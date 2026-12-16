// AlibiTests/TentPolicyTests.swift
// The interrogation-table mode: when the hinge counts as a tent or laptop pose, when the table shows,
// how the cards are dealt and what the caption under the suspect says.
import Foundation
import Testing
@testable import Alibi

@Suite("Tent mode")
struct TentPolicyTests {
    private let vance = SuspectID(rawValue: "vance")
    private let park = SuspectID(rawValue: "park")

    private func half(_ degrees: Double) -> HingeReading { HingeReading(status: .partiallyOpen, degrees: degrees) }

    // MARK: Pose

    @Test func noHingeIsNeverATable() {
        #expect(!TentPolicy.isTablePose(nil, wasTable: false))
        #expect(!TentPolicy.isTablePose(nil, wasTable: true))
    }

    @Test func closedAndFlatAreNotTables() {
        #expect(!TentPolicy.isTablePose(HingeReading(status: .closed, degrees: 90), wasTable: false))
        #expect(!TentPolicy.isTablePose(HingeReading(status: .fullyOpen, degrees: 90), wasTable: true))
    }

    @Test(arguments: [45.0, 90, 110, 150])
    func partiallyOpenInsideTheBandIsATable(degrees: Double) {
        #expect(TentPolicy.isTablePose(half(degrees), wasTable: false))
    }

    @Test(arguments: [5.0, 30, 160, 175])
    func nearlyClosedOrNearlyFlatDoesNotEnter(degrees: Double) {
        #expect(!TentPolicy.isTablePose(half(degrees), wasTable: false))
    }

    @Test func hysteresisHoldsTheTableNearTheEdges() {
        // 30 and 160 would not enter, but they do not leave either.
        #expect(TentPolicy.isTablePose(half(30), wasTable: true))
        #expect(TentPolicy.isTablePose(half(160), wasTable: true))
        // Beyond the exit band it leaves.
        #expect(!TentPolicy.isTablePose(half(20), wasTable: true))
        #expect(!TentPolicy.isTablePose(half(170), wasTable: true))
    }

    @Test func aSweepDoesNotFlicker() {
        var table = false
        var changes = 0
        let sweep: [Double] = [10, 20, 34, 36, 33, 30, 28, 31, 26, 24, 23, 26, 30]
        for degrees in sweep {
            let next = TentPolicy.isTablePose(half(degrees), wasTable: table)
            if next != table { changes += 1 }
            table = next
        }
        // Enters once at 36, holds while wobbling above 25, leaves once at 24.
        #expect(changes == 2)
        #expect(!table)
    }

    // MARK: Showing the table

    @Test func showsOnlyWhenEverythingAgrees() {
        #expect(TentPolicy.showsTable(enabled: true, tablePose: true, isRegularWidth: true, isInvestigating: true))
        #expect(!TentPolicy.showsTable(enabled: false, tablePose: true, isRegularWidth: true, isInvestigating: true))
        #expect(!TentPolicy.showsTable(enabled: true, tablePose: false, isRegularWidth: true, isInvestigating: true))
        #expect(!TentPolicy.showsTable(enabled: true, tablePose: true, isRegularWidth: false, isInvestigating: true))
        #expect(!TentPolicy.showsTable(enabled: true, tablePose: true, isRegularWidth: true, isInvestigating: false))
    }

    // MARK: Dealing the cards

    private func evidence(_ id: String) -> NotebookEntry {
        NotebookEntry(id: UUID(), content: .evidence(EvidenceID(rawValue: id)))
    }

    private func said(_ who: SuspectID, _ text: String) -> NotebookEntry {
        NotebookEntry(id: UUID(), content: .statement(Statement(id: UUID(), suspect: who, text: text, claims: [])))
    }

    @Test func dealPutsEvidenceThenTheirWordsThenOthers() {
        let parkLine = said(park, "I was at the desk.")
        let till = evidence("till-log")
        let note = NotebookEntry(id: UUID(), content: .contradiction(a: UUID(), b: UUID(), explanation: "Both."))
        let vanceLine = said(vance, "I was in the archive.")
        let keys = evidence("key-log")
        let hand = TableHand.deal([parkLine, till, note, vanceLine, keys], facing: vance)
        #expect(hand.map(\.id) == [till.id, keys.id, vanceLine.id, parkLine.id, note.id])
    }

    @Test func dealKeepsNotebookOrderWithinARank() {
        let a = said(park, "a"), b = said(vance, "b"), c = said(park, "c")
        #expect(TableHand.deal([a, b, c], facing: nil).map(\.id) == [a.id, b.id, c.id])
        #expect(TableHand.deal([], facing: vance).isEmpty)
    }

    // MARK: Caption

    private func message(_ author: ChatMessage.Author, _ text: String) -> ChatMessage {
        ChatMessage(id: UUID(), author: author, text: text, reply: nil, presented: nil)
    }

    @Test func captionIsEmptyWithNobodySeated() {
        #expect(TableCaption.line(facing: nil, transcript: [], answering: nil, streamingText: nil) == .empty)
    }

    @Test func captionInvitesTheFirstQuestion() {
        let transcript = [message(.player, "Hello?")]
        #expect(TableCaption.line(facing: vance, transcript: transcript, answering: nil, streamingText: nil) == .prompt)
    }

    @Test func captionShowsTheLastReplyNotThePlayer() {
        let transcript = [message(.suspect(vance), "First."), message(.suspect(vance), "Second."),
                          message(.player, "Really?")]
        #expect(TableCaption.line(facing: vance, transcript: transcript, answering: nil, streamingText: nil)
                == .speech("Second.", live: false))
    }

    @Test func captionThinksThenStreams() {
        let transcript = [message(.suspect(vance), "Old line.")]
        #expect(TableCaption.line(facing: vance, transcript: transcript, answering: vance, streamingText: nil) == .thinking)
        #expect(TableCaption.line(facing: vance, transcript: transcript, answering: vance, streamingText: "") == .thinking)
        #expect(TableCaption.line(facing: vance, transcript: transcript, answering: vance, streamingText: "I was")
                == .speech("I was", live: true))
    }

    @Test func captionIgnoresSomeoneElseAnswering() {
        let transcript = [message(.suspect(vance), "Mine.")]
        #expect(TableCaption.line(facing: vance, transcript: transcript, answering: park, streamingText: "Theirs")
                == .speech("Mine.", live: false))
    }
}
