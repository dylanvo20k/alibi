// Features/Voice/VoiceSpeaker.swift
// Speaks suspect lines with the on-device synthesizer and reports each word, for the figure's talk pulse.
import AVFoundation

@MainActor
final class VoiceSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    enum Event: Sendable { case started, word, finished }

    private let synthesizer = AVSpeechSynthesizer()
    private var current: ObjectIdentifier?
    /// Called on the main actor for the line being spoken now; stale callbacks are dropped.
    var onEvent: ((Event) -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
        synthesizer.usesApplicationAudioSession = true
    }

    /// The system voices worth casting: no novelty voices, no Personal Voice.
    static func availableVoices() -> [VoiceCandidate] {
        AVSpeechSynthesisVoice.speechVoices().compactMap { voice in
            if voice.voiceTraits.contains(.isNoveltyVoice) || voice.voiceTraits.contains(.isPersonalVoice) { return nil }
            let gender: VoiceGender = switch voice.gender {
            case .female: .female
            case .male: .male
            default: .unspecified
            }
            let quality = switch voice.quality {
            case .premium: 3
            case .enhanced: 2
            default: 1
            }
            return VoiceCandidate(id: voice.identifier, name: voice.name, language: voice.language,
                                  gender: gender, quality: quality)
        }
    }

    var isSpeaking: Bool { current != nil }

    func speak(_ text: String, as profile: VoiceProfile) {
        stop()
        let spoken = VoiceScript.spokenText(text)
        guard !spoken.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: spoken)
        utterance.voice = profile.voiceID.flatMap(AVSpeechSynthesisVoice.init(identifier:))
            ?? AVSpeechSynthesisVoice(language: profile.language)
        utterance.rate = profile.rate
        utterance.pitchMultiplier = profile.pitch
        utterance.volume = profile.volume
        utterance.preUtteranceDelay = 0.15
        current = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    func stop() {
        guard current != nil || synthesizer.isSpeaking else { return }
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
        onEvent?(.finished)
    }

    private func handle(_ event: Event, for utterance: ObjectIdentifier) {
        guard utterance == current else { return }
        if case .finished = event {
            current = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        onEvent?(event)
    }

    // MARK: AVSpeechSynthesizerDelegate (called off the main actor)

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.handle(.started, for: id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.handle(.word, for: id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.handle(.finished, for: id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.handle(.finished, for: id) }
    }
}
