// AI/Scripted/ScriptedConfession.swift
// The culprit's words without the model: the authored confession (or non-confession), spoken one sentence
// at a time. Also the fallback for every live failure. Must not import FoundationModels.
import Foundation

struct ScriptedConfession: Confessing {
    /// The pause before each sentence after the first.
    var beat: Duration = .milliseconds(900)

    func confess(_ brief: ConfessionBrief) -> AsyncThrowingStream<ConfessionEvent, Error> {
        let beat = beat
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await Self.speak(brief.authored, origin: .authored, beat: beat, into: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Releases `text` sentence by sentence, then the final line.
    static func speak(_ text: String, origin: ConfessionLine.Origin, beat: Duration, already: [String] = [],
                      into continuation: AsyncThrowingStream<ConfessionEvent, Error>.Continuation) async throws {
        var spoken = already
        for sentence in ConfessionText.sentences(text) {
            if !spoken.isEmpty {
                if beat > .zero { try await Task.sleep(for: beat) } else { try Task.checkCancellation() }
            }
            spoken.append(sentence)
            continuation.yield(.partial(spoken.joined(separator: " ")))
        }
        try Task.checkCancellation()
        continuation.yield(.final(ConfessionLine(text: spoken.joined(separator: " "), origin: origin)))
    }
}
