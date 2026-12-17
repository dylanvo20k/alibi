// AI/Live/Overheard/OverheardDialogue.swift
// Two suspect sessions in dialogue for an overheard conversation. No FoundationModels import: sessions
// come from a `SessionFactory`, so tests drive it with a fake.
import Foundation

/// Runs an `OverheardPlan` with one session per speaker. Each session gets its own persona and, per line,
/// only the claims the planner allowed for that line plus what its partner just said. Every line goes
/// through `ClaimGuard`; a line that fails twice, or any model error, becomes the engine's fallback text.
struct OverheardDialogue: Eavesdropping {
    private let caseFile: CaseFile
    private let makeSession: SessionFactory
    private let classify: FailureClassifier
    private let caseEntities: Set<String>

    init(caseFile: CaseFile, makeSession: @escaping SessionFactory, classify: @escaping FailureClassifier) {
        self.caseFile = caseFile
        self.makeSession = makeSession
        self.classify = classify
        self.caseEntities = SuspectPromptBuilder.caseEntities(in: caseFile)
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
            sessions[beat.speaker] = session
            let (text, origin) = try await line(for: beat, plan: plan, builder: builder, session: session,
                                                partner: previous, heard: heard) { partial in
                continuation.yield(.partial(beat: index, text: partial))
            }
            let line = OverheardLine(id: UUID(), speaker: beat.speaker, text: text,
                                     claims: beat.claims.map(\.id), origin: origin)
            continuation.yield(.line(beat: index, line))
            heard.append(text)
            previous = text
        }
    }

    /// Throws only `CancellationError`.
    private func line(for beat: OverheardBeat, plan: OverheardPlan, builder: OverheardPromptBuilder,
                      session: any SessionDriving, partner: String?, heard: [String],
                      partial: @escaping @Sendable (String) -> Void) async throws -> (String, ReplyOrigin) {
        let allowed = builder.allowedTerms(claims: beat.claims, heard: heard)
        let guardrail = ClaimGuard()
        for attempt in 0..<2 {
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
                case .guardrail: return (beat.fallback, .fallback(.guardrail))
                case .refusal: return (beat.fallback, .fallback(.refusal))
                case .contextOverflow: return (beat.fallback, .fallback(.contextOverflow))
                case .transient: return (beat.fallback, .fallback(.busy))
                case .unavailable: return (beat.fallback, .fallback(.unavailable))
                case .other: return (beat.fallback, .fallback(.other))
                }
            }
            let text = output.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, !PromptEcho.isEcho(text, speakers: speakers(beat), partnerLine: partner),
               guardrail.violations(in: text, allowed: allowed, caseEntities: caseEntities) == nil {
                return (text, .model)
            }
            session.discardLastTurn()
        }
        partial(beat.fallback)
        return (beat.fallback, .fallback(.guardFailed))
    }

    /// The first names the line prompts use as labels.
    private func speakers(_ beat: OverheardBeat) -> [String] {
        [beat.speaker, beat.listener].compactMap(suspect).map { SuspectPromptBuilder.firstName(of: $0.name) }
    }

    private func suspect(_ id: SuspectID) -> Suspect? {
        caseFile.suspects.first { $0.id == id }
    }
}
