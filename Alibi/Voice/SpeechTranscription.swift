// Voice/SpeechTranscription.swift
// SF7: the live speech engine, on the device only. Three back ends, best first:
// 1. `SpeechAnalyzer` with `SpeechTranscriber` (recent hardware);
// 2. `SpeechAnalyzer` with `DictationTranscriber`;
// 3. `SFSpeechRecognizer` with `requiresOnDeviceRecognition`, where the analyzer has no usable model (this
//    includes the simulator). It is the only one that needs the speech recognition permission.
// Microphone buffers go from the input tap straight into the recogniser and are never kept or written.
// Owned by DEV.
import AVFAudio
import Foundation
import Speech

@MainActor final class SpeechTranscription: SpeechTranscribing {
    private var backEnd: BackEnd?
    private var resolvedLocale: Locale?

    private var analyzer: SpeechAnalyzer?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioEngine: AVAudioEngine?
    private var feeder: AudioFeeder?
    private var fileTask: Task<Void, Never>?
    private var resultsTask: Task<Void, Never>?
    private var updates: AsyncStream<TranscriptUpdate>.Continuation?
    private var recording = false

    /// Which back end `prepare` settled on (nil before).
    var backEndName: String? { backEnd?.name }

    // MARK: SpeechTranscribing

    var requiresSpeechRecognitionPermission: Bool {
        if case .legacy = backEnd { return true }
        return false
    }

    func supports(_ locale: Locale) async -> Bool {
        await BackEnd.candidates(for: locale).isEmpty == false
    }

    func prepare(locale: Locale, progress: @escaping @MainActor (Double) -> Void) async throws {
        if backEnd != nil, resolvedLocale == locale { return }
        let candidates = await BackEnd.candidates(for: locale)
        #if DEBUG
        print("ALIBI_VOICE candidates=\(candidates.map(\.name)) locale=\(locale.identifier)")
        #endif
        for candidate in candidates {
            guard let module = candidate.module else {
                backEnd = candidate
                resolvedLocale = locale
                return
            }
            do {
                try await Self.install(module, progress: progress)
            } catch {
                #if DEBUG
                print("ALIBI_VOICE \(candidate.name) install failed: \(error)")
                #endif
                continue
            }
            // An installed model that still offers no audio format cannot run here; try the next one.
            guard await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) != nil else {
                #if DEBUG
                print("ALIBI_VOICE \(candidate.name) has no audio format")
                #endif
                continue
            }
            backEnd = candidate
            resolvedLocale = locale
            return
        }
        throw VoiceFailure.modelUnavailable
    }

    func start(locale: Locale, vocabulary: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        cancel()
        try await prepare(locale: locale) { _ in }
        guard let backEnd else { throw VoiceFailure.unsupported }
        let (stream, continuation) = AsyncStream.makeStream(of: TranscriptUpdate.self)
        do {
            switch backEnd {
            case .speech, .dictation:
                try await startAnalyzer(backEnd, vocabulary: vocabulary, updates: continuation)
            case .legacy(let recognizer):
                try startLegacy(recognizer, vocabulary: vocabulary, updates: continuation)
            }
            try startInput()
        } catch {
            teardown(finishingResults: false)
            continuation.finish()
            throw (error as? VoiceFailure) ?? VoiceFailure.audio
        }
        updates = continuation
        #if DEBUG
        print("ALIBI_VOICE started engine=\(backEnd.name) input=\(Self.debugInputFile?.lastPathComponent ?? "microphone")")
        #endif
        return stream
    }

    func finish() async {
        guard analyzer != nil || recognitionTask != nil else { return }
        stopInput()
        feeder?.finish()
        feeder = nil
        if let analyzer { try? await analyzer.finalizeAndFinishThroughEndOfInput() }
        await resultsTask?.value
        teardown(finishingResults: true)
    }

    func cancel() {
        teardown(finishingResults: false)
    }

    // MARK: Back ends

    private func startAnalyzer(_ backEnd: BackEnd, vocabulary: [String],
                               updates: AsyncStream<TranscriptUpdate>.Continuation) async throws {
        guard let module = backEnd.module,
              let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw VoiceFailure.unsupported
        }
        let analyzer = SpeechAnalyzer(modules: [module])
        if !vocabulary.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = vocabulary
            try? await analyzer.setContext(context)
        }
        try await analyzer.prepareToAnalyze(in: format)
        let (input, inputContinuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        feeder = AudioFeeder(sink: .analyzer(AnalyzerInputConverter(analyzerFormat: format), inputContinuation),
                             updates: updates)
        resultsTask = Task { @MainActor in
            func send(_ text: AttributedString, _ isFinal: Bool) {
                let words = String(text.characters)
                updates.yield(TranscriptUpdate(kind: isFinal ? .final(words) : .volatile(words)))
            }
            do {
                switch backEnd {
                case .speech(let module):
                    for try await result in module.results { send(result.text, result.isFinal) }
                case .dictation(let module):
                    for try await result in module.results { send(result.text, result.isFinal) }
                case .legacy:
                    break
                }
            } catch {}
        }
        try await analyzer.start(inputSequence: input)
        self.analyzer = analyzer
    }

    private func startLegacy(_ recognizer: SFSpeechRecognizer, vocabulary: [String],
                             updates: AsyncStream<TranscriptUpdate>.Continuation) throws {
        guard recognizer.isAvailable else { throw VoiceFailure.unsupported }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true      // never the network
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.contextualStrings = vocabulary
        let (results, resultsContinuation) = AsyncStream.makeStream(of: (String, Bool).self)
        recognitionTask = recognizer.recognitionTask(with: request, resultHandler: Self.handler(resultsContinuation))
        feeder = AudioFeeder(sink: .request(LegacyRequest(request)), updates: updates)
        // Partial results restate the whole utterance, so they replace the volatile text; the final one
        // settles it.
        resultsTask = Task { @MainActor in
            for await (text, isFinal) in results {
                updates.yield(TranscriptUpdate(kind: isFinal ? .final(text) : .volatile(text)))
            }
        }
    }

    /// The recogniser calls back on its own queue, so the handler is made outside the main actor.
    nonisolated private static func handler(_ results: AsyncStream<(String, Bool)>.Continuation)
        -> @Sendable (SFSpeechRecognitionResult?, (any Error)?) -> Void {
        { result, error in
            #if DEBUG
            if let error { print("ALIBI_VOICE recognizer error=\(error)") }
            #endif
            if let result { results.yield((result.bestTranscription.formattedString, result.isFinal)) }
            if error != nil || result?.isFinal == true { results.finish() }
        }
    }

    private func teardown(finishingResults: Bool) {
        stopInput()
        feeder?.finish()
        feeder = nil
        if !finishingResults { resultsTask?.cancel() }
        resultsTask = nil
        if let analyzer, !finishingResults { Task { await analyzer.cancelAndFinishNow() } }
        analyzer = nil
        if !finishingResults { recognitionTask?.cancel() }
        recognitionTask = nil
        updates?.finish()
        updates = nil
    }

    private static func install(_ module: any SpeechModule, progress: @escaping @MainActor (Double) -> Void) async throws {
        if await AssetInventory.status(forModules: [module]) == .installed { return }
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) else { return }
        let watcher = Task { @MainActor in
            while !Task.isCancelled {
                progress(request.progress.fractionCompleted)
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        defer { watcher.cancel() }
        try await request.downloadAndInstall()
        progress(1)
    }

    // MARK: Input

    private func startInput() throws {
        guard let feeder else { throw VoiceFailure.audio }
        if let url = Self.debugInputFile {
            try startFile(url, feeder: feeder)
            return
        }
        try VoiceAudioSession.beginRecording()
        recording = true
        let engine = AVAudioEngine()
        let node = engine.inputNode
        try Self.installTap(on: node, format: node.outputFormat(forBus: 0), feeder: feeder)
        engine.prepare()
        try engine.start()
        audioEngine = engine
    }

    private func stopInput() {
        fileTask?.cancel()
        fileTask = nil
        if let audioEngine {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
        audioEngine = nil
        if recording {
            recording = false
            VoiceAudioSession.endRecording()
        }
    }

    /// The tap block runs on the audio thread, so it is made outside the main actor. The throwing form
    /// (iOS 27) reports a bad route (no microphone) as an error instead of trapping. The SDK imports it
    /// under its Objective-C shape, with a `()` placeholder where the error pointer sits.
    nonisolated private static func installTap(on node: AVAudioInputNode, format: AVAudioFormat,
                                               feeder: AudioFeeder) throws {
        guard format.channelCount > 0, format.sampleRate > 0 else { throw VoiceFailure.audio }
        try node.__installTap(onBus: 0, bufferSize: 4096, format: format, error: ()) { buffer, _ in
            feeder.feed(buffer)
        }
    }

    // MARK: Debug input

    /// DEBUG: `-AlibiVoiceInput <path>` transcribes an audio file, paced like live speech, instead of the
    /// microphone, so dictation can run end to end on a simulator. Always nil in Release.
    nonisolated static var debugInputFile: URL? {
        #if DEBUG
        guard let path = UserDefaults.standard.string(forKey: "AlibiVoiceInput"), !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
        #else
        return nil
        #endif
    }

    private func startFile(_ url: URL, feeder: AudioFeeder) throws {
        #if DEBUG
        let reader = try DebugFileReader(url: url)
        fileTask = Task.detached(priority: .userInitiated) {
            while !Task.isCancelled, let buffer = reader.next() {
                feeder.feed(buffer)
                try? await Task.sleep(for: .milliseconds(100))
            }
            // Trailing silence lets the recogniser settle the last words.
            if !Task.isCancelled, let silence = reader.silence(seconds: 0.6) { feeder.feed(silence) }
        }
        #endif
    }
}

#if DEBUG
/// Reads an audio file a tenth of a second at a time (debug input only).
private final class DebugFileReader: @unchecked Sendable {
    private let file: AVAudioFile
    private let chunk: AVAudioFrameCount

    init(url: URL) throws {
        file = try AVAudioFile(forReading: url)
        chunk = AVAudioFrameCount(file.processingFormat.sampleRate / 10)
    }

    func next() -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunk),
              (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0 else { return nil }
        return buffer
    }

    func silence(seconds: Double) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(file.processingFormat.sampleRate * seconds)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        return buffer
    }
}
#endif

/// The recogniser chosen for a locale.
private enum BackEnd {
    case speech(SpeechTranscriber)
    case dictation(DictationTranscriber)
    case legacy(SFSpeechRecognizer)

    var name: String {
        switch self {
        case .speech: "speech"
        case .dictation: "dictation"
        case .legacy: "on-device recognizer"
        }
    }

    /// The analyzer module; nil for the legacy recogniser.
    var module: (any SpeechModule)? {
        switch self {
        case .speech(let module): module
        case .dictation(let module): module
        case .legacy: nil
        }
    }

    /// Every back end that supports `locale` on the device, best first. Nothing here prompts or downloads.
    static func candidates(for locale: Locale) async -> [BackEnd] {
        var found: [BackEnd] = []
        if SpeechTranscriber.isAvailable, let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
            found.append(.speech(SpeechTranscriber(locale: match, transcriptionOptions: [],
                                                   reportingOptions: [.volatileResults, .fastResults],
                                                   attributeOptions: [])))
        }
        if let match = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
            found.append(.dictation(DictationTranscriber(locale: match, contentHints: [.shortForm],
                                                         transcriptionOptions: [.punctuation],
                                                         reportingOptions: [.volatileResults, .frequentFinalization],
                                                         attributeOptions: [])))
        }
        if let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition {
            found.append(.legacy(recognizer))
        }
        return found
    }
}

/// Wraps the legacy request so the audio thread can append to it (the request is documented as safe to
/// append to from the tap).
private final class LegacyRequest: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
    init(_ request: SFSpeechAudioBufferRecognitionRequest) { self.request = request }
}

/// Hands input buffers to the recogniser and reports the input level. Called from the audio thread (or the
/// debug file reader); the lock serialises it with `finish()`.
private final class AudioFeeder: @unchecked Sendable {
    enum Sink {
        case analyzer(AnalyzerInputConverter, AsyncStream<AnalyzerInput>.Continuation)
        case request(LegacyRequest)
    }

    private let lock = NSLock()
    private let sink: Sink
    private let updates: AsyncStream<TranscriptUpdate>.Continuation
    private var done = false
    private var framesSinceLevel: AVAudioFrameCount = 0

    init(sink: Sink, updates: AsyncStream<TranscriptUpdate>.Continuation) {
        self.sink = sink
        self.updates = updates
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard !done else { return }
        switch sink {
        case .analyzer(let converter, let input):
            if let inputs = try? converter.convert(buffer, at: nil) {
                for item in inputs { input.yield(item) }
            }
        case .request(let legacy):
            legacy.request.append(buffer)
        }
        framesSinceLevel += buffer.frameLength
        if framesSinceLevel >= AVAudioFrameCount(buffer.format.sampleRate / 20) {
            framesSinceLevel = 0
            updates.yield(TranscriptUpdate(kind: .level(Self.level(of: buffer))))
        }
    }

    func finish() {
        lock.lock()
        defer { lock.unlock() }
        guard !done else { return }
        done = true
        switch sink {
        case .analyzer(let converter, let input):
            if let rest = try? converter.flush() { for item in rest { input.yield(item) } }
            input.finish()
        case .request(let legacy):
            legacy.request.endAudio()
        }
    }

    /// RMS of the first channel mapped from about -50...-10 dBFS onto 0...1.
    private static func level(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count { sum += samples[index] * samples[index] }
        let rms = (sum / Float(count)).squareRoot()
        let decibels = 20 * log10(max(rms, 0.000_01))
        return min(max((decibels + 50) / 40, 0), 1)
    }
}
