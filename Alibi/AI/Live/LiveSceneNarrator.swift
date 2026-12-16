// AI/Live/LiveSceneNarrator.swift
// Audio description phrased by the on-device model from the visible scene facts. The model sees only
// `SceneNarrationFacts` (built from the scene snapshot), never the case facts or anyone's memories.
// Any failure, timeout or reply the guard rejects falls back to the scripted narration.
import Foundation
import FoundationModels

struct LiveSceneNarrator: SceneNarrating {
    /// A narration that takes longer than this is replaced by the scripted one.
    static let timeout: Duration = .seconds(8)

    private let model: SystemLanguageModel
    private let fallback = ScriptedSceneNarrator()

    init(model: SystemLanguageModel = SystemLanguageModel(useCase: .general, guardrails: .default)) {
        self.model = model
    }

    func narrate(_ facts: SceneNarrationFacts) async -> SceneNarration {
        guard case .available = model.availability else { return fallback.narration(facts) }
        let model = self.model
        let text: String? = await withTaskGroup(of: String?.self) { group in
            group.addTask {
                let session = LanguageModelSession(model: model, tools: [], instructions: SceneNarrationPrompt.instructions)
                let options = GenerationOptions(samplingMode: .greedy,
                                                maximumResponseTokens: SceneNarrationPrompt.maximumResponseTokens)
                return try? await session.respond(to: SceneNarrationPrompt.prompt(for: facts), options: options).content
            }
            group.addTask {
                try? await Task.sleep(for: Self.timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let text, NarrationGuard.accepts(text, for: facts) else { return fallback.narration(facts) }
        return SceneNarration(text: text.trimmingCharacters(in: .whitespacesAndNewlines), origin: .model)
    }
}
