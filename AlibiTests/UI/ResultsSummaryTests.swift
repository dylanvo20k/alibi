// AlibiTests/UI/ResultsSummaryTests.swift
// The results card's words: titles, the lines behind the stars and the third-star sentence (PLAN-GAME 1.3).
import Foundation
import Testing
@testable import Alibi

@Suite struct ResultsSummaryTests {
    @Test func threeStarsHaveNothingLeftToEarn() {
        let summary = ResultsSummary(result: UIFixtures.result("c", stars: 3), hasDecoys: false)
        #expect(summary.stars == 3)
        #expect(summary.title == "Hard-boiled")
        #expect(summary.nextStar == nil)
        #expect(summary.lines.map(\.text) == [
            "Outcome: Solved",
            "Proof: 3 of 3 established",
            "Questions: 12 used, par 14",
            "Evidence: 5 of 5 found",
            "Hints: None",
        ])
        #expect(summary.lines.allSatisfy { $0.met })
    }

    @Test func twoStarsNameWhatTheThirdNeeded() {
        let result = UIFixtures.result("c", stars: 2, questions: 18, par: 14, evidence: (4, 5), hint: .answer)
        let summary = ResultsSummary(result: result, hasDecoys: false)
        #expect(summary.title == "Sharp-eyed")
        #expect(summary.nextStar == "For three stars: find every clue, stay at or under par and work it out without an answer.")
        #expect(summary.lines.first { $0.label == "Questions" }?.met == false)
        #expect(summary.lines.first { $0.label == "Evidence" }?.met == false)
        #expect(summary.lines.first { $0.label == "Hints" }?.value == "One gave the answer away")
    }

    @Test func reopeningIsNamedAndCapsTheRating() {
        let summary = ResultsSummary(result: UIFixtures.result("c", stars: 2, reopened: true), hasDecoys: false)
        #expect(summary.lines[0].text == "Outcome: Solved, after reopening")
        #expect(summary.lines[0].met == false)
        #expect(summary.nextStar == "For three stars: get it right the first time.")
    }

    @Test func noParAndDecoys() {
        let summary = ResultsSummary(result: UIFixtures.result("c", stars: 3, par: 0, evidence: (6, 6)), hasDecoys: true)
        #expect(summary.lines[2].text == "Questions: 12 used")
        #expect(summary.lines[3].text == "Evidence: 6 of 6 found, decoys not counted")
    }

    @Test func weakAndWrongOutcomes() {
        let weak = ResultsSummary(result: UIFixtures.result("c", stars: 1, outcome: .rightCulpritWeakCase, groups: (1, 3)),
                                  hasDecoys: false)
        #expect(weak.title == "Gumshoe")
        #expect(weak.lines[0].text == "Outcome: Right person, not proven")
        #expect(weak.nextStar == nil)
        let wrong = ResultsSummary(result: UIFixtures.result("c", stars: 0, outcome: .wrongCulprit), hasDecoys: false)
        #expect(wrong.title == "Back to the beat")
        #expect(wrong.lines[0].text == "Outcome: Wrong person")
        #expect(wrong.nextStar == nil)
    }

    @Test func freeHintsAreSaidToBeFree() {
        #expect(ResultsSummary(result: UIFixtures.result("c", stars: 3, hint: .nudge), hasDecoys: false)
            .lines[4].value == "Nudges only, which are free")
        #expect(ResultsSummary(result: UIFixtures.result("c", stars: 3, hint: .direction), hasDecoys: false)
            .lines[4].value == "Directions, which are free")
    }

    @Test func sealsShowOnlyOnAClosedCase() {
        let closed = ResultsSummary(result: UIFixtures.result("c", stars: 3, modifiers: [.oneShot]), hasDecoys: false)
        #expect(closed.seals == ["One Shot"])
        let open = ResultsSummary(result: UIFixtures.result("c", stars: 0, outcome: .wrongCulprit, modifiers: [.oneShot]),
                                  hasDecoys: false)
        #expect(open.seals.isEmpty)
    }

    @Test func starsAreClamped() {
        #expect(ResultsSummary(result: UIFixtures.result("c", stars: 7), hasDecoys: false).stars == 3)
        #expect(ResultsSummary(result: UIFixtures.result("c", stars: -1), hasDecoys: false).stars == 0)
    }

    @Test func accessibilityIsOneSentence() {
        let summary = ResultsSummary(result: UIFixtures.result("c", stars: 2, evidence: (4, 5)), hasDecoys: false)
        #expect(summary.accessibilityDescription == "2 of 3 stars, Sharp-eyed. Outcome: Solved. Proof: 3 of 3 established. "
                + "Questions: 12 used, par 14. Evidence: 4 of 5 found. Hints: None. For three stars: find every clue.")
    }

    @Test func listJoinsWithAnd() {
        #expect(ResultsSummary.list([]) == "")
        #expect(ResultsSummary.list(["a"]) == "a")
        #expect(ResultsSummary.list(["a", "b"]) == "a and b")
        #expect(ResultsSummary.list(["a", "b", "c"]) == "a, b and c")
    }
}
