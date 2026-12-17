// AlibiTests/Engine/GameStateModifierTests.swift
// Replay modifiers on the question caps and hints, questions used, and reopening after a wrong culprit.
import Foundation
import Testing
@testable import Alibi

@Suite struct GameStateModifierTests {
    typealias M = MiniCase

    func verdict(_ outcome: Outcome) -> Verdict {
        Verdict(rules: RulesResult(outcome: outcome, satisfied: []), motive: .partial, means: .partial,
                opportunity: .partial, summary: "", irrelevantItems: [], solutionNarrative: "", origin: .scripted)
    }

    @Test func shortLeashTakesThreeQuestionsButNeverTheLast() {
        let c = M.make(questions: 6)
        let state = GameState(caseFile: c, modifiers: .shortLeash)
        #expect(state.questionCap == 3)
        #expect(state.questionsLeft.values.allSatisfy { $0 == 3 })
        #expect(GameState(caseFile: M.make(questions: 2), modifiers: .shortLeash).questionCap == 1)
        #expect(GameState(caseFile: c, modifiers: [.noTell, .oneShot]).questionCap == 6)
        #expect(GameState(caseFile: c).modifiers == [])
    }

    @Test func questionsUsedCountsFromTheModifiedCap() {
        var state = GameState(caseFile: M.make(questions: 6), modifiers: .shortLeash)
        let reply = SuspectReply(text: "x", claims: [], brokeMemories: [], origin: .scripted,
                                 countsAgainstLimit: true, isPinnable: false)
        state.recordReply(reply, from: M.bo)
        state.recordReply(reply, from: M.bo)
        var refunded = reply
        refunded.countsAgainstLimit = false
        state.recordReply(refunded, from: M.ada)
        #expect(state.questionsUsed(by: M.bo) == 2)
        #expect(state.questionsUsed(by: M.ada) == 0)
        #expect(state.questionsUsed(by: SuspectID(rawValue: "nobody")) == 0)
        #expect(state.questionsUsed == 2)
    }

    @Test func aloneTakesNoHints() {
        var alone = GameState(caseFile: M.make(), modifiers: .alone)
        let refused = alone.takeHint(.nudge)
        #expect(refused == nil)
        #expect(alone.hints.used == 0)
        var helped = GameState(caseFile: M.make())
        let taken = helped.takeHint(.nudge)
        #expect(taken == 1)
    }

    @Test func reopenOnlyAfterAWrongCulprit() {
        var state = GameState(caseFile: M.make())
        var reopened = state.reopen()
        #expect(!reopened, "nothing to reopen without a verdict")
        state.close(with: verdict(.solved))
        reopened = state.reopen()
        #expect(!state.canReopen && !reopened)
        #expect(state.verdict != nil)

        var weak = GameState(caseFile: M.make())
        weak.close(with: verdict(.rightCulpritWeakCase))
        reopened = weak.reopen()
        #expect(!reopened)

        var wrong = GameState(caseFile: M.make())
        _ = wrong.collect(EvidenceID(rawValue: "note"))
        wrong.close(with: verdict(.wrongCulprit))
        let hint = wrong.takeHint(.nudge)
        #expect(hint == nil)
        #expect(wrong.canReopen)
        reopened = wrong.reopen()
        #expect(reopened)
        #expect(wrong.verdict == nil)
        #expect(wrong.canAsk(M.bo))
        #expect(wrong.hasCollected(EvidenceID(rawValue: "note")), "the notebook survives a reopen")
        reopened = wrong.reopen()
        #expect(!reopened, "already open")
    }

    @Test func oneShotNeverReopens() {
        var state = GameState(caseFile: M.make(), modifiers: .oneShot)
        state.close(with: verdict(.wrongCulprit))
        #expect(!state.canReopen)
        let reopened = state.reopen()
        #expect(!reopened)
        #expect(state.verdict?.rules.outcome == .wrongCulprit)
    }

    @Test func modifiersSurviveCoding() throws {
        let state = GameState(caseFile: M.make(), modifiers: [.shortLeash, .alone])
        let decoded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(state))
        #expect(decoded.modifiers == [.shortLeash, .alone])
        #expect(decoded.questionCap == 3)
        #expect(decoded.questionsLeft == state.questionsLeft)
    }
}
