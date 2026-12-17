import Foundation
import Testing
@testable import Alibi

/// A scripted speech engine: plays a list of updates when started, records every call.
@MainActor final class FakeTranscriber: SpeechTranscribing {
    var supported = true
    var prepareError: VoiceFailure?
    var startError: VoiceFailure?
    var requiresSpeechRecognitionPermission = false
    var script: [TranscriptUpdate] = []
    /// When true, `start` waits until `releaseStart()` is called (to test cancel during start).
    var holdStart = false
    var hangOnFinish = false
    private(set) var calls: [String] = []
    private var continuation: AsyncStream<TranscriptUpdate>.Continuation?
    private var startGate: CheckedContinuation<Void, Never>?

    var isOpen: Bool { continuation != nil }

    func supports(_ locale: Locale) async -> Bool {
        calls.append("supports")
        return supported
    }

    func prepare(locale: Locale, progress: @escaping @MainActor (Double) -> Void) async throws {
        calls.append("prepare")
        progress(0.5)
        if let prepareError { throw prepareError }
    }

    func start(locale: Locale, vocabulary: [String]) async throws -> AsyncStream<TranscriptUpdate> {
        calls.append("start")
        if holdStart { await withCheckedContinuation { startGate = $0 } }
        if let startError { throw startError }
        let (stream, continuation) = AsyncStream.makeStream(of: TranscriptUpdate.self)
        self.continuation = continuation
        for update in script { continuation.yield(update) }
        return stream
    }

    func releaseStart() {
        startGate?.resume()
        startGate = nil
    }

    func send(_ update: TranscriptUpdate) { continuation?.yield(update) }

    func finish() async {
        calls.append("finish")
        if hangOnFinish {
            try? await Task.sleep(for: .seconds(30))
            return
        }
        continuation?.finish()
        continuation = nil
    }

    func cancel() {
        calls.append("cancel")
        continuation?.finish()
        continuation = nil
    }
}

@MainActor final class FakePermissions: VoicePermissions {
    var current: VoicePermissionStatus = .undetermined
    var answer = true
    private(set) var requests: [Bool] = []
    private(set) var reads = 0

    func status(includingSpeech: Bool) -> VoicePermissionStatus {
        reads += 1
        return current
    }

    func request(includingSpeech: Bool) async -> Bool {
        requests.append(includingSpeech)
        current = answer ? .granted : .denied
        return answer
    }
}

@MainActor final class FakePreferences: VoicePreferences {
    var voiceQuestions = false
}

@MainActor
@Suite("Voice model")
struct VoiceModelTests {
    let engine = FakeTranscriber()
    let permissions = FakePermissions()
    let preferences = FakePreferences()

    func makeModel() -> VoiceModel {
        VoiceModel(engine: engine, permissions: permissions, preferences: preferences, locale: Locale(identifier: "en_US"))
    }

    /// Lets queued main-actor tasks run.
    func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    func enabledModel() async -> VoiceModel {
        permissions.current = .granted
        let model = makeModel()
        await model.setEnabled(true)
        return model
    }

    @Test func offByDefaultAndNothingIsAskedUntilTurnedOn() async {
        let model = makeModel()
        #expect(!model.isEnabled)
        #expect(!model.showsButton)
        await model.refreshAvailability()
        #expect(permissions.requests.isEmpty)
        #expect(!engine.calls.contains("prepare"))
        #expect(model.availability == .needsPermission)
        #expect(model.showsSettings)
    }

    @Test func turningOnPreparesThenAsksOnceAndShowsTheButton() async {
        let model = makeModel()
        await model.setEnabled(true)
        #expect(engine.calls.filter { $0 == "prepare" }.count == 1)
        #expect(permissions.requests == [false])
        #expect(model.isEnabled && preferences.voiceQuestions)
        #expect(model.availability == .ready)
        #expect(model.showsButton)
    }

    @Test func theFallbackRecognizerAlsoAsksForSpeechRecognition() async {
        engine.requiresSpeechRecognitionPermission = true
        let model = makeModel()
        await model.setEnabled(true)
        #expect(permissions.requests == [true])
    }

    @Test func refusingTurnsTheSettingBackOff() async {
        permissions.answer = false
        let model = makeModel()
        await model.setEnabled(true)
        #expect(!model.isEnabled)
        #expect(!preferences.voiceQuestions)
        #expect(model.availability == .denied)
        #expect(model.failure == .permissionDenied)
        #expect(!model.showsButton)
        // Already refused: turning it on again does not prompt (the system would not show it).
        await model.setEnabled(true)
        #expect(permissions.requests.count == 1)
    }

    @Test func unsupportedHidesEverything() async {
        engine.supported = false
        let model = makeModel()
        await model.refreshAvailability()
        #expect(model.availability == .unsupported)
        #expect(!model.showsSettings)
        await model.setEnabled(true)
        #expect(!model.isEnabled)
        #expect(permissions.requests.isEmpty)
    }

    @Test func aMissingModelIsReportedAndRetried() async {
        engine.prepareError = .modelUnavailable
        let model = makeModel()
        await model.setEnabled(true)
        #expect(model.availability == .modelMissing)
        #expect(model.failure == .modelUnavailable)
        #expect(!model.showsButton)
        #expect(permissions.requests.isEmpty)
        engine.prepareError = nil
        await model.setEnabled(true)
        #expect(model.showsButton)
    }

    @Test func permissionRevokedInSettingsHidesTheButton() async {
        let model = await enabledModel()
        #expect(model.showsButton)
        permissions.current = .denied
        await model.refreshAvailability()
        #expect(!model.showsButton)
        #expect(model.availability == .denied)
    }

    @Test func listeningFillsTheDraftAndReturnsWhatWasHeard() async {
        let model = await enabledModel()
        engine.script = [TranscriptUpdate(kind: .volatile("where")), TranscriptUpdate(kind: .level(0.9)),
                         TranscriptUpdate(kind: .final("where were you")), TranscriptUpdate(kind: .volatile("at nine"))]
        var drafts: [String] = []
        model.begin(typed: "Mr Park.", vocabulary: ["Park"], limit: 200) { drafts.append($0) }
        #expect(model.state == .starting)
        #expect(model.isListening)
        await settle()
        #expect(model.state == .listening)
        #expect(model.level > 0)
        #expect(drafts.last == "Mr Park. Where were you at nine?")
        let heard = await model.finish()
        #expect(heard == "where were you at nine")
        #expect(model.state == .idle)
        #expect(!model.isListening)
        #expect(model.level == 0)
        #expect(model.failure == nil)
        #expect(!engine.isOpen)
    }

    @Test func silenceReportsNothingHeard() async {
        let model = await enabledModel()
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        let heard = await model.finish()
        #expect(heard.isEmpty)
        #expect(model.failure == .nothingHeard)
        model.clearFailure()
        #expect(model.failure == nil)
    }

    @Test func releasedBeforeTheMicrophoneOpenedNeverLeavesItOpen() async {
        let model = await enabledModel()
        engine.holdStart = true
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        #expect(model.state == .starting)
        _ = await model.finish()
        #expect(model.state == .idle)
        engine.releaseStart()
        await settle()
        // The late start was recognised as stale and closed.
        #expect(!engine.isOpen)
        #expect(model.state == .idle)
        #expect(engine.calls.filter { $0 == "cancel" }.count >= 1)
    }

    @Test func aFailedStartSurfacesAndStaysIdle() async {
        let model = await enabledModel()
        engine.startError = .audio
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        #expect(model.state == .idle)
        #expect(model.failure == .audio)
    }

    @Test func aStuckEngineCannotHoldTheComposer() async {
        let model = await enabledModel()
        engine.script = [TranscriptUpdate(kind: .final("hello"))]
        engine.hangOnFinish = true
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        let started = ContinuousClock.now
        let heard = await model.finish()
        #expect(ContinuousClock.now - started < .seconds(5))
        #expect(heard == "hello")
        #expect(model.state == .idle)
        #expect(engine.calls.contains("cancel"))
    }

    @Test func beginIsIgnoredWhenTheButtonIsHiddenOrAlreadyListening() async {
        let off = makeModel()
        off.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        #expect(off.state == .idle)
        #expect(!engine.calls.contains("start"))

        let model = await enabledModel()
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        #expect(engine.calls.filter { $0 == "start" }.count == 1)
        model.cancel()
    }

    @Test func turningOffStopsListeningAtOnce() async {
        let model = await enabledModel()
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        await model.setEnabled(false)
        #expect(model.state == .idle)
        #expect(!model.isEnabled && !preferences.voiceQuestions)
        #expect(!model.showsButton)
        #expect(!engine.isOpen)
    }

    @Test func gameEventsStopListening() async throws {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        let events: [GameEvent] = [.suspended, .phaseChanged, .willAsk(SuspectID(rawValue: "vance"), text: "Hi")]
        for event in events {
            let model = await enabledModel()
            model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
            await settle()
            #expect(model.isListening)
            model.handle(event, store: store)
            #expect(model.state == .idle)
            #expect(!engine.isOpen)
        }
        // Unrelated events leave it alone.
        let model = await enabledModel()
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        model.handle(.hintTaken(.nudge), store: store)
        #expect(model.isListening)
        model.cancel()
    }

    @Test func noFilesAreWrittenWhileListening() async throws {
        let manager = FileManager.default
        let folders = [manager.temporaryDirectory] + manager.urls(for: .documentDirectory, in: .userDomainMask)
            + manager.urls(for: .cachesDirectory, in: .userDomainMask)
        func snapshot() -> Set<String> {
            Set(folders.flatMap { (try? manager.contentsOfDirectory(atPath: $0.path)) ?? [] })
        }
        let before = snapshot()
        let model = await enabledModel()
        engine.script = [TranscriptUpdate(kind: .final("who took the lens"))]
        model.begin(typed: "", vocabulary: [], limit: 200) { _ in }
        await settle()
        _ = await model.finish()
        #expect(snapshot().subtracting(before).filter { $0.lowercased().hasSuffix(".caf") || $0.lowercased().hasSuffix(".wav")
            || $0.lowercased().hasSuffix(".m4a") || $0.lowercased().hasSuffix(".aiff") }.isEmpty)
    }

    @Test func theDefaultsSettingRoundTrips() throws {
        let defaults = try #require(UserDefaults(suiteName: "voice-tests-\(UUID())"))
        let preferences = DefaultsVoicePreferences(defaults: defaults)
        #expect(!preferences.voiceQuestions)
        preferences.voiceQuestions = true
        #expect(defaults.bool(forKey: DefaultsVoicePreferences.key))
    }
}
