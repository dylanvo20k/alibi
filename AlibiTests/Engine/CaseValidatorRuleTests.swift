// AlibiTests/Engine/CaseValidatorRuleTests.swift
// One failing fixture per authoring rule of PLAN-GAME 5.3 that moved into the validator, plus waivers,
// measuring and the rapport-aware reachability.
import Foundation
import Testing
@testable import Alibi

@Suite struct CaseValidatorRuleTests {
    typealias F = EngineFixtures
    typealias M = MiniCase
    let validator = CaseValidator()

    func halley(_ change: (inout CaseFile) -> Void) throws -> [String] {
        validator.validate(F.mutate(try F.halley(), change))
    }

    @Test func theMiniCaseIsValid() {
        #expect(validator.validate(M.make()) == [])
        #expect(validator.audit(M.make(), discoverable: []) == [])
    }

    @Test func everyGenuineItemEarnsItsPlace() throws {
        var c = try F.halley()
        c.meta.order = 0   // off the campaign, so the row does not count the spoon
        c.evidence.append(Evidence(id: EvidenceID(rawValue: "spoon"), title: "Spoon", detail: "A spoon.", availableAtStart: true))
        let waived: Set<String> = ["unused:display-case"]
        #expect(validator.validate(c) == [], "an unused item is an authoring rule, not a playability one")
        #expect(validator.audit(c, discoverable: [], waivers: waived) == ["Evidence 'spoon' is used by no proof or proof group."])
        #expect(validator.audit(c, discoverable: [], waivers: waived.union(["unused:spoon"])) == [])
        // Halley's display case is the one accepted waiver.
        #expect(validator.audit(try F.halley(), discoverable: []) == ["Evidence 'display-case' is used by no proof or proof group."])
    }

    @Test func decoysProveNothingAndPlaceNoOne() throws {
        let errors = try halley { c in
            c.evidence[2].isDecoy = true
            c.evidence[3].isDecoy = true
        }
        #expect(errors.contains("Decoy 'key-log' is used by a proof."))
        #expect(errors.contains("Decoy 'coat-ticket' records whereabouts."))
    }

    @Test func everyInnocentHidesSomething() throws {
        let errors = try halley { c in
            c.suspects[2].memories = c.suspects[2].memories.filter { !$0.isDisclosable }
        }
        #expect(errors.contains("Innocent suspect 'bell' has nothing to hide."))
    }

    @Test func guardedThresholdsAndPolicies() throws {
        let errors = try halley { c in
            F.updateMemory(&c, "park-coat") { $0.guarded = GuardedMemory(opensAt: 5) }
            F.updateMemory(&c, "park-toast") { $0.guarded = GuardedMemory(opensAt: 1) }
        }
        #expect(errors.contains("Guarded memory 'park-coat' opens at 5; it must be 1...4."))
        #expect(errors.contains("Guarded memory 'park-toast' has nothing to admit."))
        // A guarded memory with no proofs is fine; an unguarded one is not.
        #expect(validator.validate(try F.halley()) == [])
    }

    @Test func earlyCasesNeverRequireAGuardedMemory() throws {
        var c = M.make()
        c.solution.requiredProof = [ProofGroup(id: .motive, anyOf: [M.cl("ada-secret/admission")]),
                                    ProofGroup(id: .opportunity, anyOf: [M.cl("bo-where/admission")])]
        c.meta.difficulty = 3
        #expect(validator.validate(c).contains { $0.hasPrefix("Guarded memory 'ada-secret' is the only route") })
        c.meta.difficulty = 4
        #expect(validator.validate(c) == [])
    }

    @Test func placesMustBeOnTheClockInRoomsThatExist() throws {
        let errors = try halley { c in
            F.updateMemory(&c, "park-toast") { m in
                m.truthPlaces = [Whereabouts(who: SuspectID(rawValue: "ghost"), room: "attic", from: 10, to: 5)]
            }
            c.facts[0].who = [SuspectID(rawValue: "nobody")]
            c.facts[1].room = "cellar"
            c.facts[2].minute = 999
        }
        #expect(errors.contains("Memory 'park-toast' places unknown suspect 'ghost'."))
        #expect(errors.contains("Memory 'park-toast' names unknown room 'attic'."))
        #expect(errors.contains { $0.hasPrefix("Memory 'park-toast' runs 10...5, off the clock") })
        #expect(errors.contains("Fact 'f-gala-opens' names unknown suspect 'nobody'."))
        #expect(errors.contains("Fact 'f-shop-closes' happens in unknown room 'cellar'."))
        #expect(errors.contains { $0.hasPrefix("Fact 'f-toast' at minute 999 is off the clock") })
    }

    @Test func theTruthNeverPutsOnePersonInTwoRooms() throws {
        let errors = try halley { c in
            F.updateMemory(&c, "park-toast") { m in
                m.truthPlaces = [Whereabouts(who: SuspectID(rawValue: "vance"), room: "giftShop", from: 96, to: 100)]
            }
        }
        #expect(errors.contains { $0.hasPrefix("The truth puts 'vance' in") })
    }

    @Test func lengthsAndConfessions() throws {
        let long = Array(repeating: "word", count: 61).joined(separator: " ")
        let errors = try halley { c in
            c.setting = long
            c.solution.confession = long
            c.solution.nonConfession = ""
            c.meta.tagline = String(repeating: "x", count: 61)
            F.updateMemory(&c, "park-toast") { $0.policy = .truthful(text: Array(repeating: "w", count: 46).joined(separator: " ")) }
        }
        #expect(!errors.contains { $0.hasPrefix("Setting is") }, "the setting's length is an authoring rule")
        #expect(errors.contains("Solution confession is 61 words; at most 60."))
        #expect(errors.contains("Solution non-confession is empty."))
        #expect(errors.contains("Tagline is 61 characters; at most 60."))
        #expect(errors.contains("Claim 'park-toast/truth' is 46 words; at most 45."))
        var c = try F.halley()
        c.setting = long
        #expect(validator.audit(c, discoverable: [], waivers: ["unused:display-case"]) == ["Setting is 61 words; at most 60."])
        #expect(validator.audit(c, discoverable: [], waivers: ["unused:display-case", "setting-words"]) == [])
        let banned = try halley { $0.solution.confession = "It was a crime scene." }
        #expect(banned.contains("Banned word 'crime scene' in confession."))
    }

    @Test func parLeavesRoomOverTheCheapestSolution() throws {
        let low = try halley { c in
            c.meta.order = 0
            c.meta.parQuestions = 1
        }
        #expect(low.contains { $0.hasPrefix("Par 1 is below 1.25 times the cheapest solution") })
        let high = try halley { c in
            c.meta.order = 0
            c.meta.parQuestions = 31
        }
        #expect(high.contains("Par 31 is above the question cap (30)."))
    }

    @Test func campaignCasesMatchTheirRow() throws {
        var c = try F.halley()
        c.questionsPerSuspect = 9
        c.meta.tellAllowed = false
        #expect(validator.validate(c) == [], "the row is an authoring rule")
        let errors = validator.audit(c, discoverable: [], waivers: ["unused:display-case"])
        #expect(errors == ["Difficulty: questions is 9, row 1 says 10.", "Difficulty: tell is false, row 1 says true."])
        #expect(validator.audit(c, discoverable: [], waivers: ["unused:display-case", "row:questions", "row:tell"]) == [])
    }

    @Test func rapportOpensAGuardedMemoryForReachability() throws {
        // Park's coat-check memory has no proofs at all; it is reachable through rapport.
        let c = try F.halley()
        #expect(c.suspects[1].memories.contains { $0.id.rawValue == "park-coat" && $0.breakingProofs.isEmpty })
        #expect(validator.validate(c) == [])
        let unguarded = try halley { c in F.updateMemory(&c, "park-coat") { $0.guarded = nil } }
        #expect(unguarded.contains("Memory 'park-coat' can never be broken (no proofs)."))
    }

    @Test func measureReportsTheRow() throws {
        let c = try F.shippedHalley()
        let m = try #require(validator.measure(c, discoverable: Set(c.evidence.map(\.id))))
        #expect(m == CaseMeasure(suspects: 3, rooms: 6, genuine: 5, decoys: 0, redHerrings: 1, chainDepth: 0, deepGroups: 2,
                                 guarded: 1, guardedRequired: 0, freeConflicts: 2, cheapest: 1))
    }
}
