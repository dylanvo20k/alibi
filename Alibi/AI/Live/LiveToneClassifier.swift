// AI/Live/LiveToneClassifier.swift
// Reads the tone of the detective's question with the on-device model (Features/Pressure). Fresh session
// per question, greedy sampling, a handful of response tokens. Any failure, or no answer within the time
// limit, falls back to the keyword reader, so the turn is never held up for long.
import Foundation
import FoundationModels

@Generable(description: "The tone of a detective's question to a guest at a mystery party game")
enum GeneratedQuestionTone {
    case friendly, neutral, accusatory, threatening
}

@Generable(description: "How a detective's words sound to the person being asked")
struct ToneReading {
    @Guide(description: "friendly: warm or polite. neutral: plain question. accusatory: blames or doubts the guest. threatening: warns of consequences.")
    var tone: GeneratedQuestionTone
}

struct LiveToneClassifier: ToneClassifying {
    let model: SystemLanguageModel
    let timeLimit: Duration

    init(model: SystemLanguageModel = SystemLanguageModel(useCase: .general, guardrails: .default),
         timeLimit: Duration = .seconds(2)) {
        self.model = model
        self.timeLimit = timeLimit
    }

    static let instructions = """
    You read the tone of what a detective says to a guest in a mystery party game. \
    Judge only how it sounds, not whether the guest is involved.
    """

    func prewarm() async {
        guard model.isAvailable else { return }
        makeSession().prewarm(promptPrefix: nil)
    }

    func classify(_ text: String) async -> QuestionTone {
        let fallback = HeuristicToneClassifier.tone(of: text)
        guard model.isAvailable else { return fallback }
        let limit = timeLimit
        let session = makeSession()
        let prompt = "Detective: " + SuspectPromptBuilder.sanitize(text)
        return await withTaskGroup(of: QuestionTone?.self) { group in
            group.addTask {
                let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 24,
                                                toolCallingMode: .disallowed)
                guard let response = try? await session.respond(
                    to: Prompt(prompt), generating: ToneReading.self, options: options,
                    contextOptions: ContextOptions(includeSchemaInPrompt: true)) else { return nil }
                return response.content.tone.value
            }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? fallback
        }
    }

    private func makeSession() -> LanguageModelSession {
        LanguageModelSession(model: model, tools: [], instructions: Instructions(Self.instructions))
    }
}

extension GeneratedQuestionTone {
    var value: QuestionTone {
        switch self {
        case .friendly: .friendly
        case .neutral: .neutral
        case .accusatory: .accusatory
        case .threatening: .threatening
        }
    }
}

extension LiveAIProvider: ToneClassifierProviding {
    func makeToneClassifier() -> any ToneClassifying { LiveToneClassifier() }
}
