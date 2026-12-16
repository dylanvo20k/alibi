// AlibiTests/Audio/AudioSettingsTests.swift
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite("Audio settings")
struct AudioSettingsTests {
    func freshDefaults() -> UserDefaults {
        let name = "alibi.tests.audio.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func defaults() {
        let settings = AudioSettings(defaults: freshDefaults())
        #expect(settings.musicVolume == AudioSettings.defaultMusic)
        #expect(settings.sfxVolume == AudioSettings.defaultSFX)
        #expect(settings.hapticsEnabled)
        #expect(settings.murmurEnabled)
    }

    @Test func persistsAcrossInstances() {
        let defaults = freshDefaults()
        let a = AudioSettings(defaults: defaults)
        a.musicVolume = 0.25
        a.sfxVolume = 0.5
        a.hapticsEnabled = false
        a.murmurEnabled = false
        let b = AudioSettings(defaults: defaults)
        #expect(b.musicVolume == 0.25)
        #expect(b.sfxVolume == 0.5)
        #expect(!b.hapticsEnabled)
        #expect(!b.murmurEnabled)
        b.resetToDefaults()
        let c = AudioSettings(defaults: defaults)
        #expect(c.musicVolume == AudioSettings.defaultMusic && c.hapticsEnabled && c.murmurEnabled)
    }

    @Test func clampsVolumes() {
        let defaults = freshDefaults()
        let settings = AudioSettings(defaults: defaults)
        settings.musicVolume = 1.7
        settings.sfxVolume = -0.2
        #expect(settings.musicVolume == 1)
        #expect(settings.sfxVolume == 0)
        defaults.set(5.0, forKey: AudioSettings.Key.music)
        #expect(AudioSettings(defaults: defaults).musicVolume == 1)
    }

    @Test func volumeCurve() {
        #expect(AudioSettings.gain(0) == 0)
        #expect(AudioSettings.gain(1) == 1)
        #expect(AudioSettings.gain(0.5) < 0.5)
    }

    @Test func directorRunsWithoutOutput() {
        // Under tests the director never touches the audio hardware, but the cue logic runs.
        let director = AudioDirector(store: GameStore(provider: ScriptedAIProvider(reason: .forced), repository: CaseRepository()),
                                     settings: AudioSettings(defaults: freshDefaults()), output: false)
        director.start()
        var f = AudioFrame()
        f.phase = .briefing
        director.handle(f)
        director.play(.take)
    }
}
