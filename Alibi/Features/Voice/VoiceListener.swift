// Features/Voice/VoiceListener.swift
// Hold-to-speak: microphone -> SpeechAnalyzer with an on-device SpeechTranscriber -> text.
import AVFoundation
import Speech

@MainActor
final class VoiceListener {
    enum Failure: Error, Equatable {
        case microphoneDenied, unsupported, assetsUnavailable, audio
    }

    /// The finished words plus the words still being recognised, whenever either changes.
    var onText: ((String) -> Void)?

    private var engine: AVAudioEngine?
    private var analyzer: SpeechAnalyzer?
    private var feeder: MicFeeder?
    private var resultsTask: Task<Void, Never>?
    private var finished = ""
    private var volatile = ""

    var text: String { VoiceScript.joined(finished, volatile) }
    var isRunning: Bool { engine != nil }

    /// Asks for the microphone, makes sure the recognition model is on the device (a one-time download
    /// the first time a language is used), then starts streaming the microphone into the analyzer.
    func start() async throws {
        await stopAudio()
        finished = ""
        volatile = ""
        guard await AVAudioApplication.requestRecordPermission() else { throw Failure.microphoneDenied }
        guard SpeechTranscriber.isAvailable else { throw Failure.unsupported }
        let preferred = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
        let fallback = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
        guard let locale = preferred ?? fallback else { throw Failure.unsupported }

        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [],
                                            reportingOptions: [.volatileResults], attributeOptions: [])
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
        } catch {
            throw Failure.assetsUnavailable
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw Failure.unsupported
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        do {
            try await analyzer.prepareToAnalyze(in: format)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .duckOthers])
            try session.setActive(true)

            let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let feeder = MicFeeder(converter: AnalyzerInputConverter(analyzerFormat: format), continuation: continuation)
            Self.installTap(on: input, format: input.outputFormat(forBus: 0), feeder: feeder)

            resultsTask = Task { [weak self] in
                do {
                    for try await result in transcriber.results {
                        self?.absorb(String(result.text.characters), isFinal: result.isFinal)
                    }
                } catch {}
            }
            engine.prepare()
            try engine.start()
            try await analyzer.start(inputSequence: stream)
            self.engine = engine
            self.analyzer = analyzer
            self.feeder = feeder
        } catch {
            resultsTask?.cancel()
            resultsTask = nil
            await analyzer.cancelAndFinishNow()
            throw Failure.audio
        }
    }

    /// Stops the microphone, lets the analyzer finish the last words, and returns everything heard.
    func stop() async -> String {
        await stopAudio()
        return text
    }

    /// Stops without waiting for the last words.
    func cancel() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        feeder?.finish()
        feeder = nil
        resultsTask?.cancel()
        resultsTask = nil
        if let analyzer { Task { await analyzer.cancelAndFinishNow() } }
        analyzer = nil
        deactivateSession()
    }

    private func stopAudio() async {
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        feeder?.finish()
        feeder = nil
        if let analyzer { try? await analyzer.finalizeAndFinishThroughEndOfInput() }
        analyzer = nil
        await resultsTask?.value
        resultsTask = nil
        deactivateSession()
    }

    private func absorb(_ text: String, isFinal: Bool) {
        if isFinal {
            finished = VoiceScript.joined(finished, text)
            volatile = ""
        } else {
            volatile = text
        }
        onText?(self.text)
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The tap block runs on the audio thread, so it is made outside the main actor.
    nonisolated private static func installTap(on node: AVAudioInputNode, format: AVAudioFormat, feeder: MicFeeder) {
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            feeder.feed(buffer)
        }
    }
}

/// Converts microphone buffers to the analyzer's format and queues them. Used from the audio thread.
private final class MicFeeder: @unchecked Sendable {
    private let lock = NSLock()
    private let converter: AnalyzerInputConverter
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private var done = false

    init(converter: AnalyzerInputConverter, continuation: AsyncStream<AnalyzerInput>.Continuation) {
        self.converter = converter
        self.continuation = continuation
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard !done, let inputs = try? converter.convert(buffer, at: nil) else { return }
        for input in inputs { continuation.yield(input) }
    }

    func finish() {
        lock.lock()
        defer { lock.unlock() }
        guard !done else { return }
        done = true
        if let rest = try? converter.flush() { for input in rest { continuation.yield(input) } }
        continuation.finish()
    }
}
