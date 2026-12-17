// UI/Meta/CampaignSource.swift
// What the front of house needs from the campaign (PLAN-GAME 1.1 to 1.5), as one protocol UI owns. The store's
// campaign surface (CORE) implements it through the forwarding adapter `StoreCampaign`.
// See docs/specs/UI.md sections 1 and 9.
import Foundation

/// The game the title's Continue resumes.
struct SavedCaseSummary: Equatable, Sendable {
    var caseID: String
    var title: String
    var questionsUsed: Int

    /// "The Halley Lens · 12 questions used".
    var line: String {
        let used = questionsUsed == 1 ? "1 question used" : "\(questionsUsed) questions used"
        return "\(title) · \(used)"
    }
}

@MainActor protocol CampaignSource: AnyObject {
    /// Playable cases in campaign order. A case without a diorama is never listed.
    var cases: [CaseFile] { get }
    var progress: ProgressState { get }
    /// The case being played, if any.
    var currentCaseID: String? { get }
    /// The game Continue resumes; nil when there is no save.
    var savedCase: SavedCaseSummary? { get }
    func hasSave(_ caseID: String) -> Bool

    /// Hints: the tell, the tutorial coach line, and unasked help (PLAN-GAME 1.5).
    var hints: Bool { get set }
    var tutorialCompleted: Bool { get set }

    /// The result of the case that just closed.
    var lastResult: CaseResult? { get }
    /// A wrong culprit is waiting for Reopen or Show the Solution (D4).
    var pendingWrongVerdict: Bool { get }
    /// Whether the running game can be saved and left (autosave exists).
    var canSaveAndExit: Bool { get }

    func play(caseID: String, resume: Bool) throws
    func continueLastGame() throws
    func playNextCase() throws
    func saveAndExit()
    func reopenCase()
    func showSolution()
    /// Leaves a finished case for the case select.
    func leaveCase()
    /// The front of house moved between the title and the case select (the scene follows).
    func showCases()
    func showTitle()
    /// Deletes progress and every save.
    func resetProgress()
}

extension CampaignSource {
    func isUnlocked(_ caseID: String) -> Bool {
        progress.isUnlocked(caseID, in: cases)
    }

    /// The case after `caseID` in campaign order, if there is one.
    func nextCase(after caseID: String) -> CaseFile? {
        guard let index = cases.firstIndex(where: { $0.id == caseID }), index + 1 < cases.count else { return nil }
        return cases[index + 1]
    }

    /// True when Next Case can be offered after `caseID`.
    func canPlayNext(after caseID: String) -> Bool {
        guard let next = nextCase(after: caseID) else { return false }
        return isUnlocked(next.id)
    }
}
