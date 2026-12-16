// AI/Live/LiveAIProvider.swift
import Foundation
import FoundationModels

struct LiveAIProvider: AIProvider {
    private let model: SystemLanguageModel
    private let fallbackJudge: @Sendable (CaseFile) -> any Judging

    init(fallbackJudge: @escaping @Sendable (CaseFile) -> any Judging) {
        self.model = SystemLanguageModel(useCase: .general, guardrails: .default)
        self.fallbackJudge = fallbackJudge
    }

    var mode: AIMode { .live }

    func makeInterrogator(for suspect: Suspect, mind: SuspectMind, in caseFile: CaseFile) -> any Interrogating {
        let model = self.model
        let tools: [any Tool] = LiveTuning.attachRecallTool ? [RecallTool(mind: mind)] : []
        return LiveInterrogator(
            suspect: suspect,
            mind: mind,
            caseFile: caseFile,
            contextSize: model.contextSize,
            classify: TurnFailure.classify,
            makeSession: { instructions in
                LiveSessionDriver(model: model, instructions: instructions, tools: tools)
            }
        )
    }

    func makeJudge(for caseFile: CaseFile) -> any Judging {
        LiveJudge(caseFile: caseFile, fallback: fallbackJudge(caseFile), driver: LiveJudgeDriver(model: model))
    }
}
