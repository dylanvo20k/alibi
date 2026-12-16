// AI/Live/LiveDeductionPhraser.swift
// Rewords an authored deduction in the detective's voice. The engine has already decided the deduction
// holds; the model only phrases it, and `DeductionPhraseGuard` rejects any wording that drops or adds a
// time or a name. Any failure returns nil and the authored sentence is used.
import Foundation
import FoundationModels

struct LiveDeductionPhraser: DeductionPhrasing {
    private let model: SystemLanguageModel

    init(model: SystemLanguageModel = SystemLanguageModel(useCase: .general, guardrails: .default)) {
        self.model = model
    }

    static let instructions = """
    You write one line in a detective's notebook for a mystery party game. You are given a conclusion the \
    detective has reached and the two notes it came from. Rewrite the conclusion as one short, plain sentence \
    in the detective's voice. Keep every name and every time exactly as written. Add no new facts, names or \
    times. Reply with the sentence only.
    """

    static func prompt(for request: DeductionPhraseRequest) -> String {
        var lines = ["Conclusion: \(request.authored.text)"]
        for (index, input) in request.inputs.prefix(2).enumerated() {
            lines.append("Note \(index + 1): \(LiveJudge.clip(input, 240))")
        }
        lines.append("Rewrite the conclusion.")
        return lines.joined(separator: "\n")
    }

    func phrase(_ request: DeductionPhraseRequest) async -> String? {
        guard case .available = model.availability else { return nil }
        let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(Self.instructions))
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 80)
        do {
            let response = try await session.respond(to: Prompt(Self.prompt(for: request)), options: options)
            return DeductionPhraseGuard.accept(response.content, for: request.authored.text)
        } catch {
            return nil
        }
    }
}

/// Picks the phraser for the current AI mode. Scripted play keeps the authored sentence.
enum DeductionPhrasers {
    static func make(for mode: AIMode) -> any DeductionPhrasing {
        switch mode {
        case .live: LiveDeductionPhraser()
        case .scripted: AuthoredDeductionPhraser()
        }
    }
}
