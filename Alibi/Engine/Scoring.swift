import Foundation

/// The case result in stars, by the rules in PLAN-GAME 1.3. Deterministic; the model never scores.
///
/// | Stars | Rule |
/// |---|---|
/// | 0 | Wrong culprit. |
/// | 1 | Right culprit, case not proven. |
/// | 2 | Solved. |
/// | 3 | Solved, every proof group cited, every genuine evidence item found, and no answer-strength hint. |
///
/// Not yet scored: the questions par (`CaseMeta.parQuestions` is not authored) and reopening a case
/// (there is no reopen yet, so a wrong culprit always scores 0).
struct CaseScore: Sendable, Hashable {
    static let maxStars = 3

    var stars: Int
    var outcome: Outcome
    var provenGroups: Int
    var totalGroups: Int
    var evidenceFound: Int
    var evidenceTotal: Int
    var hintsUsed: Int
    var strongestHint: HintStrength?

    /// Nil until the case has a verdict.
    static func score(caseFile: CaseFile, state: GameState) -> CaseScore? {
        guard let verdict = state.verdict else { return nil }
        let genuine = genuineEvidence(in: caseFile)
        let found = genuine.filter(state.hasCollected).count
        let groups = caseFile.solution.requiredProof.count
        let proven = verdict.rules.satisfied.count
        let hints = state.hints
        let stars: Int = switch verdict.rules.outcome {
        case .wrongCulprit: 0
        case .rightCulpritWeakCase: 1
        case .solved:
            proven >= groups && found == genuine.count && hints.strongest != .answer ? 3 : 2
        }
        return CaseScore(stars: stars, outcome: verdict.rules.outcome, provenGroups: proven, totalGroups: groups,
                         evidenceFound: found, evidenceTotal: genuine.count, hintsUsed: hints.used,
                         strongestHint: hints.strongest)
    }

    /// Evidence that proves something or breaks a story. Anything else is a decoy and is not counted.
    static func genuineEvidence(in caseFile: CaseFile) -> [EvidenceID] {
        var useful = Set<EvidenceID>()
        func add(_ proofs: [Proof]) {
            for case .evidence(let id) in proofs { useful.insert(id) }
        }
        caseFile.solution.requiredProof.forEach { add($0.anyOf) }
        for memory in caseFile.suspects.flatMap(\.memories) {
            switch memory.policy {
            case .truthful: break
            case .lie(_, _, let brokenBy): add(brokenBy)
            case .withhold(_, _, let unlockedBy): add(unlockedBy)
            }
        }
        return caseFile.evidence.map(\.id).filter(useful.contains)
    }

    var title: String {
        switch stars {
        case 3: "Hard-boiled"
        case 2: "Sharp-eyed"
        case 1: "Gumshoe"
        default: "Back to the beat"
        }
    }

    var proofLine: String { "Proof: \(provenGroups) of \(totalGroups) established" }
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
    var lines: [String] { [proofLine, evidenceLine, hintLine] }
}

/// The campaign's result for a finished case (PLAN-GAME 1.3, 8.2). Owned by CORE, which folds `CaseScore` into
/// it: the par line, reopening and the modifiers are scored here and not yet shown on the verdict screen.
enum Scoring {
    static func result(for caseFile: CaseFile, state: GameState, record: PlayRecord) -> CaseResult? {
        guard let score = CaseScore.score(caseFile: caseFile, state: state) else { return nil }
        let cap = caseFile.questionsPerSuspect
        let used = caseFile.suspects.reduce(0) { $0 + max(0, cap - (state.questionsLeft[$1.id] ?? cap)) }
        let par = caseFile.meta.parQuestions
        var stars = score.stars
        if stars == 3, par > 0, used > par { stars = 2 }
        if record.reopened { stars = min(stars, 2) }
        if score.outcome == .wrongCulprit { stars = 0 }
        return CaseResult(caseID: caseFile.id, outcome: score.outcome, stars: stars,
                          groupsSatisfied: score.provenGroups, groupsTotal: score.totalGroups,
                          questionsUsed: used, parQuestions: par,
                          evidenceFound: score.evidenceFound, evidenceTotal: score.evidenceTotal,
                          reopened: record.reopened, strongestHint: score.strongestHint, modifiers: record.modifiers)
    }
}
