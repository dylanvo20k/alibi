// AI/Live/LiveAside.swift
// SF2 Face to Face: the visitor's aside over a real language model session, fresh per aside, no tools.
import Foundation
import FoundationModels

enum LiveAside {
    static func make(for caseFile: CaseFile) -> any AsideSpeaking {
        let model = SystemLanguageModel(useCase: .general, guardrails: .default)
        return AsideDialogue(
            caseFile: caseFile,
            makeSession: { instructions in
                LiveSessionDriver(model: model, instructions: instructions, tools: [])
            },
            classify: TurnFailure.classify
        )
    }
}
