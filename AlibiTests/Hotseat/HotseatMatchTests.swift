import Foundation
import Testing
@testable import Alibi

struct HotseatMatchTests {
    @Test func turnsStartBehindTheCurtainWithDetectiveOne() {
        let match = HotseatMatch(style: .turns)
        #expect(match.awaitingHandoff)
        #expect(match.active == .one)
        #expect(!match.canAct(.one))
        var started = match
        started.beginTurn()
        #expect(started.canAct(.one))
        #expect(!started.canAct(.two))
    }

    @Test func simultaneousLetsBothAct() {
        let match = HotseatMatch(style: .simultaneous)
        #expect(!match.awaitingHandoff)
        #expect(match.canAct(.one))
        #expect(match.canAct(.two))
    }

    @Test func movesSpendTheTurnAndPassingHandsOver() {
        var match = HotseatMatch(style: .turns, movesPerTurn: 2)
        match.beginTurn()
        match.recordMoves(1, by: .one)
        #expect(match.movesLeftThisTurn == 1)
        #expect(!match.turnSpent)
        match.recordMoves(1, by: .one)
        #expect(match.turnSpent)
        match.endTurn()
        #expect(match.active == .two)
        #expect(match.awaitingHandoff)
        #expect(match.turnNumber == 2)
        #expect(match.movesLeftThisTurn == 2)
        #expect(match.totalMoves[.one] == 2)
    }

    @Test func extraMovesAreBorrowedFromTheNextTurn() {
        var match = HotseatMatch(style: .turns, movesPerTurn: 2)
        match.beginTurn()
        match.recordMoves(3, by: .one)
        match.endTurn()
        match.beginTurn()
        match.endTurn()
        #expect(match.active == .one)
        #expect(match.movesLeftThisTurn == 1)
    }

    @Test func movesByTheInactiveDetectiveDoNotSpendTheTurn() {
        var match = HotseatMatch(style: .turns)
        match.beginTurn()
        match.recordMoves(1, by: .two)
        #expect(match.movesLeftThisTurn == match.movesPerTurn)
        #expect(match.totalMoves[.two] == 1)
    }

    @Test func firstSolvedAccusationWins() {
        var match = HotseatMatch(style: .simultaneous)
        let standing = match.recordAccusation(.solved, by: .two)
        #expect(standing == .won(.two))
        #expect(match.isOver)
        #expect(match.winner == .two)
        #expect(!match.canAct(.one))
        // Later accusations change nothing.
        #expect(match.recordAccusation(.solved, by: .one) == .won(.two))
    }

    @Test func aMissPutsTheDetectiveOutAndTheRivalPlaysOn() {
        var match = HotseatMatch(style: .turns)
        match.beginTurn()
        match.recordAccusation(.wrongCulprit, by: .one)
        #expect(!match.isOver)
        #expect(match.isOut(.one))
        #expect(match.active == .two)
        #expect(match.awaitingHandoff)
        match.beginTurn()
        #expect(match.isPlayingAlone)
        match.recordMoves(5, by: .two)
        #expect(!match.turnSpent)
        match.endTurn()
        #expect(match.active == .two)
        #expect(!match.awaitingHandoff)
        match.recordAccusation(.solved, by: .two)
        #expect(match.winner == .two)
    }

    @Test func bothMissingPicksTheBetterCaseOrADraw() {
        var better = HotseatMatch(style: .simultaneous)
        better.recordAccusation(.wrongCulprit, by: .one)
        better.recordAccusation(.rightCulpritWeakCase, by: .two)
        #expect(better.standing == .won(.two))

        var draw = HotseatMatch(style: .simultaneous)
        draw.recordAccusation(.wrongCulprit, by: .one)
        draw.recordAccusation(.wrongCulprit, by: .two)
        #expect(draw.standing == .draw)
        #expect(draw.winner == nil)
    }

    @Test func foldingToTurnsRaisesTheCurtain() {
        var match = HotseatMatch(style: .simultaneous)
        match.setStyle(.turns)
        #expect(match.awaitingHandoff)
        match.setStyle(.simultaneous)
        #expect(!match.awaitingHandoff)
        #expect(match.canAct(.two))
    }

    @Test func foldingAfterAMissHandsTheTurnToTheOneStillIn() {
        var match = HotseatMatch(style: .simultaneous)
        match.recordAccusation(.wrongCulprit, by: .one)
        match.setStyle(.turns)
        #expect(match.active == .two)
    }

    @Test func movesPerTurnIsAtLeastOne() {
        #expect(HotseatMatch(style: .turns, movesPerTurn: 0).movesPerTurn == 1)
    }

    @Test func featureFlagDefaultsOnAndHonoursNo() throws {
        let defaults = try #require(UserDefaults(suiteName: "hotseat-flag-\(UUID().uuidString)"))
        #expect(HotseatFeature.isEnabled(in: defaults))
        defaults.set("NO", forKey: HotseatFeature.flagKey)
        #expect(!HotseatFeature.isEnabled(in: defaults))
        defaults.set(true, forKey: HotseatFeature.flagKey)
        #expect(HotseatFeature.isEnabled(in: defaults))
    }
}
