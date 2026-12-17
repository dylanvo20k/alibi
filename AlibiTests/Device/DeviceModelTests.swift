import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite("Device model and director")
struct DeviceModelTests {
    let vance = SuspectID(rawValue: "vance")
    let park = SuspectID(rawValue: "park")

    func makeStore() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                  repository: CaseRepository(), revealBeatDuration: .zero)
    }

    /// The investigation with every item taken, so the notebook has presentable evidence.
    func investigating() async throws -> GameStore {
        let store = makeStore()
        try await ShellAutoplay.run(store, through: .searchAll)
        store.features.meta.skipTips()   // case 1's coach glint would otherwise be the highlight
        return store
    }

    func movesWith(_ store: GameStore, _ suspect: SuspectID) -> Int {
        store.state?.transcripts[suspect]?.filter { if case .player = $0.author { true } else { false } }.count ?? 0
    }

    // MARK: Opening

    @Test func theTitleShowsTheOpeningAndEveryOtherPhaseTheOpenHouse() async throws {
        let store = makeStore()
        let device = store.features.device
        #expect(store.sceneSnapshot.opening == 0)             // closed until the launch beat
        await device.playLaunchOpening(reduceMotion: true)
        #expect(store.sceneSnapshot.opening == 1)
        device.hingeChanged(HingeReading(status: .partiallyOpen, degrees: 90))
        #expect(store.sceneSnapshot.opening == 0.5)
        device.hingeChanged(HingeReading(status: .closed, degrees: 0))
        #expect(store.sceneSnapshot.opening == 0)              // folding shut closes the house ...
        try await Task.sleep(for: DeviceModel.launchBeat + .milliseconds(300))
        #expect(store.sceneSnapshot.opening == 1)              // ... and the outer display opens it again

        try store.startCase(id: "halley-lens")
        #expect(store.sceneSnapshot.opening == 1)              // briefing: open whatever the hinge says
        store.beginInvestigation()
        #expect(store.sceneSnapshot.opening == 1)
    }

    @Test func theLaunchOpeningPlaysOnce() async {
        let device = DeviceModel()
        #expect(device.opening == 0)
        await device.playLaunchOpening(reduceMotion: false)
        #expect(device.launchOpened)
        #expect(device.opening == 1)
        await device.playLaunchOpening(reduceMotion: false)
        #expect(device.opening == 1)
        device.pinnedOpening = 0.25
        #expect(device.opening == 0.25)
    }

    @Test func directorClampsAndOnlyClosesOnTitleAndCabinet() {
        for phase: SceneInput.Phase in [.title, .cabinet, .briefing, .investigation, .verdict] {
            var input = SceneInput(phase: phase, isStreaming: false, talkPulse: 0, isJudging: false,
                                   accusationOpen: false)
            input.features.device = DeviceSceneInput(opening: 0.3, dropTarget: nil)
            let snapshot = SceneDirector.snapshot(from: input)
            #expect(snapshot.opening == ((phase == .title || phase == .cabinet) ? 0.3 : 1))
        }
        var input = SceneInput(phase: .title, isStreaming: false, talkPulse: 0, isJudging: false, accusationOpen: false)
        input.features.device = DeviceSceneInput(opening: 4, dropTarget: nil)
        #expect(SceneDirector.snapshot(from: input).opening == 1)
        input.features.device = DeviceSceneInput(opening: nil, dropTarget: nil)
        #expect(SceneDirector.snapshot(from: input).opening == 1)
    }

    @Test func deskPoseFollowsTheHinge() {
        let device = DeviceModel()
        device.hingeChanged(HingeReading(status: .partiallyOpen, degrees: 95))
        #expect(device.isDeskPose)
        device.hingeChanged(HingeReading(status: .partiallyOpen, degrees: 28))
        #expect(device.isDeskPose)
        device.hingeChanged(HingeReading(status: .fullyOpen, degrees: 180))
        #expect(!device.isDeskPose)
        device.hingeChanged(nil)
        #expect(device.hinge == nil)
    }

    // MARK: Drag to present

    @Test func aHoveringCardHighlightsOnlyAFigure() async throws {
        let store = try await investigating()
        let device = store.features.device
        let entry = try #require(store.notebook.first)
        device.hover(.suspect(vance))
        #expect(store.sceneSnapshot.highlight == nil)          // nothing is being dragged
        device.beginDrag(entry.id)
        device.hover(.suspect(vance))
        #expect(store.sceneSnapshot.highlight == .suspect(vance))
        device.hover(.room(RoomID("domeRoom")))
        #expect(store.sceneSnapshot.highlight == nil)
        device.hover(.suspect(park))
        #expect(store.sceneSnapshot.highlight == .suspect(park))
        device.endDrag()
        #expect(store.sceneSnapshot.highlight == nil)
    }

    /// Case 1's coach glints a target; a card held over a figure takes the highlight while it hovers there.
    @Test func aHoveringCardOutranksTheTutorialGlint() async throws {
        let store = makeStore()
        try await ShellAutoplay.run(store, through: .searchAll)
        let glint = store.sceneSnapshot.highlight
        try #require(glint != nil)
        let device = store.features.device
        let entry = try #require(store.notebook.first)
        device.beginDrag(entry.id)
        let other = glint == .suspect(park) ? vance : park
        device.hover(.suspect(other))
        #expect(store.sceneSnapshot.highlight == .suspect(other))
        device.hover(.room(RoomID("domeRoom")))              // not a drop target: the glint is back
        #expect(store.sceneSnapshot.highlight == glint)
        device.hover(.suspect(other))
        device.endDrag()
        #expect(store.sceneSnapshot.highlight == glint)
    }

    @Test func aDropOnAFigurePresentsExactlyOnce() async throws {
        let store = try await investigating()
        let device = store.features.device
        let entry = try #require(store.notebook.first { if case .evidence = $0.content { true } else { false } })
        let before = movesWith(store, vance)
        device.beginDrag(entry.id)
        device.hover(.suspect(vance))
        #expect(device.drop(on: .suspect(vance), store: store))
        #expect(store.selectedSuspect == vance)
        #expect(store.isAnswering || movesWith(store, vance) == before + 1)
        await store.activeTurn?.value
        #expect(movesWith(store, vance) == before + 1)
        // The same drag cannot present again (a second drop callback, or a late data transfer).
        #expect(!device.drop(on: .suspect(vance), store: store))
        device.endDrag()
        #expect(!device.drop(on: .suspect(vance), store: store))
        await store.activeTurn?.value
        #expect(movesWith(store, vance) == before + 1)
        #expect(device.dragging == nil && device.dropTarget == nil)
    }

    @Test func aDropAfterTheSourceEndedStillCounts() async throws {
        let store = try await investigating()
        let device = store.features.device
        let entry = try #require(store.notebook.first)
        device.beginDrag(entry.id)
        device.endDrag()                                       // the source reports the end first
        #expect(device.drop(on: .suspect(park), store: store))
        await store.activeTurn?.value
        #expect(movesWith(store, park) == 1)
    }

    @Test func aDropAnywhereElseDoesNothing() async throws {
        let store = try await investigating()
        let device = store.features.device
        let entry = try #require(store.notebook.first)
        let selected = store.selectedSuspect
        for target: SceneTarget? in [nil, .background, .room(RoomID("domeRoom")),
                                     .evidence(EvidenceID(rawValue: "till-log"))] {
            device.beginDrag(entry.id)
            #expect(!device.drop(on: target, store: store))
        }
        #expect(store.selectedSuspect == selected)
        #expect(!store.isAnswering)
        #expect(store.state?.transcripts.values.allSatisfy { $0.isEmpty } ?? true)
    }

    @Test func aDropAfterTheVerdictDoesNothing() async throws {
        let store = makeStore()
        try await ShellAutoplay.run(store, through: .verdict)
        let device = store.features.device
        let entry = try #require(store.notebook.first)
        let moves = movesWith(store, park)
        device.beginDrag(entry.id)
        #expect(!device.drop(on: .suspect(park), store: store))
        #expect(movesWith(store, park) == moves)
    }

    @Test func phaseChangesDropAnyDragInFlight() async throws {
        let store = makeStore()
        let device = store.features.device
        device.beginDrag(UUID())
        device.hover(.suspect(vance))
        device.handle(.phaseChanged, store: store)
        #expect(device.dragging == nil && device.dropTarget == nil)
    }
}
