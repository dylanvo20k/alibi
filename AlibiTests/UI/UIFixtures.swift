// AlibiTests/UI/UIFixtures.swift
// Shared fixtures for the front-of-house tests: the bundled campaign, results, and a fake campaign source.
import Foundation
@testable import Alibi

enum UIFixtures {
    static let campaignIDs = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup"]

    /// Every bundled case, playable or not, in campaign order.
    static func campaign() throws -> [CaseFile] {
        try campaignIDs.map { try CaseRepository().loadCase(id: $0) }
    }

    static func halley() throws -> CaseFile { try CaseRepository().loadCase(id: "halley-lens") }

    static func result(_ caseID: String, stars: Int, outcome: Outcome = .solved, questions: Int = 12, par: Int = 14,
                       groups: (Int, Int) = (3, 3), evidence: (Int, Int) = (5, 5), reopened: Bool = false,
                       hint: HintStrength? = nil, modifiers: CaseModifiers = []) -> CaseResult {
        CaseResult(caseID: caseID, outcome: outcome, stars: stars, groupsSatisfied: groups.0, groupsTotal: groups.1,
                   questionsUsed: questions, parQuestions: par, evidenceFound: evidence.0, evidenceTotal: evidence.1,
                   reopened: reopened, strongestHint: hint, modifiers: modifiers)
    }

    @MainActor static func store() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository(),
                  revealBeatDuration: .zero)
    }

    /// A private defaults suite, emptied first.
    static func defaults(_ name: String = #function) -> UserDefaults {
        let suite = "alibi.tests.ui.\(name)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}

enum CampaignError: Error, Equatable { case noSave, noNextCase }

/// A campaign source the tests set up by hand.
@MainActor final class FakeCampaign: CampaignSource {
    var cases: [CaseFile]
    var progress = ProgressState()
    var currentCaseID: String?
    var savedCase: SavedCaseSummary?
    var saves: Set<String> = []
    var hints = true
    var tutorialCompleted = false
    var lastResult: CaseResult?
    var pendingWrongVerdict = false
    var canSaveAndExit = false
    var played: [(String, Bool)] = []
    var calls: [String] = []
    var failsToPlay = false

    init(cases: [CaseFile]) { self.cases = cases }

    func hasSave(_ caseID: String) -> Bool { saves.contains(caseID) }

    func play(caseID: String, resume: Bool) throws {
        if failsToPlay { throw CampaignError.noSave }
        played.append((caseID, resume))
        currentCaseID = caseID
    }

    func continueLastGame() throws {
        guard let savedCase else { throw CampaignError.noSave }
        try play(caseID: savedCase.caseID, resume: true)
    }

    func playNextCase() throws { calls.append("next") }
    func saveAndExit() { calls.append("saveAndExit") }
    func reopenCase() { calls.append("reopen") }
    func showSolution() { calls.append("showSolution") }
    func leaveCase() { calls.append("leave"); currentCaseID = nil }
    func showCases() { calls.append("showCases") }
    func showTitle() { calls.append("showTitle") }
    func resetProgress() { calls.append("reset"); progress = ProgressState() }
}
