// AI/Scripted/ScriptedOverheard.swift
// Reads an overheard conversation straight from the engine's lines. Must not import FoundationModels.
import Foundation

struct ScriptedOverheard: Eavesdropping {
    let wordDelay: Duration
    /// Pause before each line, so the two voices take turns.
    let linePause: Duration

    init(wordDelay: Duration = .milliseconds(40), linePause: Duration = .milliseconds(450)) {
        self.wordDelay = wordDelay
        self.linePause = linePause
    }

    func perform(_ plan: OverheardPlan) -> AsyncThrowingStream<OverheardEvent, Error> {
        let wordDelay = wordDelay, linePause = linePause
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for (index, beat) in plan.beats.enumerated() {
                        if linePause > .zero { try await Task.sleep(for: linePause) }
                        var shown: [Substring] = []
                        for word in beat.fallback.split(separator: " ") {
                            try Task.checkCancellation()
                            shown.append(word)
                            continuation.yield(.partial(beat: index, text: shown.joined(separator: " ")))
                            if wordDelay > .zero { try await Task.sleep(for: wordDelay) }
                        }
                        try Task.checkCancellation()
                        let line = OverheardLine(id: UUID(), speaker: beat.speaker, text: beat.fallback,
                                                 claims: beat.claims.map(\.id), origin: .scripted)
                        continuation.yield(.line(beat: index, line))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
