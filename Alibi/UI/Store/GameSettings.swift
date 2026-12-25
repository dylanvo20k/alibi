// UI/Store/GameSettings.swift
// The player's settings (PLAN-GAME 1.5): one Codable value in UserDefaults, plus the audio settings the
// audio layer already keeps, so the settings screen reads one object. Owned by CORE.
import Foundation
import Observation

struct GameSettings: Codable, Sendable, Equatable {
    /// The nervous tell, the tutorial coach line, and whether hints are offered unasked.
    var hints = true
    /// Off: the composer shows tone buttons instead of reading the wording (SF1).
    var readMyTone = true
    /// Hold to ask out loud (SF7). Off until the player turns it on (D10).
    var voiceQuestions = false
    var tutorialCompleted = false
    /// The player has lit the lamp of a dark room at least once (D26): the line that explains dark rooms is
    /// not shown again.
    var lampLit = false

    init(hints: Bool = true, readMyTone: Bool = true, voiceQuestions: Bool = false, tutorialCompleted: Bool = false,
         lampLit: Bool = false) {
        self.hints = hints
        self.readMyTone = readMyTone
        self.voiceQuestions = voiceQuestions
        self.tutorialCompleted = tutorialCompleted
        self.lampLit = lampLit
    }

    /// Tolerant: a key missing from an older stored value takes its default instead of failing the whole value.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GameSettings()
        hints = try container.decodeIfPresent(Bool.self, forKey: .hints) ?? defaults.hints
        readMyTone = try container.decodeIfPresent(Bool.self, forKey: .readMyTone) ?? defaults.readMyTone
        voiceQuestions = try container.decodeIfPresent(Bool.self, forKey: .voiceQuestions) ?? defaults.voiceQuestions
        tutorialCompleted = try container.decodeIfPresent(Bool.self, forKey: .tutorialCompleted)
            ?? defaults.tutorialCompleted
        lampLit = try container.decodeIfPresent(Bool.self, forKey: .lampLit) ?? defaults.lampLit
    }
}

/// Holds and persists `GameSettings`. `defaults: nil` keeps them in memory only (tests, previews).
@MainActor @Observable
final class SettingsStore {
    static let key = "alibi.settings"

    @ObservationIgnored private let defaults: UserDefaults?

    /// Music, sound effects and haptics: stored by the audio layer under its own keys.
    let audio: AudioSettings

    var value: GameSettings {
        didSet {
            guard value != oldValue else { return }
            persist()
        }
    }

    init(defaults: UserDefaults?, audio: AudioSettings? = nil) {
        self.defaults = defaults
        self.audio = audio ?? AudioSettings(defaults: defaults ?? Self.scratchDefaults())
        value = Self.load(from: defaults)
    }

    /// Everything back to its default, sound included. Progress and saves are not settings.
    func resetToDefaults() {
        value = GameSettings()
        audio.resetToDefaults()
    }

    static func load(from defaults: UserDefaults?) -> GameSettings {
        guard let data = defaults?.data(forKey: key),
              let settings = try? JSONDecoder().decode(GameSettings.self, from: data)
        else { return GameSettings() }
        return settings
    }

    private func persist() {
        guard let defaults, let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// A throwaway suite so in-memory settings never touch the player's real audio preferences.
    private static func scratchDefaults() -> UserDefaults {
        let name = "alibi.scratch.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name) ?? .standard
        suite.removePersistentDomain(forName: name)
        return suite
    }
}
