// App/AppEnvironment.swift
// Picks the live or scripted AI provider and decides whether the app may be played.
import Foundation

/// Whether the app can be played, or must ask for Apple Intelligence first (Release builds only).
enum AppGate: Sendable, Equatable {
    case play
    case requiresIntelligence(ScriptedReason)
}

@MainActor
struct AppEnvironment {
    let store: GameStore
    let gate: AppGate
    /// Debug only: the model was not ready at launch, so the scripted suspects stand in "for now". The app
    /// keeps checking and hands the store a live provider once the model is ready (QA-18).
    let awaitsModel: Bool

    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> AppEnvironment {
        let forced = forcesScripted(arguments, isDebugBuild: isDebugBuild)
        var mode = ModelAvailability.currentMode(forceScripted: forced)
        if forced { mode = .scripted(.forced) }
        if let preview = previewedGate(arguments, isDebugBuild: isDebugBuild) { mode = .scripted(preview) }

        let provider: any AIProvider
        switch mode {
        case .live:
            provider = LiveAIProvider(fallbackJudge: { ScriptedJudge(caseFile: $0) })
        case .scripted(let reason):
            provider = ScriptedAIProvider(reason: reason)
        }
        let saves = saveStore(arguments, isDebugBuild: isDebugBuild)
        let settings = SettingsStore(defaults: .standard, audio: .shared)
        let store = GameStore(provider: provider, repository: CaseRepository(), saves: saves, settings: settings)
        installOverheard(on: store, live: mode == .live, arguments: arguments)
        var gate = gate(for: mode, isDebugBuild: isDebugBuild)
        let previewing = previewedGate(arguments, isDebugBuild: isDebugBuild) != nil
        if case .scripted(let reason) = mode, previewing {
            gate = .requiresIntelligence(reason)
        }
        let awaits = awaitsModel(mode: mode, forced: forced, previewing: previewing, isDebugBuild: isDebugBuild)
        if isDebugBuild, value(after: continueArgument, in: arguments).map(isTruthy) == true {
            try? store.continueLastGame()
        }
        return AppEnvironment(store: store, gate: gate, awaitsModel: awaits)
    }

    private static func installOverheard(on store: GameStore, live: Bool, arguments: [String]) {
        guard OverheardFeature.isEnabled(arguments) else { return }
        store.overheard = OverheardDesk { caseFile in
            live ? LiveOverheard.dialogue(for: caseFile) : ScriptedOverheard()
        }
    }

    /// Debug: if the model has become ready since launch, hands the store live suspects (from the next case
    /// when one is open). Returns true once that has happened, so the caller can stop checking.
    @discardableResult
    func adoptModelIfReady(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard awaitsModel, !store.hasPendingProvider, case .scripted = store.mode else { return true }
        return Self.adoptLiveModel(into: store, arguments: arguments)
    }

    /// What the model allows right now, whatever the store was given at launch.
    static func modelMode() -> AIMode { ModelAvailability.currentMode(forceScripted: false) }

    /// Hands `store` live suspects if the model is ready now (at once when no case is open, otherwise from
    /// the next case). False while the model is not ready.
    @discardableResult
    static func adoptLiveModel(into store: GameStore, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard modelMode() == .live else { return false }
        let provider = LiveAIProvider(fallbackJudge: { ScriptedJudge(caseFile: $0) })
        store.adoptProvider(provider) { store in
            Self.installOverheard(on: store, live: true, arguments: arguments)
        }
        return true
    }

    /// Only a Debug build that fell back because the model was not there yet (not forced, not a gate preview)
    /// keeps watching for it. Release builds show the gate instead, which recovers on its own.
    nonisolated static func awaitsModel(mode: AIMode, forced: Bool, previewing: Bool, isDebugBuild: Bool) -> Bool {
        guard isDebugBuild, !forced, !previewing, case .scripted(let reason) = mode else { return false }
        return reason == .modelDownloading || reason == .intelligenceOff
    }

    nonisolated static let savesArgument = "-AlibiSaves"
    nonisolated static let resetArgument = "-AlibiResetProgress"
    nonisolated static let continueArgument = "-AlibiContinue"

    /// Saves live in Application Support. Debug only: `-AlibiSaves memory` keeps them in memory (UI tests,
    /// screenshots, device walkthroughs; the default with `-AlibiAutoplay` unless `-AlibiSaves file`), and the
    /// store then keeps its cold cases and their log in a temporary directory, so nothing the player owns is
    /// read or written. `-AlibiResetProgress YES` starts from a clean slate (Cold Case results included), and
    /// `-AlibiContinue YES` opens the newest save at launch.
    static func saveStore(_ arguments: [String], isDebugBuild: Bool) -> any SaveStoring {
        guard isDebugBuild else { return FileSaveStore() }
        if usesMemorySaves(arguments) { return MemorySaveStore() }
        let files = FileSaveStore()
        if value(after: resetArgument, in: arguments).map(isTruthy) == true {
            files.resetAll()
            ColdCaseStore(directory: ColdCaseStore.location(for: files).directory).removeLog()
        }
        return files
    }

    nonisolated static func usesMemorySaves(_ arguments: [String]) -> Bool {
        switch value(after: savesArgument, in: arguments) {
        case "memory": true
        case "file": false
        default: arguments.contains("-AlibiAutoplay")
        }
    }

    nonisolated private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.lastIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    nonisolated private static func isTruthy(_ value: String) -> Bool {
        ["yes", "true", "1"].contains(value.lowercased())
    }

    /// `-AlibiForceScripted` is a debug and test switch. Release builds ignore it, so the scripted edition
    /// can never be reached in a shipped build (product decision D1).
    nonisolated static func forcesScripted(_ arguments: [String], isDebugBuild: Bool) -> Bool {
        isDebugBuild && isForcedScripted(arguments)
    }

    nonisolated static let previewGateArgument = "-AlibiGate"

    /// Debug only: `-AlibiGate <reason>` shows the Apple Intelligence gate for that reason
    /// (`deviceNotEligible`, `intelligenceOff`, `modelDownloading`, `unsupportedLanguage`), so its copy and
    /// layout can be reviewed and captured on a simulator that has the model. Release builds return nil.
    nonisolated static func previewedGate(_ arguments: [String], isDebugBuild: Bool) -> ScriptedReason? {
        guard isDebugBuild, let index = arguments.lastIndex(of: previewGateArgument),
              index + 1 < arguments.count,
              let reason = ScriptedReason(rawValue: arguments[index + 1]), reason != .forced
        else { return nil }
        return reason
    }

    nonisolated static let forceScriptedArgument = "-AlibiForceScripted"

    /// True when `-AlibiForceScripted` is followed by a truthy value, or is the last argument.
    nonisolated static func isForcedScripted(_ arguments: [String]) -> Bool {
        guard let index = arguments.lastIndex(of: forceScriptedArgument) else { return false }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return true }
        return ["yes", "true", "1"].contains(arguments[valueIndex].lowercased())
    }

    /// README-agents rule 7: Release + model unavailable + not forced -> requires Apple Intelligence.
    nonisolated static func gate(for mode: AIMode, isDebugBuild: Bool) -> AppGate {
        switch mode {
        case .live, .scripted(.forced):
            return .play
        case .scripted(let reason):
            return isDebugBuild ? .play : .requiresIntelligence(reason)
        }
    }

    nonisolated static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}
