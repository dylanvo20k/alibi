// Contracts/CaseModels.swift
import Foundation

struct CaseFile: Codable, Sendable, Identifiable {
    var id: String
    var title: String
    var briefing: String                 // shown to the player
    var setting: String                  // public knowledge given to every suspect
    var topics: [Topic]
    var facts: [Fact]                    // ground truth; never sent to a suspect
    var suspects: [Suspect]
    var evidence: [Evidence]
    var contradictions: [AuthoredContradiction]
    var solution: Solution
    var questionsPerSuspect: Int         // 10 in the MVP case
}

struct Topic: Codable, Sendable, Identifiable {
    var id: TopicID
    var label: String
    var keywords: [String]               // lowercase; matched on word boundaries
}

struct Fact: Codable, Sendable, Identifiable {
    var id: FactID
    var minute: Int?                     // minutes after 19:00
    var place: String?
    var text: String                     // third person
    var topics: [TopicID]
}

struct Suspect: Codable, Sendable, Identifiable {
    var id: SuspectID
    var name: String
    var role: String
    var persona: Persona
    var memories: [Memory]
    var fallbackLines: FallbackLines
}

struct Persona: Codable, Sendable {
    var voice: String                    // one or two sentences for the instructions
    var demeanor: String
    var openers: [String]                // scripted path flavor, e.g. "Look, ..."
}

struct FallbackLines: Codable, Sendable {
    var dontKnow: String
    var deflect: String
    var noEffect: String                 // reaction to irrelevant evidence
}

struct Memory: Codable, Sendable, Identifiable {
    var id: MemoryID
    var topic: TopicID
    var about: FactID?
    var policy: LiePolicy
}

enum LiePolicy: Codable, Sendable {
    case truthful(text: String)
    case lie(cover: String, admission: String, brokenBy: [Proof])
    case withhold(deflection: String, admission: String, unlockedBy: [Proof])
}

enum Proof: Codable, Sendable, Hashable {
    case evidence(EvidenceID)
    case claim(ClaimID)
}

struct Evidence: Codable, Sendable, Identifiable {
    var id: EvidenceID
    var title: String
    var detail: String
    var availableAtStart: Bool
}

struct AuthoredContradiction: Codable, Sendable {
    var a: ClaimID
    var b: ClaimID
    var explanation: String
}

struct Solution: Codable, Sendable {
    var culprit: SuspectID
    var motive: String
    var method: String
    var narrative: String                // the reveal, at most 80 words
    var requiredProof: [ProofGroup]
    var groupsNeededToSolve: Int         // 2 in the MVP case
}

struct ProofGroup: Codable, Sendable, Identifiable {
    enum Kind: String, Codable, Sendable { case motive, means, opportunity }
    var id: Kind
    var anyOf: [Proof]
}
