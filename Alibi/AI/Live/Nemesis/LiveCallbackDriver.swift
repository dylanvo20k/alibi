// AI/Live/Nemesis/LiveCallbackDriver.swift
// `CallbackDriving` over a fresh `LanguageModelSession` per line: no tools, short guided output.
import Foundation
import FoundationModels

@Generable(description: "One line a character says aloud to the detective")
struct CallbackLineDraft {
    @Guide(description: "The line itself, in the character's own voice, one or two sentences, no quotation marks")
    var line: String
}

actor LiveCallbackDriver: CallbackDriving {
    private let model: SystemLanguageModel
    private var prewarmed: (instructions: String, session: LanguageModelSession)?

    static let maximumResponseTokens = 120
    static let temperature = 0.8

    init(model: SystemLanguageModel = SystemLanguageModel(useCase: .general, guardrails: .default)) {
        self.model = model
    }

    private var options: GenerationOptions {
        GenerationOptions(samplingMode: .random(probabilityThreshold: 0.9), temperature: Self.temperature,
                          maximumResponseTokens: Self.maximumResponseTokens, toolCallingMode: .disallowed)
    }

    private func makeSession(_ instructions: String) -> LanguageModelSession {
        let session = LanguageModelSession(model: model, tools: [], instructions: Instructions(instructions))
        session.transcriptErrorHandlingPolicy = .revertTranscript
        return session
    }

    func prewarm(instructions: String) async {
        let session = makeSession(instructions)
        session.prewarm(promptPrefix: nil)
        prewarmed = (instructions, session)
    }

    func line(instructions: String, prompt: String) async throws -> String {
        let session: LanguageModelSession
        if let prewarmed, prewarmed.instructions == instructions {
            session = prewarmed.session
            self.prewarmed = nil
        } else {
            session = makeSession(instructions)
        }
        let response = try await session.respond(to: Prompt(prompt), generating: CallbackLineDraft.self, options: options,
                                              contextOptions: ContextOptions(includeSchemaInPrompt: true))
        return response.content.line
    }
}

extension LiveCallbackWriter {
    /// The writer over the system model.
    static func system() -> LiveCallbackWriter {
        LiveCallbackWriter(driver: LiveCallbackDriver())
    }
}
