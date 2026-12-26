// AI/Live/LiveTuning.swift
// Tunable constants for the live path. Values come from the PLAN and the spikes in docs/specs/B-live-ai.md.
import Foundation

enum LiveTuning {
    /// Spike 1: `.allowed` produced zero tool calls in 15 turns, `.required` looped forever,
    /// and attaching the tool costs ~111 tokens per turn. Pre-retrieval does the work instead.
    static let attachRecallTool = false

    static let suspectTemperature = 0.6
    static let suspectProbabilityThreshold = 0.9
    static let suspectMaximumResponseTokens = 140

    static let judgeMaximumResponseTokens = 300

    /// Fraction of `contextSize` the ledger allows before a recap reset.
    static let resetFraction = 0.7
    /// Instructions + tools must fit in this fraction of `contextSize`.
    static let instructionBudgetFraction = 0.15

    static let maxClaimsPerTurn = 3
    static let maxRecapClaims = 8
    static let maxPlayerInputCharacters = 200
    static let consecutiveBlocksBeforeHint = 3

    static let retryDelay: Duration = .seconds(1)

    /// A generation error with no class costs the session: the turn retries once on a fresh one. A turn whose
    /// retry fails too is refunded with an in-character line. After this many such turns in a row the suspect
    /// stops asking the model and answers in the engine's words for the rest of the case, like the scripted
    /// edition, so every authored claim can still be heard.
    static let failedTurnsBeforeDegraded = 2

    /// A reply whose first text has not arrived by then falls back to an in-character line, refunded.
    static let firstTokenTimeout: Duration = .seconds(25)
    /// Cap on a whole turn, regenerations included.
    static let replyTimeout: Duration = .seconds(60)

    /// Decision D44: the beat of reaction before an authored admission. Its first text must arrive within
    /// `beatFirstTokenTimeout` and the whole of it within `beatTimeout`; otherwise the admission is spoken
    /// without one.
    static let beatFirstTokenTimeout: Duration = .seconds(3)
    static let beatTimeout: Duration = .seconds(6)
    static let beatMaximumWords = 12

    /// When a reply holds a sentence or a closing stretch that the suspect's memory does not found
    /// (`StoryGuard.trimmed`), leave that part out and keep the rest, instead of asking for the whole reply
    /// again. False: such a reply is regenerated like any other that trips a guard. (A reply that leaks the
    /// prompt is never cut and kept; that one is not trusted at all.)
    static let leavesOutUnfoundedParts = true

    /// The constant head of every per-turn prompt; used for `prewarm(promptPrefix:)`.
    static let promptPrefix = "What you remember:"

    static let blockedHint = "Try asking about where someone was, what they saw, or a piece of evidence."
}
