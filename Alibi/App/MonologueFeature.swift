// App/MonologueFeature.swift
// The inner monologue hint: its feature flag and the voice for the current AI mode.
import Foundation

enum MonologueFeature {
    nonisolated static let argument = "-AlibiFeaturemonologue"

    /// On by default. `-AlibiFeaturemonologue NO` (or false / 0) turns it off.
    nonisolated static func isEnabled(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard let index = arguments.lastIndex(of: argument) else { return true }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return true }
        return !["no", "false", "0"].contains(arguments[valueIndex].lowercased())
    }

    nonisolated static let enabled = isEnabled()

    /// The live voice when the model plays the suspects, the scripted one otherwise.
    nonisolated static func makeVoice(mode: AIMode, caseFile: CaseFile) -> any Monologuing {
        switch mode {
        case .live: LiveMonologue(caseFile: caseFile)
        case .scripted: ScriptedMonologue()
        }
    }
}
