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
    var meta: CaseMeta = .unlisted       // campaign data (PLAN-GAME 8.2); generated cases use order 0
}

/// Campaign data for a case. The generator emits every field, so `Codable` stays synthesized.
struct CaseMeta: Codable, Sendable, Hashable {
    var order: Int                       // 1-based campaign position; 0 for generated or unlisted cases
    var revision: Int                    // bump when IDs or the solution change; invalidates saves
    var location: String
    var tagline: String                  // at most 60 characters
    var difficulty: Int                  // 1...5
    var tellAllowed: Bool
    var parQuestions: Int                // total across suspects; 0 means no par
    var isTutorial: Bool
    var clockStart: Int                  // minutes after midnight that `Fact.minute` counts from
    var clockEnd: Int
    var audio: CaseAudio

    /// For hand-built fixtures that are not part of the campaign.
    static let unlisted = CaseMeta(order: 0, revision: 0, location: "", tagline: "", difficulty: 1, tellAllowed: true,
                                   parQuestions: 0, isTutorial: false, clockStart: 19 * 60, clockEnd: 23 * 60,
                                   audio: CaseAudio(rooms: [:], voices: [:]))
}

/// Per-case sound, as tags the audio layer maps to instruments. The game never names an instrument.
struct CaseAudio: Codable, Sendable, Hashable {
    enum RoomTone: String, Codable, Sendable { case hall, study, service, machinery, stage, glass, vault, carriage, outdoors }
    enum VoiceTag: String, Codable, Sendable { case cello, clarinet, vibraphone, oboe, horn, harp, viola, bassoon }
    var rooms: [String: RoomTone]        // room ID (the diorama's `RoomID` raw value)
    var voices: [String: VoiceTag]       // `SuspectID` raw value
}

/// How a suspect responds to the way they are asked (SF1). Read by the engine, never by the model.
enum Temperament: String, Codable, Sendable { case opensToWarmth, yieldsToPressure, steady }

/// Someone in a room for a span of minutes (same origin as `Fact.minute`). Spans are half-open;
/// `from == to` is one minute long.
struct Whereabouts: Codable, Sendable, Hashable {
    var who: SuspectID
    var room: String                     // the diorama's `RoomID` raw value
    var from: Int
    var to: Int
}

/// A memory whose truth also opens with rapport (SF1). Opens once rapport reaches `opensAt` and, when the
/// memory lists proofs, one of them has been shown to the suspect.
struct GuardedMemory: Codable, Sendable, Hashable {
    var opensAt: Int                     // rapport threshold, 1...4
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
    var room: String? = nil              // the diorama room, when the fact happens in one
    var who: [SuspectID] = []            // suspects the fact places or moves, in order of mention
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
    var temperament: Temperament = .steady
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
    var coverPlaces: [Whereabouts] = []  // where the first-heard story puts people
    var truthPlaces: [Whereabouts] = []  // where the truth puts them
    var guarded: GuardedMemory? = nil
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
    var isDecoy: Bool = false            // looks like evidence, proves and breaks nothing
    var whereabouts: [Whereabouts] = []  // what the item itself records about who was where
    var pieces: [EvidencePiece]? = nil   // set when the item is torn (D33); absent from files without one
}

/// "<name>", unique in a case across pieces and evidence. A piece is never a `Proof`.
struct PieceID: RawRepresentable, Hashable, Codable, Sendable { var rawValue: String }

/// One piece of a torn item (D33). Found like an item, each in its own room; when the last one is taken
/// the pieces become the whole `Evidence`. Until then a piece cannot be shown, compared or cited.
struct EvidencePiece: Codable, Sendable, Identifiable, Hashable {
    var id: PieceID
    var title: String
    var detail: String                   // what this fragment shows by itself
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
    var confession: String = ""          // the culprit's words after a proven case, at most 60 words
    var nonConfession: String = ""       // after a weak case
}

struct ProofGroup: Codable, Sendable, Identifiable {
    enum Kind: String, Codable, Sendable { case motive, means, opportunity }
    var id: Kind
    var anyOf: [Proof]
}
