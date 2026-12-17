// AI/Live/LiveConfession.swift
// SF8: the culprit confesses on the on-device model, in their own voice, after the verdict. A fresh session
// with no tools. The stream is gated by sentence: a sentence reaches the screen only once it is complete and
// passes `ConfessionGuard`, so no unchecked word is ever shown. Any failure before the first sentence plays
// the authored line instead; a bad later sentence ends the confession at the last good one.
import Foundation
import FoundationModels

actor LiveConfession: Confessing {
    private let model: SystemLanguageModel
    private let caseFile: CaseFile
    private let fallback: ScriptedConfession

    init(caseFile: CaseFile, fallback: ScriptedConfession = ScriptedConfession()) {
        self.model = SystemLanguageModel(useCase: .general, guardrails: .default)
        self.caseFile = caseFile
        self.fallback = fallback
    }

    static func instructions(for brief: ConfessionBrief) -> String {
        let situation = brief.proven
            ? "The detective has just proven the case against you. Confess, in the first person, in at most three short sentences: what you did and why."
            : "The detective named you correctly but could not prove it. In at most two short sentences, admit nothing about how it was done and tell the detective they have not shown it."
        return """
        You are \(brief.name), \(brief.role), in a family-friendly mystery party game. \(brief.voice) \
        \(brief.demeanor) \(situation) Stay in character and keep it calm and dignified. Use only the facts in \
        the prompt. Never invent names, times, places or objects. Never mention violence or harm.
        """
    }

    static func prompt(for brief: ConfessionBrief) -> String {
        var lines: [String] = ["Case: \(brief.caseTitle)"]
        if brief.proven {
            lines.append("What happened: \(brief.narrative)")
            lines.append("Why: \(brief.motive)")
            lines.append("How: \(brief.method)")
        }
        lines.append("Something like what you might say: \(brief.authored)")
        lines.append(brief.proven ? "Your confession:" : "Your answer:")
        return lines.joined(separator: "\n")
    }

    nonisolated func confess(_ brief: ConfessionBrief) -> AsyncThrowingStream<ConfessionEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.run(brief, into: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ brief: ConfessionBrief,
                     into continuation: AsyncThrowingStream<ConfessionEvent, Error>.Continuation) async throws {
        guard model.isAvailable else {
            try await ScriptedConfession.speak(brief.authored, origin: .authored, beat: fallback.beat, into: continuation)
            return
        }
        let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(Self.instructions(for: brief)))
        session.transcriptErrorHandlingPolicy = .revertTranscript
        let options = GenerationOptions(samplingMode: .random(probabilityThreshold: 0.85), temperature: 0.6,
                                        maximumResponseTokens: 160, toolCallingMode: .disallowed)
        var gate = ConfessionGate(guardian: ConfessionGuard(brief: brief, caseFile: caseFile))
        do {
            let stream = session.streamResponse(to: Prompt(Self.prompt(for: brief)), options: options)
            for try await snapshot in stream {
                for event in gate.feed(snapshot.content) { continuation.yield(event) }
                if gate.isClosed { break }
            }
            for event in gate.finish() { continuation.yield(event) }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A model error: keep what was released, or fall back below.
        }
        try Task.checkCancellation()
        if let line = gate.line {
            continuation.yield(.final(line))
        } else {
            try await ScriptedConfession.speak(brief.authored, origin: .authored, beat: fallback.beat, into: continuation)
        }
    }
}

/// Releases model text one checked sentence at a time (docs/specs/SGT-sergeant.md 4.3). Fed cumulative
/// snapshots; pure, so it is tested without the model.
struct ConfessionGate: Sendable {
    let guardian: ConfessionGuard
    private(set) var released: [String] = []
    /// True once a sentence failed or the caps were reached; nothing more is released.
    private(set) var isClosed = false
    private var last = ""

    init(guardian: ConfessionGuard) {
        self.guardian = guardian
    }

    /// Releases the sentences of `snapshot` known to be complete. Returns one partial event per sentence.
    mutating func feed(_ snapshot: String) -> [ConfessionEvent] {
        last = snapshot
        return release(ConfessionText.completed(in: snapshot).done)
    }

    /// The stream ended: the last sentence is complete too.
    mutating func finish() -> [ConfessionEvent] {
        release(ConfessionText.sentences(last))
    }

    /// The confession as released, or nil when nothing passed (the authored line plays instead).
    var line: ConfessionLine? {
        released.isEmpty ? nil : ConfessionLine(text: released.joined(separator: " "), origin: .model)
    }

    private mutating func release(_ sentences: [String]) -> [ConfessionEvent] {
        guard !isClosed else { return [] }
        var events: [ConfessionEvent] = []
        for sentence in sentences.dropFirst(released.count) {
            let words = ConfessionText.wordCount((released + [sentence]).joined(separator: " "))
            guard released.count < ConfessionText.maxSentences, words <= ConfessionText.maxWords,
                  guardian.accepts(sentence) else {
                isClosed = true
                break
            }
            released.append(sentence)
            events.append(.partial(released.joined(separator: " ")))
        }
        return events
    }
}

/// Checks one sentence of a generated confession: every clock time and case entity it mentions must appear
/// in the brief's ground text (`ClaimGuard`), no banned word, at most 40 words, and the culprit never speaks
/// of themselves by name.
struct ConfessionGuard: Sendable {
    static let maxSentenceWords = 40
    static let refusals = ["i can't", "i cannot", "as an ai", "i'm sorry, but", "language model"]

    let brief: ConfessionBrief
    private let entities: Set<String>
    private let ownName: Set<String>

    init(brief: ConfessionBrief, caseFile: CaseFile) {
        self.brief = brief
        entities = CaseVocabulary.entityTerms(in: caseFile)
        ownName = CaseVocabulary.nameTerms(brief.name)
    }

    func accepts(_ sentence: String) -> Bool {
        let text = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, ConfessionText.wordCount(text) <= Self.maxSentenceWords else { return false }
        let lower = text.lowercased()
        if Self.refusals.contains(where: lower.contains) { return false }
        if CaseVocabulary.bannedWords.contains(where: { CaseVocabulary.mentions(text, $0) }) { return false }
        if ownName.contains(where: { CaseVocabulary.mentions(text, $0) }) { return false }
        return ClaimGuard().violations(in: text, allowed: [brief.groundText], caseEntities: entities) == nil
    }
}
