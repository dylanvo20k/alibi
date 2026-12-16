// Audio/AudioViews.swift
// The SwiftUI surface: `.alibiAudio(store)` at the app root, and a settings section that any
// settings screen can embed.
import SwiftUI

extension EnvironmentValues {
    /// The running audio director, for interface sounds (`director?.play(.uiTap)`).
    @Entry var audioDirector: AudioDirector? = nil
}

extension AudioSettings {
    /// The app-wide settings the director and the settings section share.
    static let shared = AudioSettings()
}

extension View {
    /// Scores the game: observes the store, plays music, sound effects and haptics.
    func alibiAudio(_ store: GameStore) -> some View {
        modifier(AlibiAudioModifier(store: store))
    }
}

private struct AlibiAudioModifier: ViewModifier {
    let store: GameStore
    @State private var director: AudioDirector?
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .environment(\.audioDirector, director)
            .task(id: ObjectIdentifier(store)) {
                director?.stop()
                let made = AudioDirector(store: store)
                director = made
                made.start()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { director?.resume() }
            }
    }
}

/// Sound and haptics preferences, as a `Form` section.
struct AudioSettingsSection: View {
    var settings: AudioSettings = .shared

    var body: some View {
        @Bindable var settings = settings
        Section {
            LabeledContent {
                Slider(value: $settings.musicVolume, in: 0...1)
                    .accessibilityLabel("Music volume")
            } label: {
                Label("Music", systemImage: "music.note")
            }
            LabeledContent {
                Slider(value: $settings.sfxVolume, in: 0...1)
                    .accessibilityLabel("Sound effects volume")
            } label: {
                Label("Effects", systemImage: "speaker.wave.2")
            }
            Toggle(isOn: $settings.murmurEnabled) {
                Label("Suspect Murmur", systemImage: "waveform")
            }
            Toggle(isOn: $settings.hapticsEnabled) {
                Label("Haptics", systemImage: "hand.tap")
            }
        } header: {
            Text("Sound")
        } footer: {
            Text("The murmur is a soft, wordless voice while a suspect answers. Sound follows the silent switch.")
        }
    }
}

#Preview {
    Form { AudioSettingsSection(settings: AudioSettings(defaults: UserDefaults(suiteName: "preview.audio")!)) }
}
