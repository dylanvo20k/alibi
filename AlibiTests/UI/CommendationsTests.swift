// AlibiTests/UI/CommendationsTests.swift
// Commendations are awarded only for what the engine can verify (PLAN-GAME 1.3).
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite struct CommendationsTests {
    @Test func idsAreUniqueAndTitled() {
        let ids = Commendations.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(Commendations.all.allSatisfy { !$0.title.isEmpty && $0.detail.hasSuffix(".") })
        #expect(Commendations.commendation("under-par")?.title == "Under Par")
        #expect(Commendations.commendation("nope") == nil)
    }

    @Test func aCleanSolveEarnsTheRightOnes() async throws {
        let store = UIFixtures.store()
        try await ShellAutoplay.run(store, through: .verdict)
        let caseFile = try #require(store.caseFile)
        let state = try #require(store.state)
        let result = try #require(Scoring.result(for: caseFile, state: state, record: PlayRecord()))
        var progress = ProgressState()
        progress.record(result)
        let earned = Set(Commendations.earned(caseFile: caseFile, state: state, result: result, progress: progress,
                                              campaign: try UIFixtures.campaign()).map(\.id))
        #expect(earned.contains("closed"))
        #expect(earned.contains("first-try"))
        #expect(earned.contains("alone"))
        #expect(earned.contains("every-clue"))
        #expect(!earned.contains("sealed"))
        #expect(!earned.contains("campaign"), "Four cases are still open")
        #expect(earned.contains("every-story") == Commendations.brokeEveryStory(caseFile: caseFile, state: state))
        #expect(earned.contains("under-par") == (result.questionsUsed <= result.parQuestions))
    }

    @Test func wrongCulpritEarnsNoSolveCommendations() async throws {
        let store = UIFixtures.store()
        try await ShellAutoplay.run(store, through: .verdict)
        let caseFile = try #require(store.caseFile)
        let state = try #require(store.state)
        let wrong = UIFixtures.result(caseFile.id, stars: 0, outcome: .wrongCulprit, evidence: (2, 5))
        let earned = Commendations.earned(caseFile: caseFile, state: state, result: wrong, progress: ProgressState(),
                                          campaign: [])
        #expect(!earned.contains { ["closed", "under-par", "alone", "first-try", "hard-boiled", "every-clue"].contains($0.id) })
    }

    @Test func campaignCommendationsNeedEveryCase() async throws {
        let store = UIFixtures.store()
        try await ShellAutoplay.run(store, through: .verdict)
        let caseFile = try #require(store.caseFile)
        let state = try #require(store.state)
        let campaign = try UIFixtures.campaign()
        var progress = ProgressState()
        for file in campaign { progress.record(UIFixtures.result(file.id, stars: 3)) }
        let result = UIFixtures.result(caseFile.id, stars: 3, modifiers: [.noTell])
        let ids = Set(Commendations.earned(caseFile: caseFile, state: state, result: result, progress: progress,
                                           campaign: campaign).map(\.id))
        #expect(ids.isSuperset(of: ["campaign", "perfect-campaign", "hard-boiled", "sealed"]))
        let fresh = Commendations.new(Commendations.all, held: ["closed"])
        #expect(!fresh.contains { $0.id == "closed" })
        #expect(fresh.count == Commendations.all.count - 1)
    }
}
