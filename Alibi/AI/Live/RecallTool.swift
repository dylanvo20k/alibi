// AI/Live/RecallTool.swift
// The optional `recall` tool (PLAN section 3). Not attached by default: see `LiveTuning.attachRecallTool`.
import Foundation
import FoundationModels

struct RecallTool: Tool {
    let mind: SuspectMind

    let name = "recall"
    let description = "Look up what you remember about one subject from the evening."

    @Generable
    struct Arguments {
        @Guide(description: "The subject to remember, in a few words")
        var query: String
    }

    /// Never throws. Whatever it returns is recorded as served by `SuspectMind`.
    func call(arguments: Arguments) async throws -> String {
        let claims = await mind.recall(matching: arguments.query)
        guard !claims.isEmpty else { return "You have no memory of that." }
        return claims.prefix(LiveTuning.maxClaimsPerTurn).map(\.text).joined(separator: "\n")
    }
}
