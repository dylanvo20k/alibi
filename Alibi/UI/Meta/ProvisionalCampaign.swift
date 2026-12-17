// UI/Meta/ProvisionalCampaign.swift
// The campaign over today's store, until CORE's campaign surface lands (docs/specs/UI.md section 1).
// Progress lives for the launch; the two settings the front of house owns the UI for persist in
// `UserDefaults`. There are no saves, so Continue and Save and Exit stay hidden, and a wrong culprit
// still plays the full reveal. Replaced by a forwarding adapter at integration (section 9).
import Foundation
import Observation

enum CampaignError: Error, Equatable { case noSave, noNextCase }

@MainActor @Observable final class ProvisionalCampaign: CampaignSource {
    struct Settings: Codable, Equatable {
        var hints = true
        var tutorialCompleted = false
    }

    static let settingsKey = "AlibiFrontSettings"

    @ObservationIgnored private unowned let store: GameStore
    @ObservationIgnored private let defaults: UserDefaults
    private(set) var progress = ProgressState()
    private var settings: Settings {
        didSet { save() }
    }

    init(store: GameStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.settingsKey),
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = decoded
        } else {
            settings = Settings()
        }
        watchVerdict()
    }

    /// Records each verdict as it arrives, without the shell having to forward it.
    private func watchVerdict() {
        withObservationTracking {
            _ = store.state?.verdict != nil
            _ = store.caseFile?.id
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.syncVerdict()
                self?.watchVerdict()
            }
        }
    }

    // MARK: CampaignSource

    var cases: [CaseFile] { store.availableCases() }
    var currentCaseID: String? { store.caseFile?.id }
    var savedCase: SavedCaseSummary? { nil }
    func hasSave(_ caseID: String) -> Bool { false }

    var hints: Bool {
        get { settings.hints }
        set { settings.hints = newValue }
    }

    var tutorialCompleted: Bool {
        get { settings.tutorialCompleted }
        set { settings.tutorialCompleted = newValue }
    }

    var lastResult: CaseResult? {
        guard let id = store.caseFile?.id, store.state?.verdict != nil else { return nil }
        return currentResult ?? progress.best[id]
    }

    var pendingWrongVerdict: Bool { false }
    var canSaveAndExit: Bool { false }

    func play(caseID: String, resume: Bool) throws {
        try store.startCase(id: caseID)
    }

    func continueLastGame() throws { throw CampaignError.noSave }

    func playNextCase() throws {
        guard let id = store.caseFile?.id, let next = nextCase(after: id), isUnlocked(next.id) else {
            throw CampaignError.noNextCase
        }
        try store.startCase(id: next.id)
    }

    func saveAndExit() {}
    func reopenCase() {}
    func showSolution() {}

    func leaveCase() {
        store.restart()
    }

    func resetProgress() {
        progress = ProgressState()
        currentResult = nil
        settings.tutorialCompleted = false
        store.restart()
    }

    // MARK: Recording

    /// The result of the verdict on screen, as recorded.
    private(set) var currentResult: CaseResult?

    /// Scores the store's verdict once and keeps the better result. Call whenever the verdict comes or goes:
    /// a game without a verdict clears the current result, so the next verdict is recorded again.
    func syncVerdict() {
        guard let caseFile = store.caseFile, let state = store.state, state.verdict != nil else {
            currentResult = nil
            return
        }
        guard currentResult == nil,
              let result = Scoring.result(for: caseFile, state: state, record: PlayRecord()) else { return }
        currentResult = result
        progress.record(result)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: Self.settingsKey) }
    }
}
