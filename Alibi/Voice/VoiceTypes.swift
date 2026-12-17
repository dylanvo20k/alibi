// Voice/VoiceTypes.swift
// SF7 Ask out loud: the states the feature can be in, and the seams that let tests replace the speech
// engine, the permission prompt and the stored setting. Owned by DEV.
import Foundation

/// Whether the voice button can exist on this device right now.
enum VoiceAvailability: Equatable, Sendable {
    /// Not checked yet (nothing has asked; no permission API has been called).
    case unknown
    /// No on-device transcription for the device language. The settings section hides itself.
    case unsupported
    /// Supported, but the microphone has not been asked for yet.
    case needsPermission
    /// The player refused the microphone (or a profile restricts it).
    case denied
    /// The speech model for the language is being installed. `progress` is 0...1 when known.
    case preparing(progress: Double?)
    /// The speech model could not be installed; turning the setting on again retries.
    case modelMissing
    /// Ready to listen.
    case ready

    var isSupported: Bool { self != .unsupported }
}

/// What the microphone is doing.
enum VoiceListeningState: Equatable, Sendable {
    case idle
    /// The engine is starting (permission checked, analyzer preparing).
    case starting
    case listening
    /// The microphone is closed and the last words are being finalised.
    case finishing

    /// True whenever the microphone is or is about to be open; audio ducks on it.
    var isActive: Bool { self == .starting || self == .listening }
}

enum VoiceFailure: Error, Equatable, Sendable {
    case permissionDenied
    case unsupported
    /// The speech model could not be installed (no connection the first time, or no space).
    case modelUnavailable
    /// The microphone or the analyzer would not start (a call, another app recording).
    case audio
    /// Listening finished with no words.
    case nothingHeard

    /// One short line for the caption over the button or the settings footer.
    var message: String {
        switch self {
        case .permissionDenied: "Microphone access is off for Alibi."
        case .unsupported: "Voice questions aren't available in this language."
        case .modelUnavailable: "The speech model couldn't be downloaded. Try again with a connection."
        case .audio: "The microphone is busy. Try again in a moment."
        case .nothingHeard: "Didn't catch that. Hold the button and speak."
        }
    }
}

/// One update from the transcriber: what is settled, what is still being recognised, and how loud.
struct TranscriptUpdate: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// Settled words (appended to what was settled before).
        case final(String)
        /// The words still being recognised; each volatile update replaces the previous one.
        case volatile(String)
        /// Input level, 0...1, roughly 20 times a second while the microphone is open.
        case level(Float)
    }
    var kind: Kind
}

/// The speech engine. The live one is `SpeechTranscription`; tests use a fake.
@MainActor protocol SpeechTranscribing: AnyObject, Sendable {
    /// Whether on-device transcription exists for `locale` (no prompt, no download).
    func supports(_ locale: Locale) async -> Bool
    /// True when the recogniser chosen by `prepare` also needs the speech recognition permission (only the
    /// fallback recogniser does; `SpeechAnalyzer` needs the microphone alone).
    var requiresSpeechRecognitionPermission: Bool { get }
    /// Installs the speech model for `locale` if it is missing. `progress` is called on the main actor.
    func prepare(locale: Locale, progress: @escaping @MainActor (Double) -> Void) async throws
    /// Opens the microphone and starts streaming updates. `vocabulary` biases recognition towards the
    /// case's names. The stream ends after `finish()` or `cancel()`.
    func start(locale: Locale, vocabulary: [String]) async throws -> AsyncStream<TranscriptUpdate>
    /// Closes the microphone and waits for the last words.
    func finish() async
    /// Closes the microphone and drops anything not yet settled.
    func cancel()
}

enum VoicePermissionStatus: Equatable, Sendable { case undetermined, granted, denied }

/// The microphone permission, plus speech recognition when the fallback recogniser is in use. Nothing calls
/// `request` until the player turns the setting on.
@MainActor protocol VoicePermissions: AnyObject, Sendable {
    func status(includingSpeech: Bool) -> VoicePermissionStatus
    func request(includingSpeech: Bool) async -> Bool
}

/// Where the on/off setting lives. CORE's `GameSettings.voiceQuestions` replaces the default store.
@MainActor protocol VoicePreferences: AnyObject, Sendable {
    var voiceQuestions: Bool { get set }
}

/// The setting in `UserDefaults`, key `AlibiVoiceQuestions` (so `-AlibiVoiceQuestions YES` turns it on
/// for one launch in debug runs).
@MainActor final class DefaultsVoicePreferences: VoicePreferences {
    static let key = "AlibiVoiceQuestions"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var voiceQuestions: Bool {
        get { defaults.bool(forKey: Self.key) }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}
