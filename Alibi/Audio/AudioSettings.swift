// Audio/AudioSettings.swift
// Player preferences for sound and haptics, persisted in UserDefaults.
import Foundation
import Observation

@MainActor @Observable
final class AudioSettings {
    enum Key {
        static let music = "alibi.audio.musicVolume"
        static let sfx = "alibi.audio.sfxVolume"
        static let haptics = "alibi.audio.haptics"
        static let murmur = "alibi.audio.murmur"
    }

    static let defaultMusic = 0.8
    static let defaultSFX = 0.9

    @ObservationIgnored private let defaults: UserDefaults

    var musicVolume: Double {
        didSet {
            let clamped = musicVolume.clamped(0, 1)
            if clamped != musicVolume { musicVolume = clamped; return }
            defaults.set(musicVolume, forKey: Key.music)
        }
    }

    var sfxVolume: Double {
        didSet {
            let clamped = sfxVolume.clamped(0, 1)
            if clamped != sfxVolume { sfxVolume = clamped; return }
            defaults.set(sfxVolume, forKey: Key.sfx)
        }
    }

    var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Key.haptics) } }

    /// The soft syllable murmur while a suspect's reply streams in.
    var murmurEnabled: Bool { didSet { defaults.set(murmurEnabled, forKey: Key.murmur) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        musicVolume = (defaults.object(forKey: Key.music) as? Double ?? Self.defaultMusic).clamped(0, 1)
        sfxVolume = (defaults.object(forKey: Key.sfx) as? Double ?? Self.defaultSFX).clamped(0, 1)
        hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        murmurEnabled = defaults.object(forKey: Key.murmur) as? Bool ?? true
    }

    func resetToDefaults() {
        musicVolume = Self.defaultMusic
        sfxVolume = Self.defaultSFX
        hapticsEnabled = true
        murmurEnabled = true
    }

    /// Perceptual volume curve: the slider is linear to the ear, not to the amplitude.
    static func gain(_ volume: Double) -> Float {
        let v = volume.clamped(0, 1)
        return v <= 0 ? 0 : Float(pow(v, 2))
    }
}
