import Foundation
import Testing
@testable import Alibi

@Suite struct SuspectMindTests {
    typealias F = EngineFixtures

    func mind(_ id: String) throws -> (SuspectMind, CaseFile) {
        let c = try F.halley()
        return (SuspectMind(suspect: F.suspect(c, id), caseFile: c), c)
    }

    @Test func coverBeforeAdmissionAfter() async throws {
        let (vance, _) = try mind("vance")
        let before = await vance.recall(topic: TopicID(rawValue: "whereabouts"))
        #expect(before.map(\.id.rawValue) == ["vance-whereabouts/cover"])
        #expect(before.first?.kind == .cover)

        let result = await vance.present(F.ev("till-log"))
        guard case .broke(let claims) = result else { Issue.record("expected broke"); return }
        #expect(claims.map(\.id.rawValue) == ["vance-whereabouts/admission", "vance-gift-shop/admission"])
        #expect(claims.allSatisfy { $0.kind == .admission })

        let after = await vance.recall(topic: TopicID(rawValue: "whereabouts"))
        #expect(after.map(\.id.rawValue) == ["vance-whereabouts/admission"])
        #expect(await vance.isDisclosed(MemoryID(rawValue: "vance-whereabouts")))
    }

    @Test func coverAndAdmissionNeverTogether() async throws {
        let c = try F.halley()
        let questions = ["Where were you after the toast, and were you in the gift shop?",
                         "Tell me about the master key and the archive", "Were you on the stairs? Your coat?"]
        for suspect in c.suspects {
            let mind = SuspectMind(suspect: suspect, caseFile: c)
            for proof in [F.ev("till-log"), F.ev("key-log"), F.ev("coat-ticket"),
                          F.cl("park-keys/admission"), F.cl("park-stairs/truth")] {
                for q in questions {
                    let memories = await mind.recall(matching: q).map(\.memory)
                    #expect(Set(memories).count == memories.count)
                }
                for topic in c.topics {
                    let memories = await mind.recall(topic: topic.id).map(\.memory)
                    #expect(Set(memories).count == memories.count)
                }
                _ = await mind.present(proof)
            }
        }
    }

    @Test func recallIsDeterministic() async throws {
        let (bell, _) = try mind("bell")
        let q = "Where were you, and did you use the stairs?"
        let first = await bell.recall(matching: q)
        let second = await bell.recall(matching: q)
        #expect(first == second)
        #expect(!first.isEmpty)
    }

    @Test func recallMatchingCapsAtThree() async throws {
        let (park, _) = try mind("park")
        let claims = await park.recall(matching: "Where were you at the toast, the gift shop, the stairs, the archive, the key and the sale?")
        #expect(claims.count == SuspectMind.maxClaimsPerRecall)
    }

    @Test func unmatchedQuestionRecallsNothing() async throws {
        let (park, _) = try mind("park")
        #expect(await park.recall(matching: "Lovely weather tonight").isEmpty)
        #expect(await park.recall(matching: "Did you pick up a camera from the coat check?").isEmpty)
    }

    @Test func irrelevantProofHasNoEffect() async throws {
        let (park, _) = try mind("park")
        #expect(await park.present(F.ev("till-log")) == .noEffect)
        #expect(await park.present(F.cl("vance-toast/truth")) == .noEffect)
        // The key log names only T.P., so it does not move Vance.
        let (vance, _) = try mind("vance")
        #expect(await vance.present(F.ev("key-log")) == .noEffect)
        #expect(await vance.recall(topic: TopicID(rawValue: "keys")).first?.kind == .cover)
    }

    @Test func repeatPresentationHasNoEffect() async throws {
        let (park, _) = try mind("park")
        guard case .broke = await park.present(F.ev("key-log")) else { Issue.record("expected broke"); return }
        #expect(await park.present(F.ev("key-log")) == .noEffect)
    }

    @Test func withholdChainThroughAnotherSuspectsClaim() async throws {
        let (vance, _) = try mind("vance")
        #expect(await vance.recall(topic: TopicID(rawValue: "archive")).first?.kind == .deflection)
        let result = await vance.present(F.cl("park-keys/admission"))
        guard case .broke(let claims) = result else { Issue.record("expected broke"); return }
        #expect(claims.map(\.id.rawValue) == ["vance-keys/admission", "vance-archive/admission"])
    }

    @Test func turnBookkeeping() async throws {
        let (vance, _) = try mind("vance")
        await vance.beginTurn()
        _ = await vance.recall(matching: "Where were you after the toast?")
        _ = await vance.recall(matching: "Where were you after the toast?")
        let ids = await vance.endTurn()
        #expect(ids.map(\.rawValue) == ["vance-whereabouts/cover", "vance-toast/truth"])
        #expect(await vance.endTurn() == [])

        await vance.beginTurn()
        _ = await vance.present(F.ev("till-log"))
        #expect(await vance.endTurn().map(\.rawValue) == ["vance-whereabouts/admission", "vance-gift-shop/admission"])

        await vance.beginTurn()
        _ = await vance.recall(matching: "nothing relevant")
        #expect(await vance.endTurn() == [])
    }

    @Test func beginTurnClearsUnendedTurn() async throws {
        let (vance, _) = try mind("vance")
        await vance.beginTurn()
        _ = await vance.recall(matching: "the toast")
        await vance.beginTurn()
        #expect(await vance.endTurn() == [])
    }

    @Test func saidSoFarIsCurrentStateOldestFirst() async throws {
        let (vance, _) = try mind("vance")
        #expect(await vance.saidSoFar().isEmpty)
        _ = await vance.recall(topic: TopicID(rawValue: "toast"))
        _ = await vance.recall(topic: TopicID(rawValue: "whereabouts"))
        _ = await vance.recall(topic: TopicID(rawValue: "toast"))
        #expect(await vance.saidSoFar().map(\.id.rawValue) == ["vance-toast/truth", "vance-whereabouts/cover"])
        _ = await vance.present(F.ev("till-log"))
        #expect(await vance.saidSoFar().map(\.id.rawValue)
                == ["vance-toast/truth", "vance-whereabouts/admission", "vance-gift-shop/admission"])
    }

    @Test func allowedTermsGrowWithServedClaims() async throws {
        let (park, _) = try mind("park")
        let initial = await park.allowedTerms()
        // Public setting and own name.
        #expect(initial.contains("8:30"))
        #expect(initial.contains("9:15"))
        #expect(initial.contains("dome room"))
        #expect(initial.contains("theo"))
        #expect(initial.contains("park"))
        #expect(!initial.contains("8:55"))
        #expect(!initial.contains("bell"))
        #expect(!initial.contains("east stairs"))

        _ = await park.recall(topic: TopicID(rawValue: "stairs"))
        let after = await park.allowedTerms()
        #expect(after.contains("8:55"))
        #expect(after.contains("bell"))
        #expect(after.contains("east stairs"))
        #expect(!after.contains("8:35"))
    }

    @Test func allowedTermsIncludePresentedEvidence() async throws {
        let (park, _) = try mind("park")
        _ = await park.present(F.ev("coat-ticket"))
        let terms = await park.allowedTerms()
        #expect(terms.contains("coat-check ticket"))
        #expect(terms.contains("8:48"))
        #expect(terms.contains("marcus"))
    }

    @Test func allowedTermsAfterAdmission() async throws {
        let (park, _) = try mind("park")
        _ = await park.present(F.ev("key-log"))
        let terms = await park.allowedTerms()
        #expect(terms.contains("8:35"))
        #expect(terms.contains("9:05"))
        #expect(terms.contains("vance"))
        #expect(terms.contains("key cabinet log"))
    }

    @Test func clockTimeExtraction() {
        #expect(CaseVocabulary.clockTimes(in: "At 08:30 and 9.15, then 10 pm and 7 o'clock.")
                == ["8:30", "9:15", "10 pm", "7 o'clock"])
        #expect(CaseVocabulary.clockTimes(in: "From 7 to 10 P.M.") == ["10 pm"])
        #expect(CaseVocabulary.clockTimes(in: "No times here, just 41.").isEmpty)
    }

    @Test func entityTerms() throws {
        let terms = CaseVocabulary.entityTerms(in: try F.halley())
        #expect(terms.isSuperset(of: ["dr. imogen vance", "imogen", "vance", "theo", "park", "marcus", "bell",
                                      "gift shop till log", "dome room", "archive", "east stairs"]))
        #expect(!terms.contains("dr"))
    }
}
