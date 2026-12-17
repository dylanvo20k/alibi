// App/MonologueFeature.swift
// The inner monologue hint (the Sergeant, SF4) and the confession (SF8): the feature flag and the voices for
// the current AI mode.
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

    /// The culprit's voice after the verdict: live when the model plays the suspects, the authored line otherwise.
    nonisolated static func makeConfessor(mode: AIMode, caseFile: CaseFile) -> any Confessing {
        switch mode {
        case .live: LiveConfession(caseFile: caseFile)
        case .scripted: ScriptedConfession()
        }
    }
}
