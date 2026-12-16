// AI/Live/LiveJudgeDriver.swift
// `JudgeDriving` over fresh `LanguageModelSession`s: no tools, greedy sampling, 300 response tokens,
// reasoning `.light` only when the model supports it (the simulator's AFM 3 Core Advanced does not).
import Foundation
import FoundationModels

actor LiveJudgeDriver: JudgeDriving {
    private let model: SystemLanguageModel
    private var prewarmedVerdictSession: LanguageModelSession?

    init(model: SystemLanguageModel) {
        self.model = model
    }

    private var options: GenerationOptions {
        GenerationOptions(samplingMode: .greedy, maximumResponseTokens: LiveTuning.judgeMaximumResponseTokens, toolCallingMode: .disallowed)
    }

    private var contextOptions: ContextOptions {
        ContextOptions(includeSchemaInPrompt: true, reasoningLevel: model.capabilities.contains(.reasoning) ? .light : nil)
    }

    private func makeSession(_ instructions: String) -> LanguageModelSession {
        let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(instructions))
        session.transcriptErrorHandlingPolicy = .revertTranscript
        return session
    }

    func prewarmVerdict(instructions: String) async {
        let session = makeSession(instructions)
        session.prewarm(promptPrefix: nil)
        prewarmedVerdictSession = session
    }

    func assess(instructions: String, prompt: String) async throws -> JudgeAssessmentValues {
        let session = prewarmedVerdictSession ?? makeSession(instructions)
        prewarmedVerdictSession = nil
        let response = try await session.respond(
            to: Prompt(prompt), generating: JudgeAssessment.self, options: options, contextOptions: contextOptions)
        return response.content.values
    }

    func compare(instructions: String, prompt: String) async throws -> ContradictionValues {
        let session = makeSession(instructions)
        let response = try await session.respond(
            to: Prompt(prompt), generating: ContradictionAssessment.self, options: options, contextOptions: contextOptions)
        return response.content.values
    }
}
