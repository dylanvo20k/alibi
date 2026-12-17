// UI/Results/ResultsSummary.swift
// The words of the results card (PLAN-GAME 1.3): the stars, their title, the four lines behind them, the hint
// line and what a third star would have needed. Pure, built from `CaseResult` alone.
import Foundation

struct ResultsSummary: Hashable, Sendable {
    struct Line: Hashable, Sendable, Identifiable {
        var label: String
        var value: String
        var met: Bool
        var id: String { label }
        var text: String { "\(label): \(value)" }
    }

    var stars: Int
    var title: String
    var lines: [Line]
    /// What stood between this result and three stars, as one sentence; nil at three stars or without a solve.
    var nextStar: String?
    var seals: [String]

    init(result: CaseResult, hasDecoys: Bool) {
        stars = min(max(result.stars, 0), CaseScore.maxStars)
        title = Self.title(stars: stars)
        seals = result.stars >= 1 ? CaseCards.sealNames(result.modifiers) : []

        let outcome: String = switch result.outcome {
        case .solved: "Solved"
        case .rightCulpritWeakCase: "Right person, not proven"
        case .wrongCulprit: "Wrong person"
        }
        let questions = result.parQuestions > 0
            ? "\(result.questionsUsed) used, par \(result.parQuestions)"
            : "\(result.questionsUsed) used"
        let evidence = "\(result.evidenceFound) of \(result.evidenceTotal) found" + (hasDecoys ? ", decoys not counted" : "")
        let hint: String = switch result.strongestHint {
        case nil: "None"
        case .nudge?: "Nudges only, which are free"
        case .direction?: "Directions, which are free"
        case .answer?: "One gave the answer away"
        }
        let underPar = result.parQuestions == 0 || result.questionsUsed <= result.parQuestions
        lines = [
            Line(label: "Outcome", value: outcome + (result.reopened ? ", after reopening" : ""),
                 met: result.outcome == .solved && !result.reopened),
            Line(label: "Proof", value: "\(result.groupsSatisfied) of \(result.groupsTotal) established",
                 met: result.groupsSatisfied >= result.groupsTotal),
            Line(label: "Questions", value: questions, met: underPar),
            Line(label: "Evidence", value: evidence, met: result.evidenceFound >= result.evidenceTotal),
            Line(label: "Hints", value: hint, met: result.strongestHint != .answer),
        ]

        guard result.outcome == .solved, stars < CaseScore.maxStars else {
            nextStar = nil
            return
        }
        var needs: [String] = []
        if result.groupsSatisfied < result.groupsTotal { needs.append("establish every part of the case") }
        if result.evidenceFound < result.evidenceTotal { needs.append("find every clue") }
        if !underPar { needs.append("stay at or under par") }
        if result.reopened { needs.append("get it right the first time") }
        if result.strongestHint == .answer { needs.append("work it out without an answer") }
        nextStar = needs.isEmpty ? nil : "For three stars: " + Self.list(needs) + "."
    }

    static func title(stars: Int) -> String {
        switch stars {
        case 3: "Hard-boiled"
        case 2: "Sharp-eyed"
        case 1: "Gumshoe"
        default: "Back to the beat"
        }
    }

    /// The card as one VoiceOver sentence.
    var accessibilityDescription: String {
        var parts = ["\(stars) of \(CaseScore.maxStars) stars, \(title)"]
        parts += lines.map(\.text)
        if !seals.isEmpty { parts.append("Seals: " + seals.joined(separator: ", ")) }
        if let nextStar { parts.append(String(nextStar.dropLast())) }
        return parts.joined(separator: ". ") + "."
    }

    /// "a, b and c".
    static func list(_ items: [String]) -> String {
        switch items.count {
        case 0: ""
        case 1: items[0]
        default: items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
        }
    }
}
