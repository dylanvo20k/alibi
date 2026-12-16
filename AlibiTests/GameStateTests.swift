import Foundation
import Testing
@testable import Alibi

@Suite struct GameStateTests {
    typealias F = EngineFixtures
    let vance = SuspectID(rawValue: "vance")
    let park = SuspectID(rawValue: "park")

    func fresh() throws -> GameState { GameState(caseFile: try F.halley()) }

    func verdict(_ outcome: Outcome = .solved) -> Verdict {
        Verdict(rules: RulesResult(outcome: outcome, satisfied: []), motive: .established, means: .partial,
                opportunity: .unsupported, summary: "s", irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }

    @Test func initialState() throws {
        let s = try fresh()
        #expect(s.notebook.count == 5)
        #expect(s.notebook.map(\.content) == ["display-case", "till-log", "key-log", "coat-ticket", "sale-memo"]
            .map { NotebookEntry.Content.evidence(EvidenceID(rawValue: $0)) })
        #expect(s.questionsLeft == [vance: 10, park: 10, SuspectID(rawValue: "bell"): 10])
        #expect(s.transcripts.values.allSatisfy { $0.isEmpty })
        #expect(s.transcripts.count == 3)
        #expect(s.verdict == nil)
        #expect(s.canAsk(vance))
        #expect(!s.canAsk(SuspectID(rawValue: "nobody")))
    }

    @Test func shippedCaseStartsWithEmptyNotebookAndCollects() throws {
        var s = GameState(caseFile: try F.shippedHalley())
        let till = EvidenceID(rawValue: "till-log")
        #expect(s.notebook.isEmpty)
        #expect(!s.hasCollected(till))
        let collected = s.collect(till)
        let entry = try #require(collected)
        #expect(entry.content == .evidence(till))
        #expect(s.hasCollected(till))
        let again = s.collect(till)
        #expect(again == nil)
        #expect(s.notebook.count == 1)
        let round = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(s))
        #expect(round.hasCollected(till))
    }

    @Test func onlyStartingEvidenceInNotebook() throws {
        var c = try F.halley()
        c.evidence[0].availableAtStart = false
        #expect(GameState(caseFile: c).notebook.count == 4)
    }

    @Test func recordQuestionAndReply() throws {
        var s = try fresh()
        let id = s.recordPlayerMove(.question("Where were you?"), to: vance)
        #expect(s.transcripts[vance]?.last?.id == id)
        #expect(s.transcripts[vance]?.last?.author == .player)
        #expect(s.questionsLeft[vance] == 10)
        s.recordReply(F.reply("I was in the shop.", claims: ["vance-whereabouts/cover"]), from: vance)
        #expect(s.questionsLeft[vance] == 9)
        #expect(s.transcripts[vance]?.count == 2)
        #expect(s.transcripts[vance]?.last?.author == .suspect(vance))
        #expect(s.transcripts[vance]?.last?.reply?.claims == [F.cid("vance-whereabouts/cover")])
        #expect(s.questionsLeft[park] == 10)
    }

    @Test func refundedReplyDoesNotDecrement() throws {
        var s = try fresh()
        _ = s.recordPlayerMove(.question("?"), to: vance)
        s.recordReply(F.reply(counts: false), from: vance)
        #expect(s.questionsLeft[vance] == 10)
    }

    @Test func presentMoveText() throws {
        var s = try fresh()
        _ = s.recordPlayerMove(.present(F.ev("till-log"), title: "Gift shop till log", comment: nil), to: vance)
        _ = s.recordPlayerMove(.present(F.ev("till-log"), title: "Gift shop till log", comment: "  "), to: vance)
        _ = s.recordPlayerMove(.present(F.ev("till-log"), title: "Gift shop till log", comment: "Explain this."), to: vance)
        let texts = s.transcripts[vance]!.map(\.text)
        #expect(texts == ["Gift shop till log", "Gift shop till log", "Explain this."])
        #expect(s.transcripts[vance]!.allSatisfy { $0.presented == F.ev("till-log") })
    }

    @Test func questionCap() throws {
        var s = try fresh()
        for _ in 0..<10 {
            #expect(s.canAsk(vance))
            _ = s.recordPlayerMove(.question("q"), to: vance)
            s.recordReply(F.reply(), from: vance)
        }
        #expect(!s.canAsk(vance))
        #expect(s.questionsLeft[vance] == 0)
        s.recordReply(F.reply(), from: vance)
        #expect(s.questionsLeft[vance] == 0)
        #expect(s.canAsk(park))
    }

    @Test func closeStopsAsking() throws {
        var s = try fresh()
        s.close(with: verdict())
        #expect(s.verdict?.rules.outcome == .solved)
        #expect(!s.canAsk(vance))
    }

    @Test func pinRules() throws {
        var s = try fresh()
        let question = s.recordPlayerMove(.question("q"), to: park)
        s.recordReply(F.reply("Shop was dark.", claims: ["park-gift-shop/truth"]), from: park)
        s.recordReply(F.reply("No.", pinnable: false), from: park)
        let messages = s.transcripts[park]!
        let pinnableID = messages[1].id, unpinnableID = messages[2].id

        #expect(s.pin(messageID: question) == nil)          // player message
        #expect(s.pin(messageID: unpinnableID) == nil)      // not pinnable
        #expect(s.pin(messageID: UUID()) == nil)            // unknown

        let pinnedEntry = s.pin(messageID: pinnableID)
        let entry = try #require(pinnedEntry)
        guard case .statement(let statement) = entry.content else { Issue.record("expected statement"); return }
        #expect(statement.id == pinnableID)
        #expect(statement.suspect == park)
        #expect(statement.text == "Shop was dark.")
        #expect(statement.claims == [F.cid("park-gift-shop/truth")])
        #expect(s.notebook.last == entry)
        #expect(s.pin(messageID: pinnableID) == nil)        // already pinned
        #expect(s.notebook.count == 6)
    }

    func pinned(_ s: inout GameState, _ suspect: SuspectID, _ claims: [String]) -> NotebookEntry {
        _ = s.recordPlayerMove(.question("q"), to: suspect)
        s.recordReply(F.reply(claims: claims), from: suspect)
        return s.pin(messageID: s.transcripts[suspect]!.last!.id)!
    }

    @Test func contradictionsAndProofExpansion() throws {
        var s = try fresh()
        let a = pinned(&s, vance, ["vance-whereabouts/cover", "vance-toast/truth"])
        let b = pinned(&s, park, ["park-gift-shop/truth"])
        let finding = ContradictionFinding(relation: .contradict, explanation: "Shop was dark.", isAuthored: true)

        s.addContradiction(ContradictionFinding(relation: .consistent, explanation: "x", isAuthored: false), a: a.id, b: b.id)
        s.addContradiction(finding, a: a.id, b: a.id)
        #expect(s.notebook.count == 7)

        s.addContradiction(finding, a: a.id, b: b.id)
        s.addContradiction(finding, a: b.id, b: a.id)
        #expect(s.notebook.count == 8)
        let note = s.notebook.last!
        #expect(note.content == .contradiction(a: a.id, b: b.id, explanation: "Shop was dark."))

        #expect(s.proof(for: note) == [F.cl("vance-whereabouts/cover"), F.cl("vance-toast/truth"), F.cl("park-gift-shop/truth")])
        #expect(s.proof(for: a) == [F.cl("vance-whereabouts/cover"), F.cl("vance-toast/truth")])
        #expect(s.proof(for: s.notebook[1]) == [F.ev("till-log")])
    }

    @Test func contradictionAcceptsStatementIDs() throws {
        var s = try fresh()
        let a = pinned(&s, vance, ["vance-keys/cover"])
        let b = pinned(&s, park, ["park-keys/admission"])
        guard case .statement(let sa) = a.content, case .statement(let sb) = b.content else { return }
        s.addContradiction(ContradictionFinding(relation: .contradict, explanation: "e", isAuthored: true), a: sa.id, b: sb.id)
        #expect(s.proof(for: s.notebook.last!) == [F.cl("vance-keys/cover"), F.cl("park-keys/admission")])
    }

    @Test func codableRoundTrip() throws {
        var s = try fresh()
        _ = pinned(&s, park, ["park-stairs/truth"])
        s.close(with: verdict(.rightCulpritWeakCase))
        let data = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(GameState.self, from: data)
        #expect(decoded.notebook == s.notebook)
        #expect(decoded.transcripts == s.transcripts)
        #expect(decoded.questionsLeft == s.questionsLeft)
        #expect(decoded.verdict == s.verdict)
    }
}
