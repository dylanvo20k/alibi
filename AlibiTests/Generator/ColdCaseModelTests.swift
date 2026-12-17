// AlibiTests/Generator/ColdCaseModelTests.swift
// The drawer's model: the shelf, opening a day, recording a verdict once, the unlock rule.
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct ColdCaseModelTests {
    nonisolated static let noon = Date(timeIntervalSince1970: 1_797_422_400)   // 2026-12-16 12:00 UTC

    func makeStore() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository(),
                  revealBeatDuration: .milliseconds(1))
    }

    func makeModel(_ directory: URL) -> ColdCaseModel {
        ColdCaseModel(directory: directory, now: { Self.noon })
    }

    @Test func refreshBuildsTodayAndTheSixDaysBefore() async throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeModel(directory)
        let store = makeStore()
        await model.refresh(store: store)
        #expect(model.status == .ready)
        // The drawer opens at once while the campaign is short, and after case 3 once it is not.
        let playable = store.availableCases().filter { $0.meta.order > 0 }.count
        #expect(model.isUnlocked == model.unlockRule(playableCampaignCases: playable))
        let today = try #require(model.today)
        #expect(today.day == ColdCaseDay(date: Self.noon))
        #expect(model.shelf.count == ColdCaseModel.shelfLength - 1)
        #expect(model.shelf.map(\.day) == Array(today.day.shelf().dropFirst()))
        // Scripted mode never types: the template is the file.
        #expect(model.writingProgress == nil)
        #expect(today.caseFile.briefing == today.stored.generated.caseFile.briefing)
        // Only the stageable location is offered today.
        if !DioramaBuilder.isAvailable {
            #expect(([today] + model.shelf).allSatisfy { $0.stored.generated.templateID == "observatory" })
        }
    }

    @Test func openingAndAVerdictAreRecordedOnce() async throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeModel(directory)
        let store = makeStore()
        await model.refresh(store: store)
        let today = try #require(model.today)
        model.open(today, in: store)
        #expect(store.caseFile?.id == today.caseFile.id)
        #expect(model.activeDay == today.day)

        store.beginInvestigation()
        let item = try #require(today.caseFile.evidence.first).id
        store.take(item)
        let entry = try #require(store.state?.notebook.first)
        let innocent = try #require(today.caseFile.suspects.first { $0.id != today.caseFile.solution.culprit }).id
        await store.accuse(Accusation(culprit: innocent, cited: [entry], theory: ""))
        #expect(store.state?.verdict != nil)

        model.handle(.verdictReached(try #require(store.state?.verdict)), store: store)
        model.recordVerdict(in: store)     // the bridge path: counted once
        let record = try #require(model.log.record(for: today.day))
        #expect(record.outcome == .wrongCulprit && record.stars == 0)
        #expect(model.today?.record == record)
        #expect(model.streak == 0)

        // A better result later replaces it, and the log is on disk.
        model.record(CaseResult(caseID: today.caseFile.id, outcome: .solved, stars: 3, groupsSatisfied: 3, groupsTotal: 3,
                                questionsUsed: 11, parQuestions: 13, evidenceFound: 5, evidenceTotal: 5, reopened: false,
                                strongestHint: nil, modifiers: []), caseFile: today.caseFile)
        #expect(model.log.record(for: today.day)?.stars == 3)
        #expect(model.streak == 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(ColdCaseStore(directory: directory).loadLog().record(for: today.day)?.stars == 3)
    }

    @Test func theDrawerOpensAfterCaseThree() throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeModel(directory)
        #expect(model.unlockRule(playableCampaignCases: 1), "a short campaign keeps the drawer open")
        #expect(!model.unlockRule(playableCampaignCases: 5))
        #expect(model.unlockRule(playableCampaignCases: 5, caseThreeClosed: true), "the campaign's record also opens it")
        var campaign = try CaseRepository().loadCase(id: "halley-lens")
        campaign.meta.order = 3
        model.record(CaseResult(caseID: campaign.id, outcome: .solved, stars: 2, groupsSatisfied: 2, groupsTotal: 3,
                                questionsUsed: 15, parQuestions: 14, evidenceFound: 5, evidenceTotal: 5, reopened: false,
                                strongestHint: nil, modifiers: []), caseFile: campaign)
        #expect(model.unlockRule(playableCampaignCases: 5))
    }

    /// A case 3 closed in an earlier launch is only in the log on disk: the first refresh must read it.
    @Test func theDrawerStaysOpenAfterARelaunch() async throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var log = ColdCaseLog()
        log.closedCampaignOrders = [1, 2, 3]
        try ColdCaseStore(directory: directory).saveLog(log)
        let model = makeModel(directory)
        let store = makeStore()
        await model.refresh(store: store)
        #expect(model.status == .ready)
        #expect(model.isUnlocked)
    }

    @Test func entriesAreFoundByCaseID() async throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeModel(directory)
        await model.refresh(store: makeStore())
        let last = try #require(model.shelf.last)
        #expect(model.entry(for: last.caseFile.id)?.day == last.day)
        #expect(model.entry(for: "halley-lens") == nil)
    }
}
