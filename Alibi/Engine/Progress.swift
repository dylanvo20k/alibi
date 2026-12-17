// Engine/Progress.swift
// Campaign progress and per-game records (PLAN-GAME 1.3, 8.2). Owned by CORE. Pure Foundation.
import Foundation

/// Replay modifiers; each earns a seal on the case card.
struct CaseModifiers: OptionSet, Codable, Sendable, Hashable {
    let rawValue: Int
    static let noTell = CaseModifiers(rawValue: 1)
    static let shortLeash = CaseModifiers(rawValue: 2)    // three fewer questions per suspect
    static let oneShot = CaseModifiers(rawValue: 4)       // no reopening
    static let alone = CaseModifiers(rawValue: 8)         // no hints
}

/// What a finished case scored, with the lines behind the stars.
struct CaseResult: Codable, Sendable, Hashable {
    var caseID: String
    var outcome: Outcome
    var stars: Int                        // 0...3
    var groupsSatisfied: Int
    var groupsTotal: Int
    var questionsUsed: Int
    var parQuestions: Int                 // 0: the case has no par
    var evidenceFound: Int
    var evidenceTotal: Int                // decoys excluded
    var reopened: Bool
    var strongestHint: HintStrength?
    var modifiers: CaseModifiers

    /// Better means more stars, then fewer questions.
    func isBetter(than other: CaseResult) -> Bool {
        stars != other.stars ? stars > other.stars : questionsUsed < other.questionsUsed
    }
}

/// What a running or finished game carries besides `GameState`. The hint budget lives in `GameState.hints`.
struct PlayRecord: Codable, Sendable, Hashable {
    var reopened = false
    var sawSolutionAfterWrongCulprit = false
    var modifiers: CaseModifiers = []
}

struct ProgressState: Codable, Sendable, Equatable {
    var schema = 1
    var best: [String: CaseResult] = [:]
    var seals: [String: CaseModifiers] = [:]
    var commendations: Set<String> = []
    var coldCaseStars = 0
    var coldCaseStreak = 0
    var lastColdCaseDay: String?
    var lastPlayed: String?

    /// Keeps the better result and adds the result's modifiers to the case's seals when it was closed.
    mutating func record(_ result: CaseResult) {
        if let old = best[result.caseID], !result.isBetter(than: old) {} else { best[result.caseID] = result }
        if result.stars >= 1 { seals[result.caseID, default: []].formUnion(result.modifiers) }
        lastPlayed = result.caseID
    }

    /// Linear unlock: the first case in campaign order is open; case N+1 opens when case N has at least 1 star.
    func isUnlocked(_ caseID: String, in catalog: [CaseFile]) -> Bool {
        let ordered = catalog.filter { $0.meta.order > 0 }.sorted { $0.meta.order < $1.meta.order }
        guard let index = ordered.firstIndex(where: { $0.id == caseID }) else { return false }
        guard index > 0 else { return true }
        return (best[ordered[index - 1].id]?.stars ?? 0) >= 1
    }

    var totalStars: Int { best.values.reduce(0) { $0 + $1.stars } }
}
