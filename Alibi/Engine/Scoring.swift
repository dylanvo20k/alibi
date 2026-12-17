import Foundation

/// The campaign's one rating (PLAN-GAME 1.3). Deterministic; the model never scores.
///
/// | Stars | Rule |
/// |---|---|
/// | 0 | Wrong culprit (reopened later or the solution shown). |
/// | 1 | Right culprit, case not proven. |
/// | 2 | Solved. |
/// | 3 | Solved, every proof group cited, every genuine item found, questions at or under par, never reopened, and no answer-strength hint. |
///
/// A reopened case scores at most 2. Questions are counted against the cap the game was started with, so
/// the caller passes the case file the game runs on (Short Leash lowers `questionsPerSuspect`).
enum Scoring {
    static func result(for caseFile: CaseFile, state: GameState, record: PlayRecord) -> CaseResult? {
        guard let verdict = state.verdict else { return nil }
        let outcome = verdict.rules.outcome
        let genuine = genuineEvidence(in: caseFile)
        let found = genuine.filter(state.hasCollected).count
        let groupsTotal = caseFile.solution.requiredProof.count
        let groupsSatisfied = verdict.rules.satisfied.count
        let used = questionsUsed(in: caseFile, state: state)
        let par = caseFile.meta.parQuestions
        let strongest = state.hints.strongest

        var stars: Int = switch outcome {
        case .wrongCulprit: 0
        case .rightCulpritWeakCase: 1
        case .solved: 2
        }
        if outcome == .solved,
           groupsSatisfied >= groupsTotal,
           found == genuine.count,
           par <= 0 || used <= par,
           !record.reopened,
           strongest != .answer {
            stars = 3
        }
        if record.reopened { stars = min(stars, 2) }

        return CaseResult(caseID: caseFile.id, outcome: outcome, stars: stars,
                          groupsSatisfied: groupsSatisfied, groupsTotal: groupsTotal,
                          questionsUsed: used, parQuestions: par,
                          evidenceFound: found, evidenceTotal: genuine.count,
                          reopened: record.reopened, strongestHint: strongest, modifiers: record.modifiers)
    }

    /// Questions spent, summed over suspects, against the case file's cap.
    static func questionsUsed(in caseFile: CaseFile, state: GameState) -> Int {
        let cap = max(0, caseFile.questionsPerSuspect)
        return caseFile.suspects.reduce(0) { $0 + max(0, cap - (state.questionsLeft[$1.id] ?? cap)) }
    }

    /// Evidence that counts towards "every item found": everything the content does not mark as a decoy.
    static func genuineEvidence(in caseFile: CaseFile) -> [EvidenceID] {
        caseFile.evidence.filter { !$0.isDecoy }.map(\.id)
    }
}

/// The lines behind the stars for the verdict card. Built from a `CaseResult`; it never decides anything.
struct CaseScore: Sendable, Hashable {
    static let maxStars = 3

    var result: CaseResult
    var hintsUsed: Int

    var stars: Int { result.stars }
    var outcome: Outcome { result.outcome }
    var provenGroups: Int { result.groupsSatisfied }
    var totalGroups: Int { result.groupsTotal }
    var evidenceFound: Int { result.evidenceFound }
    var evidenceTotal: Int { result.evidenceTotal }
    var strongestHint: HintStrength? { result.strongestHint }

    init(result: CaseResult, hintsUsed: Int) {
        self.result = result
        self.hintsUsed = hintsUsed
    }

    /// Nil until the case has a verdict. Scores as a game that was never reopened; the store's
    /// `lastResult` carries the real record.
    static func score(caseFile: CaseFile, state: GameState, record: PlayRecord = PlayRecord()) -> CaseScore? {
        Scoring.result(for: caseFile, state: state, record: record).map {
            CaseScore(result: $0, hintsUsed: state.hints.used)
        }
    }

    static func genuineEvidence(in caseFile: CaseFile) -> [EvidenceID] { Scoring.genuineEvidence(in: caseFile) }

    var title: String {
        switch stars {
        case 3: "Hard-boiled"
        case 2: "Sharp-eyed"
        case 1: "Gumshoe"
        default: "Back to the beat"
        }
    }

    var outcomeLine: String {
        let base: String = switch outcome {
        case .solved: "Outcome: solved"
        case .rightCulpritWeakCase: "Outcome: right person, not proven"
        case .wrongCulprit: "Outcome: wrong person"
        }
        return result.reopened ? base + ", after reopening the case" : base
    }

    var proofLine: String { "Proof: \(provenGroups) of \(totalGroups) established" }

    var questionsLine: String {
        let used = result.questionsUsed
        let noun = used == 1 ? "question" : "questions"
        guard result.parQuestions > 0 else { return "Questions: \(used) \(noun) used" }
        return "Questions: \(used) used, par \(result.parQuestions)"
    }

    var evidenceLine: String { "Evidence: \(evidenceFound) of \(evidenceTotal) found" }

    var hintLine: String {
        guard hintsUsed > 0, let strongestHint else { return "Hints: none. Worked it out alone." }
        let times = hintsUsed == 1 ? "once" : "\(hintsUsed) times"
        switch strongestHint {
        case .answer: return "Hints: thought it over \(times), and one gave the answer away. No third star."
        case .direction, .nudge: return "Hints: thought it over \(times). Nudges and directions are free."
        }
    }

    /// The lines behind the stars, so the rating is never a mystery.
    var lines: [String] { [proofLine, questionsLine, evidenceLine, hintLine] }
}
