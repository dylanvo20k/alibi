import Foundation
import Testing
@testable import Alibi

@MainActor
struct HotseatControllerTests {
    static let caseID = "halley-lens"

    private func makeStore() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                  repository: CaseRepository(), revealBeatDuration: .zero)
    }

    private func controller() -> HotseatController {
        HotseatController(makeStore: { [self] in makeStore() })
    }

    @Test func beginGivesEachDetectiveTheirOwnStore() throws {
        let hotseat = controller()
        try hotseat.begin(caseID: Self.caseID, style: .simultaneous)
        let one = try #require(hotseat.store(.one)), two = try #require(hotseat.store(.two))
        #expect(one !== two)
        #expect(one.phase == .briefing && two.phase == .briefing)
        #expect(one.sceneLayout != nil && two.sceneLayout != nil)
        #expect(hotseat.blueprint != nil)
    }

    @Test func answeredQuestionsCountForTheirDetectiveOnly() async throws {
        let hotseat = controller()
        try hotseat.begin(caseID: Self.caseID, style: .turns)
        hotseat.beginTurn()
        let one = try #require(hotseat.store(.one))
        one.beginInvestigation()
        one.select(SuspectID(rawValue: "vance"))
        one.draft = "Where were you after the toast?"
        one.send()
        await one.activeTurn?.value
        hotseat.reconcile()
        #expect(hotseat.match?.totalMoves[.one] == 1)
        #expect(hotseat.match?.totalMoves[.two] == 0)
        #expect(hotseat.match?.movesLeftThisTurn == HotseatMatch.defaultMovesPerTurn - 1)
        // The rival's budget is untouched.
        let two = try #require(hotseat.store(.two))
        #expect(two.questionsLeft(for: SuspectID(rawValue: "vance")) == two.questionsPerSuspect)
    }

    @Test func aSolvedCaseWinsTheMatch() async throws {
        let one = makeStore(), two = makeStore()
        try await ShellAutoplay.run(one, through: .verdict)
        try two.startCase(id: Self.caseID)
        let hotseat = controller()
        hotseat.install(one, two, caseID: Self.caseID, style: .simultaneous)
        hotseat.reconcile()
        #expect(hotseat.match?.winner == .one)
        #expect(hotseat.viewing == .one)
    }

    @Test func restartingFromADetectivesMenuEndsTheMatch() throws {
        let hotseat = controller()
        try hotseat.begin(caseID: Self.caseID, style: .simultaneous)
        hotseat.store(.two)?.restart()
        hotseat.reconcile()
        #expect(!hotseat.isActive)
        #expect(hotseat.store(.one) == nil)
    }

    @Test func endTurnClosesTheAccusationAndHandsOver() throws {
        let hotseat = controller()
        try hotseat.begin(caseID: Self.caseID, style: .turns)
        hotseat.beginTurn()
        let one = try #require(hotseat.store(.one))
        one.beginInvestigation()
        one.accusationOpen = true
        hotseat.endTurn()
        #expect(!one.accusationOpen)
        #expect(hotseat.match?.active == .two)
        #expect(hotseat.match?.awaitingHandoff == true)
    }
}
