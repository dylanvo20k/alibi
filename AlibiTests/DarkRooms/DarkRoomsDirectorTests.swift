// AlibiTests/DarkRooms/DarkRoomsDirectorTests.swift
// The pure half of dark rooms (D26): which rooms a snapshot shows unlit, what that keeps out of reach, and
// what the lamps are told.
import Foundation
import Testing
@testable import Alibi

@Suite struct DarkRoomsDirectorTests {
    func input(_ phase: SceneInput.Phase, lit: Set<RoomID> = []) throws -> SceneInput {
        let file = try DarkFixture.caseFile()
        var input = SceneInput(phase: phase, caseFile: file, state: GameState(caseFile: file), selectedSuspect: nil,
                               answeringSuspect: nil, isStreaming: false, talkPulse: 0, pendingMove: nil, isJudging: false,
                               examining: nil, focusedRoom: nil, accusationOpen: false, accusationCulprit: nil,
                               revealBeat: phase == .verdict ? .restored : nil)
        input.features.darkRooms = DarkRoomsSceneInput(startDark: DarkFixture.rooms, lit: lit)
        return input
    }

    @Test func roomsAreDarkWhileTheCaseIsInvestigatedAndLitForTheReveal() throws {
        let layout = try DarkFixture.stage().layout
        for phase in [SceneInput.Phase.briefing, .investigation] {
            #expect(SceneDirector.snapshot(from: try input(phase), layout: layout).dark == Set(DarkFixture.rooms))
        }
        // The reveal (and the replay, which plays in the same phase) and the front of house show every room lit.
        for phase in [SceneInput.Phase.verdict, .title, .cabinet] {
            #expect(SceneDirector.snapshot(from: try input(phase), layout: layout).dark.isEmpty)
        }
        for beat in RevealBeat.allCases {
            var reveal = try input(.verdict)
            reveal.revealBeat = beat
            #expect(SceneDirector.snapshot(from: reveal, layout: layout).dark.isEmpty, "\(beat)")
        }
    }

    @Test func aLitRoomLeavesTheDark() throws {
        let layout = try DarkFixture.stage().layout
        let some = SceneDirector.snapshot(from: try input(.investigation, lit: [.archive]), layout: layout)
        #expect(some.dark == [.giftShop, .keyNook])
        let all = SceneDirector.snapshot(from: try input(.investigation, lit: Set(DarkFixture.rooms)), layout: layout)
        #expect(all.dark.isEmpty)
        // A room the staged diorama does not have is never dark.
        var stray = try input(.investigation)
        stray.features.darkRooms.startDark.append(RoomID("cellar"))
        #expect(SceneDirector.snapshot(from: stray, layout: layout).dark == Set(DarkFixture.rooms))
    }

    @Test func theEveningClockShowsEveryRoomLit() throws {
        let layout = try DarkFixture.stage().layout
        let dark = SceneDirector.snapshot(from: try input(.investigation), layout: layout)
        let rewound = DarkRoomsDirector.lit(dark)
        #expect(rewound.dark.isEmpty)
        var expected = dark
        expected.dark = []
        #expect(rewound == expected, "nothing else changes")
    }

    @Test func itemsAndContainersOfADarkRoomAreOutOfReachAndSuspectsAreNot() throws {
        let layout = try DarkFixture.stage().layout
        let dark = Set(DarkFixture.rooms)
        #expect(DarkRoomsDirector.darkRoom(of: .evidence(DarkFixture.memo), dark: dark, layout: layout) == .archive)
        #expect(DarkRoomsDirector.darkRoom(of: .evidence(DarkFixture.till), dark: dark, layout: layout) == .giftShop)
        #expect(DarkRoomsDirector.darkRoom(of: .container(DarkFixture.box), dark: dark, layout: layout) == .archive)
        #expect(DarkRoomsDirector.darkRoom(of: .evidence(DarkFixture.displayCase), dark: dark, layout: layout) == nil)
        // Park stands in the dark key nook and can still be picked; a room is never out of reach either.
        #expect(layout.suspectRoom[DarkFixture.park] == .keyNook)
        #expect(DarkRoomsDirector.darkRoom(of: .suspect(DarkFixture.park), dark: dark, layout: layout) == nil)
        #expect(DarkRoomsDirector.darkRoom(of: .room(.archive), dark: dark, layout: layout) == nil)
        #expect(DarkRoomsDirector.darkRoom(of: .evidence(DarkFixture.memo), dark: [], layout: layout) == nil)
        #expect(DarkRoomsDirector.darkRoom(of: .evidence(DarkFixture.memo), dark: [.giftShop], layout: layout) == nil)
    }

    @Test func nothingPointsIntoTheDark() throws {
        let layout = try DarkFixture.stage().layout
        var pointing = try input(.investigation)
        pointing.features.tutorial.highlight = .evidence(DarkFixture.memo)
        #expect(SceneDirector.snapshot(from: pointing, layout: layout).highlight == nil)
        pointing.features.tutorial.highlight = .evidence(DarkFixture.displayCase)
        #expect(SceneDirector.snapshot(from: pointing, layout: layout).highlight == .evidence(DarkFixture.displayCase))
        pointing.features.darkRooms.lit = [.archive]
        pointing.features.tutorial.highlight = .evidence(DarkFixture.memo)
        #expect(SceneDirector.snapshot(from: pointing, layout: layout).highlight == .evidence(DarkFixture.memo))
    }

    @MainActor @Test func aDarkRoomsLampGivesNoLight() throws {
        let layout = try DarkFixture.stage().layout
        var snapshot = SceneDirector.snapshot(from: try input(.investigation), layout: layout)
        let levels = LightRig.levels(for: snapshot, layout: layout)
        for room in DarkFixture.rooms { #expect(levels.lamps[room] == 0, "\(room.rawValue)") }
        #expect(levels.lamps[.domeRoom] == 1 && levels.lamps[.reception] == 1 && levels.lamps[.eastStairs] == 1)
        #expect(levels.lampsEnabled)

        // Focused, a dark room is still dark; the others dim as they always do.
        snapshot.focus = .room(.archive)
        let focused = LightRig.levels(for: snapshot, layout: layout)
        #expect(focused.lamps[.archive] == 0 && focused.lamps[.domeRoom] == 0.4)

        // Lit, every lamp is back to what the snapshot would give without dark rooms.
        snapshot.dark = []
        #expect(LightRig.levels(for: snapshot, layout: layout).lamps[.archive] == 1)
        #expect(DarkRoomsDirector.lampLevels([.archive: 1, .domeRoom: 0.4], dark: []) == [.archive: 1, .domeRoom: 0.4])
        // A lamp with no level (another wing) is not given one.
        #expect(DarkRoomsDirector.lampLevels([.domeRoom: 1], dark: [.archive]) == [.domeRoom: 1])
    }

    /// Acceptance 2: with no dark rooms the director adds nothing.
    @Test func withoutDarkRoomsNothingChanges() throws {
        let file = try EngineFixtures.shippedHalley()
        let layout = try #require(DioramaCatalog.blueprint(for: file)).layout
        for phase in [SceneInput.Phase.title, .briefing, .investigation, .verdict] {
            var input = try input(phase)
            input.caseFile = file
            input.features.darkRooms = DarkRoomsSceneInput()
            let snapshot = SceneDirector.snapshot(from: input, layout: layout)
            #expect(snapshot.dark.isEmpty)
            var before = snapshot
            DarkRoomsDirector.direct(input, layout: layout, into: &before)
            #expect(before == snapshot)
        }
    }
}
