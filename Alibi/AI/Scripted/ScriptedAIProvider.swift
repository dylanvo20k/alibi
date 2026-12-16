// AI/Scripted/ScriptedAIProvider.swift
// Deterministic provider used when the on-device model is unavailable, in DEBUG, tests and previews.
// Must not import FoundationModels.
import Foundation

struct ScriptedAIProvider: AIProvider {
    let reason: ScriptedReason
    let wordDelay: Duration

    init(reason: ScriptedReason, wordDelay: Duration = .milliseconds(25)) {
        self.reason = reason
        self.wordDelay = wordDelay
    }

    var mode: AIMode { .scripted(reason) }

    func makeInterrogator(for suspect: Suspect, mind: SuspectMind, in caseFile: CaseFile) -> any Interrogating {
        ScriptedInterrogator(suspect: suspect, mind: mind, wordDelay: wordDelay)
    }

    func makeJudge(for caseFile: CaseFile) -> any Judging {
        ScriptedJudge(caseFile: caseFile)
    }
}
