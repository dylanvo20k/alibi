// Engine/Commendations.swift
// Commendations (PLAN-GAME 1.3): small honours for things the engine can verify from the case, the finished
// game and the result. Owned by UI. Pure Foundation; awarding them into `ProgressState.commendations` is the
// campaign's job, showing them is the results card's.
import Foundation

struct Commendation: Hashable, Sendable, Identifiable {
    var id: String
    var title: String
    var detail: String
}

enum Commendations {
    /// Every commendation, in display order.
    static let all: [Commendation] = [
        Commendation(id: "closed", title: "Case Closed", detail: "Solve a case."),
        Commendation(id: "hard-boiled", title: "Hard-boiled", detail: "Earn three stars on a case."),
        Commendation(id: "under-par", title: "Under Par", detail: "Solve a case at or under its par."),
        Commendation(id: "economy", title: "Economy of Words", detail: "Solve a case using half its par or less."),
        Commendation(id: "every-clue", title: "Thorough", detail: "Find every clue in a case."),
        Commendation(id: "every-story", title: "Nothing Left Standing", detail: "Break every false story in a case."),
        Commendation(id: "contradiction", title: "Two Stories", detail: "Catch two statements contradicting each other."),
        Commendation(id: "alone", title: "On My Own", detail: "Solve a case without a single hint."),
        Commendation(id: "first-try", title: "First Try", detail: "Solve a case without reopening it."),
        Commendation(id: "sealed", title: "Under Seal", detail: "Close a case with a replay modifier."),
        Commendation(id: "campaign", title: "The Whole File", detail: "Close every case."),
        Commendation(id: "perfect-campaign", title: "Spotless Record", detail: "Earn three stars on every case."),
    ]

    static func commendation(_ id: String) -> Commendation? { all.first { $0.id == id } }

    /// The commendations this finished game earns, in display order. `progress` is the campaign after this
    /// result was recorded; `campaign` is the list of campaign cases (for the whole-campaign ones).
    static func earned(caseFile: CaseFile, state: GameState, result: CaseResult, progress: ProgressState,
                       campaign: [CaseFile]) -> [Commendation] {
        var ids = Set<String>()
        let solved = result.outcome == .solved
        if solved {
            ids.insert("closed")
            if result.parQuestions > 0, result.questionsUsed <= result.parQuestions { ids.insert("under-par") }
            if result.parQuestions > 0, result.questionsUsed * 2 <= result.parQuestions { ids.insert("economy") }
            if state.hints.used == 0 { ids.insert("alone") }
            if !result.reopened { ids.insert("first-try") }
            if !result.modifiers.isEmpty { ids.insert("sealed") }
        }
        if result.stars >= CaseScore.maxStars { ids.insert("hard-boiled") }
        if result.evidenceTotal > 0, result.evidenceFound >= result.evidenceTotal { ids.insert("every-clue") }
        if brokeEveryStory(caseFile: caseFile, state: state) { ids.insert("every-story") }
        if state.notebook.contains(where: { if case .contradiction = $0.content { true } else { false } }) {
            ids.insert("contradiction")
        }
        let listed = campaign.filter { $0.meta.order > 0 }
        if !listed.isEmpty, listed.allSatisfy({ (progress.best[$0.id]?.stars ?? 0) >= 1 }) { ids.insert("campaign") }
        if !listed.isEmpty, listed.allSatisfy({ (progress.best[$0.id]?.stars ?? 0) >= CaseScore.maxStars }) {
            ids.insert("perfect-campaign")
        }
        return all.filter { ids.contains($0.id) }
    }

    /// Earned now and not held before.
    static func new(_ earned: [Commendation], held: Set<String>) -> [Commendation] {
        earned.filter { !held.contains($0.id) }
    }

    /// True when every lie in the case was broken by a presentation the player made.
    static func brokeEveryStory(caseFile: CaseFile, state: GameState) -> Bool {
        let lies = Set(caseFile.suspects.flatMap(\.memories).compactMap { memory -> MemoryID? in
            if case .lie = memory.policy { return memory.id }
            return nil
        })
        guard !lies.isEmpty else { return false }
        let broken = Set(state.transcripts.values.joined().flatMap { $0.reply?.brokeMemories ?? [] })
        return lies.isSubset(of: broken)
    }
}
