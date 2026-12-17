// AlibiTests/App/AppEnvironmentTests.swift
// Launch switches for saves and the late model (QA-18). Owned by CORE.
import Testing
@testable import Alibi

struct AppEnvironmentTests {
    @Test func savesStayInMemoryOnlyWhenAsked() {
        #expect(!AppEnvironment.usesMemorySaves(["Alibi"]))
        #expect(AppEnvironment.usesMemorySaves(["Alibi", "-AlibiSaves", "memory"]))
        #expect(AppEnvironment.usesMemorySaves(["Alibi", "-AlibiAutoplay", "verdict"]))
        #expect(!AppEnvironment.usesMemorySaves(["Alibi", "-AlibiAutoplay", "verdict", "-AlibiSaves", "file"]))
    }

    @Test func releaseAlwaysSavesToFiles() async {
        let store = await AppEnvironment.saveStore(["Alibi", "-AlibiSaves", "memory"], isDebugBuild: false)
        #expect(store is FileSaveStore)
    }

    @Test func onlyADebugBuildWaitingForTheModelKeepsChecking() {
        typealias E = AppEnvironment
        #expect(E.awaitsModel(mode: .scripted(.modelDownloading), forced: false, previewing: false, isDebugBuild: true))
        #expect(E.awaitsModel(mode: .scripted(.intelligenceOff), forced: false, previewing: false, isDebugBuild: true))
        #expect(!E.awaitsModel(mode: .scripted(.modelDownloading), forced: false, previewing: false, isDebugBuild: false))
        #expect(!E.awaitsModel(mode: .scripted(.forced), forced: true, previewing: false, isDebugBuild: true))
        #expect(!E.awaitsModel(mode: .scripted(.modelDownloading), forced: false, previewing: true, isDebugBuild: true))
        #expect(!E.awaitsModel(mode: .scripted(.deviceNotEligible), forced: false, previewing: false, isDebugBuild: true))
        #expect(!E.awaitsModel(mode: .live, forced: false, previewing: false, isDebugBuild: true))
    }
}
