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
        let forced = isForcedScripted(arguments)
        var mode = ModelAvailability.currentMode(forceScripted: forced)
        if forced { mode = .scripted(.forced) }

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
        return AppEnvironment(store: store, gate: gate(for: mode, isDebugBuild: isDebugBuild))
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
