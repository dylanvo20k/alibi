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
        let store = GameStore(provider: provider, repository: CaseRepository())
        if OverheardFeature.isEnabled(arguments) {
            let isLive = mode == .live
            store.overheard = OverheardDesk { caseFile in
                isLive ? LiveOverheard.dialogue(for: caseFile) : ScriptedOverheard()
            }
        }
        var gate = gate(for: mode, isDebugBuild: isDebugBuild)
        if case .scripted(let reason) = mode, previewedGate(arguments, isDebugBuild: isDebugBuild) != nil {
            gate = .requiresIntelligence(reason)
        }
        return AppEnvironment(store: store, gate: gate)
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
