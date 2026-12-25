// AlibiTests/Core/PlayableCampaignTests.swift
// Decision D28: what spans the campaign (the two whole-campaign commendations, Next Case, the unlock chain)
// counts the cases that can be played, never one that is bundled but hidden. Every test adds a hidden case of
// its own to the store's catalog and reads the playable cases from the store, so it holds whichever bundled
// cases have a diorama.
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite struct PlayableCampaignTests {
    /// A bundled case with no diorama, placed in campaign order by `order`.
    static func hiddenCase(id: String, order: Int) -> CaseFile {
        var file = LiveTestFixture.caseFile
        file.id = id
        file.title = "The Hidden File"
        file.meta.order = order
        return file
    }

    /// A store whose catalog ends with a hidden case, and its playable cases.
    static func storeWithAHiddenLastCase() throws -> (store: GameStore, playable: [CaseFile], hidden: CaseFile) {
        let store = CoreFixtures.store()
        let playable = store.availableCases()
        try #require(playable.count >= 2, "the campaign has cases to play")
        let hidden = hiddenCase(id: "zz-hidden-last", order: (store.catalog.map(\.meta.order).max() ?? 0) + 1)
        store.catalog.append(hidden)
        #expect(!DioramaCatalog.hasDiorama(hidden.id))
        #expect(store.catalogCases().last?.id == hidden.id)
        #expect(store.availableCases().map(\.id) == playable.map(\.id))
        return (store, playable, hidden)
    }

    static func close(_ cases: [CaseFile], in store: GameStore, stars: Int = 3) {
        for file in cases { store.progress.record(UIFixtures.result(file.id, stars: stars)) }
    }

    // MARK: Commendations

    @Test func theWholeCampaignIsEveryPlayableCase() async throws {
        let (store, playable, hidden) = try Self.storeWithAHiddenLastCase()
        try await ShellAutoplay.run(store, through: .verdict)
        let caseFile = try #require(store.caseFile)
        let state = try #require(store.state)
        let result = UIFixtures.result(caseFile.id, stars: 3)
        Self.close(playable, in: store)
        #expect(store.progress.best[hidden.id] == nil)

        let campaign = StoreCampaign(store: store)
        let earned = Set(ResultsCard.commendations(result: result, caseFile: caseFile, state: state,
                                                   campaign: campaign).map(\.id))
        #expect(earned.contains("campaign"), "The Whole File needs every case that can be played, no more")
        #expect(earned.contains("perfect-campaign"), "Spotless Record needs three stars on every playable case")

        // The engine's rule itself is unchanged: counted over the whole catalog the hidden case blocks both.
        let overCatalog = Set(Commendations.earned(caseFile: caseFile, state: state, result: result,
                                                   progress: store.progress, campaign: store.catalogCases()).map(\.id))
        #expect(!overCatalog.contains("campaign") && !overCatalog.contains("perfect-campaign"))
    }

    @Test func aPlayableCaseStillOpenWithholdsThem() async throws {
        let (store, playable, _) = try Self.storeWithAHiddenLastCase()
        try await ShellAutoplay.run(store, through: .verdict)
        let caseFile = try #require(store.caseFile)
        let state = try #require(store.state)
        Self.close(Array(playable.dropLast()), in: store)
        let campaign = StoreCampaign(store: store)
        let result = UIFixtures.result(caseFile.id, stars: 3)
        var earned = Set(ResultsCard.commendations(result: result, caseFile: caseFile, state: state,
                                                   campaign: campaign).map(\.id))
        #expect(!earned.contains("campaign") && !earned.contains("perfect-campaign"))

        // Every playable case closed, one of them with two stars: the file is whole, the record is not spotless.
        store.progress.record(UIFixtures.result(try #require(playable.last).id, stars: 2))
        earned = Set(ResultsCard.commendations(result: result, caseFile: caseFile, state: state,
                                               campaign: campaign).map(\.id))
        #expect(earned.contains("campaign"))
        #expect(!earned.contains("perfect-campaign"))
    }

    // MARK: Next Case

    @Test func nextCaseEndsAtTheLastPlayableCase() throws {
        let (store, playable, hidden) = try Self.storeWithAHiddenLastCase()
        let last = try #require(playable.last)
        Self.close(playable, in: store)
        try store.play(caseID: last.id, resume: false)

        // The button is not offered, and the store has nothing to open: never the hidden case.
        let campaign = StoreCampaign(store: store)
        #expect(campaign.nextCase(after: last.id) == nil)
        #expect(!campaign.canPlayNext(after: last.id))
        #expect(store.nextPlayableCase(after: last.id) == nil)
        #expect(throws: GameStore.CaseError.unknown(last.id)) { try store.playNextCase() }
        #expect(store.caseFile?.id == last.id, "the open case is left alone")
        #expect(throws: GameStore.CaseError.noDiorama(hidden.id)) { try store.play(caseID: hidden.id, resume: false) }
    }

    @Test func nextCasePassesOverAHiddenCase() throws {
        let store = CoreFixtures.store()
        let playable = store.availableCases()
        try #require(playable.count >= 2)
        let first = playable[0], second = playable[1]
        // Hidden, and second in campaign order: the same position as the first case, with a later ID.
        let hidden = Self.hiddenCase(id: first.id + "-zz-hidden", order: first.meta.order)
        store.catalog.insert(hidden, at: 1)
        #expect(ProgressState.campaign(store.catalogCases()).prefix(3).map(\.id) == [first.id, hidden.id, second.id])

        try store.play(caseID: first.id, resume: false)
        store.progress.record(UIFixtures.result(first.id, stars: 1, outcome: .rightCulpritWeakCase))

        let campaign = StoreCampaign(store: store)
        #expect(campaign.nextCase(after: first.id)?.id == second.id)
        #expect(campaign.canPlayNext(after: first.id))
        #expect(store.nextPlayableCase(after: first.id)?.id == second.id)
        #expect(store.isUnlocked(second.id), "a hidden case does not hold up the case after it")
        #expect(!store.isUnlocked(hidden.id))
        try store.playNextCase()
        #expect(store.caseFile?.id == second.id)
        #expect(store.phase == .briefing)
    }

    @Test func nextCaseStillNeedsTheCaseBeforeItClosed() throws {
        let store = CoreFixtures.store()
        let playable = store.availableCases()
        try #require(playable.count >= 2)
        let first = playable[0], second = playable[1]
        try store.play(caseID: first.id, resume: false)
        #expect(!StoreCampaign(store: store).canPlayNext(after: first.id))
        #expect(throws: GameStore.CaseError.locked(second.id)) { try store.playNextCase() }
        #expect(store.caseFile?.id == first.id)
    }

    @Test func withNothingPlayedThereIsNoNextCase() {
        let store = CoreFixtures.store()
        #expect(throws: GameStore.CaseError.unknown("")) { try store.playNextCase() }
    }
}
