// AlibiTests/Engine/MiniCase.swift
// A small hand-built case with one suspect of each temperament, for rapport, guarded memories, the planner
// and the timeline. Every item is in hand from the start.
import Foundation
@testable import Alibi

enum MiniCase {
    static let ada = SuspectID(rawValue: "ada")     // opensToWarmth
    static let bo = SuspectID(rawValue: "bo")       // yieldsToPressure, the culprit
    static let cy = SuspectID(rawValue: "cy")       // steady

    static func memory(_ id: String) -> MemoryID { MemoryID(rawValue: id) }
    static func claim(_ id: String) -> ClaimID { ClaimID(rawValue: id) }
    static func ev(_ id: String) -> Proof { .evidence(EvidenceID(rawValue: id)) }
    static func cl(_ id: String) -> Proof { .claim(ClaimID(rawValue: id)) }
    static func topic(_ id: String) -> TopicID { TopicID(rawValue: id) }

    static func at(_ who: SuspectID, _ room: String, _ from: Int, _ to: Int? = nil) -> Whereabouts {
        Whereabouts(who: who, room: room, from: from, to: to ?? from)
    }

    static func make(questions: Int = 6) -> CaseFile {
        func person(_ id: SuspectID, _ name: String, _ temperament: Temperament, _ memories: [Memory]) -> Suspect {
            Suspect(id: id, name: name, role: "Guest",
                    persona: Persona(voice: "Plain.", demeanor: "Calm.", openers: ["Well,"], temperament: temperament),
                    memories: memories,
                    fallbackLines: FallbackLines(dontKnow: "No idea.", deflect: "Next question.", noEffect: "So?"))
        }
        func withhold(_ id: String, _ topic: String, opensAt: Int? = nil, needs: [Proof] = [],
                      cover: [Whereabouts] = [], truth: [Whereabouts] = []) -> Memory {
            Memory(id: memory(id), topic: self.topic(topic), about: nil,
                   policy: .withhold(deflection: "\(id) deflects.", admission: "\(id) admits.", unlockedBy: needs),
                   coverPlaces: cover, truthPlaces: truth, guarded: opensAt.map(GuardedMemory.init(opensAt:)))
        }
        func lie(_ id: String, _ topic: String, brokenBy: [Proof], cover: [Whereabouts] = [], truth: [Whereabouts] = []) -> Memory {
            Memory(id: memory(id), topic: self.topic(topic), about: nil,
                   policy: .lie(cover: "\(id) covers.", admission: "\(id) admits.", brokenBy: brokenBy),
                   coverPlaces: cover, truthPlaces: truth)
        }
        func truth(_ id: String, _ topic: String, places: [Whereabouts] = []) -> Memory {
            Memory(id: memory(id), topic: self.topic(topic), about: nil, policy: .truthful(text: "\(id) says."),
                   coverPlaces: places, truthPlaces: places)
        }
        let topics = [
            Topic(id: topic("where"), label: "Where they were", keywords: ["where"]),
            Topic(id: topic("key"), label: "The key", keywords: ["key"]),
            Topic(id: topic("secret"), label: "The secret", keywords: ["secret"]),
            Topic(id: topic("hall"), label: "The hall", keywords: ["hall"]),
        ]
        let suspects = [
            person(ada, "Ada Lark", .opensToWarmth, [
                truth("ada-where", "where", places: [at(bo, "hall", 10)]),
                withhold("ada-secret", "secret", opensAt: 2),
                withhold("ada-key", "key", opensAt: 2, needs: [ev("note")]),
            ]),
            person(bo, "Bo Finch", .yieldsToPressure, [
                lie("bo-where", "where", brokenBy: [ev("ticket")], cover: [at(bo, "study", 0, 30)],
                    truth: [at(bo, "hall", 10)]),
                withhold("bo-secret", "secret", opensAt: 3),
                truth("bo-hall", "hall"),
            ]),
            person(cy, "Cy Moss", .steady, [
                lie("cy-where", "where", brokenBy: [ev("stub")], cover: [at(cy, "hall", 0, 30)],
                    truth: [at(cy, "study", 5, 6)]),
                withhold("cy-secret", "secret", opensAt: 1),
            ]),
        ]
        let evidence = ["note", "ticket", "stub", "vase"].map { id in
            Evidence(id: EvidenceID(rawValue: id), title: "The \(id)", detail: "A \(id).", availableAtStart: true,
                     isDecoy: id == "vase", whereabouts: id == "ticket" ? [at(bo, "hall", 12)] : [])
        }
        let solution = Solution(
            culprit: bo, motive: "Money.", method: "The key.", narrative: "Bo took it.",
            requiredProof: [
                ProofGroup(id: .opportunity, anyOf: [cl("bo-where/admission")]),
                ProofGroup(id: .motive, anyOf: [cl("ada-secret/admission"), cl("bo-secret/admission")]),
                ProofGroup(id: .means, anyOf: [cl("ada-key/admission")]),
            ],
            groupsNeededToSolve: 2, confession: "I did it.", nonConfession: "Prove it.")
        var meta = CaseMeta.unlisted
        meta.audio = CaseAudio(rooms: ["hall": .hall, "study": .study], voices: [:])
        return CaseFile(id: "mini", title: "Mini", briefing: "A small case.", setting: "A small house.",
                        topics: topics, facts: [], suspects: suspects, evidence: evidence, contradictions: [],
                        solution: solution, questionsPerSuspect: questions, meta: meta)
    }

    static func suspect(_ c: CaseFile, _ id: SuspectID) -> Suspect { c.suspects.first { $0.id == id }! }

    static func mind(_ c: CaseFile, _ id: SuspectID, restoring snapshot: MindSnapshot = MindSnapshot()) -> SuspectMind {
        SuspectMind(suspect: suspect(c, id), caseFile: c, restoring: snapshot)
    }
}
