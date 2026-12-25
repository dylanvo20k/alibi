// UI/Cases/CaseCard.swift
// One page of the case select (PLAN-GAME 1.1): what the card says, worked out from the case and the progress.
// Pure, so the lock lines, stars and seals are tested without a view.
import Foundation

struct CaseCard: Identifiable, Hashable, Sendable {
    enum Status: Hashable, Sendable {
        case open
        case resume
        case closed(stars: Int)
        case locked(String)
        /// Debug review only: bundled, but its diorama is not built yet.
        case preparing
    }

    var id: String
    var number: Int
    var title: String
    var location: String
    var tagline: String
    var difficulty: Int                  // 1...5
    var suspects: Int
    var clues: Int                       // every item to find; decoys are named only in the results
    var questionsPerSuspect: Int
    var bestStars: Int?
    var seals: [String]
    var status: Status

    var isPlayable: Bool {
        switch status {
        case .open, .resume, .closed: true
        case .locked, .preparing: false
        }
    }

    var isLocked: Bool { !isPlayable }

    /// The primary button's title, or nil when the card has none.
    var actionTitle: String? {
        switch status {
        case .open: "Open Case"
        case .resume: "Resume"
        case .closed: "Play Again"
        case .locked, .preparing: nil
        }
    }

    /// The line in place of the button on a closed-off card.
    var lockLine: String? {
        switch status {
        case .locked(let line): line
        case .preparing: "Diorama in preparation"
        default: nil
        }
    }

    var caseLabel: String { "Case \(number)" }

    /// The counts, one fact each. The card sets them on a line and breaks only between facts.
    var factList: [String] {
        ["\(suspects) suspects", "\(clues) clues", "\(questionsPerSuspect) questions each"]
    }

    var facts: String { factList.joined(separator: Self.factSeparator) }

    static let factSeparator = " \u{B7} "

    /// Every way to set `facts` on lines without breaking inside one, fewest lines first: all on one line,
    /// then two lines (the longer run first), then one fact per line. A separator never starts or ends a line.
    static func factLines(_ facts: [String]) -> [[String]] {
        guard facts.count > 1 else { return [facts] }
        var arrangements = [[facts.joined(separator: factSeparator)]]
        if facts.count > 2 {
            for split in stride(from: facts.count - 1, through: 1, by: -1) {
                arrangements.append([facts[..<split].joined(separator: factSeparator),
                                     facts[split...].joined(separator: factSeparator)])
            }
        }
        arrangements.append(facts)
        return arrangements
    }

    /// The card as one VoiceOver sentence.
    var accessibilityDescription: String {
        var parts = ["\(caseLabel), \(title)", location, "Difficulty \(difficulty) of 5",
                     "\(suspects) suspects, \(clues) clues"]
        if let bestStars { parts.append("Best: \(bestStars) of \(CaseScore.maxStars) stars") }
        if !seals.isEmpty { parts.append("Seals: " + seals.joined(separator: ", ")) }
        switch status {
        case .open: parts.append("Open")
        case .resume: parts.append("In progress")
        case .closed: parts.append("Closed")
        case .locked(let line): parts.append("Locked. \(line)")
        case .preparing: parts.append("Not yet available")
        }
        return parts.joined(separator: ". ") + "."
    }
}

enum CaseCards {
    /// One card per case, in campaign order.
    static func make(cases: [CaseFile], progress: ProgressState,
                                hasSave: (String) -> Bool) -> [CaseCard] {
        let ordered = cases.sorted { ($0.meta.order, $0.id) < ($1.meta.order, $1.id) }
        return ordered.enumerated().map { index, caseFile in
            let best = progress.best[caseFile.id]
            let status: CaseCard.Status
            if !progress.isUnlocked(caseFile.id, in: ordered) {
                let previous = index > 0 ? ordered[index - 1].title : "the case before"
                status = .locked("Close \(previous) to unlock")
            } else if hasSave(caseFile.id) {
                status = .resume
            } else if let best, best.stars >= 1 {
                status = .closed(stars: best.stars)
            } else {
                status = .open
            }
            return card(for: caseFile, number: caseFile.meta.order > 0 ? caseFile.meta.order : index + 1,
                        best: best, seals: progress.seals[caseFile.id] ?? [], status: status)
        }
    }

    /// Debug review: a bundled case whose diorama is not built yet.
    static func preparing(_ caseFile: CaseFile) -> CaseCard {
        card(for: caseFile, number: caseFile.meta.order, best: nil, seals: [], status: .preparing)
    }

    /// The card to land on: a game in progress, else the first open case, else the first card.
    static func suggested(in cards: [CaseCard]) -> CaseCard? {
        cards.first { $0.status == .resume } ?? cards.first { $0.status == .open } ?? cards.first
    }

    static func sealNames(_ seals: CaseModifiers) -> [String] {
        var names: [String] = []
        if seals.contains(.noTell) { names.append("No Tell") }
        if seals.contains(.shortLeash) { names.append("Short Leash") }
        if seals.contains(.oneShot) { names.append("One Shot") }
        if seals.contains(.alone) { names.append("Alone") }
        return names
    }

    private static func card(for caseFile: CaseFile, number: Int, best: CaseResult?, seals: CaseModifiers,
                             status: CaseCard.Status) -> CaseCard {
        CaseCard(id: caseFile.id, number: number, title: caseFile.title, location: caseFile.meta.location,
                 tagline: caseFile.meta.tagline, difficulty: min(max(caseFile.meta.difficulty, 1), 5),
                 suspects: caseFile.suspects.count, clues: caseFile.evidence.count,
                 questionsPerSuspect: caseFile.questionsPerSuspect, bestStars: best?.stars,
                 seals: sealNames(seals), status: status)
    }
}
