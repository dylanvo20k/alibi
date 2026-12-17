// AlibiTests/Core/ScoringTests.swift
// PLAN-GAME 1.3, row by row: the one rating. Owned by CORE.
import Foundation
import Testing
@testable import Alibi

@Suite("Scoring")
struct ScoringTests {
    /// Halley as shipped: five genuine items, par 14, 10 questions per suspect, three proof groups.
    struct Game {
        var file: CaseFile
        var state: GameState

        init(_ id: String = CoreFixtures.halley) throws {
            file = try CoreFixtures.caseFile(id)
            state = GameState(caseFile: file)
        }

        mutating func findAll(genuineOnly: Bool = true) {
            for item in file.evidence where !genuineOnly || !item.isDecoy { _ = state.collect(item.id) }
        }

        /// Spends `count` questions, spread over the suspects in order.
        mutating func spend(_ count: Int) {
            var left = count
            for suspect in file.suspects {
                while left > 0, state.canAsk(suspect.id) {
                    _ = state.recordPlayerMove(.question("Where were you?"), to: suspect.id)
                    state.recordReply(SuspectReply(text: "Here.", claims: [], brokeMemories: [], origin: .scripted,
                                                   countsAgainstLimit: true, isPinnable: false), from: suspect.id)
                    left -= 1
                }
            }
        }

        mutating func close(_ outcome: Outcome, groups: [ProofGroup.Kind]? = nil) {
            let satisfied = Set(groups ?? file.solution.requiredProof.map(\.id))
            state.close(with: Verdict(rules: RulesResult(outcome: outcome, satisfied: satisfied), motive: .partial,
                                      means: .partial, opportunity: .partial, summary: "", irrelevantItems: [],
                                      solutionNarrative: "", origin: .scripted))
        }

        func result(_ record: PlayRecord = PlayRecord()) -> CaseResult? {
            Scoring.result(for: file, state: state, record: record)
        }
    }

    @Test func noVerdictNoResult() throws {
        #expect(try Game().result() == nil)
    }

    @Test func wrongCulpritIsZero() throws {
        var game = try Game()
        game.findAll()
        game.close(.wrongCulprit)
        #expect(game.result()?.stars == 0)
        #expect(game.result(PlayRecord(sawSolutionAfterWrongCulprit: true))?.stars == 0)
    }

    @Test func rightButNotProvenIsOne() throws {
        var game = try Game()
        game.findAll()
        game.close(.rightCulpritWeakCase, groups: [.motive])
        #expect(game.result()?.stars == 1)
        #expect(game.result()?.isClosed == true)
    }

    @Test func solvedIsTwoAndEverythingIsThree() throws {
        var game = try Game()
        game.close(.solved)
        #expect(game.result()?.stars == 2, "not every item found")
        game.findAll()
        #expect(game.result()?.stars == 3)
    }

    @Test func everyThirdStarConditionIsNeeded() throws {
        var base = try Game()
        base.findAll()

        var missingGroup = base
        missingGroup.close(.solved, groups: [.motive, .means])
        #expect(missingGroup.result()?.stars == 2)

        var overPar = base
        overPar.spend(15)
        overPar.close(.solved)
        #expect(overPar.result()?.questionsUsed == 15)
        #expect(overPar.result()?.stars == 2)

        var atPar = base
        atPar.spend(14)
        atPar.close(.solved)
        #expect(atPar.result()?.stars == 3)

        var reopened = base
        reopened.close(.solved)
        #expect(reopened.result(PlayRecord(reopened: true))?.stars == 2)

        var answered = base
        _ = answered.state.takeHint(.answer)
        answered.close(.solved)
        #expect(answered.result()?.stars == 2)
        #expect(answered.result()?.strongestHint == .answer)

        var nudged = base
        _ = nudged.state.takeHint(.nudge)
        _ = nudged.state.takeHint(.direction)
        nudged.close(.solved)
        #expect(nudged.result()?.stars == 3)
    }

    @Test func reopeningCapsEveryOutcome() throws {
        var game = try Game()
        game.findAll()
        game.close(.rightCulpritWeakCase)
        #expect(game.result(PlayRecord(reopened: true))?.stars == 1)
        #expect(game.result(PlayRecord(reopened: true))?.reopened == true)
    }

    @Test func noParMeansAnyCount() throws {
        var game = try Game()
        game.file.meta.parQuestions = 0
        game.findAll()
        game.spend(25)
        game.close(.solved)
        #expect(game.result()?.stars == 3)
        #expect(game.result()?.parQuestions == 0)
    }

    @Test func decoysAreNotCounted() throws {
        var game = try Game("wren-chart")
        let decoys = game.file.evidence.filter(\.isDecoy)
        #expect(decoys.count == 3)
        game.findAll(genuineOnly: true)
        game.file.meta.parQuestions = 0
        game.close(.solved)
        let result = try #require(game.result())
        #expect(result.evidenceTotal == game.file.evidence.count - decoys.count)
        #expect(result.evidenceFound == result.evidenceTotal)
        #expect(result.stars == 3)
        #expect(Scoring.genuineEvidence(in: game.file).allSatisfy { id in !decoys.contains { $0.id == id } })
    }

    @Test func shortLeashCountsAgainstItsOwnCap() throws {
        var game = try Game()
        game.file = CaseModifiers.shortLeash.applied(to: game.file)
        game.state = GameState(caseFile: game.file)
        #expect(game.file.questionsPerSuspect == 7)
        game.findAll()
        game.spend(4)
        game.close(.solved)
        let result = try #require(game.result(PlayRecord(modifiers: .shortLeash)))
        #expect(result.questionsUsed == 4)
        #expect(result.modifiers == .shortLeash)
        #expect(result.stars == 3)
    }

    @Test func theCardShowsTheLinesBehindTheStars() throws {
        var game = try Game()
        game.findAll()
        game.spend(3)
        _ = game.state.takeHint(.answer)
        game.close(.solved)
        let score = try #require(CaseScore.score(caseFile: game.file, state: game.state))
        #expect(score.stars == 2)
        #expect(score.title == "Sharp-eyed")
        #expect(score.lines == [
            "Proof: 3 of 3 established",
            "Questions: 3 used, par 14",
            "Evidence: 5 of 5 found",
            "Hints: thought it over once, and one gave the answer away. No third star.",
        ])
        let reopened = CaseScore(result: try #require(game.result(PlayRecord(reopened: true))), hintsUsed: 1)
        #expect(reopened.outcomeLine == "Outcome: solved, after reopening the case")
    }
}
