// AI/Live/SessionDriving.swift
// Test seam between LiveInterrogator and a language model session. No FoundationModels import.
import Foundation

struct SessionTurnOutput: Sendable, Hashable {
    var text: String
    var inputTokens: Int
    var outputTokens: Int
}

/// One suspect's conversation with the model. Implementations are used from a single actor at a time.
protocol SessionDriving: AnyObject, Sendable {
    func prewarm(promptPrefix: String)
    /// Streams one turn. `onPartial` receives cumulative text. Throws the raw framework error.
    func respond(to prompt: String, onPartial: @escaping @Sendable (String) -> Void) async throws -> SessionTurnOutput
    /// Removes the most recent turn from the transcript (used before regenerating).
    func discardLastTurn()
    /// Size of the current transcript in tokens; nil when it cannot be measured.
    func transcriptTokenCount() async -> Int?
    /// Instructions plus tool definitions in tokens; nil when it cannot be measured.
    func baselineTokenCount() async -> Int?
}

typealias SessionFactory = @Sendable (_ instructions: String) -> any SessionDriving

/// How the interrogator should treat a failed generation. Produced by `TurnFailure.classify` (live)
/// or by a test classifier.
enum TurnFailure: Equatable, Sendable {
    case guardrail
    case refusal
    case contextOverflow
    case transient
    case unavailable
    case other
    case cancelled
}

typealias FailureClassifier = @Sendable (any Error) -> TurnFailure
