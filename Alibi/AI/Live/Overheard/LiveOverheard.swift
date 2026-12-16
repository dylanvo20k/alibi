// AI/Live/Overheard/LiveOverheard.swift
// Builds the live overheard dialogue over real language model sessions.
import Foundation
import FoundationModels

enum LiveOverheard {
    /// A dialogue whose sessions share one on-device model. Fresh sessions per conversation, no tools.
    static func dialogue(for caseFile: CaseFile) -> any Eavesdropping {
        let model = SystemLanguageModel(useCase: .general, guardrails: .default)
        return OverheardDialogue(
            caseFile: caseFile,
            makeSession: { instructions in
                LiveSessionDriver(model: model, instructions: instructions, tools: [])
            },
            classify: TurnFailure.classify
        )
    }
}
