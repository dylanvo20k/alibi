// AI/Live/Overheard/OverheardDialogue.swift
// Two suspect sessions in dialogue for an overheard conversation. No FoundationModels import: sessions
// come from a `SessionFactory`, so tests drive it with a fake.
import Foundation

/// Runs an `OverheardPlan` with one session per speaker. Each session gets its own persona and, per line,
/// only the claims the planner allowed for that line plus what its partner just said. Every line goes
/// through `ClaimGuard`; a line that fails twice, or any model error, becomes the engine's fallback text.
///
/// A line that is an admission is never the model's (decision D44): it is the engine's text, exactly, after
/// at most one short beat from the speaker's session (`AdmissionBeat`).
///
/// A speaker's session lasts for the conversation, so a failed one is never kept: after an error with no
/// class the line is tried once more on a fresh session, and after any error but a guardrail or a refusal
/// (which say something about the line, not the session) the speaker's next line starts on a fresh one.
struct OverheardDialogue: Eavesdropping {
    private let caseFile: CaseFile
    private let makeSession: SessionFactory
    private let classify: FailureClassifier
    private let caseEntities: Set<String>
    private let caseWords: Set<String>

    init(caseFile: CaseFile, makeSession: @escaping SessionFactory, classify: @escaping FailureClassifier) {
        self.caseFile = caseFile
        self.makeSession = makeSession
        self.classify = classify
        self.caseEntities = SuspectPromptBuilder.caseEntities(in: caseFile)
        self.caseWords = AdmissionBeat.vocabulary(of: caseFile)
    }

    func perform(_ plan: OverheardPlan) -> AsyncThrowingStream<OverheardEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(plan, into: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ plan: OverheardPlan, into continuation: AsyncThrowingStream<OverheardEvent, Error>.Continuation) async throws {
        var sessions: [SuspectID: any SessionDriving] = [:]
        var heard: [String] = []
        var previous: String?
        for (index, beat) in plan.beats.enumerated() {
            try Task.checkCancellation()
            guard let speaker = suspect(beat.speaker), let listener = suspect(beat.listener) else { continue }
            let builder = OverheardPromptBuilder(speaker: speaker, listener: listener, setting: caseFile.setting)
            let session = sessions[beat.speaker] ?? makeSession(builder.instructions())
            let (text, origin, kept) = try await line(for: beat, plan: plan, builder: builder, session: session,
                                                      partner: previous, heard: heard) { partial in
                continuation.yield(.partial(beat: index, text: partial))
            }
            sessions[beat.speaker] = kept
            let line = OverheardLine(id: UUID(), speaker: beat.speaker, text: text,
                                     claims: beat.claims.map(\.id), origin: origin)
            continuation.yield(.line(beat: index, line))
            heard.append(text)
            previous = text
        }
    }

    /// The line, where it came from, and the session the speaker keeps for their next line (nil when the one
    /// used here failed and must not be asked again). Throws only `CancellationError`.
    private func line(for beat: OverheardBeat, plan: OverheardPlan, builder: OverheardPromptBuilder,
                      session first: any SessionDriving, partner: String?, heard: [String],
                      partial: @escaping @Sendable (String) -> Void
    ) async throws -> (String, ReplyOrigin, (any SessionDriving)?) {
        let who = beat.speaker.rawValue
        if beat.claims.contains(where: { $0.kind == .admission }) {
            return try await admission(for: beat, builder: builder, session: first, partner: partner, partial: partial)
        }
        let allowed = builder.allowedTerms(claims: beat.claims, heard: heard)
        let guardrail = ClaimGuard()
        var session = first
        var retriedOther = false
        var attempt = 0
        while attempt < 2 {
            try Task.checkCancellation()
            let prompt = builder.linePrompt(claims: beat.claims, topicLabel: plan.topicLabel,
                                            partnerLine: partner, strict: attempt > 0)
            let output: SessionTurnOutput
            do {
                output = try await session.respond(to: prompt, onPartial: partial)
            } catch {
                let failure: TurnFailure = Task.isCancelled ? .cancelled : classify(error)
                switch failure {
                case .cancelled: throw CancellationError()
                case .guardrail: return (beat.fallback, .fallback(.guardrail), session)
                case .refusal: return (beat.fallback, .fallback(.refusal), session)
                case .contextOverflow: return (beat.fallback, .fallback(.contextOverflow), nil)
                case .transient: return (beat.fallback, .fallback(.busy), nil)
                case .unavailable: return (beat.fallback, .fallback(.unavailable), nil)
                case .other:
                    LiveDiagnostics.emit(LiveDiagnostics.errorLine(who: who, attempt: retriedOther ? 2 : 1, error: error))
                    guard !retriedOther else { return (beat.fallback, .fallback(.other), nil) }
                    retriedOther = true
                    session = makeSession(builder.instructions())
                    continue
                }
            }
            let text = output.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let trip: (LiveDiagnostics.GuardTrip, [String])?
            if text.isEmpty || PromptEcho.isEcho(text, speakers: speakers(beat), promptLine: partner) {
                trip = (.promptEcho, text.isEmpty ? ["empty line"] : [])
            } else if let terms = guardrail.violations(in: text, allowed: allowed, caseEntities: caseEntities) {
                trip = (.claimGuard, terms)
            } else {
                trip = nil
            }
            guard let trip else { return (text, .model, session) }
            attempt += 1
            LiveDiagnostics.emit(LiveDiagnostics.guardLine(who: who, tripped: trip.0,
                                                           action: attempt < 2 ? .regenerate : .replaced, detail: trip.1))
            session.discardLastTurn()
        }
        partial(beat.fallback)
        return (beat.fallback, .fallback(.guardFailed), session)
    }

    /// A line that is an admission (decision D44): `beat.fallback`, which is the admission as authored,
    /// after at most one short beat from the model. One attempt, no retry. `.model` means a beat and the
    /// authored text, `.fallback(reason)` the authored text alone.
    private func admission(for beat: OverheardBeat, builder: OverheardPromptBuilder, session: any SessionDriving,
                           partner: String?, partial: @escaping @Sendable (String) -> Void
    ) async throws -> (String, ReplyOrigin, (any SessionDriving)?) {
        let outcome = await AdmissionBeat.attempt(on: session, prompt: builder.beatPrompt(partnerLine: partner),
                                                  caseEntities: caseEntities, caseWords: caseWords, promptLine: partner,
                                                  speakers: speakers(beat), partial: partial)
        if case .cancelled = outcome { throw CancellationError() }
        try Task.checkCancellation()
        LiveDiagnostics.emit(LiveDiagnostics.admissionLine(who: beat.speaker.rawValue + "(overheard)", beat: outcome,
                                                           classify: classify))
        var text = beat.fallback
        let origin: ReplyOrigin
        // A session whose beat was stopped or never came may still be generating, so it is not kept.
        var kept: (any SessionDriving)?
        switch outcome {
        case .spoken(let spoken):
            text = AdmissionBeat.reply(beat: spoken, admission: beat.fallback)
            origin = .model
            kept = session
        case .rejected:
            origin = .fallback(.guardFailed)
        case .slow:
            origin = .fallback(.busy)
        case .cancelled:
            throw CancellationError()
        case .failed(let error):
            switch classify(error) {
            case .guardrail: (origin, kept) = (.fallback(.guardrail), session)
            case .refusal: (origin, kept) = (.fallback(.refusal), session)
            case .contextOverflow: origin = .fallback(.contextOverflow)
            case .transient: origin = .fallback(.busy)
            case .unavailable: origin = .fallback(.unavailable)
            case .other, .cancelled:
                LiveDiagnostics.emit(LiveDiagnostics.errorLine(who: beat.speaker.rawValue, attempt: 1, error: error))
                origin = .fallback(.other)
            }
        }
        partial(text)
        return (text, origin, kept)
    }

    /// The first names the line prompts use as labels.
    private func speakers(_ beat: OverheardBeat) -> [String] {
        [beat.speaker, beat.listener].compactMap(suspect).map { SuspectPromptBuilder.firstName(of: $0.name) }
    }

    private func suspect(_ id: SuspectID) -> Suspect? {
        caseFile.suspects.first { $0.id == id }
    }
}
