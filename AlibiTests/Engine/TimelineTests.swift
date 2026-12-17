// AlibiTests/Engine/TimelineTests.swift
// SF3: spans and conflicts from the notebook only, marks, and the truth after the verdict.
import Foundation
import Testing
@testable import Alibi

@Suite struct TimelineTests {
    typealias M = MiniCase
    typealias F = EngineFixtures

    func statement(_ suspect: SuspectID, _ claims: [String]) -> NotebookEntry {
        NotebookEntry(id: UUID(), content: .statement(Statement(id: UUID(), suspect: suspect, text: "x", claims: claims.map(M.claim))))
    }

    func item(_ id: String) -> NotebookEntry { NotebookEntry(id: UUID(), content: .evidence(EvidenceID(rawValue: id))) }

    @Test func anEmptyNotebookShowsNothing() throws {
        for c in [M.make(), try F.halley()] {
            #expect(Timeline.spans(notebook: [], caseFile: c).isEmpty)
            #expect(Timeline.conflicts(in: [], caseFile: c).isEmpty)
            #expect(Timeline.marks(in: []).isEmpty)
        }
    }

    @Test func claimsPlaceByTheirStateAndItemsByTheirRecord() {
        let c = M.make()
        let cover = statement(M.bo, ["bo-where/cover"])
        let admission = statement(M.bo, ["bo-where/admission"])
        let ticket = item("ticket")
        let spans = Timeline.spans(notebook: [cover, admission, ticket, item("vase"), item("note")], caseFile: c)
        #expect(spans.map(\.place) == [M.at(M.bo, "study", 0, 30), M.at(M.bo, "hall", 10), M.at(M.bo, "hall", 12)])
        #expect(spans.map(\.source) == [cover.id, admission.id, ticket.id])
        #expect(spans.map(\.isClaim) == [true, true, false])
        // A deflection has no places here; a contradiction entry adds nothing.
        let contradiction = NotebookEntry(id: UUID(), content: .contradiction(a: cover.id, b: ticket.id, explanation: "x"))
        #expect(Timeline.spans(notebook: [statement(M.ada, ["ada-secret/deflection"]), contradiction], caseFile: c).isEmpty)
    }

    @Test func oneConflictPerPairOfEntriesAtTheFirstClash() {
        let c = M.make()
        let cover = statement(M.bo, ["bo-where/cover"])
        let sighting = statement(M.ada, ["ada-where/truth"])
        let ticket = item("ticket")
        let spans = Timeline.spans(notebook: [cover, sighting, ticket], caseFile: c)
        let conflicts = Timeline.conflicts(in: spans, caseFile: c)
        #expect(conflicts.count == 2)
        let first = conflicts[0]
        #expect(first.a == cover.id && first.b == sighting.id)
        #expect(first.who == M.bo && first.minute == 10 && first.rooms == ["study", "hall"])
        #expect(first.explanation == "Bo Finch cannot be in the study and the hall at 7:10.")
        #expect(first.finding == ContradictionFinding(relation: .contradict, explanation: first.explanation, isAuthored: true))
        #expect(conflicts[1].b == ticket.id && conflicts[1].minute == 12)
        // The sighting and the ticket agree with each other: no conflict between them.
        #expect(!conflicts.contains { Set([$0.a, $0.b]) == Set([sighting.id, ticket.id]) })
        // Two marks: different minutes.
        #expect(Timeline.marks(in: conflicts).count == 2)
    }

    @Test func oneStoryToldTwiceIsOneMark() {
        let c = M.make()
        let first = statement(M.bo, ["bo-where/cover"])
        let again = statement(M.bo, ["bo-where/cover"])
        let sighting = statement(M.ada, ["ada-where/truth"])
        let conflicts = Timeline.conflicts(in: Timeline.spans(notebook: [first, again, sighting], caseFile: c), caseFile: c)
        #expect(conflicts.count == 2, "each telling conflicts with the sighting")
        let marks = Timeline.marks(in: conflicts)
        #expect(marks.count == 1)
        #expect(marks[0].conflicts.count == 2 && marks[0].rooms == ["study", "hall"] && marks[0].minute == 10)
    }

    @Test func adjacentMinutesInTwoRoomsAreNoConflict() {
        var c = M.make()
        c.evidence[3].isDecoy = false
        c.evidence[3].whereabouts = [M.at(M.bo, "study", 11)]
        let conflicts = Timeline.conflicts(in: Timeline.spans(notebook: [statement(M.ada, ["ada-where/truth"]), item("vase")],
                                                              caseFile: c), caseFile: c)
        #expect(conflicts.isEmpty, "10 in the hall then 11 in the study is travel, not a clash")
    }

    @Test func halleyFreeMarksAreTheTwoTheRowAsksFor() throws {
        let c = try F.halley()
        let marks = CaseValidator.freeMarks(c)
        #expect(Set(marks.map(\.who.rawValue)) == ["bell", "vance"])
        let bell = try #require(marks.first { $0.who.rawValue == "bell" })
        #expect(bell.minute == 115 && bell.rooms == ["reception", "eastStairs"])
        #expect(bell.conflicts.first?.explanation == "Marcus Bell cannot be in the reception and the east stairs at 8:55."
                || bell.conflicts.first?.explanation == "Marcus Bell cannot be in the east stairs and the reception at 8:55.")
        let vance = try #require(marks.first { $0.who.rawValue == "vance" })
        #expect(vance.minute == 125 && vance.conflicts.count == 2, "both gift-shop stories against Bell's sighting")
    }

    @Test func truthComesOnlyAfterTheVerdict() throws {
        let c = try F.halley()
        var state = GameState(caseFile: c)
        #expect(Timeline.truth(caseFile: c, state: state).isEmpty)
        state.close(with: Verdict(rules: RulesResult(outcome: .solved, satisfied: []), motive: .partial, means: .partial,
                                  opportunity: .partial, summary: "", irrelevantItems: [], solutionNarrative: "", origin: .scripted))
        let truth = Timeline.truth(caseFile: c, state: state)
        #expect(truth == Timeline.truth(caseFile: c))
        #expect(truth.contains(Whereabouts(who: SuspectID(rawValue: "vance"), room: "archive", from: 103, to: 110)))
        #expect(zip(truth, truth.dropFirst()).allSatisfy { a, b in
            a.from < b.from || (a.from == b.from && a.who.rawValue <= b.who.rawValue)
        })
        #expect(Set(truth).count == truth.count)
    }

    @Test func clockAndRoomWords() {
        let c = M.make()   // clock starts at 7 pm
        #expect(Timeline.clock(0, caseFile: c) == "7:00")
        #expect(Timeline.clock(115, caseFile: c) == "8:55")
        #expect(Timeline.clock(300, caseFile: c) == "12:00")
        #expect(Timeline.roomName("giftShop") == "gift shop")
        #expect(Timeline.roomName("strongroomCorridor") == "strongroom corridor")
        #expect(Timeline.roomName("hall") == "hall")
    }
}
