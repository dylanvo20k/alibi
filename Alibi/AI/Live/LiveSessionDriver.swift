// AI/Live/LiveSessionDriver.swift
// `SessionDriving` over a real `LanguageModelSession`, and the mapping from FoundationModels errors
// to `TurnFailure` (PLAN section 5, "Runtime errors").
import Foundation
import FoundationModels

/// Used from one `LiveInterrogator` actor at a time, which serializes every call.
final class LiveSessionDriver: SessionDriving, @unchecked Sendable {
    private let model: SystemLanguageModel
    private let tools: [any Tool]
    private let instructions: String
    private let session: LanguageModelSession
    private let options: GenerationOptions
    private var transcriptBeforeTurn: Transcript?

    init(model: SystemLanguageModel, instructions: String, tools: [any Tool]) {
        self.model = model
        self.tools = tools
        self.instructions = instructions
        self.session = LanguageModelSession(model: model, tools: tools, instructions: Instructions(instructions))
        self.session.transcriptErrorHandlingPolicy = .revertTranscript
        self.options = GenerationOptions(
            samplingMode: .random(probabilityThreshold: LiveTuning.suspectProbabilityThreshold),
            temperature: LiveTuning.suspectTemperature,
            maximumResponseTokens: LiveTuning.suspectMaximumResponseTokens,
            toolCallingMode: tools.isEmpty ? .disallowed : .allowed
        )
    }

    func prewarm(promptPrefix: String) {
        session.prewarm(promptPrefix: Prompt(promptPrefix))
    }

    func respond(to prompt: String, onPartial: @escaping @Sendable (String) -> Void) async throws -> SessionTurnOutput {
        transcriptBeforeTurn = session.transcript
        let stream = session.streamResponse(to: Prompt(prompt), options: options)
        for try await snapshot in stream {
            onPartial(snapshot.content)
        }
        // Spike 2: collect() after iteration returns the finished response without generating again.
        let response = try await stream.collect()
        return SessionTurnOutput(
            text: response.content,
            inputTokens: response.usage.input.totalTokenCount,
            outputTokens: response.usage.output.totalTokenCount
        )
    }

    func discardLastTurn() {
        guard let saved = transcriptBeforeTurn, !session.isResponding else { return }
        session.transcript = saved
        transcriptBeforeTurn = nil
    }

    func transcriptTokenCount() async -> Int? {
        try? await model.tokenCount(for: session.transcript)
    }

    func baselineTokenCount() async -> Int? {
        guard let base = try? await model.tokenCount(for: Instructions(instructions)) else { return nil }
        guard !tools.isEmpty else { return base }
        return base + ((try? await model.tokenCount(for: tools)) ?? 0)
    }
}

extension TurnFailure {
    /// Maps errors thrown by FoundationModels to the interrogator's handling classes.
    static func classify(_ error: any Error) -> TurnFailure {
        if error is CancellationError { return .cancelled }
        if let e = error as? LanguageModelError {
            switch e {
            case .guardrailViolation: return .guardrail
            case .refusal: return .refusal
            case .contextSizeExceeded: return .contextOverflow
            case .rateLimited, .timeout: return .transient
            case .unsupportedLanguageOrLocale: return .unavailable
            default: return .other
            }
        }
        if let e = error as? LanguageModelSession.Error {
            return e == .concurrentRequests ? .transient : .other
        }
        if error is SystemLanguageModel.Error { return .unavailable }
        return .other
    }
}
