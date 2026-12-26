// AlibiTests/Core/CampaignContractTests.swift
// The phase 0 contracts: campaign order, the diorama gate, progress, scoring and the seams. Owned by CORE.
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite struct CampaignContractTests {
    static let campaign = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup",
                           "ludgate-negative"]

    func store() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced), repository: CaseRepository())
    }

    @Test func catalogFollowsMetaOrder() {
        let catalog = store().catalogCases()
        #expect(catalog.map(\.id) == Self.campaign)
        #expect(catalog.map(\.meta.order) == [1, 2, 3, 4, 5, 6, 7])
        #expect(catalog.first?.meta.isTutorial == true)
    }

    @Test func onlyCasesWithADioramaArePlayable() throws {
        let store = store()
        let playable = store.availableCases().map(\.id)
        #expect(playable.contains("halley-lens"))
        #expect(playable == Self.campaign.filter(DioramaCatalog.hasDiorama))
        for id in Self.campaign where !DioramaCatalog.hasDiorama(id) {
            #expect(throws: GameStore.CaseError.noDiorama(id)) { try store.startCase(id: id) }
            #expect(store.caseFile == nil)
        }
    }

    @Test func everyPlayableCaseHasItsOwnBlueprint() throws {
        for file in store().availableCases() {
            let blueprint = try #require(DioramaCatalog.blueprint(for: file))
            #expect(blueprint.caseID == file.id)
            #expect(Set(blueprint.layout.suspects.keys) == Set(file.suspects.map(\.id)))
        }
    }

    @Test func halleyLayoutNamesItsRooms() throws {
        let file = try CaseRepository().loadCase(id: "halley-lens")
        let layout = SceneBuilder.halleyLens(caseFile: file).layout
        #expect(layout.orderedRooms == RoomID.halleyLens)
        #expect(layout.briefingRoom == .domeRoom && layout.prizeRoom == .domeRoom && layout.hidingRoom == .archive)
        #expect(layout.roomTitles[.giftShop] == "Gift Shop")
    }

    @Test func roomIDsEncodeAsPlainStrings() throws {
        let data = try JSONEncoder().encode([RoomID("galley")])
        #expect(String(decoding: data, as: UTF8.self) == "[\"galley\"]")
    }

    // MARK: Progress and scoring

    func result(_ id: String, stars: Int, questions: Int = 10) -> CaseResult {
        CaseResult(caseID: id, outcome: stars >= 2 ? .solved : (stars == 1 ? .rightCulpritWeakCase : .wrongCulprit),
                   stars: stars, groupsSatisfied: 2, groupsTotal: 3, questionsUsed: questions, parQuestions: 14,
                   evidenceFound: 5, evidenceTotal: 5, reopened: false, strongestHint: nil, modifiers: [])
    }

    @Test func unlockIsLinear() {
        let catalog = store().catalogCases()
        var progress = ProgressState()
        #expect(progress.isUnlocked("halley-lens", in: catalog))
        #expect(!progress.isUnlocked("kestrel-violin", in: catalog))
        progress.record(result("halley-lens", stars: 0))
        #expect(!progress.isUnlocked("kestrel-violin", in: catalog))
        progress.record(result("halley-lens", stars: 1))
        #expect(progress.isUnlocked("kestrel-violin", in: catalog))
        #expect(!progress.isUnlocked("prompt-book", in: catalog))
    }

    @Test func bestResultIsKept() {
        var progress = ProgressState()
        progress.record(result("halley-lens", stars: 2, questions: 12))
        progress.record(result("halley-lens", stars: 2, questions: 15))
        #expect(progress.best["halley-lens"]?.questionsUsed == 12)
        progress.record(result("halley-lens", stars: 3, questions: 20))
        #expect(progress.best["halley-lens"]?.stars == 3)
        #expect(progress.totalStars == 3)
    }

    @Test func scoringIsNilWithoutAVerdict() throws {
        let file = try CaseRepository().loadCase(id: "halley-lens")
        #expect(Scoring.result(for: file, state: GameState(caseFile: file), record: PlayRecord()) == nil)
        #expect(file.meta.parQuestions == 14)
    }

    @Test func memorySaveStoreDropsAStaleRevision() throws {
        let file = try CaseRepository().loadCase(id: "halley-lens")
        let saves = MemorySaveStore()
        let game = SavedGame(caseID: file.id, caseRevision: 1, phase: .investigation, state: GameState(caseFile: file),
                             minds: [:], record: PlayRecord(), featureData: [:], savedAt: .now)
        try saves.saveGame(game)
        #expect(saves.loadGame(caseID: file.id, revision: 1) != nil)
        #expect(saves.loadGame(caseID: file.id, revision: 2) == nil)
        #expect(saves.loadGame(caseID: file.id, revision: 1) == nil)   // removed on mismatch
    }

    // MARK: Seams

    @Test func emptySeamsChangeNothing() throws {
        let store = store()
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        let file = try #require(store.caseFile)
        store.sceneLayout = SceneBuilder.halleyLens(caseFile: file).layout
        // Case 1 is the tutorial: its coach highlights a target through the seam. Without tips it adds nothing.
        store.features.meta.skipTips()
        var bare = store.sceneInput
        bare.features = FeatureSceneInput()
        #expect(SceneDirector.snapshot(from: bare, layout: store.sceneLayout) == store.sceneSnapshot)
        #expect(store.features.all.count == 6)
        #expect(Set(store.features.all.map { type(of: $0).saveKey }).count == 6)
        store.emit(.phaseChanged)
        #expect(StagePlugins.make().count == 4)
    }

    @Test func tellFollowsTheCase() throws {
        let store = store()
        try store.startCase(id: "halley-lens")
        #expect(store.sceneInput.tellsEnabled == store.caseFile?.meta.tellAllowed)
    }
}
