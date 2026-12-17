// AI/Live/CaseWriter.swift
// The cold-case writer (PLAN-GAME SF5, layer 3): rewords one string of a generated case with the on-device
// model. A fresh session per string, a single-field reply, a time limit; any error, refusal or guardrail
// violation returns the original. `ColdCaseDresser` then holds every rewrite to `ProseGuard` and the validator.
import Foundation
import FoundationModels

@Generable(description: "One line of a cosy mystery party game, reworded")
struct ReworkedLine {
    @Guide(description: "The same meaning in fresh, natural words. At most 30 words. Every name, place, item, number and clock time exactly as given.")
    var text: String
}

struct LiveCaseWriter: CaseWriting {
    let model: SystemLanguageModel
    let timeLimit: Duration

    init(model: SystemLanguageModel = SystemLanguageModel(useCase: .general, guardrails: .default),
         timeLimit: Duration = .seconds(6)) {
        self.model = model
        self.timeLimit = timeLimit
    }

    static let instructions = """
    You are the copy editor of a cosy mystery party game. Nobody is ever hurt. You reword one line at a time \
    so it reads naturally and fits the speaker. Keep the meaning exactly. Keep every name, place, item, number \
    and clock time exactly as written, and add none. Keep a "not" or "never" if the line has one. Never say \
    who did anything or what is true. Reply with the reworded line only.
    """

    static func prompt(_ original: String, kind: ProseKind, facts: [String], voice: String?) -> String {
        var lines = facts.map { "- " + $0 }
        if let voice { lines.append("- The speaker's voice: \(voice)") }
        lines.append("- Kind of line: \(kind.rawValue)")
        return "About this line:\n" + lines.joined(separator: "\n") + "\n\nLine: " + original
    }

    func rewrite(_ original: String, kind: ProseKind, facts: [String], voice: String?) async -> String {
        guard model.isAvailable else { return original }
        let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(Self.instructions))
        let prompt = Self.prompt(original, kind: kind, facts: facts, voice: voice)
        let limit = timeLimit
        let maxTokens = max(60, original.count / 2)
        return await withTaskGroup(of: String?.self) { group in
            group.addTask {
                let options = GenerationOptions(samplingMode: .random(probabilityThreshold: 0.9), temperature: 0.8,
                                                maximumResponseTokens: maxTokens, toolCallingMode: .disallowed)
                guard let response = try? await session.respond(to: Prompt(prompt), generating: ReworkedLine.self,
                                                                 options: options) else { return nil }
                return response.content.text
            }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? original
        }
    }
}

/// The writer for this game's AI mode: the model when live, the template otherwise.
enum ColdCaseWriters {
    static func writer(for mode: AIMode) -> any CaseWriting {
        switch mode {
        case .live: LiveCaseWriter()
        case .scripted: TemplateCaseWriter()
        }
    }
}
