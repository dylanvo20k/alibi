// AI/Live/LiveInterrogator.swift
// The live turn pipeline (PLAN sections 3, 4, 5). No FoundationModels import: the model is reached through
// `SessionDriving`, and framework errors are mapped by the injected `FailureClassifier`.
import Foundation

actor LiveInterrogator: Interrogating {
    private let suspect: Suspect
    private let mind: SuspectMind
    private let builder: SuspectPromptBuilder
    private let caseEntities: Set<String>
    private let caseWords: Set<String>
    private let fixedAllowed: Set<String>
    private let contextSize: Int
    private let makeSession: SessionFactory
    private let classify: FailureClassifier
    private let retryDelay: Duration
    private let claimGuard = ClaimGuard()
    private let storyGuard = StoryGuard()
    private let deadline: ReplyDeadline
    private let beatDeadline: ReplyDeadline

    private var session: (any SessionDriving)?
    private var ledger: ContextLedger
    private var lastExchange: SuspectPromptBuilder.Exchange?
    private var consecutiveBlocks = 0
    private var budgetChecked = false
    /// Pressure and rapport: one line of voice direction per turn (Features/Pressure).
    private var stance: PressureStance = .steady
    /// Set when the session was given up (a timeout, a failure with no class, two transient failures): the
    /// next turn starts a fresh one, rebuilt with the recap of what the suspect has said.
    private var needsFreshSession = false
    /// Turns that ended with no reply because generation failed on two sessions (`fallback(other)`), with no
    /// answer from the model since.
    private var failedTurns = 0
    /// Set by a turn that gave its session up and wants the replacement ready before the next question:
    /// after an admission the player usually goes straight on with the same suspect.
    private var warmsReplacement = false

    /// True once the model became unusable for this suspect (assets, locale, or failures on fresh sessions
    /// turn after turn); replies are then engine text.
    private(set) var isDegraded = false
    /// Number of sessions built so far (first build plus every reset). Exposed for tests.
    private(set) var sessionBuilds = 0
    var ledgerSnapshot: ContextLedger { ledger }

    init(
        suspect: Suspect,
        mind: SuspectMind,
        caseFile: CaseFile,
        contextSize: Int,
        resetFraction: Double = LiveTuning.resetFraction,
        retryDelay: Duration = LiveTuning.retryDelay,
        deadline: ReplyDeadline = .standard,
        beatDeadline: ReplyDeadline = .beat,
        classify: @escaping FailureClassifier,
        makeSession: @escaping SessionFactory
    ) {
        self.suspect = suspect
        self.mind = mind
        self.builder = SuspectPromptBuilder(suspect: suspect, caseFile: caseFile)
        self.caseEntities = SuspectPromptBuilder.caseEntities(in: caseFile)
        self.caseWords = AdmissionBeat.vocabulary(of: caseFile)
        self.fixedAllowed = [caseFile.setting, suspect.name, suspect.role]
        self.contextSize = contextSize
        self.ledger = ContextLedger(contextSize: contextSize, resetFraction: resetFraction)
        self.retryDelay = retryDelay
        self.deadline = deadline
        self.beatDeadline = beatDeadline
        self.classify = classify
        self.makeSession = makeSession
    }

    // MARK: Interrogating

    func setStance(_ stance: PressureStance) {
        self.stance = stance
    }

    func prewarm() async {
        // A turn in flight, and the replacement it may be building, come first.
        await lastTurn?.value
        guard !isDegraded else { return }
        if ledger.shouldReset || needsFreshSession {
            needsFreshSession = false
            await resetSession()
        }
        ensureSession().prewarm(promptPrefix: LiveTuning.promptPrefix)
    }

    nonisolated func ask(_ move: PlayerMove) -> AsyncThrowingStream<InterrogationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                await self.run(move, continuation)
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Turn

    private struct PreparedTurn: Sendable {
        var prompt: String
        var strictPrompt: String
        var claims: [Claim]                 // shown to the model (and the player on fallback)
        var droppedClaimIDs: Set<ClaimID>   // recalled beyond the per-turn cap
        var brokeMemories: [MemoryID]
        var isBrokenPresentation: Bool
        var detectiveLine: String
        var playerText: String
        var emptyLine: String               // dontKnow or noEffect, for degraded replies
    }

    /// Turns are chained so a cancelled turn finishes its cleanup (`endTurn`) before the next one begins,
    /// even if the caller re-asks immediately after cancelling. The link in the chain also covers what a
    /// turn leaves to be done once its reply is out (`warmReplacement`).
    private var lastTurn: Task<Void, Never>?

    private func run(_ move: PlayerMove, _ continuation: AsyncThrowingStream<InterrogationEvent, Error>.Continuation) async {
        let previous = lastTurn
        let current = Task {
            await previous?.value
            do {
                try Task.checkCancellation()
                let reply = try await self.turn(move) { continuation.yield(.partial($0)) }
                try Task.checkCancellation()
                continuation.yield(.final(reply))
                continuation.finish()
            } catch {
                continuation.finish(throwing: CancellationError())
            }
        }
        // Not part of `current`: the reply is out by then, and the caller's cancellation must not reach it.
        lastTurn = Task {
            await current.value
            await self.warmReplacement()
        }
        await withTaskCancellationHandler {
            await current.value
        } onCancel: {
            current.cancel()
        }
    }

    /// Throws only `CancellationError`.
    private func turn(_ move: PlayerMove, partial: @escaping @Sendable (String) -> Void) async throws -> SuspectReply {
        if !isDegraded, ledger.shouldReset || needsFreshSession {
            needsFreshSession = false
            await resetSession()
        }
        await mind.beginTurn()
        let p = await prepare(move)
        if Task.isCancelled { return try await cancelTurn() }

        if isDegraded {
            if p.isBrokenPresentation {
                LiveDiagnostics.emit(LiveDiagnostics.admissionLine(who: suspect.id.rawValue, beat: nil, classify: classify))
            }
            return await degradedReply(p)
        }
        // Decision D44: an admission is the case's own text. Only the beat before it is asked of the model.
        if p.isBrokenPresentation { return try await admit(p, partial: partial) }

        var guardFailures = 0
        var retriedOverflow = false
        var retriedTransient = false
        var retriedOther = false
        let clock = ContinuousClock()
        let ends = clock.now.advanced(by: deadline.total)
        while true {
            if Task.isCancelled { return try await cancelTurn() }
            let driver = ensureSession()
            let prompt = guardFailures > 0 ? p.strictPrompt : p.prompt
            let output: SessionTurnOutput
            do {
                let remaining = clock.now.duration(to: ends)
                guard remaining > .zero else { throw ReplyTimedOut() }
                output = try await DeadlineRace.run(firstToken: min(deadline.firstToken, remaining), total: remaining) { onText in
                    try await driver.respond(to: prompt) { text in
                        if !text.isEmpty { onText() }
                        partial(text)
                    }
                }
            } catch is ReplyTimedOut {
                if Task.isCancelled { return try await cancelTurn() }
                // The stalled session may still be generating; abandon it and refund the question.
                abandonSession()
                return await fallbackReply(p, reason: .busy, line: suspect.fallbackLines.deflect)
            } catch {
                let failure: TurnFailure = Task.isCancelled ? .cancelled : classify(error)
                switch failure {
                case .cancelled:
                    return try await cancelTurn()
                case .guardrail, .refusal:
                    consecutiveBlocks += 1
                    var line = suspect.fallbackLines.deflect
                    if consecutiveBlocks >= LiveTuning.consecutiveBlocksBeforeHint {
                        line += "\n\n" + LiveTuning.blockedHint
                        consecutiveBlocks = 0
                    }
                    return await fallbackReply(p, reason: failure == .guardrail ? .guardrail : .refusal, line: line, resetsBlocks: false)
                case .contextOverflow:
                    if !retriedOverflow {
                        retriedOverflow = true
                        await resetSession()
                        continue
                    }
                    return await fallbackReply(p, reason: .contextOverflow, line: suspect.fallbackLines.dontKnow)
                case .transient:
                    if !retriedTransient {
                        retriedTransient = true
                        do { try await Task.sleep(for: retryDelay) } catch { return try await cancelTurn() }
                        continue
                    }
                    // Busy twice running: nothing says this session will ever answer, so it is not kept.
                    abandonSession()
                    return await fallbackReply(p, reason: .busy, line: suspect.fallbackLines.deflect)
                case .unavailable:
                    isDegraded = true
                    session = nil
                    return await degradedReply(p)
                case .other:
                    // A session that failed this way is never used again: seen live, it then failed at once on
                    // every later turn while the other suspects' sessions went on answering.
                    LiveDiagnostics.emit(LiveDiagnostics.errorLine(who: suspect.id.rawValue, attempt: retriedOther ? 2 : 1,
                                                                   error: error))
                    abandonSession()
                    if !retriedOther {
                        retriedOther = true
                        needsFreshSession = false
                        await resetSession()
                        continue
                    }
                    // The fresh session failed too. Once: an in-character line, refunded, and the next turn starts
                    // on another fresh session. Twice running: the model is not answering for this suspect, so
                    // they speak the engine's words from here on and the case stays solvable.
                    failedTurns += 1
                    if failedTurns >= LiveTuning.failedTurnsBeforeDegraded {
                        isDegraded = true
                        LiveDiagnostics.emit(LiveDiagnostics.degradedLine(
                            who: suspect.id.rawValue, reason: "\(failedTurns) turns running failed on fresh sessions"))
                        return await degradedReply(p)
                    }
                    return await fallbackReply(p, reason: .other, line: suspect.fallbackLines.deflect)
                }
            }

            failedTurns = 0
            await recordUsage(output, driver: driver)
            if Task.isCancelled { return try await cancelTurn() }

            let allowed = await allowedTerms(for: p)
            var text = Self.tidy(output.text)
            let lines = suspect.fallbackLines
            let story = StoryGuard.Context(served: p.claims.map(\.text), said: await mind.saidSoFar().map(\.text),
                                           ownLines: [lines.dontKnow, lines.deflect, lines.noEffect],
                                           background: [builder.setting, p.playerText])
            // What the suspect added on their own account is left out; the rest of the reply stands or
            // falls like any other.
            if LiveTuning.leavesOutUnfoundedParts, let cut = storyGuard.trimmed(text, context: story) {
                LiveDiagnostics.emit(LiveDiagnostics.guardLine(who: suspect.id.rawValue, tripped: .storyGuard,
                                                               action: .trimmed, detail: cut.dropped))
                text = cut.text
                partial(text)
            }
            if let trip = guardTrip(text, promptLine: p.detectiveLine, allowed: allowed, story: story) {
                guardFailures += 1
                driver.discardLastTurn()
                let replaces = guardFailures >= 2
                LiveDiagnostics.emit(LiveDiagnostics.guardLine(who: suspect.id.rawValue, tripped: trip.tripped,
                                                               action: replaces ? .replaced : .regenerate, detail: trip.detail))
                if replaces {
                    consecutiveBlocks = 0
                    let text = p.claims.isEmpty ? p.emptyLine : Self.verbatim(p.claims)
                    return await finish(p, text: text, origin: .fallback(.guardFailed), counts: true, pinnable: !p.claims.isEmpty)
                }
                continue
            }

            consecutiveBlocks = 0
            return await finish(p, text: text, origin: .model, counts: true, pinnable: true)
        }
    }

    private func prepare(_ move: PlayerMove) async -> PreparedTurn {
        switch move {
        case .question(let raw):
            let text = SuspectPromptBuilder.sanitize(raw)
            let recalled = await mind.recall(matching: text)
            let shown = Array(recalled.prefix(LiveTuning.maxClaimsPerTurn))
            let dropped = Set(recalled.dropFirst(LiveTuning.maxClaimsPerTurn).map(\.id))
                .subtracting(shown.map(\.id))
            return PreparedTurn(
                prompt: builder.questionPrompt(text, claims: shown, stance: stance),
                strictPrompt: builder.questionPrompt(text, claims: shown, strict: true, stance: stance),
                claims: shown,
                droppedClaimIDs: dropped,
                brokeMemories: [],
                isBrokenPresentation: false,
                detectiveLine: text,
                playerText: text,
                emptyLine: suspect.fallbackLines.dontKnow
            )
        case .present(let proof, let title, let comment):
            let result = await mind.present(proof)
            var claims: [Claim] = []
            if case .broke(let broke) = result { claims = broke }
            var memories: [MemoryID] = []
            for c in claims where !memories.contains(c.memory) { memories.append(c.memory) }
            let line = SuspectPromptBuilder.detectiveLine(title: title, comment: comment)
            return PreparedTurn(
                prompt: builder.presentationPrompt(title: title, comment: comment, result: result, stance: stance),
                strictPrompt: builder.presentationPrompt(title: title, comment: comment, result: result, strict: true,
                                                         stance: stance),
                claims: claims,
                droppedClaimIDs: [],
                brokeMemories: memories,
                isBrokenPresentation: !claims.isEmpty,
                detectiveLine: line,
                playerText: title + " " + line,
                emptyLine: suspect.fallbackLines.noEffect
            )
        }
    }

    // MARK: Replies

    private func finish(_ p: PreparedTurn, text: String, origin: ReplyOrigin, counts: Bool, pinnable: Bool) async -> SuspectReply {
        let served = await mind.endTurn().filter { !p.droppedClaimIDs.contains($0) }
        lastExchange = .init(detective: p.detectiveLine, reply: text)
        return SuspectReply(
            text: text,
            claims: served,
            brokeMemories: p.brokeMemories,
            origin: origin,
            countsAgainstLimit: counts,
            isPinnable: pinnable && !text.isEmpty
        )
    }

    /// The reply to a presentation or a confrontation that broke a story (decision D44): the authored
    /// admission, exactly, after at most one short beat of reaction from the model. The beat is asked for
    /// once; a beat that breaks its rules, comes too late or fails leaves the admission to be spoken alone,
    /// at once. Either way the reply counts and can be pinned, and nothing follows the admission.
    ///
    /// `origin` tells the two apart: `.model` for a beat and the authored text, `.fallback(reason)` for the
    /// authored text alone, where the reason says what became of the beat.
    private func admit(_ p: PreparedTurn, partial: @escaping @Sendable (String) -> Void) async throws -> SuspectReply {
        let admission = Self.verbatim(p.claims)
        let outcome = await AdmissionBeat.attempt(on: ensureSession(), prompt: p.prompt, caseEntities: caseEntities,
                                                  caseWords: caseWords, promptLine: SuspectPromptBuilder.beatDetectiveLine, deadline: beatDeadline,
                                                  partial: partial)
        // This session told the story that has just broken and never heard the admission; it may also
        // still be generating a beat that was stopped. The next turn speaks from one built from the recap,
        // which holds the admission in the authored words.
        abandonSession()
        warmsReplacement = true

        var beat: String?
        let origin: ReplyOrigin
        switch outcome {
        case .cancelled:
            return try await cancelTurn()
        case .spoken(let text):
            beat = text
            origin = .model
            failedTurns = 0
            consecutiveBlocks = 0
        case .rejected:
            // The model answered, only not with a beat.
            origin = .fallback(.guardFailed)
            failedTurns = 0
            consecutiveBlocks = 0
        case .slow:
            origin = .fallback(.busy)
        case .failed(let error):
            // A failed beat is not a failed turn: the admission is spoken, nothing is retried, and neither
            // the count of failed turns (D32) nor the count of blocked ones moves.
            switch classify(error) {
            case .guardrail: origin = .fallback(.guardrail)
            case .refusal: origin = .fallback(.refusal)
            case .contextOverflow: origin = .fallback(.contextOverflow)
            case .transient: origin = .fallback(.busy)
            case .unavailable:
                isDegraded = true
                origin = .fallback(.unavailable)
            case .other, .cancelled:
                LiveDiagnostics.emit(LiveDiagnostics.errorLine(who: suspect.id.rawValue, attempt: 1, error: error))
                origin = .fallback(.other)
            }
        }
        if Task.isCancelled { return try await cancelTurn() }
        LiveDiagnostics.emit(LiveDiagnostics.admissionLine(who: suspect.id.rawValue, beat: outcome, classify: classify))
        let text = AdmissionBeat.reply(beat: beat, admission: admission)
        partial(text)
        let reply = await finish(p, text: text, origin: origin, counts: true, pinnable: true)
        // The replacement's recap already holds the admission among what the suspect has told. Quoting it
        // again as the last exchange made the fresh session say it back to whatever was asked next.
        lastExchange = nil
        return reply
    }

    /// Recoverable failure: refunded.
    private func fallbackReply(_ p: PreparedTurn, reason: FallbackReason, line: String, resetsBlocks: Bool = true) async -> SuspectReply {
        if resetsBlocks { consecutiveBlocks = 0 }
        _ = await mind.endTurn()
        return SuspectReply(text: line, claims: [], brokeMemories: [], origin: .fallback(reason), countsAgainstLimit: false, isPinnable: false)
    }

    /// Model unusable for this suspect: answer with the engine's claim texts, like the scripted edition.
    private func degradedReply(_ p: PreparedTurn) async -> SuspectReply {
        let text = p.claims.isEmpty ? p.emptyLine : Self.verbatim(p.claims)
        return await finish(p, text: text, origin: .fallback(.unavailable), counts: true, pinnable: !p.claims.isEmpty)
    }

    /// The first check a model reply fails, with what it objected to; nil when the reply stands.
    private func guardTrip(_ text: String, promptLine: String, allowed: Set<String>,
                           story: StoryGuard.Context) -> (tripped: LiveDiagnostics.GuardTrip, detail: [String])? {
        if PromptEcho.isEcho(text, promptLine: promptLine) { return (.promptEcho, [String(text.prefix(160))]) }
        if let terms = claimGuard.violations(in: text, allowed: allowed, caseEntities: caseEntities) {
            return (.claimGuard, terms)
        }
        if let problems = storyGuard.problems(in: text, context: story) { return (.storyGuard, problems) }
        return nil
    }

    private func cancelTurn() async throws -> SuspectReply {
        _ = await mind.endTurn()
        throw CancellationError()
    }

    /// One paragraph of speech: markdown hard breaks and stray newlines become spaces, and a list marker at
    /// the head of a line is dropped (asked to tell what it remembers, the model sometimes hands the lines
    /// back as the list it was given; the words are the suspect's, the dashes are not speech).
    static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .map { line -> String in
                var line = line.trimmingCharacters(in: .whitespaces)
                while let marker = ["- ", "* ", "\u{2022} "].first(where: line.hasPrefix) {
                    line = String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
                }
                return line
            }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func verbatim(_ claims: [Claim]) -> String {
        claims.map(\.text).joined(separator: " ")
    }

    // MARK: Session and budget

    private func ensureSession() -> any SessionDriving {
        if let session { return session }
        let driver = makeSession(builder.instructions())
        session = driver
        sessionBuilds += 1
        checkBudgetOnce(driver)
        return driver
    }

    /// Gives the session up. It may be broken or still generating, so nothing more is asked of it; the next
    /// turn (or the retry within this one) builds another from the recap.
    private func abandonSession() {
        session = nil
        needsFreshSession = true
    }

    /// Builds and prewarms the session a turn asked for (`warmsReplacement`), once its reply is out.
    private func warmReplacement() async {
        guard warmsReplacement else { return }
        warmsReplacement = false
        guard !isDegraded, needsFreshSession else { return }
        needsFreshSession = false
        await resetSession()
        session?.prewarm(promptPrefix: LiveTuning.promptPrefix)
    }

    private func resetSession() async {
        let said = await mind.saidSoFar()
        let recap = SuspectPromptBuilder.recap(said: said, lastExchange: lastExchange)
        let driver = makeSession(builder.instructions(recap: recap))
        session = driver
        sessionBuilds += 1
        let baseline = await driver.baselineTokenCount() ?? 0
        ledger.didReset(baselineTokens: baseline)
    }

    private func recordUsage(_ output: SessionTurnOutput, driver: any SessionDriving) async {
        if output.inputTokens + output.outputTokens > 0 {
            ledger.record(inputTokens: output.inputTokens, outputTokens: output.outputTokens)
        } else if let measured = await driver.transcriptTokenCount() {
            ledger.record(inputTokens: measured, outputTokens: 0)
        }
    }

    private func checkBudgetOnce(_ driver: any SessionDriving) {
        #if DEBUG
        guard !budgetChecked else { return }
        budgetChecked = true
        let limit = Int(Double(ContextLedger(contextSize: contextSize).contextSize) * LiveTuning.instructionBudgetFraction)
        let name = suspect.name
        Task.detached(priority: .background) {
            guard let tokens = await driver.baselineTokenCount() else { return }
            if tokens > limit {
                assertionFailure("Instructions for \(name) use \(tokens) tokens, over the \(limit)-token budget.")
            }
        }
        #endif
    }

    private func allowedTerms(for p: PreparedTurn) async -> Set<String> {
        var allowed = await mind.allowedTerms()
        allowed.formUnion(fixedAllowed)
        allowed.insert(p.playerText)
        for claim in p.claims { allowed.insert(claim.text) }
        for claim in await mind.saidSoFar() { allowed.insert(claim.text) }
        return allowed
    }
}

extension LiveInterrogator: StanceReceiving {}
