// AlibiTests/Generator/ColdCaseLogSafetyTests.swift
// The Cold Case log never loses a verdict: one recorded while the shelf is still loading survives the load,
// and two copies of the log merge to the better of each day.
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct ColdCaseLogSafetyTests {
    nonisolated static let noon = ColdCaseModelTests.noon

    func makeStore() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository(),
                  revealBeatDuration: .milliseconds(1))
    }

    func result(_ caseID: String, outcome: Outcome = .solved, stars: Int, questions: Int = 11) -> CaseResult {
        CaseResult(caseID: caseID, outcome: outcome, stars: stars, groupsSatisfied: stars, groupsTotal: 3,
                   questionsUsed: questions, parQuestions: 13, evidenceFound: 5, evidenceTotal: 5, reopened: false,
                   strongestHint: nil, modifiers: [])
    }

    /// A stand-in for the day's cold case: only its ID matters to the log.
    func coldCase(for day: ColdCaseDay) throws -> CaseFile {
        var file = try CaseRepository().loadCase(id: CoreFixtures.halley)
        file.id = ColdCaseID.make(day)
        file.meta = .unlisted
        return file
    }

    @Test func mergingKeepsTheBetterResultOfEachDayAndEveryClosure() {
        let monday = ColdCaseDay(year: 2026, month: 12, day: 14)
        let tuesday = monday.adding(days: 1)
        let wednesday = monday.adding(days: 2)
        var disk = ColdCaseLog()
        disk.record(.init(outcome: .solved, stars: 3, questions: 12), for: monday)
        disk.record(.init(outcome: .wrongCulprit, stars: 0, questions: 9), for: tuesday)
        disk.closedCampaignOrders = [1, 2]
        var memory = ColdCaseLog()
        memory.record(.init(outcome: .solved, stars: 2, questions: 8), for: monday)
        memory.record(.init(outcome: .solved, stars: 2, questions: 14), for: tuesday)
        memory.record(.init(outcome: .solved, stars: 1, questions: 20), for: wednesday)
        memory.closedCampaignOrders = [3]

        let merged = disk.merging(memory)
        #expect(merged.record(for: monday)?.stars == 3)
        #expect(merged.record(for: tuesday)?.stars == 2)
        #expect(merged.record(for: wednesday)?.stars == 1)
        #expect(merged.closedCampaignOrders == [1, 2, 3])
        #expect(memory.merging(disk) == merged, "the order of the two copies does not matter")
        #expect(merged.merging(ColdCaseLog()) == merged)
        // Equal stars: fewer questions wins, whichever side holds it.
        var quick = ColdCaseLog()
        quick.record(.init(outcome: .solved, stars: 3, questions: 10), for: monday)
        #expect(merged.merging(quick).record(for: monday)?.questions == 10)
        #expect(quick.merging(merged).record(for: monday)?.questions == 10)
    }

    /// The race of the full-game report: the refresh reads the log, a verdict is recorded and saved while the
    /// shelf is still being generated, and the refresh then finishes with its older copy. The verdict must
    /// be in the model afterwards, and a later verdict must not write the older copy over it on disk.
    @Test func aVerdictRecordedWhileTheShelfLoadsSurvivesTheRefresh() async throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = ColdCaseStore(directory: directory)
        let today = ColdCaseDay(date: Self.noon)
        let yesterday = today.adding(days: -1)
        var earlier = ColdCaseLog()
        earlier.record(.init(outcome: .solved, stars: 2, questions: 12), for: yesterday)
        earlier.closedCampaignOrders = [1]
        try disk.saveLog(earlier)

        let model = ColdCaseModel(directory: directory, now: { Self.noon })
        let store = makeStore()
        let refresh = Task { await model.refresh(store: store) }

        // The loader reads the log before it prepares the first day, so once today's file is on disk the
        // log has been read, and the six days before it are still to be generated.
        let todayPath = disk.url(for: today).path(percentEncoded: false)
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(30)
        while !FileManager.default.fileExists(atPath: todayPath), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(FileManager.default.fileExists(atPath: todayPath), "today's case was never written")
        try #require(model.status == .loading, "the shelf finished loading before the verdict could be recorded")

        model.record(result(ColdCaseID.make(today), stars: 3), caseFile: try coldCase(for: today))
        #expect(model.log.record(for: today)?.stars == 3)
        await refresh.value

        #expect(model.status == .ready)
        #expect(model.log.record(for: today)?.stars == 3, "the refresh dropped the verdict recorded while it loaded")
        #expect(model.today?.record?.stars == 3)
        #expect(model.streak == 2)
        #expect(model.log.record(for: yesterday)?.stars == 2)
        #expect(model.shelf.first?.record?.stars == 2)
        #expect(model.log.closedCampaignOrders == [1])

        // The next verdict saves the model's log: today's result must still be in it.
        var campaign = try CaseRepository().loadCase(id: CoreFixtures.halley)
        campaign.meta.order = 3
        model.record(result(campaign.id, stars: 2), caseFile: campaign)
        let saved = disk.loadLog()
        #expect(saved.record(for: today)?.stars == 3)
        #expect(saved.record(for: yesterday)?.stars == 2)
        #expect(saved.closedCampaignOrders == [1, 3])
        #expect(saved == model.log)
    }

    /// Before any refresh the model's log is only what it has recorded itself: a verdict then is added to
    /// the log on disk, and a second one keeps the first.
    @Test func verdictsBeforeTheFirstRefreshAddToTheLogOnDisk() throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = ColdCaseStore(directory: directory)
        let today = ColdCaseDay(date: Self.noon)
        var earlier = ColdCaseLog()
        earlier.record(.init(outcome: .solved, stars: 1, questions: 15), for: today.adding(days: -1))
        try disk.saveLog(earlier)

        let model = ColdCaseModel(directory: directory, now: { Self.noon })
        model.record(result(ColdCaseID.make(today), stars: 3), caseFile: try coldCase(for: today))
        var campaign = try CaseRepository().loadCase(id: CoreFixtures.halley)
        campaign.meta.order = 3
        model.record(result(campaign.id, stars: 2), caseFile: campaign)

        let saved = disk.loadLog()
        #expect(saved.record(for: today)?.stars == 3)
        #expect(saved.record(for: today.adding(days: -1))?.stars == 1)
        #expect(saved.closedCampaignOrders == [3])
        #expect(model.streak == 2)
    }
}
