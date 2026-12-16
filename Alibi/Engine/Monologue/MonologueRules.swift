import Foundation

/// How many times the detective may think aloud per case, and what each thought costs.
struct MonologueBudget: Sendable, Hashable, Codable {
    static let hintsPerCase = 3

    private(set) var used = 0
    var remaining: Int { max(0, Self.hintsPerCase - used) }
    var canThink: Bool { remaining > 0 }

    /// Spends one hint. Returns the hint number (1-based), or nil when none are left.
    mutating func spend() -> Int? {
        guard canThink else { return nil }
        used += 1
        return used
    }

    /// A failed thought is refunded.
    mutating func refund() {
        used = max(0, used - 1)
    }
}

/// The detective's rating at the end of a case: the verdict sets the ceiling, every hint costs a star.
struct DetectiveRating: Sendable, Hashable {
    static let maxStars = 5

    var stars: Int
    var title: String
    var hintsUsed: Int
    /// Stars the case earned before hints were taken off.
    var earned: Int

    static func rate(outcome: Outcome, provenGroups: Int, hintsUsed: Int) -> DetectiveRating {
        let earned: Int = switch outcome {
        case .solved: provenGroups >= 3 ? 5 : 4
        case .rightCulpritWeakCase: 2
        case .wrongCulprit: 1
        }
        let stars = max(1, earned - max(0, hintsUsed))
        return DetectiveRating(stars: stars, title: title(for: stars), hintsUsed: max(0, hintsUsed), earned: earned)
    }

    static func title(for stars: Int) -> String {
        switch stars {
        case 5...: "Hard-boiled"
        case 4: "Sharp-eyed"
        case 3: "Gumshoe"
        case 2: "Rookie"
        default: "Wet Behind the Ears"
        }
    }

    var hintLine: String {
        switch hintsUsed {
        case 0: "Worked it out alone. No second thoughts."
        case 1: "Thought it over once: one star off."
        default: "Thought it over \(hintsUsed) times: \(earned - stars) stars off."
        }
    }
}

/// Checks a generated thought against its brief. A thought may only mention clock times and case entities
/// that appear in the brief (so it cannot name evidence the player has not found), and may not name a culprit.
enum MonologueGuard {
    static let accusingPhrases = ["culprit", "guilty", "did it", "is the one who", "took the lens"]

    static func accepts(_ text: String, brief: MonologueBrief, caseFile: CaseFile) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 12 else { return false }
        let source = brief.sourceText
        let lower = trimmed.lowercased()
        if accusingPhrases.contains(where: { lower.contains($0) }) { return false }
        guard CaseVocabulary.clockTimes(in: trimmed).isSubset(of: CaseVocabulary.clockTimes(in: source)) else {
            return false
        }
        // Suspect names are public (the People list shows everyone); other entities must come from the brief.
        let names = caseFile.suspects.reduce(into: Set<String>()) { $0.formUnion(CaseVocabulary.nameTerms($1.name)) }
        for term in CaseVocabulary.entityTerms(in: caseFile) where !names.contains(term) {
            if CaseVocabulary.mentions(trimmed, term) && !CaseVocabulary.mentions(source, term) { return false }
        }
        return true
    }
}

extension MonologueGuard {
    private static let filler: Set<String> = ["the", "statement", "from", "about", "with", "that", "this", "where", "they", "were"]

    /// True when `text` names something from the lead (any significant word of any anchor), or the lead has
    /// no anchors. Keeps a generated nudge pointing where the planner pointed.
    static func staysOnLead(_ text: String, lead: MonologueLead) -> Bool {
        let anchors = lead.anchors
        guard !anchors.isEmpty else { return true }
        let words = Set(TopicMatcher.tokenize(text))
        return anchors.contains { anchor in
            TopicMatcher.tokenize(anchor).contains { $0.count > 3 && !filler.contains($0) && words.contains($0) }
        }
    }
}
