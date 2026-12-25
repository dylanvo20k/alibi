// AlibiTests/Core/ResetProgressColdCaseTests.swift
// Reset Progress (D22) takes the Cold Case results, the streak and the unlock with the campaign's progress.
// The generated case files stay.
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct ResetProgressColdCaseTests {
    func result(_ caseID: String, stars: Int) -> CaseResult {
        CaseResult(caseID: caseID, outcome: .solved, stars: stars, groupsSatisfied: stars, groupsTotal: 3,
                   questionsUsed: 11, parQuestions: 13, evidenceFound: 5, evidenceTotal: 5, reopened: false,
                   strongestHint: nil, modifiers: [])
    }

    /// A store with file saves in a directory of its own, so its cold cases sit beside them.
    func makeStore(_ directory: URL) -> GameStore {
        CoreFixtures.store(saves: FileSaveStore(directory: directory))
    }

    /// Plays the state the report describes: case 3 closed, today's and yesterday's cold cases solved.
    func fill(_ store: GameStore) throws {
        let model = store.features.coldCases
        let today = try #require(model.today)
        let yesterday = try #require(model.shelf.first)
        model.record(result(today.caseFile.id, stars: 3), caseFile: today.caseFile)
        model.record(result(yesterday.caseFile.id, stars: 2), caseFile: yesterday.caseFile)
        var campaign = try CoreFixtures.caseFile(CoreFixtures.halley)
        campaign.meta.order = ColdCaseModel.unlockAfterCase
        model.record(result(campaign.id, stars: 2), caseFile: campaign)
    }

    @Test func resetClearsTheResultsTheStreakAndTheUnlock() async throws {
        let directory = CoreFixtures.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(directory)
        let model = store.features.coldCases
        let disk = ColdCaseStore(directory: try #require(model.directory))
        await model.refresh(store: store)
        try fill(store)
        let today = try #require(model.today)
        #expect(model.streak == 2)
        #expect(model.isUnlocked)
        #expect(model.today?.record?.stars == 3)
        #expect(disk.loadLog().records.count == 2)

        store.resetProgress()

        #expect(model.log == ColdCaseLog())
        #expect(model.streak == 0)
        #expect(model.today?.record == nil)
        #expect(model.shelf.allSatisfy { $0.record == nil })
        #expect(disk.loadLog() == ColdCaseLog(), "the old results are still on disk")
        // With three or more playable cases the drawer waits for case 3 again.
        let playable = store.availableCases().filter { $0.meta.order > 0 }.count
        #expect(model.isUnlocked == model.unlockRule(playableCampaignCases: playable, caseThreeClosed: false))
        if playable >= ColdCaseModel.unlockAfterCase { #expect(!model.isUnlocked) }
        // The generated files stay, and the shelf is still there to be played.
        #expect(model.status == .ready)
        #expect(model.today?.caseFile.id == today.caseFile.id)
        #expect(FileManager.default.fileExists(atPath: disk.url(for: today.day).path(percentEncoded: false)))

        // A relaunch finds nothing either.
        let relaunched = makeStore(directory)
        await relaunched.features.coldCases.refresh(store: relaunched)
        #expect(relaunched.features.coldCases.log == ColdCaseLog())
        #expect(relaunched.features.coldCases.streak == 0)
        if playable >= ColdCaseModel.unlockAfterCase { #expect(!relaunched.features.coldCases.isUnlocked) }

        // And the log works again afterwards.
        model.record(result(today.caseFile.id, stars: 1), caseFile: today.caseFile)
        #expect(model.streak == 1)
        #expect(disk.loadLog().record(for: today.day)?.stars == 1)
    }

    /// A reset while the shelf is loading: the log that load read from disk must not come back with it.
    @Test func resetDuringALoadDoesNotBringTheOldLogBack() async throws {
        let directory = CoreFixtures.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(directory)
        let model = store.features.coldCases
        let disk = ColdCaseStore(directory: try #require(model.directory))
        var old = ColdCaseLog()
        old.record(.init(outcome: .solved, stars: 3, questions: 9), for: model.todayDay)
        old.closedCampaignOrders = [1, 2, 3]
        try disk.saveLog(old)

        let refresh = Task { await model.refresh(store: store) }
        while model.status == .idle { await Task.yield() }
        // Let the loader get as far as it likes: reset before, during or after its read of the log.
        try await Task.sleep(for: .milliseconds(5))
        store.resetProgress()
        await refresh.value

        #expect(model.status == .ready)
        #expect(model.log == ColdCaseLog())
        #expect(model.today?.record == nil)
        #expect(model.streak == 0)
        #expect(disk.loadLog() == ColdCaseLog())
    }

    @Test func resetAlsoClearsTheCampaignAsBefore() async throws {
        let directory = CoreFixtures.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(directory)
        try store.startCase(id: CoreFixtures.halley)
        store.beginInvestigation()
        let file = try #require(store.caseFile)
        store.take(try #require(file.evidence.first).id)
        let entry = try #require(store.state?.notebook.first)
        await store.accuse(Accusation(culprit: file.solution.culprit, cited: [entry], theory: ""))
        #expect(store.progress.isClosed(file.id))
        #expect(store.features.coldCases.log.closedCampaignOrders.contains(file.meta.order))

        store.resetProgress()

        #expect(store.phase == .title)
        #expect(store.progress == ProgressState())
        #expect(store.features.coldCases.log.closedCampaignOrders.isEmpty)
    }
}
