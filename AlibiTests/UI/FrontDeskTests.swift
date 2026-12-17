// AlibiTests/UI/FrontDeskTests.swift
// The front of house's navigation and the provisional campaign over today's store.
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite struct FrontDeskTests {
    @Test func browsingClampsToTheCards() throws {
        let desk = FrontDesk(campaign: FakeCampaign(cases: try UIFixtures.campaign()))
        #expect(desk.screen == .title)
        desk.openCases()
        #expect(desk.screen == .cases)
        #expect(desk.browsedCaseID == "halley-lens")
        desk.browse(by: -1)
        #expect(desk.browsedCaseID == "halley-lens")
        desk.browse(by: 2)
        #expect(desk.browsedCaseID == "prompt-book")
        desk.browse(by: 9)
        #expect(desk.browsedCaseID == "wren-chart")
        desk.backToTitle()
        #expect(desk.screen == .title)
    }

    @Test func lockedCardsDoNotOpen() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        let desk = FrontDesk(campaign: campaign)
        let cards = desk.cards
        desk.open(cards[1])
        #expect(campaign.played.isEmpty)
        desk.open(cards[0])
        #expect(campaign.played.map(\.0) == ["halley-lens"])
        #expect(campaign.played.map(\.1) == [false])
    }

    @Test func aSavedCaseResumes() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        campaign.saves = ["halley-lens"]
        campaign.savedCase = SavedCaseSummary(caseID: "halley-lens", title: "The Halley Lens", questionsUsed: 12)
        let desk = FrontDesk(campaign: campaign)
        #expect(desk.cards[0].status == .resume)
        desk.open(desk.cards[0])
        #expect(campaign.played.last?.1 == true)
        desk.continueLastGame()
        #expect(campaign.played.count == 2)
        #expect(campaign.savedCase?.line == "The Halley Lens · 12 questions used")
        #expect(SavedCaseSummary(caseID: "x", title: "X", questionsUsed: 1).line == "X · 1 question used")
    }

    @Test func failuresLeaveANotice() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        campaign.failsToPlay = true
        let desk = FrontDesk(campaign: campaign)
        desk.open(desk.cards[0])
        #expect(desk.notice != nil)
        campaign.failsToPlay = false
        desk.open(desk.cards[0])
        #expect(desk.notice == nil)
    }

    @Test func leavingForCasesLandsOnTheNextOpenCase() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        let desk = FrontDesk(campaign: campaign)
        campaign.currentCaseID = "halley-lens"
        desk.leaveForCases(from: "halley-lens")
        #expect(desk.screen == .cases)
        #expect(desk.browsedCaseID == "halley-lens", "Case 2 is still locked")
        campaign.progress.record(UIFixtures.result("halley-lens", stars: 2))
        desk.leaveForCases(from: "halley-lens")
        #expect(desk.browsedCaseID == "kestrel-violin")
        #expect(campaign.calls.filter { $0 == "leave" }.count == 2)
    }

    @Test func pauseActions() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        let desk = FrontDesk(campaign: campaign)
        campaign.currentCaseID = "halley-lens"
        desk.isPauseOpen = true
        desk.restartCase()
        #expect(campaign.played.last?.0 == "halley-lens")
        #expect(campaign.played.last?.1 == false)
        #expect(!desk.isPauseOpen)
        desk.isPauseOpen = true
        desk.saveAndExit()
        #expect(campaign.calls.contains("saveAndExit"))
        #expect(desk.screen == .cases)
        #expect(!desk.isPauseOpen)
    }

    @Test func resetReturnsToTheTitle() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        let desk = FrontDesk(campaign: campaign)
        desk.openCases()
        desk.isSettingsOpen = true
        desk.resetProgress()
        #expect(campaign.calls.contains("reset"))
        #expect(desk.screen == .title)
        #expect(!desk.isSettingsOpen)
        #expect(desk.browsedCaseID == nil)
    }

    @Test func previewCasesAreListedLockedAndInOrder() throws {
        let all = try UIFixtures.campaign()
        let desk = FrontDesk(campaign: FakeCampaign(cases: [all[0]]), previewCases: all)
        #expect(desk.cards.map(\.id) == UIFixtures.campaignIDs)
        #expect(desk.cards.dropFirst().allSatisfy { $0.status == .preparing })
        #expect(desk.maximumStars == 3, "Only playable cases count towards the stars")
    }

    @Test func stagedCaseFollowsTheScreen() throws {
        let all = try UIFixtures.campaign()
        let campaign = FakeCampaign(cases: all)
        let desk = FrontDesk(campaign: campaign)
        #expect(desk.stagedCaseID == "halley-lens")
        campaign.progress.record(UIFixtures.result("halley-lens", stars: 3))
        desk.openCases()
        desk.browsedCaseID = "kestrel-violin"
        #expect(desk.stagedCaseID == "kestrel-violin")
        desk.browsedCaseID = "wren-chart"
        #expect(desk.stagedCaseID == "halley-lens", "A locked case is not staged")
    }

    @Test func nextCaseNeedsAnUnlock() throws {
        let campaign = FakeCampaign(cases: try UIFixtures.campaign())
        #expect(campaign.nextCase(after: "halley-lens")?.id == "kestrel-violin")
        #expect(!campaign.canPlayNext(after: "halley-lens"))
        campaign.progress.record(UIFixtures.result("halley-lens", stars: 1, outcome: .rightCulpritWeakCase))
        #expect(campaign.canPlayNext(after: "halley-lens"))
        #expect(campaign.nextCase(after: "wren-chart") == nil)
        #expect(!campaign.canPlayNext(after: "wren-chart"))
    }
}

@MainActor @Suite struct ProvisionalCampaignTests {
    @Test func settingsPersistInTheGivenDefaults() {
        let defaults = UIFixtures.defaults()
        let store = UIFixtures.store()
        let campaign = ProvisionalCampaign(store: store, defaults: defaults)
        #expect(campaign.hints)
        #expect(!campaign.tutorialCompleted)
        campaign.hints = false
        campaign.tutorialCompleted = true
        let again = ProvisionalCampaign(store: store, defaults: defaults)
        #expect(!again.hints)
        #expect(again.tutorialCompleted)
    }

    @Test func listsOnlyPlayableCases() {
        let store = UIFixtures.store()
        let campaign = ProvisionalCampaign(store: store, defaults: UIFixtures.defaults())
        #expect(campaign.cases.map(\.id) == store.availableCases().map(\.id))
        #expect(campaign.savedCase == nil)
        #expect(!campaign.canSaveAndExit)
        #expect(!campaign.pendingWrongVerdict)
        #expect(throws: CampaignError.noSave) { try campaign.continueLastGame() }
    }

    @Test func recordsEachVerdictOnce() async throws {
        let store = UIFixtures.store()
        let campaign = ProvisionalCampaign(store: store, defaults: UIFixtures.defaults())
        try campaign.play(caseID: "halley-lens", resume: false)
        #expect(campaign.currentCaseID == "halley-lens")
        #expect(campaign.lastResult == nil)
        try await ShellAutoplay.run(store, through: .verdict)
        campaign.syncVerdict()
        campaign.syncVerdict()
        let result = try #require(campaign.lastResult)
        #expect(result.caseID == "halley-lens")
        #expect(result.outcome == .solved)
        #expect(campaign.progress.best["halley-lens"] == result)
        #expect(campaign.progress.lastPlayed == "halley-lens")

        campaign.leaveCase()
        campaign.syncVerdict()
        #expect(campaign.currentResult == nil)
        #expect(campaign.currentCaseID == nil)

        campaign.resetProgress()
        #expect(campaign.progress == ProgressState())
    }

    @Test func nextCaseThrowsWhenThereIsNone() throws {
        let store = UIFixtures.store()
        let campaign = ProvisionalCampaign(store: store, defaults: UIFixtures.defaults())
        #expect(throws: CampaignError.noNextCase) { try campaign.playNextCase() }
    }
}

@Suite struct SettingsTests {
    @Test func resetAsksTwice() {
        var reset = ResetConfirmation()
        #expect(reset.confirm() == false, "Nothing to confirm before asking")
        reset.begin()
        #expect(reset.isAsking)
        #expect(reset.confirm() == false)
        #expect(reset.isConfirming)
        #expect(reset.confirm() == true)
        #expect(reset.stage == .idle)
        reset.begin()
        reset.cancel()
        #expect(reset.stage == .idle)
        reset.begin()
        reset.isAsking = false
        #expect(reset.stage == .idle)
    }

    @Test func hintsFooterNamesCasesWithoutTheTell() throws {
        let cases = try UIFixtures.campaign()
        let footer = SettingsCopy.hintsFooter(cases: cases)
        let noTell = cases.filter { !$0.meta.tellAllowed }.map(\.title)
        #expect(!noTell.isEmpty)
        for title in noTell { #expect(footer.contains(title)) }
        #expect(try SettingsCopy.hintsFooter(cases: [UIFixtures.halley()]).hasSuffix("unasked."))
    }

    @Test func versionReadsTheBundle() {
        #expect(!SettingsCopy.version(.main).isEmpty)
    }

    @Test func briefingNamesThePlace() throws {
        #expect(try BriefingCard.searchLine(UIFixtures.halley())
                == "Search Pinecrest Observatory for 5 clues. Tap anything that glints, then take it for your notebook.")
        let kestrel = try CaseRepository().loadCase(id: "kestrel-violin")
        #expect(BriefingCard.searchLine(kestrel).hasPrefix("Search the Aurora Limited"))
    }

    @Test func roomNamesPreferTheLayout() throws {
        #expect(RoomID.spelled("conductorCabin") == "Conductor cabin")
        #expect(RoomID(rawValue: "luggageVan").displayName == "Luggage van")
        let halley = try #require(try DioramaCatalog.blueprint(for: UIFixtures.halley())?.layout)
        for room in halley.orderedRooms {
            #expect(!room.displayName(in: halley).isEmpty)
        }
    }

    @Test func roomGroupsSplitByWing() {
        let box = SceneLayout.Box(center: .zero, size: .one)
        var layout = SceneLayout(bounds: box, rooms: [RoomID("a"): box, RoomID("b"): box, RoomID("c"): box],
                                 suspects: [:], suspectRoom: [:], evidence: [:], evidenceRoom: [:],
                                 hidingPlace: box, prizeHome: box)
        layout.roomOrder = [RoomID("a"), RoomID("b"), RoomID("c")]
        #expect(RoomGroups.make(layout: layout) == [RoomGroups(wing: nil, rooms: layout.roomOrder)])
        layout.wings = [WingID(rawValue: "east"), WingID(rawValue: "west")]
        layout.roomWing = [RoomID("a"): WingID(rawValue: "east"), RoomID("c"): WingID(rawValue: "west")]
        #expect(RoomGroups.make(layout: layout) == [
            RoomGroups(wing: WingID(rawValue: "east"), rooms: [RoomID("a")]),
            RoomGroups(wing: WingID(rawValue: "west"), rooms: [RoomID("c")]),
            RoomGroups(wing: nil, rooms: [RoomID("b")]),
        ])
    }
}
