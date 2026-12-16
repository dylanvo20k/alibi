// Features/Voice/VoiceDirector.swift
// Owns the voice layer: the settings, who is speaking, and the hold-to-speak session.
import Foundation
import Observation

/// Feature flag and settings keys. `-AlibiFeaturevoice NO` turns the whole feature off for a launch.
enum VoiceFeature {
    static let flagKey = "AlibiFeaturevoice"
    static let repliesKey = "AlibiVoiceReplies"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: flagKey) == nil ? true : UserDefaults.standard.bool(forKey: flagKey)
    }

    /// The test host never speaks or listens.
    static var isTesting: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}

@MainActor @Observable
final class VoiceDirector {
    static let shared = VoiceDirector()

    enum Listening: Equatable { case idle, starting, listening, failed(String) }

    /// What the diorama adds on top of the director's snapshot.
    private(set) var stage = VoiceStage()
    private(set) var listening: Listening = .idle

    /// Suspects answer aloud. Persisted; on by default.
    var repliesOn: Bool {
        didSet {
            UserDefaults.standard.set(repliesOn, forKey: VoiceFeature.repliesKey)
            if !repliesOn { stopSpeaking() }
            refreshStage()
        }
    }

    let isAvailable: Bool

    @ObservationIgnored private var speaker: VoiceSpeaker?
    @ObservationIgnored private var listener: VoiceListener?
    @ObservationIgnored private var cast: [SuspectID: VoiceProfile] = [:]
    @ObservationIgnored private var castCase: String?
    @ObservationIgnored private var seen: Set<UUID> = []
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private var pendingSpeaker: SuspectID?

    init(available: Bool = VoiceFeature.isEnabled && !VoiceFeature.isTesting) {
        isAvailable = available
        repliesOn = UserDefaults.standard.object(forKey: VoiceFeature.repliesKey) as? Bool ?? true
        refreshStage()
    }

    private func refreshStage() {
        stage.holdsStreamingTalk = isAvailable && repliesOn
    }

    // MARK: Replies

    /// Marks every message as already heard (a new case, or the first look at the store).
    func seed(_ transcripts: [SuspectID: [ChatMessage]]) {
        seen = VoiceScript.allIDs(in: transcripts)
    }

    /// Speaks the newest suspect reply that has not been heard yet.
    func transcriptsChanged(_ transcripts: [SuspectID: [ChatMessage]], caseFile: CaseFile?) {
        let fresh = VoiceScript.unseenReplies(in: transcripts, seen: seen)
        seen.formUnion(VoiceScript.allIDs(in: transcripts))
        guard isAvailable, repliesOn, let caseFile, let (suspect, message) = fresh.last else { return }
        speak(message.text, reply: message.reply, from: suspect, in: caseFile)
    }

    func speak(_ text: String, reply: SuspectReply?, from suspect: SuspectID, in caseFile: CaseFile) {
        guard isAvailable else { return }
        if castCase != caseFile.id {
            cast = VoiceCasting.cast(caseFile.suspects, voices: VoiceSpeaker.availableVoices(),
                                     language: Self.castingLanguage)
            castCase = caseFile.id
        }
        guard let profile = cast[suspect] else { return }
        let speaker = speaker ?? makeSpeaker()
        pendingSpeaker = suspect
        speaker.speak(text, as: VoiceCasting.delivery(profile, for: reply))
    }

    /// The cases are written in English: the player's English variant if they use one, else US English.
    static var castingLanguage: String {
        let language = Locale.current.language
        guard language.languageCode == .english, let region = language.region?.identifier else { return "en-US" }
        return "en-\(region)"
    }

    func stopSpeaking() {
        speaker?.stop()
        pendingSpeaker = nil
        stage.speaker = nil
    }

    private func makeSpeaker() -> VoiceSpeaker {
        let made = VoiceSpeaker()
        made.onEvent = { [weak self] event in self?.handle(event) }
        speaker = made
        return made
    }

    private func handle(_ event: VoiceSpeaker.Event) {
        switch event {
        case .started:
            stage.speaker = pendingSpeaker
            stage.pulse += 1
        case .word:
            stage.pulse += 1
        case .finished:
            stage.speaker = nil
        }
    }

    // MARK: Hold to speak

    /// Starts dictation. `onText` gets the words heard so far as they arrive.
    func beginListening(onText: @escaping @MainActor (String) -> Void) {
        guard isAvailable, listenTask == nil else { return }
        stopSpeaking()
        listening = .starting
        let listener = listener ?? VoiceListener()
        self.listener = listener
        listener.onText = onText
        listenTask = Task { [weak self] in
            do {
                try await listener.start()
                if self?.listening == .starting { self?.listening = .listening }
            } catch let failure as VoiceListener.Failure {
                self?.listening = .failed(Self.message(for: failure))
            } catch {
                self?.listening = .failed(Self.message(for: .audio))
            }
        }
    }

    /// Stops dictation and returns what was heard (empty when nothing was, or it failed).
    func endListening() async -> String {
        guard let task = listenTask, let listener else { return "" }
        await task.value
        listenTask = nil
        defer { listener.onText = nil }
        if case .failed = listening { return "" }
        let heard = await listener.stop()
        listening = .idle
        return heard.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func clearFailure() {
        if case .failed = listening { listening = .idle }
    }

    static func message(for failure: VoiceListener.Failure) -> String {
        switch failure {
        case .microphoneDenied: "Allow microphone access in Settings to ask out loud."
        case .unsupported: "Speech recognition isn't available for this language on this device."
        case .assetsUnavailable: "The speech model isn't installed yet. Connect once to download it."
        case .audio: "The microphone couldn't start. Try again, or type your question."
        }
    }
}
