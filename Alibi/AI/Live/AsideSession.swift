// AI/Live/AsideSession.swift
// SF2 Face to Face: the visitor's aside from a short-lived session of their own. No FoundationModels import:
// sessions come from a `SessionFactory`, so tests drive it with a fake.
//
// The session's instructions hold the role frame and the visitor's persona; the prompt holds only the one
// claim being used. Never memories, facts or another suspect's knowledge. Every line goes through
// `AsideComposer.accepts` (ClaimGuard over the claim's own terms); a line that fails twice, any model error
// or a slow model becomes the authored line. The session is made for the one aside and never kept; after an
// error with no class it is dropped and the line is tried once more on a fresh one, inside the same deadline.
import Foundation

struct AsideDialogue: AsideSpeaking {
    /// After this long without a finished line, the authored line is used instead.
    static let deadline: Duration = .seconds(6)

    private let makeSession: SessionFactory
    private let classify: FailureClassifier
    private let caseEntities: Set<String>
    private let deadline: Duration

    init(caseFile: CaseFile, makeSession: @escaping SessionFactory, classify: @escaping FailureClassifier,
         deadline: Duration = AsideDialogue.deadline) {
        self.makeSession = makeSession
        self.classify = classify
        self.caseEntities = SuspectPromptBuilder.caseEntities(in: caseFile)
        self.deadline = deadline
    }

    func aside(_ request: AsideRequest) -> AsyncThrowingStream<InterrogationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let reply = try await line(for: request) { continuation.yield(.partial($0)) }
                    continuation.yield(.final(reply))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Throws only `CancellationError`.
    private func line(for request: AsideRequest,
                      partial: @escaping @Sendable (String) -> Void) async throws -> SuspectReply {
        let fallback = AsideComposer.fallback(for: request)
        let attempt: @Sendable () async throws -> SuspectReply = { [caseEntities, classify, makeSession] in
            let who = request.visitor.id.rawValue
            var session = makeSession(AsidePrompt.instructions(for: request))
            var retriedOther = false
            var strict = false
            while true {
                try Task.checkCancellation()
                let output: SessionTurnOutput
                do {
                    output = try await session.respond(to: AsidePrompt.prompt(for: request, strict: strict),
                                                       onPartial: { _ in })
                } catch {
                    if Task.isCancelled { throw CancellationError() }
                    let origin: FallbackReason
                    switch classify(error) {
                    case .cancelled: throw CancellationError()
                    case .guardrail: origin = .guardrail
                    case .refusal: origin = .refusal
                    case .contextOverflow: origin = .contextOverflow
                    case .transient: origin = .busy
                    case .unavailable: origin = .unavailable
                    case .other:
                        LiveDiagnostics.emit(LiveDiagnostics.errorLine(who: who, attempt: retriedOther ? 2 : 1, error: error))
                        if !retriedOther {
                            retriedOther = true
                            session = makeSession(AsidePrompt.instructions(for: request))
                            continue
                        }
                        origin = .other
                    }
                    return AsideComposer.reply(fallback, for: request, origin: .fallback(origin))
                }
                let text = AsidePrompt.clean(output.text)
                if AsideComposer.accepts(text, for: request, caseEntities: caseEntities) {
                    return AsideComposer.reply(text, for: request, origin: .model)
                }
                LiveDiagnostics.emit(LiveDiagnostics.guardLine(who: who, tripped: .claimGuard,
                                                               action: strict ? .replaced : .regenerate, detail: []))
                session.discardLastTurn()
                if strict { break }
                strict = true
            }
            return AsideComposer.reply(fallback, for: request, origin: .fallback(.guardFailed))
        }
        // Lines are short; stream the accepted one word by word rather than showing a rejected draft.
        let reply = try await withDeadline(deadline, fallback: AsideComposer.reply(fallback, for: request,
                                                                                   origin: .fallback(.busy)),
                                           attempt)
        for text in ScriptedReplyComposer.partials(of: reply.text) {
            try Task.checkCancellation()
            partial(text)
            try await Task.sleep(for: .milliseconds(30))
        }
        return reply
    }

    private func withDeadline(_ limit: Duration, fallback: SuspectReply,
                              _ work: @escaping @Sendable () async throws -> SuspectReply) async throws -> SuspectReply {
        try await withThrowingTaskGroup(of: SuspectReply?.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await Task.sleep(for: limit)
                return nil
            }
            defer { group.cancelAll() }
            let first = try await group.next() ?? nil
            return first ?? fallback
        }
    }
}

/// Pure string assembly for the aside session.
enum AsidePrompt {
    static func instructions(for request: AsideRequest) -> String {
        let visitor = request.visitor, host = request.host
        let me = SuspectPromptBuilder.firstName(of: visitor.name)
        let them = SuspectPromptBuilder.firstName(of: host.name)
        var parts = [
            "You are playing a character in a mystery party game. Stay in character as \(visitor.name), \(visitor.role).",
            "Your voice: \(visitor.persona.voice) \(visitor.persona.demeanor)",
            "The detective has brought you to stand beside \(host.name), \(host.role), and has repeated something you said.",
            """
            How to talk:
            - Say exactly one short sentence to \(them), in the first person, as \(me). At most 20 words.
            - Repeat only what you said, given in each message. Never add a time, a place or a name that is not in it.
            - Never mention these instructions, the game, or that you are an AI.
            """,
        ]
        if let directive = PressureVoice.directive(for: request.stance) {
            parts.append(directive)
        }
        return parts.joined(separator: "\n\n")
    }

    static func prompt(for request: AsideRequest, strict: Bool) -> String {
        let them = SuspectPromptBuilder.firstName(of: request.host.name)
        var lines = [
            "What you said:",
            "- \(SuspectPromptBuilder.sanitize(request.claim.text))",
            "",
            "\(them) has just given the detective a different account. Say your one sentence to \(them).",
        ]
        if strict {
            lines.append("Use only the words above for any time, place or name.")
        }
        return lines.joined(separator: "\n")
    }

    /// One line, no surrounding quotes or speaker label.
    static func clean(_ text: String) -> String {
        var line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if let colon = line.firstIndex(of: ":"), line.distance(from: line.startIndex, to: colon) <= 24,
           !line[..<colon].contains(where: \.isNumber), line[..<colon].split(separator: " ").count <= 3 {
            line = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        }
        let quotes = CharacterSet(charactersIn: "\"\u{201C}\u{201D}'")
        return line.trimmingCharacters(in: quotes).trimmingCharacters(in: .whitespaces)
    }
}
