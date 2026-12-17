// Voice/VoiceModel.swift
// SF7 Ask out loud: the setting, whether transcription is available, and the listening session that turns
// speech into the question field's text. Lives in `store.features.voice`. Audio ducks on `isListening`.
// Owned by DEV. Opt-in (D10): no permission API is called until the player turns the setting on.
import Foundation
import Observation

@MainActor @Observable final class VoiceModel: GameFeature {
    static let saveKey = "voice"
    /// A stuck analyzer must never hold the composer: finishing gives up after this long.
    static let finishTimeout: Duration = .milliseconds(1500)

    /// The player's setting (off by default).
    private(set) var isEnabled: Bool
    private(set) var availability: VoiceAvailability = .unknown
    private(set) var state: VoiceListeningState = .idle
    private(set) var transcript = VoiceTranscript()
    /// Input level while listening, 0...1, smoothed.
    private(set) var level: Float = 0
    /// The last thing that went wrong, for the caption. Cleared by the next attempt or `clearFailure()`.
    private(set) var failure: VoiceFailure?

    /// The microphone is open or opening. Audio ducks while it is (PLAN-GAME 7).
    var isListening: Bool { state.isActive }
    /// The composer shows the button only when all of this holds.
    var showsButton: Bool { isEnabled && availability == .ready }
    /// The settings section exists only where transcription is supported.
    var showsSettings: Bool { availability.isSupported }

    @ObservationIgnored private let engine: any SpeechTranscribing
    @ObservationIgnored private let permissions: any VoicePermissions
    @ObservationIgnored private let preferences: any VoicePreferences
    @ObservationIgnored private let locale: Locale
    /// Bumped by every begin and cancel, so a start that completes late is recognised as stale.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pump: Task<Void, Never>?
    @ObservationIgnored private var compose: ((String) -> Void)?
    @ObservationIgnored private var supportChecked: Bool?

    init(engine: any SpeechTranscribing, permissions: any VoicePermissions, preferences: any VoicePreferences,
         locale: Locale = .current) {
        self.engine = engine
        self.permissions = permissions
        self.preferences = preferences
        self.locale = locale
        self.isEnabled = preferences.voiceQuestions
    }

    /// The live model. Creating it touches no permission, microphone or speech API.
    convenience init() {
        self.init(engine: Self.liveEngine(), permissions: LiveVoicePermissions(),
                  preferences: DefaultsVoicePreferences())
    }

    private static func liveEngine() -> any SpeechTranscribing {
        #if DEBUG
        if let phrase = ScriptedTranscription.phrase { return ScriptedTranscription(phrase: phrase) }
        #endif
        return SpeechTranscription()
    }

    // MARK: Setting

    /// Turns voice questions on or off. On: makes sure the speech model is on the device, then asks for
    /// the microphone (the only place the app asks). A refusal turns the setting back off.
    func setEnabled(_ on: Bool) async {
        guard on else {
            cancel()
            isEnabled = false
            preferences.voiceQuestions = false
            failure = nil
            if availability == .ready { availability = .needsPermission }
            return
        }
        failure = nil
        guard await isSupported() else {
            availability = .unsupported
            failure = .unsupported
            return
        }
        isEnabled = true            // the toggle moves at once; progress and prompts follow
        guard await prepareModel() else { return }
        let speech = engine.requiresSpeechRecognitionPermission
        var status = permissions.status(includingSpeech: speech)
        if status == .undetermined {
            status = await permissions.request(includingSpeech: speech) ? .granted : .denied
        }
        guard status == .granted else {
            isEnabled = false
            preferences.voiceQuestions = false
            availability = .denied
            failure = .permissionDenied
            return
        }
        preferences.voiceQuestions = true
        availability = .ready
    }

    /// Re-reads support and permission without prompting (at launch when the setting is on, when the
    /// settings appear, and on return to the foreground, since permission can change in Settings).
    func refreshAvailability() async {
        guard await isSupported() else {
            availability = .unsupported
            return
        }
        guard isEnabled else {
            if permissions.status(includingSpeech: false) == .denied {
                availability = .denied
            } else if availability != .needsPermission {
                availability = .needsPermission
            }
            return
        }
        if availability != .ready {
            guard await prepareModel() else { return }
        }
        switch permissions.status(includingSpeech: engine.requiresSpeechRecognitionPermission) {
        case .granted:
            availability = .ready
        case .denied:
            availability = .denied
            cancel()
        case .undetermined:
            // Permission was reset in Settings: turning the setting on again asks.
            availability = .needsPermission
            cancel()
        }
    }

    /// Installs the speech model if it is missing. False (with the reason recorded) when it cannot.
    private func prepareModel() async -> Bool {
        if case .preparing = availability { return false }
        availability = .preparing(progress: nil)
        do {
            try await engine.prepare(locale: locale) { [weak self] fraction in
                guard let self, case .preparing = self.availability else { return }
                self.availability = .preparing(progress: min(max(fraction, 0), 1))
            }
            availability = .needsPermission
            return true
        } catch {
            availability = .modelMissing
            failure = .modelUnavailable
            return false
        }
    }

    private func isSupported() async -> Bool {
        if let supportChecked { return supportChecked }
        let supported = await engine.supports(locale)
        supportChecked = supported
        return supported
    }

    // MARK: Listening

    /// Opens the microphone. `typed` is the question field's text before speaking; `onDraft` receives the
    /// field's new text (typed text plus the heard words) every time recognition changes.
    func begin(typed: String, vocabulary: [String], limit: Int, onDraft: @escaping @MainActor (String) -> Void) {
        guard showsButton, state == .idle else { return }
        generation += 1
        let token = generation
        state = .starting
        transcript.reset()
        level = 0
        failure = nil
        compose = { heard in onDraft(VoiceDraft.compose(typed: typed, heard: heard, limit: limit)) }
        Task { [weak self, engine, locale] in
            guard let self else { return }
            do {
                let updates = try await engine.start(locale: locale, vocabulary: vocabulary)
                guard token == self.generation else {
                    engine.cancel()
                    return
                }
                self.state = .listening
                self.pump = Task { [weak self] in
                    for await update in updates {
                        guard let self, token == self.generation else { return }
                        self.absorb(update)
                    }
                }
            } catch {
                guard token == self.generation else { return }
                self.state = .idle
                self.compose = nil
                self.failure = (error as? VoiceFailure) ?? .audio
            }
        }
    }

    /// Closes the microphone, waits (briefly) for the last words, and returns everything heard. The
    /// question field already holds it through `onDraft`.
    @discardableResult
    func finish() async -> String {
        switch state {
        case .idle, .finishing:
            return ""
        case .starting:
            // Released before the microphone opened: nothing was said.
            cancel()
            failure = .nothingHeard
            return ""
        case .listening:
            break
        }
        let token = generation
        state = .finishing
        let finished = await finishEngine(within: Self.finishTimeout)
        if !finished { engine.cancel() }
        await pump?.value
        guard token == generation else { return "" }
        let heard = transcript.text
        if !heard.isEmpty { compose?(heard) }
        endSession()
        if heard.isEmpty { failure = .nothingHeard }
        return heard
    }

    /// Stops listening at once and drops anything not yet settled. Safe to call at any time.
    func cancel() {
        generation += 1
        guard state != .idle || pump != nil else { return }
        engine.cancel()
        pump?.cancel()
        endSession()
    }

    func clearFailure() { failure = nil }

    private func absorb(_ update: TranscriptUpdate) {
        if case .level(let value) = update.kind {
            // Fast attack, slower release, so the ring breathes with the voice instead of flickering.
            let target = min(max(value, 0), 1)
            level = target > level ? target : level * 0.7 + target * 0.3
            return
        }
        transcript.apply(update)
        compose?(transcript.text)
    }

    /// True when the engine finished in time; false when the timeout won.
    private func finishEngine(within timeout: Duration) async -> Bool {
        let engine = engine
        return await withCheckedContinuation { continuation in
            let race = FirstResult(continuation)
            Task { @MainActor in
                await engine.finish()
                race.resolve(true)
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                race.resolve(false)
            }
        }
    }

    private func endSession() {
        pump = nil
        compose = nil
        state = .idle
        level = 0
    }

    // MARK: GameFeature

    /// Listening never outlives the moment it was for.
    func handle(_ event: GameEvent, store: GameStore) {
        switch event {
        case .suspended, .phaseChanged, .willAsk, .accusationSubmitted, .caseStarted, .caseResumed:
            cancel()
        default:
            break
        }
    }
}

/// Resumes a continuation with whichever result arrives first.
@MainActor private final class FirstResult {
    private var continuation: CheckedContinuation<Bool, Never>?
    init(_ continuation: CheckedContinuation<Bool, Never>) { self.continuation = continuation }
    func resolve(_ value: Bool) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
