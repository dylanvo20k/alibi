import Testing
@testable import Alibi

/// Product decision D1: Release builds require Apple Intelligence. No launch argument may open the
/// scripted edition or change the gate in a Release build.
struct ReleaseGateTests {
    @Test func forceScriptedIsIgnoredInRelease() {
        let arguments = ["Alibi", "-AlibiForceScripted", "YES"]
        #expect(AppEnvironment.forcesScripted(arguments, isDebugBuild: true))
        #expect(!AppEnvironment.forcesScripted(arguments, isDebugBuild: false))
    }

    @Test func gatePreviewIsDebugOnly() {
        let arguments = ["Alibi", "-AlibiGate", "intelligenceOff"]
        #expect(AppEnvironment.previewedGate(arguments, isDebugBuild: true) == .intelligenceOff)
        #expect(AppEnvironment.previewedGate(arguments, isDebugBuild: false) == nil)
        #expect(AppEnvironment.previewedGate(["Alibi", "-AlibiGate", "forced"], isDebugBuild: true) == nil)
        #expect(AppEnvironment.previewedGate(["Alibi", "-AlibiGate"], isDebugBuild: true) == nil)
    }

    @Test(arguments: [ScriptedReason.deviceNotEligible, .intelligenceOff, .modelDownloading, .unsupportedLanguage])
    func releaseShowsTheGateForEveryUnavailableReason(reason: ScriptedReason) {
        #expect(AppEnvironment.gate(for: .scripted(reason), isDebugBuild: false) == .requiresIntelligence(reason))
    }

    @Test func gateCopyCoversEveryReason() {
        for reason in [ScriptedReason.deviceNotEligible, .intelligenceOff, .modelDownloading, .unsupportedLanguage] {
            let copy = IntelligenceGateCopy(reason: reason)
            #expect(!copy.headline.isEmpty)
            #expect(!copy.explanation.isEmpty)
        }
        #expect(IntelligenceGateCopy(reason: .intelligenceOff).offersSettings)
        #expect(IntelligenceGateCopy(reason: .unsupportedLanguage).offersSettings)
        #expect(!IntelligenceGateCopy(reason: .deviceNotEligible).offersSettings)
        #expect(!IntelligenceGateCopy(reason: .modelDownloading).offersSettings)
    }
}
