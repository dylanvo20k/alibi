// Voice/ScriptedTranscription.swift
// DEBUG only: a recogniser that "hears" a fixed phrase, word by word, the way the live one reports
// speech (volatile words growing, then the settled sentence, with an input level). Simulators ship speech
// models that fail to load, so this is how the whole voice path (button, model, question field, send)
// runs end to end on one: `-AlibiVoiceScript "Where were you at nine?"`. Owned by DEV.
#if DEBUG
import Foundation

@MainActor final class ScriptedTranscription: SpeechTranscribing {
    static let argument = "AlibiVoiceScript"

    /// The phrase from `-AlibiVoiceScript`, if any.
    static var phrase: String? {
        guard let text = UserDefaults.standard.string(forKey: argument), !text.isEmpty else { return nil }
        return text
    }

    let phrase: String
    let wordDelay: Duration
    private var task: Task<Void, Never>?
    private var continuation: AsyncStream<TranscriptUpdate>.Continuation?

    init(phrase: String, wordDelay: Duration = .milliseconds(320)) {
        self.phrase = phrase
        self.wordDelay = wordDelay
    }

    var requiresSpeechRecognitionPermission: Bool { false }

    func supports(_ locale: Locale) async -> Bool { true }

    func prepare(locale: Locale, progress: @escaping @MainActor (Double) -> Void) async throws {
        progress(1)
    }

    func start(locale: Locale, vocabulary: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        cancel()
        let (stream, continuation) = AsyncStream.makeStream(of: TranscriptUpdate.self)
        self.continuation = continuation
        let words = phrase.split(separator: " ").map(String.init)
        let delay = wordDelay
        task = Task {
            for count in 1...max(words.count, 1) {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                continuation.yield(TranscriptUpdate(kind: .level(Float.random(in: 0.45...0.9))))
                continuation.yield(TranscriptUpdate(kind: .volatile(words.prefix(count).joined(separator: " "))))
            }
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            continuation.yield(TranscriptUpdate(kind: .level(0.1)))
            continuation.yield(TranscriptUpdate(kind: .final(phrase)))
        }
        return stream
    }

    func finish() async {
        await task?.value
        continuation?.finish()
        continuation = nil
        task = nil
    }

    func cancel() {
        task?.cancel()
        task = nil
        continuation?.finish()
        continuation = nil
    }
}
#endif
