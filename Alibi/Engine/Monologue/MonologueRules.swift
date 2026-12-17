import Foundation

/// How strong a hint was, in the plan's SF4 terms. A nudge points at what the player can already see, a
/// direction names who to ask about what, and an answer names the exact move (show this item to that person).
enum HintStrength: Int, Sendable, Hashable, Codable, Comparable {
    case nudge, direction, answer

    static func < (lhs: HintStrength, rhs: HintStrength) -> Bool { lhs.rawValue < rhs.rawValue }

    /// One step up, for "think harder"; nil after an answer.
    var stronger: HintStrength? { HintStrength(rawValue: rawValue + 1) }
}

/// How many times the detective may think aloud per case, and the strongest hint taken. Part of `GameState`,
/// so it is saved and resumed with the rest of the game. Every thought spends one, whatever its strength.
struct MonologueBudget: Sendable, Hashable, Codable {
    /// The allowance of a case with no tuning (and of hand-built fixtures).
    static let hintsPerCase = 3
    /// No case allows more; `spend` refuses past it even when the caller forgets the case's allowance.
    static let ceiling = 5

    private(set) var used = 0
    /// The strongest hint taken this case, if any. An answer-strength hint costs the third star.
    private(set) var strongest: HintStrength?
    var remaining: Int { max(0, Self.hintsPerCase - used) }
    var canThink: Bool { remaining > 0 }

    /// Per-case tuning: harder cases allow more thoughts. Difficulty 1 and 2 (and the tutorial): 3;
    /// difficulty 3: 4; difficulty 4 and 5: 5.
    static func allowance(for caseFile: CaseFile) -> Int {
        if caseFile.meta.isTutorial { return hintsPerCase }
        return switch caseFile.meta.difficulty {
        case ...2: hintsPerCase
        case 3: 4
        default: ceiling
        }
    }

    func remaining(for caseFile: CaseFile) -> Int { max(0, Self.allowance(for: caseFile) - used) }
    func canThink(for caseFile: CaseFile) -> Bool { remaining(for: caseFile) > 0 }

    /// Spends one hint of the given strength. Returns the hint number (1-based), or nil past the ceiling.
    /// Callers check the case's allowance first (`canThink(for:)`).
    mutating func spend(_ strength: HintStrength = .nudge) -> Int? {
        guard used < Self.ceiling else { return nil }
        used += 1
        strongest = max(strongest ?? strength, strength)
        return used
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

    /// True when a nudge's pointer names nobody and nothing: no suspect, item, room or other case entity.
    static func staysVague(_ text: String, caseFile: CaseFile) -> Bool {
        let names = caseFile.suspects.reduce(into: Set<String>()) { $0.formUnion(CaseVocabulary.nameTerms($1.name)) }
        let terms = names.union(CaseVocabulary.entityTerms(in: caseFile))
        return !terms.contains { CaseVocabulary.mentions(text, $0) }
    }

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
