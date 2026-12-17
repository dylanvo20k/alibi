// UI/Meta/StoreCampaign.swift
// The campaign as the store keeps it (docs/specs/UI.md section 9): every member forwards to the store's
// campaign surface, so progress, saves, settings and the wrong-culprit choice live in one place.
import Foundation

@MainActor final class StoreCampaign: CampaignSource {
    private unowned let store: GameStore

    init(store: GameStore) {
        self.store = store
    }

    var cases: [CaseFile] { store.availableCases() }
    var progress: ProgressState { store.progress }
    var currentCaseID: String? { store.caseFile?.id }

    var savedCase: SavedCaseSummary? {
        store.continueSummary.map {
            SavedCaseSummary(caseID: $0.caseID, title: $0.title, questionsUsed: $0.questionsUsed)
        }
    }

    func hasSave(_ caseID: String) -> Bool { store.hasSave(caseID) }

    var hints: Bool {
        get { store.settings.hints }
        set { store.settings.hints = newValue }
    }

    var tutorialCompleted: Bool {
        get { store.settings.tutorialCompleted }
        set { store.settings.tutorialCompleted = newValue }
    }

    var lastResult: CaseResult? { store.lastResult }
    var pendingWrongVerdict: Bool { store.pendingWrongVerdict }
    /// A case in play is autosaved, so it can always be left and resumed.
    var canSaveAndExit: Bool { store.caseFile != nil && store.phase != .verdict }

    func play(caseID: String, resume: Bool) throws {
        try store.play(caseID: caseID, resume: resume, modifiers: [])
    }

    func continueLastGame() throws { try store.continueLastGame() }
    func playNextCase() throws { try store.playNextCase() }
    func saveAndExit() { store.saveAndExit() }
    func reopenCase() { store.reopenCase() }
    func showSolution() { store.showSolution() }
    func leaveCase() { store.openCabinet() }
    func showCases() { if store.phase != .cabinet { store.openCabinet() } }
    func showTitle() { if store.phase != .title { store.backToTitle() } }
    func resetProgress() { store.resetProgress() }
}
