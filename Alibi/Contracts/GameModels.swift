// Contracts/GameModels.swift
import Foundation

enum ClaimKind: String, Codable, Sendable { case truth, cover, deflection, admission }

struct Claim: Codable, Sendable, Hashable, Identifiable {
    var id: ClaimID
    var suspect: SuspectID
    var memory: MemoryID
    var topic: TopicID
    var kind: ClaimKind                  // engine-internal; never shown before the verdict
    var text: String
}

enum PlayerMove: Sendable, Hashable {
    case question(String)
    case present(Proof, title: String, comment: String?)
}

enum ReplyOrigin: Codable, Sendable, Hashable {
    case model
    case scripted
    case fallback(FallbackReason)
}

enum FallbackReason: String, Codable, Sendable {
    case guardrail, refusal, contextOverflow, guardFailed, busy, unavailable, other
}

struct SuspectReply: Codable, Sendable, Hashable {
    var text: String
    var claims: [ClaimID]                // claims served by the engine this turn
    var brokeMemories: [MemoryID]        // non-empty when a presentation landed
    var origin: ReplyOrigin
    var countsAgainstLimit: Bool         // false means the question is refunded
    var isPinnable: Bool
}

enum InterrogationEvent: Sendable {
    case partial(String)                 // cumulative text so far
    case final(SuspectReply)
}

struct ChatMessage: Codable, Sendable, Identifiable, Hashable {
    enum Author: Codable, Sendable, Hashable { case player, suspect(SuspectID) }
    var id: UUID
    var author: Author
    var text: String
    var reply: SuspectReply?             // set for completed suspect messages
    var presented: Proof?                // set when the player presented something
}

struct Statement: Codable, Sendable, Identifiable, Hashable {
    var id: UUID
    var suspect: SuspectID
    var text: String
    var claims: [ClaimID]
}

struct NotebookEntry: Codable, Sendable, Identifiable, Hashable {
    enum Content: Codable, Sendable, Hashable {
        case evidence(EvidenceID)
        case statement(Statement)
        case contradiction(a: UUID, b: UUID, explanation: String)
    }
    var id: UUID
    var content: Content
}

struct Accusation: Codable, Sendable, Hashable {
    var culprit: SuspectID
    var cited: [NotebookEntry]           // 1...4
    var theory: String                   // at most 200 characters, may be empty
}

enum Outcome: String, Codable, Sendable { case solved, rightCulpritWeakCase, wrongCulprit }
enum Support: String, Codable, Sendable { case established, partial, unsupported }

struct RulesResult: Codable, Sendable, Hashable {
    var outcome: Outcome
    var satisfied: Set<ProofGroup.Kind>
}

struct Verdict: Codable, Sendable, Hashable {
    var rules: RulesResult
    var motive: Support
    var means: Support
    var opportunity: Support
    var summary: String
    var irrelevantItems: [String]
    var solutionNarrative: String
    var origin: ReplyOrigin
}

enum StatementRelation: String, Codable, Sendable { case contradict, consistent, unrelated }

struct ContradictionFinding: Codable, Sendable, Hashable {
    var relation: StatementRelation
    var explanation: String
    var isAuthored: Bool                 // true when confirmed by the case data
}
