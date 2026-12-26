// AlibiTests/Scene/RevealFramingTests.swift
// The last beat of the reveal, the prize back in its home. When the culprit stands in the home room or in a
// room that adjoins it, the beat frames the home and the culprit together, as it always has. When they are
// farther apart (other storeys, the other wing) it frames the home room alone with the prize back in place:
// framed together across the model the prize was too small to read.
import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct RevealFramingTests {
    typealias Covered = ShotPlanner.Covered

    /// Each playable case: whether its culprit stands in, or next to, the room the prize belongs in.
    static let together: [String: Bool] = [
        "halley-lens": true,        // Vance is in the Dome Room with the lens's case
        "kestrel-violin": false,    // the galley is two cars from the compartments
        "prompt-book": true,        // the producer's office is beside the stage
        "ghost-orchid": false,      // the judges' room is in the other wing
        "wren-chart": true,         // the library is beside the gallery
        "fairweather-cup": false,   // the kitchen is at the tower's foot, the watch room two storeys up
    ]

    /// The displays the beat is played on: the same views and coverings the overview is checked at.
    static let displays = WideShotTests.overviews

    static func loaded(_ id: String) throws -> (file: CaseFile, layout: SceneLayout) {
        let file = try CaseRepository().loadCase(id: id)
        return (file, try #require(DioramaCatalog.blueprint(for: file), "no diorama for \(id)").layout)
    }

    @Test func theSixCasesAreTheOnesListed() {
        #expect(Set(Self.together.keys) == Set(DioramaCatalog.caseIDs))
    }

    /// The rule: the same room, or rooms that share a wall or a floor.
    @Test(arguments: DioramaCatalog.caseIDs)
    func theCulpritIsFramedOnlyFromTheHomeRoomOrOneBesideIt(_ id: String) throws {
        let (file, layout) = try Self.loaded(id)
        let culprit = file.solution.culprit
        let home = try #require(layout.prizeRoom), room = try #require(layout.suspectRoom[culprit])
        let adjoining = RoomAdjacency.adjacentRooms(in: layout).contains([home, room])
        #expect(ShotPlanner.restoredFramesTheCulprit(culprit, layout: layout) == (home == room || adjoining))
        #expect(ShotPlanner.restoredFramesTheCulprit(culprit, layout: layout) == Self.together[id], "\(id): \(room.rawValue) and \(home.rawValue)")
        // And for whoever else might be named: every suspect of the case follows the same rule.
        for (suspect, theirs) in layout.suspectRoom {
            let near = theirs == home || RoomAdjacency.adjacentRooms(in: layout).contains([home, theirs])
            #expect(ShotPlanner.restoredFramesTheCulprit(suspect, layout: layout) == near, "\(id) \(suspect.rawValue)")
        }
        #expect(!ShotPlanner.restoredFramesTheCulprit(nil, layout: layout))
        #expect(!ShotPlanner.restoredFramesTheCulprit(SuspectID(rawValue: "nobody"), layout: layout))
    }

    @Test(arguments: DioramaCatalog.caseIDs)
    func theLastBeatFramesTheHomeAndTheCulpritOrTheHomeRoom(_ id: String) throws {
        let (file, layout) = try Self.loaded(id)
        let culprit = file.solution.culprit
        let home = try #require(layout.prizeRoom), room = try #require(layout.rooms[home])
        let figure = try #require(layout.suspects[culprit])
        let prize = ShotPlanner.grown(layout.prizeHome, toAtLeast: [2.4, 2.4, 2.4], keepFloor: true)
        for (size, covered) in Self.displays {
            let aspect = size.x / size.y
            let shot = ShotPlanner.restored(culprit: culprit, layout: layout, aspect: aspect, covered: covered)
            // The beat as it was framed before: the prize's home and the culprit, whatever lay between them.
            let both = ShotPlannerAsItWas.frame([prize, figure], yaw: 0, pitch: ShotPlanner.radians(10), fov: 32, aspect: aspect,
                                                covered: covered)
            let label = "\(id) at \(size), \(covered)"
            func onScreen(_ box: SceneLayout.Box, _ s: CameraShot) throws -> SIMD2<Float> {
                let points = try ShotPlanner.corners(box).map { try #require(ShotPlanner.project($0, shot: s, aspect: aspect)) }
                return [(points.map(\.x).max()! - points.map(\.x).min()!) / 2 * size.x, (points.map(\.y).max()! - points.map(\.y).min()!) / 2 * size.y]
            }
            let rect = ShotPlanner.visibleRect(covered)
            if Self.together[id] == true {
                #expect(shot == both, "\(label): the same or adjoining rooms are framed as before")
            } else {
                // The home room, as a tap on the room frames it.
                #expect(shot == ShotPlanner.shot(for: .room(home), layout: layout, aspect: aspect, covered: covered), "\(label)")
                #expect(shot != both)
                for corner in ShotPlanner.corners(room) {
                    let p = try #require(ShotPlanner.project(corner, shot: shot, aspect: aspect))
                    #expect(p.x >= rect.min.x - 0.001 && p.x <= rect.max.x + 0.001 && p.y >= rect.min.y - 0.001 && p.y <= rect.max.y + 0.001,
                            "\(label): the home room is whole in the uncovered part")
                }
                #expect(ShotPlanner.clearsCeiling(shot, room: room), "\(label): seen under its ceiling")
                // The prize reads: on an upright display its home is drawn larger than it was with the culprit in
                // the frame, and on every display it is at least 24 pt across (the smallest is the Orchid's pot,
                // 0.46 m, in the Duo's split pane, 25 pt). In a wide, short view the room's height is what limits
                // the frame, and the home can come out a little smaller than it did with the culprit.
                let now = try onScreen(layout.prizeHome, shot), was = try onScreen(layout.prizeHome, both)
                if size.x < size.y { #expect(now.x > was.x * 1.1, "\(label): the prize's home is \(now.x) pt wide, was \(was.x)") }
                #expect(now.x >= 24, "\(label): the prize's home is \(now.x) pt wide")
            }
            // Either way the prize's home is on screen, inside the uncovered part.
            let centre = try #require(ShotPlanner.project(layout.prizeHome.center, shot: shot, aspect: aspect))
            #expect(centre.x > rect.min.x && centre.x < rect.max.x && centre.y > rect.min.y && centre.y < rect.max.y, "\(label)")
            // Nobody named yet: the home alone, as the planner frames the beat on its own.
            #expect(ShotPlanner.restored(culprit: nil, layout: layout, aspect: aspect, covered: covered)
                == ShotPlanner.shot(for: .reveal(.restored), layout: layout, aspect: aspect, covered: covered))
        }
    }

    /// The stage frames the beat by that rule.
    @MainActor @Test(arguments: DioramaCatalog.caseIDs)
    func theStageFramesTheLastBeatByTheRule(_ id: String) throws {
        let file = try CaseRepository().loadCase(id: id)
        let blueprint = try #require(DioramaCatalog.blueprint(for: file))
        let coordinator = try StageCoordinator(blueprint: blueprint)
        var snapshot = SceneSnapshot()
        snapshot.focus = .reveal(.restored)
        snapshot.lighting = .reveal(.solved)
        snapshot.culprit = file.solution.culprit
        snapshot.accused = file.solution.culprit
        snapshot.prize = .onDisplay
        let size = SIMD2<Float>(390, 844)
        let covered = Covered(bottom: 0.45)
        coordinator.apply(snapshot, options: StageOptions(covered: covered, frozen: true), viewSize: size)
        let wing = ShotPlanner.activeWing(for: snapshot, layout: blueprint.layout)
        #expect(wing == blueprint.layout.prizeRoom.flatMap { blueprint.layout.roomWing[$0] } ?? blueprint.layout.wings.first)
        #expect(coordinator.shot(for: snapshot) == ShotPlanner.restored(culprit: file.solution.culprit, layout: blueprint.layout,
                                                                         aspect: size.x / size.y, covered: covered, wing: wing))
        #expect(coordinator.camera.destination == coordinator.shot(for: snapshot))
    }
}
