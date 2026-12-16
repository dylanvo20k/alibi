// Features/AudioDescribed/UI/AudioDescriptionController.swift
// Speaks the scene narration and the short change cues. With VoiceOver on, everything goes through
// VoiceOver announcements (so it follows the user's voice, rate and braille display); otherwise the
// narration is read with the system speech synthesizer and shown as a caption.
import AVFAudio
import Accessibility
import Foundation
import Observation
import SwiftUI

@MainActor @Observable
final class AudioDescriptionController {
    /// The narration on screen, if any.
    private(set) var caption: SceneNarration?
    private(set) var isWorking = false

    @ObservationIgnored private var narrator: any SceneNarrating = ScriptedSceneNarrator()
    @ObservationIgnored private var narratorMode: AIMode?
    @ObservationIgnored private var lastFacts: SceneNarrationFacts?
    @ObservationIgnored private var cache: [SceneNarrationFacts: SceneNarration] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()

    /// Live mode phrases narration with the on-device model; scripted mode uses the template.
    func configure(mode: AIMode) {
        guard mode != narratorMode else { return }
        narratorMode = mode
        cache = [:]
        narrator = mode == .live ? LiveSceneNarrator() : ScriptedSceneNarrator()
    }

    /// Describes the current moment in full.
    func describe(_ facts: SceneNarrationFacts, voiceOver: Bool) {
        task?.cancel()
        if let cached = cache[facts] {
            present(cached, voiceOver: voiceOver)
            return
        }
        isWorking = true
        let narrator = self.narrator
        task = Task { [weak self] in
            let narration = await narrator.narrate(facts)
            guard let self, !Task.isCancelled else { return }
            self.isWorking = false
            self.cache[facts] = narration
            self.present(narration, voiceOver: voiceOver)
        }
    }

    /// Call on every scene change. With VoiceOver on, announces what changed on screen.
    func sceneChanged(_ facts: SceneNarrationFacts, voiceOver: Bool) {
        let cues = SceneChangeCues.cues(from: lastFacts, to: facts)
        lastFacts = facts
        if caption != nil, caption?.text != cache[facts]?.text { dismiss() }
        guard voiceOver, !cues.isEmpty else { return }
        announce(cues.joined(separator: " "), important: false)
    }

    func dismiss() {
        task?.cancel()
        isWorking = false
        caption = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .word) }
    }

    private func present(_ narration: SceneNarration, voiceOver: Bool) {
        caption = narration
        // The caption goes once it has had time to be read (about 2.5 words a second, plus a moment).
        let words = narration.text.split(separator: " ").count
        let shown = narration
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Double(words) / 2.5 + 3))
            if let self, self.caption == shown { self.caption = nil }
        }
        if voiceOver {
            announce(narration.text, important: true)
        } else {
            if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
            let utterance = AVSpeechUtterance(string: narration.text)
            utterance.prefersAssistiveTechnologySettings = true
            synthesizer.speak(utterance)
        }
    }

    private func announce(_ text: String, important: Bool) {
        var message = AttributedString(text)
        message.accessibilitySpeechAnnouncementPriority = important ? .high : .default
        AccessibilityNotification.Announcement(message).post()
    }
}
