// AI/Live/ContextLedger.swift
// Pure logic. No FoundationModels import (PLAN section 4).
import Foundation

/// Tracks how full a suspect session's context window is and says when to reset it with a recap.
///
/// `record` stores `input + output` from the latest response: the input count already contains the
/// whole transcript the model saw, so the ledger sets rather than accumulates.
struct ContextLedger: Sendable, Equatable {
    static let fallbackContextSize = 4096

    let contextSize: Int
    let resetFraction: Double
    private(set) var currentTokens: Int = 0
    private(set) var resetCount: Int = 0

    init(contextSize: Int, resetFraction: Double = 0.7) {
        self.contextSize = contextSize > 0 ? contextSize : Self.fallbackContextSize
        self.resetFraction = resetFraction.isFinite ? min(max(resetFraction, 0.01), 1.0) : 0.7
    }

    /// Token count at which `shouldReset` turns true.
    var threshold: Int { max(1, Int(Double(contextSize) * resetFraction)) }

    var fractionUsed: Double { Double(currentTokens) / Double(contextSize) }

    /// Records the context as the model just saw it. A (0, 0) pair means usage was unavailable and is ignored;
    /// callers should then measure the transcript and record that instead.
    mutating func record(inputTokens: Int, outputTokens: Int) {
        let total = max(0, inputTokens) + max(0, outputTokens)
        guard total > 0 else { return }
        currentTokens = total
    }

    var shouldReset: Bool { currentTokens >= threshold }

    /// Call after the session was rebuilt; `baselineTokens` is the new instructions (with recap) size.
    mutating func didReset(baselineTokens: Int) {
        currentTokens = max(0, baselineTokens)
        resetCount += 1
    }
}
