// AlibiTests/Core/SettingsTests.swift
// GameSettings in UserDefaults and what they drive (PLAN-GAME 1.5). Owned by CORE.
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite("Settings")
struct SettingsTests {
    func suite() -> (UserDefaults, String) {
        let name = "alibi.tests.settings.\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    @Test func defaultsMatchThePlan() {
        let settings = GameSettings()
        #expect(settings.hints && settings.readMyTone)
        #expect(!settings.voiceQuestions && !settings.tutorialCompleted)
        #expect(SettingsStore(defaults: nil).value == settings)
    }

    @Test func settingsPersistAsOneValue() {
        let (defaults, name) = suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SettingsStore(defaults: defaults)
        store.value.hints = false
        store.value.voiceQuestions = true
        #expect(defaults.data(forKey: SettingsStore.key) != nil)
        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.value == GameSettings(hints: false, voiceQuestions: true))
    }

    @Test func badOrPartialDataFallsBackToDefaults() {
        let (defaults, name) = suite()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data("nonsense".utf8), forKey: SettingsStore.key)
        #expect(SettingsStore(defaults: defaults).value == GameSettings())
        defaults.set(Data("{\"hints\": false}".utf8), forKey: SettingsStore.key)
        #expect(SettingsStore(defaults: defaults).value == GameSettings(hints: false))
    }

    @Test func resetIncludesTheSound() {
        let (defaults, name) = suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SettingsStore(defaults: defaults)
        store.value.readMyTone = false
        store.audio.musicVolume = 0.1
        store.resetToDefaults()
        #expect(store.value == GameSettings())
        #expect(store.audio.musicVolume == AudioSettings.defaultMusic)
    }

    @Test func theTellNeedsTheCaseTheSettingAndNoModifier() throws {
        let store = CoreFixtures.store()
        try store.play(caseID: CoreFixtures.halley, resume: false)
        #expect(store.tellsEnabled)
        store.settings.hints = false
        #expect(!store.tellsEnabled)
        #expect(!store.sceneInput.tellsEnabled)
        store.settings.hints = true

        var noTell = try CoreFixtures.caseFile("ghost-orchid")
        #expect(!noTell.meta.tellAllowed)
        store.start(noTell)
        #expect(!store.tellsEnabled)
        noTell.meta.tellAllowed = true
        store.start(noTell, modifiers: .noTell)
        #expect(!store.tellsEnabled)
        store.start(noTell)
        #expect(store.tellsEnabled)
    }
}
