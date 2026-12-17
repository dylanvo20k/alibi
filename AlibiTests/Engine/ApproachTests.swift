// AlibiTests/Engine/ApproachTests.swift
// SF1: the rapport table, registration, and guarded memories in SuspectMind.
import Foundation
import Testing
@testable import Alibi

@Suite struct ApproachTests {
    typealias M = MiniCase

    // MARK: The table

    @Test func tableMatchesThePlan() {
        let expected: [Temperament: [Approach: Int]] = [
            .opensToWarmth: [.warm: 1, .neutral: 0, .pressing: -1],
            .yieldsToPressure: [.warm: -1, .neutral: 0, .pressing: 1],
        ]
        for (temperament, row) in expected {
            for (approach, delta) in row {
                #expect(Rapport.delta(for: approach, temperament: temperament, storyBroken: false) == delta)
                #expect(Rapport.delta(for: approach, temperament: temperament, storyBroken: true) == delta)
            }
        }
        for approach in Approach.allCases {
            #expect(Rapport.delta(for: approach, temperament: .steady, storyBroken: false) == 0)
            #expect(Rapport.delta(for: approach, temperament: .steady, storyBroken: true) == (approach == .neutral ? 1 : 0))
        }
        #expect(Temperament.opensToWarmth.favouredApproach == .warm)
        #expect(Temperament.yieldsToPressure.favouredApproach == .pressing)
        #expect(Temperament.steady.favouredApproach == .neutral)
    }

    @Test func rapportStaysBetweenFloorAndCap() {
        #expect(Rapport.applying(.pressing, to: 0, temperament: .opensToWarmth, storyBroken: false) == 0)
        #expect(Rapport.applying(.warm, to: 4, temperament: .opensToWarmth, storyBroken: false) == 4)
        #expect(Rapport.clamp(-3) == 0 && Rapport.clamp(9) == 4)
    }

    @Test func approachEncodesAsItsName() throws {
        let data = try JSONEncoder().encode([Approach.warm, .pressing])
        #expect(String(decoding: data, as: UTF8.self) == #"["warm","pressing"]"#)
    }

    // MARK: Registration

    @Test func registerReportsTheAppliedChange() async {
        let c = M.make()
        let ada = M.mind(c, M.ada)
        #expect(await ada.register(.pressing) == RapportChange(rapport: 0, delta: 0, opened: []))
        #expect(await ada.register(.warm) == RapportChange(rapport: 1, delta: 1, opened: []))
        #expect(await ada.register(.neutral) == RapportChange(rapport: 1, delta: 0, opened: []))
        #expect(await ada.register(.pressing) == RapportChange(rapport: 0, delta: -1, opened: []))
    }

    @Test func steadyWarmsOnlyAfterAStoryBreaks() async {
        let c = M.make()
        let cy = M.mind(c, M.cy)
        #expect(await cy.register(.neutral).rapport == 0)
        #expect(await cy.register(.warm).rapport == 0)
        _ = await cy.present(M.ev("stub"))
        let change = await cy.register(.neutral)
        #expect(change.rapport == 1)
        #expect(change.opened == [M.memory("cy-secret")])
        #expect(await cy.register(.pressing).rapport == 1, "steady never loses rapport")
    }

    // MARK: Guarded memories

    @Test func rapportAloneOpensAGuardedMemoryAndTheSameQuestionTellsIt() async {
        let c = M.make()
        let ada = M.mind(c, M.ada)
        #expect(await ada.register(.warm).opened.isEmpty)
        #expect(await ada.recall(matching: "secret").map(\.kind) == [.deflection])
        let change = await ada.register(.warm)
        #expect(change.opened == [M.memory("ada-secret")])
        #expect(await ada.recall(matching: "secret").map(\.id) == [M.claim("ada-secret/admission")])
        #expect(await ada.isDisclosed(M.memory("ada-secret")))
    }

    @Test func aGuardedMemoryThatNeedsAProofWaitsForBoth() async {
        let c = M.make()
        // Proof first, rapport later: the proof is remembered and rapport opens it.
        let first = M.mind(c, M.ada)
        #expect(await first.present(M.ev("note")) == .noEffect)
        _ = await first.register(.warm)
        #expect(await first.register(.warm).opened == [M.memory("ada-secret"), M.memory("ada-key")])
        // Rapport first, then the proof: the presentation breaks it and serves the admission.
        let second = M.mind(c, M.ada)
        _ = await second.register(.warm)
        _ = await second.register(.warm)
        #expect(await second.recall(matching: "key").map(\.kind) == [.deflection])
        guard case .broke(let claims) = await second.present(M.ev("note")) else {
            Issue.record("expected the note to open Ada's key memory"); return
        }
        #expect(claims.map(\.id) == [M.claim("ada-key/admission")])
        // Rapport without the proof never opens it.
        let third = M.mind(c, M.ada)
        for _ in 0..<4 { _ = await third.register(.warm) }
        #expect(await third.recall(matching: "key").map(\.kind) == [.deflection])
    }

    @Test func guardedTextIsNeverServedBelowItsThreshold() async {
        let c = M.make()
        // Every approach sequence of length four to Bo (threshold 3): the admission appears only once
        // rapport has reached 3.
        for sequence in sequences(of: 4) {
            let bo = M.mind(c, M.bo)
            var reached = false
            for approach in sequence {
                let change = await bo.register(approach)
                reached = reached || change.rapport >= 3
                let kinds = await bo.recall(matching: "secret").map(\.kind)
                #expect(kinds == [reached ? .admission : .deflection], "\(sequence)")
            }
        }
    }

    @Test func anOpenedMemoryStaysOpenWhenRapportFalls() async {
        let c = M.make()
        let ada = M.mind(c, M.ada)
        _ = await ada.register(.warm)
        _ = await ada.register(.warm)
        _ = await ada.register(.pressing)
        _ = await ada.register(.pressing)
        #expect(await ada.rapport == 0)
        #expect(await ada.recall(matching: "secret").map(\.kind) == [.admission])
    }

    @Test func aCoverAndItsAdmissionNeverShareARecall() async {
        let c = M.make()
        let proofs = [M.ev("note"), M.ev("ticket"), M.ev("stub")]
        for suspect in c.suspects {
            for sequence in sequences(of: 3) {
                let mind = M.mind(c, suspect.id)
                for (index, approach) in sequence.enumerated() {
                    _ = await mind.register(approach)
                    _ = await mind.present(proofs[index])
                    for text in ["where", "secret and key", "where is the key, and the secret?"] {
                        let memories = await mind.recall(matching: text).map(\.memory)
                        #expect(Set(memories).count == memories.count)
                    }
                }
            }
        }
    }

    @Test func halleyParkOpensUpWhenAskedKindly() async throws {
        let c = try EngineFixtures.halley()
        let park = SuspectMind(suspect: EngineFixtures.suspect(c, "park"), caseFile: c)
        let question = "Tell me about the coat check."
        #expect(await park.recall(matching: question).map(\.id.rawValue) == ["park-coat/deflection"])
        _ = await park.register(.warm)
        #expect(await park.register(.warm).opened == [MemoryID(rawValue: "park-coat")])
        #expect(await park.recall(matching: question).map(\.id.rawValue) == ["park-coat/admission"])
    }

    private func sequences(of length: Int) -> [[Approach]] {
        (0..<length).reduce([[]]) { partial, _ in partial.flatMap { prefix in Approach.allCases.map { prefix + [$0] } } }
    }
}
