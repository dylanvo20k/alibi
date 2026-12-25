// AlibiTests/DarkRooms/FairweatherCupDarkRoomsTests.swift
// Dark rooms switched on for case 6, The Fairweather Cup (decision D26; CASE-fairweather-cup section 8): the
// lantern room, the lamp store and the boathouse start unlit, Tolley can be questioned in the dark boathouse,
// the four items in dark rooms and the prize's hiding place are out of reach until a lamp is lit, and the case
// is still solved with three stars.
import Foundation
import RealityKit
import Testing
import simd
@testable import Alibi

@MainActor
@Suite(.serialized) struct FairweatherCupDarkRoomsTests {
    typealias D = FairweatherCupDiorama

    static let tolley = D.who("tolley")
    /// The four items that lie in dark rooms, with their rooms.
    static let inTheDark: [(item: EvidenceID, room: RoomID)] = [
        (D.ev("store-ledger"), D.lampStore), (D.ev("switchboard"), D.lampStore),
        (D.ev("winch-tally"), D.boathouse), (D.ev("heaving-line"), D.lanternRoom),
    ]

    let file: CaseFile
    let blueprint: SceneBlueprint

    init() throws {
        file = try CaseRepository().loadCase(id: D.caseID)
        blueprint = try #require(DioramaCatalog.blueprint(for: file))
    }

    /// A store in the investigation of the case, with its layout staged.
    func investigation(saves: any SaveStoring = MemorySaveStore()) -> GameStore {
        let store = CoreFixtures.store(saves: saves)
        store.start(file)
        store.sceneLayout = blueprint.layout
        store.beginInvestigation()
        return store
    }

    // MARK: The three rooms

    @Test func theLanternRoomTheLampStoreAndTheBoathouseStartDark() throws {
        let spec = try #require(DioramaCatalog.spec(for: D.caseID))
        #expect(spec.darkRooms == D.darkRooms && DioramaBuilder.problems(in: spec).isEmpty)
        #expect(blueprint.darkRooms == [D.lanternRoom, D.lampStore, D.boathouse])
        #expect(Set(D.darkRooms).isSubset(of: blueprint.lampRooms))

        let store = CoreFixtures.store()
        store.start(file)
        let dark = store.features.darkRooms
        #expect(dark.dark(in: store) == Set(D.darkRooms), "dark from the briefing on")
        store.beginInvestigation()
        #expect(dark.startDark(in: store) == [D.lanternRoom, D.lampStore, D.boathouse])
        #expect(store.sceneSnapshot.dark == Set(D.darkRooms))
        for room in [D.watchRoom, D.quarters, D.kitchen] { #expect(!dark.isDark(room, in: store)) }
        #expect(store.evidenceProgress == (0, 10), "everything still counts")
    }

    /// The lighthouse stands one draw under its limit: darkness adds nothing that is drawn to the blueprint.
    @Test func darknessAddsNoDrawToTheDiorama() throws {
        var lit = try #require(DioramaCatalog.spec(for: D.caseID))
        lit.darkRooms = []
        let plain = try #require(DioramaBuilder.blueprint(for: lit, caseFile: file))
        #expect(blueprint.stats.drawnMeshes == plain.stats.drawnMeshes && blueprint.stats.drawnMeshes <= 150)
        #expect(blueprint.stats.triangles == plain.stats.triangles && blueprint.stats.lights == plain.stats.lights)
        #expect(blueprint.stats.materials == plain.stats.materials)
        #expect(blueprint.stats.nodes == plain.stats.nodes + D.darkRooms.count, "one empty mark a room")
        #expect(blueprint.layout == plain.layout)
    }

    // MARK: Tolley

    @Test func tolleyCanBeQuestionedInTheDarkBoathouse() async throws {
        let store = investigation()
        #expect(blueprint.layout.suspectRoom[Self.tolley] == D.boathouse)
        store.handleSceneTap(.suspect(Self.tolley))
        #expect(store.selectedSuspect == Self.tolley && store.focusedRoom == D.boathouse)
        #expect(store.features.darkRooms.isDark(D.boathouse, in: store))
        store.draft = "Where were you when the lamp went out?"
        store.send()
        await store.activeTurn?.value
        #expect(store.transcript(for: Self.tolley).contains { $0.reply != nil })
        #expect(store.features.darkRooms.isDark(D.boathouse, in: store), "talking does not light the lamp")
        // Stepping back leaves the dark boathouse framed; its tap lights it.
        store.stepBack()
        #expect(store.focusedRoom == D.boathouse)
        store.handleSceneTap(.room(D.boathouse))
        #expect(!store.features.darkRooms.isDark(D.boathouse, in: store))
    }

    @Test func tolleyAndHisLanternStandOutOfTheDarkOnTheStage() throws {
        StageCache.coordinator = nil
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let plugin = try #require(coordinator.plugins.compactMap { $0 as? DarkRoomsPlugin }.first)
        let size = DarkRoomsStageTests.size
        let s = DarkRoomsStageTests.snapshot(blueprint.layout, dark: Set(D.darkRooms))
        coordinator.apply(s, options: DarkRoomsStageTests.frozen, viewSize: size)
        coordinator.tick(dt: 1.0 / 60)

        for room in D.darkRooms {
            #expect(plugin.gloom(of: room) == 1 && plugin.showsUnlitLamp(room), "\(room.rawValue)")
            let lamp = try #require(coordinator.realized.lamps[room])
            #expect(DarkRoomsStageTests.intensity(lamp) == 0 && lamp.isEnabled)
        }
        for room in [D.watchRoom, D.quarters, D.kitchen] {
            #expect(plugin.gloom(of: room) == 0 && !plugin.showsUnlitLamp(room), "\(room.rawValue)")
        }
        // A tap finds Tolley; the tally beside him is out of reach.
        let point = try DarkRoomsStageTests.point(coordinator, .suspect(Self.tolley))
        #expect(coordinator.snapCandidate(near: point) == .suspect(Self.tolley))
        let tally = try DarkRoomsStageTests.point(coordinator, .evidence(D.ev("winch-tally")))
        #expect(coordinator.snapCandidate(near: tally) != .evidence(D.ev("winch-tally")))
        #expect(coordinator.pick(tally, in: nil) != .evidence(D.ev("winch-tally")))

        // He keeps his colours, and the slit of his shuttered lantern on the boards keeps burning: it is his
        // own light, not the room's lamp.
        let built = DarkRoomsStageTests.brightness(try Realizer.realize(blueprint).root)
        let now = DarkRoomsStageTests.brightness(coordinator.realized.root)
        let figure = try #require(coordinator.realized.interactables[.suspect(Self.tolley)])
        let parts = DarkRoomsStageTests.drawn(under: figure).map(\.name)
        #expect(!parts.isEmpty && parts.allSatisfy { now[$0] == built[$0] })
        let slit = "room.boathouse.\(Palette.name(Palette.glow))"
        #expect(try #require(now[slit]) == built[slit], "the lantern's slit")
        let boards = "room.boathouse.\(Palette.name(Palette.floor))"
        let darkBoards = try #require(now[boards]), builtBoards = try #require(built[boards])
        #expect(darkBoards < builtBoards, "the boathouse itself is dark")
    }

    // MARK: The four items and the hiding place

    @Test func theFourItemsInDarkRoomsAreOutOfReachUntilTheirLampIsLit() throws {
        let store = investigation()
        #expect(Set(Self.inTheDark.map(\.item)) == Set(file.evidence.map(\.id).filter { store.isInTheDark(.evidence($0)) }))
        for (item, room) in Self.inTheDark {
            #expect(blueprint.layout.evidenceRoom[item] == room)
            store.examine(item)
            #expect(store.examining == nil, "\(item.rawValue)")
            store.take(item)
            #expect(!store.hasTaken(item), "\(item.rawValue)")
        }
        // The six others are as they always were (three of them behind a container that opens).
        for item in file.evidence.map(\.id) where !Self.inTheDark.contains(where: { $0.item == item }) {
            if let container = blueprint.layout.evidenceContainer[item] { store.open(container: container) }
            store.take(item)
            #expect(store.hasTaken(item), "\(item.rawValue)")
        }
        #expect(store.evidenceProgress == (6, 10))

        // One lamp at a time: each room gives up only its own.
        for room in D.darkRooms {
            store.handleSceneTap(.room(room))
            for (item, home) in Self.inTheDark where !store.hasTaken(item) {
                store.take(item)
                #expect(store.hasTaken(item) == (home == room), "\(item.rawValue) with \(room.rawValue) lit")
            }
        }
        #expect(store.evidenceProgress == (10, 10))
        #expect(store.state?.questionsLeft.values.allSatisfy { $0 == store.questionsPerSuspect } == true, "all of it free")
    }

    @Test func theHidingPlaceOpensOnlyOnceTheBoathouseIsLitOrInTheReveal() throws {
        #expect(blueprint.layout.hidingContainer == D.buoyLocker)
        #expect(blueprint.layout.containerRoom[D.buoyLocker] == D.boathouse)
        let store = investigation()
        #expect(store.isInTheDark(.container(D.buoyLocker)))
        store.open(container: D.buoyLocker)
        store.handleSceneTap(.container(D.buoyLocker))
        #expect(store.opened.isEmpty, "shut while the boathouse is dark")
        #expect(!store.features.darkRooms.isDark(D.boathouse, in: store), "the tap lit the lamp instead")
        #expect(!OpeningsPlugin.isOpen(D.buoyLocker, in: store.sceneSnapshot, hidingContainer: D.buoyLocker))
        store.open(container: D.buoyLocker)
        #expect(store.opened == [D.buoyLocker])
        #expect(OpeningsPlugin.isOpen(D.buoyLocker, in: store.sceneSnapshot, hidingContainer: D.buoyLocker))

        // The reveal opens it whatever the player lit: here every dark room is still dark.
        let dark = investigation()
        #expect(!OpeningsPlugin.isOpen(D.buoyLocker, in: dark.sceneSnapshot, hidingContainer: D.buoyLocker))
        var input = dark.sceneInput
        input.phase = .verdict
        for beat in RevealBeat.allCases {
            input.revealBeat = beat
            let snapshot = SceneDirector.snapshot(from: input, layout: blueprint.layout)
            #expect(snapshot.dark.isEmpty, "\(beat): every room lit")
            #expect(OpeningsPlugin.isOpen(D.buoyLocker, in: snapshot, hidingContainer: D.buoyLocker)
                == (beat.rawValue >= RevealBeat.hidingPlace.rawValue), "\(beat)")
        }
        #expect(dark.features.darkRooms.lit.isEmpty, "the reveal lights the stage, not the player's lamps")
    }

    // MARK: The planner and the Sergeant

    /// CASE-fairweather-cup section 8: the only route to opportunity starts with the winch tally in the unlit
    /// boathouse, so every plan lights that lamp, for free, before it searches there.
    @Test func thePlanLightsTheBoathouseBeforeTheWinchTally() throws {
        let layout = blueprint.layout
        let rooms = layout.evidenceRoom.mapValues(\.rawValue)
        let containers = layout.evidenceContainer
        let dark = Set(D.darkRooms.map(\.rawValue))
        let plain = try #require(SolutionPlanner.plan(caseFile: file, evidenceRooms: rooms, containers: containers))
        let plan = try #require(SolutionPlanner.plan(caseFile: file, evidenceRooms: rooms, containers: containers,
                                                     darkRooms: dark))
        #expect(SolutionPlanner.cost(of: plan) == SolutionPlanner.cost(of: plain), "lamps are free")
        let light = try #require(plan.firstIndex(of: .light(room: "boathouse")), "the boathouse is never lit: \(plan)")
        let search = try #require(plan.firstIndex(of: .search(room: "boathouse")))
        #expect(light < search)
        var lit = Set<String>()
        for step in plan {
            switch step {
            case .light(let room): #expect(dark.contains(room) && lit.insert(room).inserted)
            case .search(let room), .open(_, let room): #expect(!dark.contains(room) || lit.contains(room), "\(step)")
            default: break
            }
        }
    }

    @Test func theSergeantSaysTheBoathouseIsStillDark() throws {
        let store = investigation()
        // Everything that can be had without a lamp is in the notebook; the route's next find is in the dark.
        for item in file.evidence.map(\.id) where !Self.inTheDark.contains(where: { $0.item == item }) {
            if let container = blueprint.layout.evidenceContainer[item] { store.open(container: container) }
            store.take(item)
        }
        let state = try #require(store.state)
        let first = try #require(HintRoute.plan(caseFile: file, state: state)?.first)
        guard case .search(let item) = first, let home = Self.inTheDark.first(where: { $0.item == item })?.room else {
            Issue.record("with the lit rooms searched the route should want something from a dark room, not \(first)")
            return
        }
        let titles = store.features.darkRooms.darkRoomTitles(in: store)
        let room = try #require(titles[item])
        #expect(room == DetectiveMonologue.roomTitle(home, layout: blueprint.layout))
        let title = MonologuePlanner.itemName(.evidence(item), in: file)
        for strength in [HintStrength.nudge, .direction, .answer] {
            let brief = MonologuePlanner.brief(caseFile: file, state: state, strength: strength,
                                               rooms: DetectiveMonologue.rooms(in: store), darkRooms: titles)
            let thought = brief.settled(ScriptedMonologue.thought(for: brief, hintNumber: 1))
            #expect(thought.nudge == MonologuePlanner.darkRoomLine(room), "\(strength)")
            #expect(!thought.nudge.contains(title) && !brief.sourceText.contains(title), "\(strength): names the item")
            #expect(brief.strength != .answer && brief.isFree)
        }
        #expect(MonologuePlanner.darkRoomLine("boathouse") == "The boathouse is still dark. Light its lamp first.")
        // With that lamp lit the answer is the ordinary one and names the item.
        store.handleSceneTap(.room(home))
        let answer = MonologuePlanner.brief(caseFile: file, state: state, strength: .answer,
                                            rooms: DetectiveMonologue.rooms(in: store),
                                            darkRooms: store.features.darkRooms.darkRoomTitles(in: store))
        #expect(answer.darkRoom == nil && !answer.isFree && answer.lead == .take(item: title, room: room))
    }

    /// Decision D35: a thought that can only say a room is still dark uses none of the case's thoughts and
    /// records no hint strength, whatever was asked for. Once the lamp is lit, thoughts cost what they always did.
    @Test func aHintThatOnlySaysARoomIsDarkIsFree() async throws {
        let store = investigation()
        for item in file.evidence.map(\.id) where !Self.inTheDark.contains(where: { $0.item == item }) {
            if let container = blueprint.layout.evidenceContainer[item] { store.open(container: container) }
            store.take(item)
        }
        let monologue = DetectiveMonologue(isEnabled: true)
        let allowance = monologue.remaining(in: store)
        var said: String?
        for strength in [HintStrength.nudge, .direction, .answer, .answer] {
            monologue.think(in: store, strength: strength)
            await monologue.activeThought?.value
            let thought = try #require(monologue.thought, "\(strength)")
            let room = try #require(thought.darkRoom, "\(strength): the next find is in a dark room")
            #expect(thought.nudge == MonologuePlanner.darkRoomLine(room))
            #expect(store.state?.hints.used == 0 && store.state?.hints.strongest == nil, "\(strength): spent a thought")
            #expect(monologue.remaining(in: store) == allowance)
            said = room
        }
        // Light that room: the same question now gets an ordinary thought, at the ordinary price.
        let layout = blueprint.layout
        let home = try #require(D.darkRooms.first { DetectiveMonologue.roomTitle($0, layout: layout) == said })
        store.handleSceneTap(.room(home))
        monologue.think(in: store, strength: .direction)
        await monologue.activeThought?.value
        #expect(monologue.thought?.darkRoom == nil)
        #expect(store.state?.hints.used == 1 && store.state?.hints.strongest == .direction)
        #expect(monologue.remaining(in: store) == allowance - 1)
    }

    // MARK: Played through

    #if DEBUG
    /// The bundled walkthrough through the app's own player: solved with three stars, the lamps it needed lit
    /// on the way, and the lantern room (which holds only the decoy) left dark.
    @Test func theWalkthroughSolvesTheCaseWithItsRoomsStartingDark() async throws {
        let store = CoreFixtures.store()
        await ShellWalkthrough.run(store, caseID: D.caseID, pause: .zero, arguments: ["Alibi"])
        #expect(store.phase == .verdict)
        #expect(store.state?.verdict?.rules.outcome == .solved)
        #expect(store.lastResult?.stars == 3)
        #expect(store.features.darkRooms.lit == [D.lampStore, D.boathouse])
        #expect(store.sceneSnapshot.dark.isEmpty, "the reveal shows every room lit")
    }
    #endif

    /// Lamps lit in case 6 survive a save and a resume, like everything else in the game.
    @Test func litLampsComeBackWithTheSave() async throws {
        let saves = MemorySaveStore()
        let store = investigation(saves: saves)
        store.handleSceneTap(.room(D.boathouse))
        store.take(D.ev("winch-tally"))
        await store.flushSaves()
        let again = CoreFixtures.store(saves: saves)
        #expect(again.resumeSave(of: file))
        await again.mindsReady?.value
        #expect(again.features.darkRooms.lit == [D.boathouse])
        #expect(again.features.darkRooms.dark(in: again) == [D.lanternRoom, D.lampStore])
        #expect(again.hasTaken(D.ev("winch-tally")))
    }
}
