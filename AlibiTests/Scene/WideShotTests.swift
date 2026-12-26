// AlibiTests/Scene/WideShotTests.swift
// Wide shots of two-wing dioramas (decision D37): on the title and on case select the first wing stands alone,
// whole and centred like a one-wing case; inside a case the overview keeps a short stand-in for the other wing,
// clear of what covers the view's edges, whose far end fades into the night. And the proof that none of this
// moved a single shot of the one-wing cases.
import Foundation
import RealityKit
import simd
import Testing
@testable import Alibi

/// The shot planner as it was before two-wing wide shots changed, kept word for word (composition, framing and
/// the ceiling rule), so the planner of today can be held against it.
enum ShotPlannerAsItWas {
    typealias Covered = ShotPlanner.Covered

    static func shot(for focus: CameraFocus, layout: SceneLayout, aspect: Float,
                     covered: Covered, wing: WingID? = nil) -> CameraShot {
        let (boxes, yaw, pitch, fov) = composition(for: focus, layout: layout, wing: wing)
        var degrees = pitch
        var shot = frame(boxes, yaw: ShotPlanner.radians(yaw), pitch: ShotPlanner.radians(degrees), fov: fov, aspect: aspect,
                         covered: covered)
        if let room = ShotPlanner.room(of: focus, layout: layout), let box = layout.rooms[room] {
            let isEvidence = if case .evidence = focus { true } else { false }
            let ceiling = box.center.y + box.size.y / 2 - ShotPlanner.ceilingMargin
            while degrees > 0, !ShotPlanner.clearsCeiling(shot, room: box)
                    || (isEvidence && ShotPlanner.cameraPosition(shot).y > ceiling) {
                degrees = max(degrees - 2, 0)
                shot = frame(boxes, yaw: ShotPlanner.radians(yaw), pitch: ShotPlanner.radians(degrees), fov: fov, aspect: aspect,
                             covered: covered)
            }
        }
        return shot
    }

    static func wideBox(_ layout: SceneLayout, wing: WingID?) -> SceneLayout.Box {
        guard layout.wings.count > 1, let w = wing ?? layout.wings.first, let box = layout.wingBounds[w] else {
            return layout.bounds
        }
        return box
    }

    static func lineupBoxes(_ layout: SceneLayout, wing: WingID?) -> [SceneLayout.Box] {
        guard layout.wings.count > 1, let w = wing ?? layout.wings.first else { return Array(layout.suspects.values) }
        return layout.suspects.filter { layout.suspectRoom[$0.key].flatMap { layout.roomWing[$0] } == w }.map(\.value)
    }

    static func composition(for focus: CameraFocus, layout: SceneLayout, wing: WingID? = nil)
        -> (boxes: [SceneLayout.Box], yaw: Float, pitch: Float, fov: Float) {
        let wide = wideBox(layout, wing: wing)
        switch focus {
        case .title:
            return ([wide], 24, 8, 34)
        case .overview, .cabinet:
            return ([wide], 0, 12, 34)
        case .container(let id):
            guard let box = layout.containers[id] else { return ([layout.bounds], 0, 12, 34) }
            return ([ShotPlanner.grown(box, toAtLeast: [0.9, 0.9, 0.9], keepFloor: true)], 0, 24, 30)
        case .faceToFace(let host, let visitor):
            guard let hostBox = layout.suspects[host] else { return ([layout.bounds], 0, 12, 34) }
            var boxes = [hostBox]
            if let spot = FaceToFaceStaging.guestSpot(for: host, in: layout) {
                let size = layout.suspects[visitor]?.size ?? hostBox.size
                boxes.append(.init(center: spot + [0, size.y / 2, 0], size: size))
            }
            return (boxes, 6, 6, 30)
        case .room(let room):
            return ([layout.rooms[room] ?? layout.bounds], 0, 10, 34)
        case .suspect(let id):
            guard let box = layout.suspects[id] else { return ([layout.bounds], 0, 12, 34) }
            return ([ShotPlanner.grown(box, toAtLeast: [1.4, 2.0, 1.4], keepFloor: true)], 8, 6, 30)
        case .evidence(let id):
            guard let box = layout.evidence[id] else { return ([layout.bounds], 0, 12, 34) }
            return ([ShotPlanner.grown(box, toAtLeast: [0.7, 0.7, 0.7], keepFloor: false)], 0, 28, 30)
        case .lineup:
            let boxes = lineupBoxes(layout, wing: wing)
            return (boxes.isEmpty ? [wide] : boxes, 0, 8, 34)
        case .reveal(.accused):
            let boxes = lineupBoxes(layout, wing: wing)
            return (boxes.isEmpty ? [wide] : boxes, 0, 8, 30)
        case .reveal(.hidingPlace):
            return ([layout.hidingRoom.flatMap { layout.rooms[$0] } ?? layout.bounds], -10, 10, 32)
        case .reveal(.prizeFound):
            return ([ShotPlanner.grown(layout.hidingPlace, toAtLeast: [1.2, 1.2, 1.2], keepFloor: true)], 0, 18, 30)
        case .reveal(.restored):
            return ([ShotPlanner.grown(layout.prizeHome, toAtLeast: [2.4, 2.4, 2.4], keepFloor: true)], 0, 10, 32)
        }
    }

    static func frame(_ boxes: [SceneLayout.Box], yaw: Float, pitch: Float, fov: Float,
                      aspect: Float, covered: Covered, margin: Float = 0.08) -> CameraShot {
        let box = ShotPlanner.union(boxes)
        let aspect = max(aspect, 0.05)
        let rect = ShotPlanner.visibleRect(covered)
        let rotation = ShotPlanner.orientation(yaw: yaw, pitch: pitch)
        let right = rotation.act([1, 0, 0])
        let up = rotation.act([0, 1, 0])
        let tanV = tan(ShotPlanner.radians(fov) / 2)
        let tanH = tanV * aspect
        let visibleHalf = (rect.max - rect.min) / 2
        let visibleCenter = (rect.max + rect.min) / 2
        let radius = max(simd_length(box.size) / 2, 0.05)
        let halfAngle = min(atan(tanH * visibleHalf.x), atan(tanV * visibleHalf.y))
        var distance = radius / max(sin(halfAngle), 0.01) * 0.4
        let corners = ShotPlanner.corners(box)
        let inner = (min: rect.min + visibleHalf * margin, max: rect.max - visibleHalf * margin)
        var shot = CameraShot(target: box.center, yaw: yaw, pitch: pitch, distance: distance, fieldOfViewDegrees: fov)
        for _ in 0..<80 {
            let shift = right * (visibleCenter.x * tanH * distance) + up * (visibleCenter.y * tanV * distance)
            shot = CameraShot(target: box.center - shift, yaw: yaw, pitch: pitch,
                              distance: distance, fieldOfViewDegrees: fov)
            let fits = corners.allSatisfy { corner in
                guard let p = ShotPlanner.project(corner, shot: shot, aspect: aspect) else { return false }
                return p.x >= inner.min.x && p.x <= inner.max.x && p.y >= inner.min.y && p.y <= inner.max.y
            }
            if fits { break }
            distance *= 1.04
        }
        return shot
    }
}

@Suite struct WideShotTests {
    typealias Covered = ShotPlanner.Covered

    /// The view sizes the dioramas' own tests check their wide shots at: the Duo's outer display, the two
    /// phones upright, and the Duo's split stage pane.
    static let viewSizes: [SIMD2<Float>] = [[466, 678], [390, 844], [440, 956], [466, 363]]

    /// What covers the view in a wide shot: nothing; a sheet over the bottom; the Duo's status area down the
    /// trailing side with the HUD and a sheet; a title's wordmark and card; the case select's card.
    static let coverings: [Covered] = [
        Covered(), Covered(bottom: 0.45), Covered(top: 0.08, bottom: 0.4, trailing: 0.21),
        Covered(top: 162.0 / 678, bottom: 0.35, trailing: 0.21), Covered(top: 0.06, bottom: 0.62),
        Covered(top: 0.04, trailing: 0.21),
    ]

    static func blueprint(_ id: String) throws -> SceneBlueprint {
        try #require(DioramaCatalog.blueprint(for: try CaseRepository().loadCase(id: id)), "no diorama for \(id)")
    }

    static let oneWingCases = ["halley-lens", "kestrel-violin", "prompt-book", "fairweather-cup"]
    static let twoWingCases = ["ghost-orchid", "wren-chart"]

    static func twoWingBlueprints() throws -> [SceneBlueprint] {
        try twoWingCases.map(blueprint) + [try KitFixtures.blueprint()]
    }

    /// Every focus a layout offers.
    static func focuses(_ layout: SceneLayout) -> [CameraFocus] {
        var out: [CameraFocus] = [.title, .overview, .cabinet, .lineup]
        out += RevealBeat.allCases.map { .reveal($0) }
        out += layout.orderedRooms.map { .room($0) }
        let suspects = layout.suspects.keys.sorted { $0.rawValue < $1.rawValue }
        out += suspects.map { .suspect($0) }
        out += layout.evidence.keys.sorted { $0.rawValue < $1.rawValue }.map { .evidence($0) }
        out += layout.containers.keys.sorted().map { .container($0) }
        if suspects.count > 1 { out.append(.faceToFace(host: suspects[0], visitor: suspects[1])) }
        return out
    }

    static func ndc(_ point: SIMD3<Float>, _ shot: CameraShot, _ aspect: Float) throws -> SIMD2<Float> {
        try #require(ShotPlanner.project(point, shot: shot, aspect: aspect))
    }

    // MARK: One-wing cases

    /// The four one-wing cases: every shot of every focus, at every size and covering, is bit for bit the shot
    /// the planner gave before.
    @Test(arguments: oneWingCases)
    func theShotsOfAOneWingCaseAreUnchanged(_ id: String) throws {
        let layout = try Self.blueprint(id).layout
        #expect(layout.wings.count == 1)
        #expect(ShotPlanner.aloneBox(layout) == nil && ShotPlanner.standIn(beside: layout.wings.first, layout: layout) == nil)
        var compared = 0
        for focus in Self.focuses(layout) {
            #expect(!ShotPlanner.showsOneWingAlone(focus, layout: layout))
            for size in Self.viewSizes + [[1024, 1200], [678, 466]] { for covered in Self.coverings {
                let aspect = size.x / size.y
                for wing in [nil, layout.wings.first] {
                    let now = ShotPlanner.shot(for: focus, layout: layout, aspect: aspect, covered: covered, wing: wing)
                    let was = ShotPlannerAsItWas.shot(for: focus, layout: layout, aspect: aspect, covered: covered, wing: wing)
                    #expect(now == was, "\(id) \(focus) at \(size), \(covered): \(now) was \(was)")
                    compared += 1
                }
            } }
        }
        #expect(compared > 1_000, "\(compared) shots compared")
        // The active wing is still the only one, whatever the focus.
        var snapshot = SceneSnapshot()
        for focus in [CameraFocus.title, .cabinet, .overview] {
            snapshot.focus = focus
            #expect(ShotPlanner.activeWing(for: snapshot, layout: layout) == layout.wings.first)
        }
    }

    /// With two wings, every shot that is not a wide one is also the shot it was.
    @Test func closeShotsOfTwoWingCasesAreUnchanged() throws {
        for blueprint in try Self.twoWingBlueprints() {
            let layout = blueprint.layout
            for focus in Self.focuses(layout) {
                switch focus {
                case .title, .cabinet, .overview: continue
                default: break
                }
                for size in Self.viewSizes { for covered in Self.coverings { for wing in layout.wings {
                    let aspect = size.x / size.y
                    #expect(ShotPlanner.shot(for: focus, layout: layout, aspect: aspect, covered: covered, wing: wing)
                        == ShotPlannerAsItWas.shot(for: focus, layout: layout, aspect: aspect, covered: covered, wing: wing),
                            "\(blueprint.caseID) \(focus)")
                } } }
            }
        }
    }

    // MARK: The title and case select: the first wing alone

    /// The nodes a two-wing diorama draws while its first wing stands alone: that wing, the piece that joins the
    /// wings, the wing's own plinth and what ends the joining piece. Not the other wing, either proxy, the
    /// plinth under both or the other wing's own.
    static func drawnAlone(_ blueprint: SceneBlueprint) -> [NodeSpec] {
        let layout = blueprint.layout
        let first = layout.wings[0]
        let diorama = blueprint.root.children.first { $0.role == .dioramaRoot }!
        let own = ShotPlanner.wingPlinthName(first)
        let hasOwn = diorama.children.contains { $0.name == own }
        return diorama.children.filter { node in
            switch node.role {
            case .wing(let id)?: return id == first
            case .wingProxy?: return false
            case .prize?, .facade?: return false
            default: break
            }
            if node.light != nil { return false }
            if node.name.hasPrefix("plinth.") { return hasOwn ? node.name == own : true }
            return true
        }
    }

    @Test func theTitleAndCaseSelectShowTheFirstWingAlone() throws {
        for blueprint in try Self.twoWingBlueprints() {
            let layout = blueprint.layout
            let first = layout.wings[0], second = layout.wings[1]
            var snapshot = SceneSnapshot()
            for focus in [CameraFocus.title, .cabinet] {
                #expect(ShotPlanner.showsOneWingAlone(focus, layout: layout))
                snapshot.focus = focus
                // Whatever wing the game was last in, these two draw the first.
                for wing in [nil, first, second] {
                    snapshot.wing = wing
                    #expect(ShotPlanner.activeWing(for: snapshot, layout: layout) == first, "\(blueprint.caseID) \(focus)")
                }
            }
            for focus in [CameraFocus.overview, .lineup, .room(layout.orderedRooms[0])] {
                #expect(!ShotPlanner.showsOneWingAlone(focus, layout: layout))
            }
            snapshot.focus = .overview
            snapshot.wing = second
            #expect(ShotPlanner.activeWing(for: snapshot, layout: layout) == second, "an overview follows the snapshot's wing")

            // The box they frame: the first wing, the joining piece up to where the other wing begins, and the
            // plinth's depth and base; not the other wing.
            let alone = try #require(ShotPlanner.aloneBox(layout))
            let wing = try #require(layout.wingBounds[first]), other = try #require(layout.wingBounds[second])
            let lo = alone.center - alone.size / 2, hi = alone.center + alone.size / 2
            #expect(lo.x <= wing.center.x - wing.size.x / 2 && hi.x >= wing.center.x + wing.size.x / 2)
            #expect(hi.x <= other.center.x - other.size.x / 2 + 0.6 && hi.x >= other.center.x - other.size.x / 2,
                    "\(blueprint.caseID): it ends where the other wing begins")
            #expect(alone.size.x < layout.bounds.size.x - other.size.x + 1.5)
            #expect(abs(lo.y - (layout.bounds.center.y - layout.bounds.size.y / 2)) < 1e-4, "down to the plinth's base")
            #expect(abs(alone.size.z - layout.bounds.size.z) < 1e-4)
            for focus in [CameraFocus.title, .cabinet] {
                for wing in [nil, second] {
                    #expect(ShotPlanner.composition(for: focus, layout: layout, wing: wing).boxes == [alone])
                }
            }
        }
    }

    /// Whole and centred like a one-wing case, and nothing of the model under what covers the view's edges: on
    /// every title and case select, everything that is drawn lies inside the uncovered part of the view, and the
    /// framed box sits in the middle of it.
    @Test(arguments: twoWingCases)
    func aloneTheFirstWingIsWholeAndCentred(_ id: String) throws {
        let blueprint = try Self.blueprint(id)
        let layout = blueprint.layout
        let alone = try #require(ShotPlanner.aloneBox(layout))
        // What is drawn, as boxes in the world.
        let diorama = try #require(blueprint.root.children.first { $0.role == .dioramaRoot })
        let world = MeshMath.transform(of: blueprint.root) * MeshMath.transform(of: diorama)
        let drawn = Self.drawnAlone(blueprint).compactMap { MeshMath.worldBounds(of: $0, parent: world) }
        #expect(drawn.count >= 3, "the wing, the joining piece and the plinth")
        let own = try #require(diorama.children.first { $0.name == ShotPlanner.wingPlinthName(layout.wings[0]) },
                               "\(id): the first wing has a plinth of its own")
        let plinth = try #require(MeshMath.worldBounds(of: own, parent: world))
        // The plinth is the wing's: it reaches a foot past the wing and the joining piece, and stops there.
        let other = try #require(layout.wingBounds[layout.wings[1]])
        #expect(plinth.center.x + plinth.size.x / 2 < other.center.x - other.size.x / 2 + 1.0, "\(id): the plinth stops at the joint")
        #expect(plinth.center.x + plinth.size.x / 2 > other.center.x - other.size.x / 2, "\(id): the joint stands on it")

        for focus in [CameraFocus.title, .cabinet] { for size in Self.viewSizes { for covered in Self.coverings {
            let aspect = size.x / size.y
            // The second wing as the game's wing changes nothing here.
            let shot = ShotPlanner.shot(for: focus, layout: layout, aspect: aspect, covered: covered, wing: layout.wings[1])
            let rect = ShotPlanner.visibleRect(covered)
            let label = "\(id) \(focus) at \(size), \(covered)"
            for box in drawn { for corner in ShotPlanner.corners(box) {
                let p = try Self.ndc(corner, shot, aspect)
                #expect(p.x >= rect.min.x - 0.001 && p.x <= rect.max.x + 0.001, "\(label): \(p.x) is under a covered side")
                #expect(p.y >= rect.min.y - 0.001 && p.y <= rect.max.y + 0.001, "\(label): \(p.y) is under a covered edge")
            } }
            // Centred: the framed box's middle is the middle of the uncovered part, as for a one-wing case.
            let middle = try Self.ndc(alone.center, shot, aspect)
            #expect(simd_distance(middle, (rect.min + rect.max) / 2) < 0.02, "\(label): centred at \(middle)")
            // And as large as a one-wing case's model would be: the box fills the frame to its margin on one axis.
            let corners = try ShotPlanner.corners(alone).map { try Self.ndc($0, shot, aspect) }
            let wide = (corners.map(\.x).max()! - corners.map(\.x).min()!) / (rect.max.x - rect.min.x)
            let tall = (corners.map(\.y).max()! - corners.map(\.y).min()!) / (rect.max.y - rect.min.y)
            #expect(max(wide, tall) > 0.75 && max(wide, tall) <= 0.921, "\(label): fills \(wide) by \(tall)")
        } } }
    }

    // MARK: The overview: a stand-in beside the active wing

    @Test func theStandInIsTheNearEndOfTheOtherWing() throws {
        for blueprint in try Self.twoWingBlueprints() {
            let layout = blueprint.layout
            for active in layout.wings {
                let other = try #require(layout.wings.first { $0 != active })
                let standIn = try #require(ShotPlanner.standIn(beside: active, layout: layout))
                let own = try #require(layout.wingBounds[active]), far = try #require(layout.wingBounds[other])
                #expect(standIn.wing == other)
                #expect(standIn.isTrailing == (far.center.x > own.center.x))
                // As long as fits beside the active wing at nine tenths of its size, and never more than the most.
                let gap = abs((standIn.isTrailing ? far.center.x - far.size.x / 2 : far.center.x + far.size.x / 2)
                    - (standIn.isTrailing ? own.center.x + own.size.x / 2 : own.center.x - own.size.x / 2))
                let length = ShotPlanner.standInLength(beside: own.size.x, gap: gap)
                #expect(abs(standIn.box.size.x - length) < 1e-4 && length > 0 && length <= ShotPlanner.standInLength)
                #expect(standIn.box.size.y == far.size.y && standIn.box.size.z == far.size.z)
                // It starts where the other wing starts and runs away from the active wing.
                let near = standIn.isTrailing ? far.center.x - far.size.x / 2 : far.center.x + far.size.x / 2
                let edge = standIn.isTrailing ? standIn.box.center.x - standIn.box.size.x / 2 : standIn.box.center.x + standIn.box.size.x / 2
                #expect(abs(edge - near) < 1e-4)
                #expect(abs(standIn.fadeTo - (standIn.isTrailing ? near + length : near - length)) < 1e-4)
                #expect(abs(abs(standIn.fadeTo - standIn.fadeFrom) - length * ShotPlanner.standInFade) < 1e-4)
                #expect(ShotPlanner.standInFade < 1, "some of it is drawn in full")
                // The tap box is the drawn part and the gap between the wings, nothing more.
                let tapLo = standIn.tapBox.center.x - standIn.tapBox.size.x / 2, tapHi = standIn.tapBox.center.x + standIn.tapBox.size.x / 2
                let ownEdge = standIn.isTrailing ? own.center.x + own.size.x / 2 : own.center.x - own.size.x / 2
                #expect(abs((standIn.isTrailing ? tapLo : tapHi) - ownEdge) < 1e-4)
                #expect(abs((standIn.isTrailing ? tapHi : tapLo) - standIn.fadeTo) < 1e-4)
            }
            #expect(ShotPlanner.standIn(beside: nil, layout: layout) == ShotPlanner.standIn(beside: layout.wings[0], layout: layout))
        }
        // The length: what a wide wing frees less the gap, capped; nothing beside a wing too narrow to free the gap.
        #expect(ShotPlanner.standInLength(beside: 12.6, gap: 1.3) == 12.6 * ShotPlanner.standInRoom - 1.3)
        #expect(ShotPlanner.standInLength(beside: 30, gap: 1) == ShotPlanner.standInLength)
        #expect(ShotPlanner.standInLength(beside: 6, gap: 2) == 0)
    }

    /// The overviews a case is played in: the Duo's outer display stacked (bare, with the sheet, with the HUD,
    /// the sheet and the status area down the trailing side) and split (the stage pane, with the status area),
    /// and the two phones (bare, with the sheet at its two detents under the HUD).
    static let overviews: [(size: SIMD2<Float>, covered: Covered)] = [
        ([466, 678], Covered()), ([466, 678], Covered(bottom: 0.45)), ([466, 678], Covered(top: 0.08, bottom: 0.4, trailing: 0.21)),
        ([466, 678], Covered(top: 0.04, trailing: 0.21)), ([466, 678], Covered(top: 0.08, bottom: 0.52, trailing: 0.21)),
        ([466, 363], Covered()), ([466, 363], Covered(top: 0.07, trailing: 0.21)), ([466, 322], Covered(top: 24.0 / 322, trailing: 0.21)),
        ([390, 844], Covered()), ([390, 844], Covered(bottom: 0.45)), ([390, 844], Covered(top: 0.1, bottom: 0.35)),
        ([390, 844], Covered(top: 0.07, bottom: 0.5)),
        ([440, 956], Covered()), ([440, 956], Covered(bottom: 0.45)), ([440, 956], Covered(top: 0.1, bottom: 0.35)),
        ([440, 956], Covered(top: 0.07, bottom: 0.5)),
    ]

    /// In every overview of the two shipped two-wing cases and of the fixture: the active wing is at least 90%
    /// of the size it had framed on its own, it is whole on screen inside the uncovered part of the view, and so
    /// is the stand-in's drawn part: it is clear of the Duo's status area, and it ends at its own faded end, not
    /// at the screen's edge. The stand-in is a 44 pt target.
    @Test(arguments: twoWingCases + [KitFixtures.caseID])
    func theOverviewKeepsAStandInClearOfTheEdges(_ id: String) throws {
        let layout = try id == KitFixtures.caseID ? KitFixtures.blueprint().layout : Self.blueprint(id).layout
        for active in layout.wings { for (size, covered) in Self.overviews {
            let aspect = size.x / size.y
            let standIn = try #require(ShotPlanner.standIn(beside: active, layout: layout))
            let shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: covered, wing: active)
            let was = ShotPlannerAsItWas.shot(for: .overview, layout: layout, aspect: aspect, covered: covered, wing: active)
            let label = "\(id)/\(active.rawValue) at \(size), \(covered)"
            try Self.expectTheWingKeepsItsSize(shot, was, layout: layout, active: active, aspect: aspect, covered: covered, label)
            let rect = ShotPlanner.visibleRect(covered)
            // The drawn part of the stand-in: wholly inside the uncovered width, so nothing of it is under
            // the status area and the screen's edge never cuts it.
            for corner in ShotPlanner.corners(standIn.box) {
                let p = try Self.ndc(corner, shot, aspect)
                #expect(p.x >= rect.min.x - 0.001 && p.x <= rect.max.x + 0.001, "\(label): the stand-in runs under a covered side (\(p.x))")
                #expect(abs(p.x) <= 1.001, "\(label): the screen's edge cuts the stand-in")
            }
            // A target: the drawn part and the gap beside it, at least 44 pt across on its front face.
            let tap = standIn.tapBox
            let front = tap.center.z + tap.size.z / 2
            let a = try Self.ndc([tap.center.x - tap.size.x / 2, tap.center.y, front], shot, aspect)
            let b = try Self.ndc([tap.center.x + tap.size.x / 2, tap.center.y, front], shot, aspect)
            #expect(abs(b.x - a.x) / 2 * size.x >= 44, "\(label): the stand-in is \(abs(b.x - a.x) / 2 * size.x) pt across")
            let c = try Self.ndc([tap.center.x, tap.center.y - tap.size.y / 2, front], shot, aspect)
            let d = try Self.ndc([tap.center.x, tap.center.y + tap.size.y / 2, front], shot, aspect)
            #expect(abs(d.y - c.y) / 2 * size.y >= 44)
            #expect(min(a.x, b.x) >= rect.min.x - 0.001 && max(a.x, b.x) <= rect.max.x + 0.001, "\(label): all of it can be tapped")
        } }
    }

    /// The active wing in an overview with a stand-in: the same camera as before, moved back and aside; at
    /// least 90% of the size it had; whole inside the uncovered part of the view.
    static func expectTheWingKeepsItsSize(_ shot: CameraShot, _ was: CameraShot, layout: SceneLayout, active: WingID,
                                          aspect: Float, covered: Covered, _ label: String) throws {
        #expect(shot.yaw == was.yaw && shot.pitch == was.pitch && shot.fieldOfViewDegrees == was.fieldOfViewDegrees)
        // Size on screen goes with one over the distance.
        #expect(shot.distance >= was.distance - 1e-3)
        #expect(was.distance / shot.distance >= ShotPlanner.standInWingScale - 1e-4,
                "\(label): the wing is \(was.distance / shot.distance) of its size")
        // Measured on screen too: the width of the wing's front, along its eaves.
        let wing = try #require(layout.wingBounds[active])
        let front = wing.center.z + wing.size.z / 2, top = wing.center.y + wing.size.y / 2
        func width(_ s: CameraShot) throws -> Float {
            let a = try ndc([wing.center.x - wing.size.x / 2, top, front], s, aspect)
            let b = try ndc([wing.center.x + wing.size.x / 2, top, front], s, aspect)
            return abs(b.x - a.x)
        }
        #expect(try width(shot) >= (try width(was)) * ShotPlanner.standInWingScale - 1e-3, "\(label): measured on screen")
        let rect = ShotPlanner.visibleRect(covered)
        for corner in ShotPlanner.corners(wing) {
            let p = try ndc(corner, shot, aspect)
            #expect(p.x >= rect.min.x - 0.001 && p.x <= rect.max.x + 0.001 && p.y >= rect.min.y - 0.001 && p.y <= rect.max.y + 0.001,
                    "\(label): the active wing is whole in the uncovered part (\(p))")
        }
    }

    /// The rule where it cannot be met: a stand-in far too long for the room beside the wing. The wing keeps
    /// nine tenths of its size and its outer margin, whole in the uncovered part of the view; the stand-in's
    /// faded end runs on past it.
    @Test func withoutRoomTheWingKeepsItsSizeAndTheStandInRunsOn() throws {
        let layout = try Self.blueprint("wren-chart").layout
        for active in layout.wings { for (size, covered) in Self.overviews where size.x < size.y {
            let aspect = size.x / size.y
            var standIn = try #require(ShotPlanner.standIn(beside: active, layout: layout))
            let direction: Float = standIn.isTrailing ? 1 : -1
            standIn.box.center.x += direction * 3
            standIn.box.size.x += 6
            let shot = ShotPlanner.overview(with: standIn, layout: layout, aspect: aspect, covered: covered, wing: active)
            let was = ShotPlannerAsItWas.shot(for: .overview, layout: layout, aspect: aspect, covered: covered, wing: active)
            let label = "wren-chart/\(active.rawValue) at \(size), \(covered)"
            try Self.expectTheWingKeepsItsSize(shot, was, layout: layout, active: active, aspect: aspect, covered: covered, label)
            let rect = ShotPlanner.visibleRect(covered)
            let xs = try ShotPlanner.corners(standIn.box).map { try Self.ndc($0, shot, aspect).x }
            #expect(standIn.isTrailing ? xs.max()! > rect.max.x : xs.min()! < rect.min.x, "\(label): it cannot fit")
            // The wing is as far over as its outer margin lets it go.
            let wing = try #require(layout.wingBounds[active])
            let outer = try ShotPlanner.corners(wing).map { try Self.ndc($0, shot, aspect).x }
            let margin = (rect.max.x - rect.min.x) / 2 * ShotPlanner.standInOuterMargin
            if standIn.isTrailing {
                #expect(abs(outer.min()! - (rect.min.x + margin)) < 0.005, "\(label): \(outer.min()!)")
            } else {
                #expect(abs(outer.max()! - (rect.max.x - margin)) < 0.005, "\(label): \(outer.max()!)")
            }
        } }
    }

    /// Where the active wing's own framing already has room for the stand-in (a wide view, where height is what
    /// limits the wing), nothing moves at all.
    @Test func anOverviewWithRoomToSpareIsTheShotItWas() throws {
        let layout = try Self.blueprint("wren-chart").layout
        let size = SIMD2<Float>(1200, 500)
        for active in layout.wings {
            let now = ShotPlanner.shot(for: .overview, layout: layout, aspect: size.x / size.y, covered: Covered(), wing: active)
            let was = ShotPlannerAsItWas.shot(for: .overview, layout: layout, aspect: size.x / size.y, covered: Covered(), wing: active)
            #expect(now == was, "\(active.rawValue)")
        }
    }

    // MARK: The envelopes

    /// Each wing of the two shipped two-wing cases has a plinth of its own under the wing and the joining piece,
    /// lettered with the diorama's title, and a proxy that is only the stand-in.
    @Test(arguments: twoWingCases)
    func eachWingHasItsOwnPlinthAndAShortProxy(_ id: String) throws {
        let blueprint = try Self.blueprint(id)
        let spec = try #require(DioramaCatalog.spec(for: id))
        let layout = blueprint.layout
        let diorama = try #require(blueprint.root.children.first { $0.role == .dioramaRoot })
        let lettered = id == "ghost-orchid" ? GhostOrchidEnvelope.plinthTitle : WrenChartEnvelope.plinthTitle
        #expect(lettered == spec.plinthTitle, "the wings' plinths carry the diorama's title")
        let shared = try #require(MeshMath.worldBounds(of: NodeSpec(name: "plinths", children: diorama.children.filter {
            $0.name.hasPrefix("plinth.") && !$0.name.hasPrefix("plinth.wing.")
        })))
        for wing in layout.wings {
            let other = try #require(layout.wings.first { $0 != wing })
            let own = try #require(diorama.children.first { $0.name == ShotPlanner.wingPlinthName(wing) }, "\(id) \(wing.rawValue)")
            #expect(own.children.count == 2 && own.children.allSatisfy { $0.name.hasPrefix(own.name + ".") })
            let box = try #require(MeshMath.worldBounds(of: own))
            let wingBox = try #require(layout.wingBounds[wing]), farBox = try #require(layout.wingBounds[other])
            // As deep and as tall as the plinth under both; under its wing; ends where the other wing begins.
            #expect(abs(box.size.y - shared.size.y) < 1e-3 && abs(box.size.z - shared.size.z) < 1e-3 && abs(box.center.y - shared.center.y) < 1e-3)
            let trailing = farBox.center.x > wingBox.center.x
            // At the wing's outer end it stops exactly where the plinth under both wings stops.
            let outer = trailing ? box.center.x - box.size.x / 2 : box.center.x + box.size.x / 2
            let sharedOuter = trailing ? shared.center.x - shared.size.x / 2 : shared.center.x + shared.size.x / 2
            #expect(abs(outer - sharedOuter) < 1e-3, "\(id) \(wing.rawValue): the plinth's outer end is at \(outer), the shared one's at \(sharedOuter)")
            let end = trailing ? box.center.x + box.size.x / 2 : box.center.x - box.size.x / 2
            let farNear = trailing ? farBox.center.x - farBox.size.x / 2 : farBox.center.x + farBox.size.x / 2
            #expect(abs(end - farNear) < 0.8, "\(id) \(wing.rawValue): the plinth ends \(abs(end - farNear)) m from the other wing")
            #expect(box.size.x < shared.size.x - farBox.size.x + 1.5)

            // The proxy that stands for this wing: inside the stand-in's box, and reaching its end.
            let standIn = try #require(ShotPlanner.standIn(beside: other, layout: layout))
            let proxy = try #require(diorama.children.first { $0.role == .wingProxy(wing) })
            var points: [SIMD3<Float>] = []
            var meshes = 0
            MeshMath.walk(proxy) { node, world in
                guard let shape = node.shape, let mesh = MeshMath.mesh(for: shape) else { return }
                meshes += 1
                points += mesh.transformed(by: world).positions
            }
            // Walls, roof, and lit windows where the part drawn in full has room for one (see below).
            let drawnInFull = standIn.box.size.x * (1 - ShotPlanner.standInFade)
            #expect(meshes == (drawnInFull >= 0.45 ? 3 : 2), "\(id) \(wing.rawValue): \(meshes) meshes for \(drawnInFull) m drawn in full")
            let drawn = try #require(MeshMath.box(around: points))
            // From the wing's near end, as long as the longest stand-in; the stand-in itself may be shorter.
            let near = standIn.isTrailing ? standIn.box.center.x - standIn.box.size.x / 2 : standIn.box.center.x + standIn.box.size.x / 2
            let lo = standIn.isTrailing ? near : near - ShotPlanner.standInLength
            let hi = standIn.isTrailing ? near + ShotPlanner.standInLength : near
            #expect(drawn.center.x - drawn.size.x / 2 >= lo - 0.05 && drawn.center.x + drawn.size.x / 2 <= hi + 0.05,
                    "\(id) \(wing.rawValue): the proxy runs \(drawn.center.x - drawn.size.x / 2)...\(drawn.center.x + drawn.size.x / 2), the longest stand-in \(lo)...\(hi)")
            #expect(drawn.size.x > ShotPlanner.standInLength - 0.3 && drawn.size.x >= standIn.box.size.x - 0.05, "it fills the stand-in")
            // A lit window in the part that is drawn in full or nearly so.
            // Its lit window stands in the near half, which the longest stand-in draws in full: a lamp is never
            // left shining in the part that fades.
            // Beside a narrow wing the stand-in is too short for a window, and the proxy has none.
            guard drawnInFull >= 0.45 else {
                #expect(!proxy.children.contains { $0.material == Palette.glow }, "\(id) \(wing.rawValue): a lamp where there is no room for it")
                continue
            }
            let glow = try #require(proxy.children.first { $0.material == Palette.glow }.flatMap { $0.shape }.flatMap(MeshMath.mesh(for:)))
            let lit = try #require(MeshMath.box(around: glow.positions))
            let solid = standIn.box.size.x * (1 - ShotPlanner.standInFade)
            if standIn.isTrailing {
                #expect(lit.center.x - lit.size.x / 2 >= near && lit.center.x + lit.size.x / 2 <= near + solid, "\(id) \(wing.rawValue): the window runs to \(lit.center.x + lit.size.x / 2 - near) m")
            } else {
                #expect(lit.center.x + lit.size.x / 2 <= near && lit.center.x - lit.size.x / 2 >= near - solid, "\(id) \(wing.rawValue): the window runs to \(near - (lit.center.x - lit.size.x / 2)) m")
            }
        }
        // What ends the joining piece when the first wing stands alone is named for the stage to find.
        let dressing = diorama.children.filter { $0.name.hasPrefix(ShotPlanner.aloneNamePrefix) }
        #expect(dressing.count == (id == "ghost-orchid" ? 1 : 0))
    }

    // MARK: The veil

    @Test func theVeilIsLayersOfNightRoundTheStandInsFarEnd() throws {
        // Behind every layer so little is left that a lit window, many times brighter than white, is out.
        #expect(pow(1 - WingStage.veilLayerOpacity, Float(WingStage.veilLayers)) < 0.0001)
        // The layers begin where they leave an even fall along the fade: half is left about half way.
        #expect(WingStage.veilStart(0) > 0.05 && WingStage.veilStart(WingStage.veilLayers - 1) < 1)
        for index in 1..<WingStage.veilLayers { #expect(WingStage.veilStart(index) > WingStage.veilStart(index - 1)) }
        for left: Float in [0.75, 0.5, 0.25, 0.1] {
            let layers = (0..<WingStage.veilLayers).filter { WingStage.veilStart($0) <= 1 - left }.count
            #expect(abs(pow(1 - WingStage.veilLayerOpacity, Float(layers)) - left) < 0.15, "\(left) of the stand-in is left \(1 - left) of the way along")
        }
        for blueprint in try Self.twoWingBlueprints() { for active in blueprint.layout.wings {
            let standIn = try #require(ShotPlanner.standIn(beside: active, layout: blueprint.layout))
            let mesh = WingStage.veilMesh(for: standIn)
            #expect(mesh == WingStage.veilMesh(for: standIn))
            #expect(mesh.triangleCount == WingStage.veilLayers * 10)
            let box = try #require(MeshMath.box(around: mesh.positions))
            let lo = box.center - box.size / 2, hi = box.center + box.size / 2
            let s = standIn.box
            // Round the stand-in above, below, in front and behind; from where the fade begins to past its end.
            #expect(lo.y < s.center.y - s.size.y / 2 && hi.y > s.center.y + s.size.y / 2 && lo.z < s.center.z - s.size.z / 2 && hi.z > s.center.z + s.size.z / 2)
            // From just inside the fade (where the first layer begins) to past its end.
            let first = standIn.fadeFrom + (standIn.isTrailing ? 1 : -1) * abs(standIn.fadeTo - standIn.fadeFrom) * WingStage.veilStart(0)
            if standIn.isTrailing {
                #expect(abs(lo.x - first) < 1e-4 && hi.x > standIn.fadeTo)
            } else {
                #expect(abs(hi.x - first) < 1e-4 && lo.x < standIn.fadeTo)
            }
            // The layers start one after another along the fade: more of them cover what lies farther along.
            func layers(over x: Float) -> Int {
                var count = 0
                for t in stride(from: 0, to: mesh.indices.count, by: 6) {
                    let quad = (0..<6).map { mesh.positions[Int(mesh.indices[t + $0])] }
                    // Front faces only.
                    guard quad.allSatisfy({ abs($0.z - quad[0].z) < 1e-5 }), quad[0].z > s.center.z else { continue }
                    if x >= quad.map(\.x).min()! && x <= quad.map(\.x).max()! { count += 1 }
                }
                return count
            }
            let direction: Float = standIn.isTrailing ? 1 : -1
            let fade = abs(standIn.fadeTo - standIn.fadeFrom)
            #expect(layers(over: standIn.fadeFrom - direction * 0.01) == 0, "nothing over the part drawn in full")
            #expect(layers(over: standIn.fadeFrom + direction * fade * 0.5) == (0..<WingStage.veilLayers).filter { WingStage.veilStart($0) <= 0.5 }.count)
            #expect(layers(over: standIn.fadeTo) == WingStage.veilLayers, "every layer over the far end")
            var last = 0
            for step in 0...20 {
                let count = layers(over: standIn.fadeFrom + direction * fade * Float(step) / 20)
                #expect(count >= last)
                last = count
            }
            // A whole-wing proxy is veiled to its far end, round the plinth too.
            let far = try #require(blueprint.layout.wingBounds[standIn.wing])
            let end = standIn.isTrailing ? far.center.x + far.size.x / 2 : far.center.x - far.size.x / 2
            let long = try #require(MeshMath.box(around: WingStage.veilMesh(for: standIn, around: blueprint.layout.bounds, to: end).positions))
            #expect(long.size.x > far.size.x - ShotPlanner.standInLength && long.size.y > blueprint.layout.bounds.size.y)
        } }
    }
}

/// The stage side of the wide shots.
@MainActor @Suite(.serialized) struct WideShotStageTests {
    static let size = SIMD2<Float>(466, 678)

    static func snapshot(_ focus: CameraFocus, wing: WingID? = nil) -> SceneSnapshot {
        var s = SceneSnapshot()
        s.focus = focus
        s.lighting = focus == .title || focus == .cabinet ? .title : .gala
        s.wing = wing
        return s
    }

    @Test(arguments: WideShotTests.twoWingCases)
    func theStageDrawsOneWingAloneOrWithItsStandIn(_ id: String) throws {
        StageCache.coordinator = nil
        let blueprint = try WideShotTests.blueprint(id)
        let layout = blueprint.layout
        let first = layout.wings[0], second = layout.wings[1]
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let realized = coordinator.realized
        let root = realized.dioramaRoot
        let shared = root.children.filter { $0.name.hasPrefix("plinth.") && !$0.name.hasPrefix("plinth.wing.") }
        #expect(shared.count == 2, "the plinth under both wings")
        func plinth(_ wing: WingID) throws -> Entity { try #require(root.findEntity(named: ShotPlanner.wingPlinthName(wing))) }
        let dressing = root.children.filter { $0.name.hasPrefix(ShotPlanner.aloneNamePrefix) }
        let options = StageOptions(frozen: true)

        // The title and case select, whatever wing the game was in: the first wing alone on its own plinth.
        for focus in [CameraFocus.title, .cabinet] { for wing in [nil, second] {
            coordinator.apply(Self.snapshot(focus, wing: wing), options: options, viewSize: Self.size)
            coordinator.tick(dt: 1.0 / 60)
            #expect(coordinator.wings.active == first && coordinator.wings.alone, "\(id) \(focus)")
            #expect(realized.wings[first]?.isEnabled == true && realized.wings[second]?.isEnabled == false)
            #expect(realized.wingProxies.values.allSatisfy { !$0.isEnabled }, "\(id) \(focus): no stand-in")
            let (ownPlinth, otherPlinth) = (try plinth(first), try plinth(second))
            #expect(ownPlinth.isEnabled && !otherPlinth.isEnabled)
            #expect(shared.allSatisfy { !$0.isEnabled }, "\(id) \(focus): no plinth runs on under the wing that is not drawn")
            #expect(dressing.allSatisfy { $0.isEnabled })
            // Only the first wing's lamps are lit.
            for (room, lamp) in realized.lamps { #expect(lamp.isEnabled == (layout.roomWing[room] == first), "\(room.rawValue)") }
        } }

        // Inside the case: the active wing, and the other as its stand-in with the veil over its far end.
        for active in [first, second, first] {
            let other = active == first ? second : first
            coordinator.apply(Self.snapshot(.overview, wing: active), options: options, viewSize: Self.size)
            coordinator.tick(dt: 1.0 / 60)
            #expect(coordinator.wings.active == active && !coordinator.wings.alone)
            #expect(realized.wings[active]?.isEnabled == true && realized.wings[other]?.isEnabled == false)
            #expect(realized.wingProxies[other]?.isEnabled == true && realized.wingProxies[active]?.isEnabled == false)
            let (ownPlinth, otherPlinth) = (try plinth(active), try plinth(other))
            #expect(ownPlinth.isEnabled && !otherPlinth.isEnabled)
            #expect(shared.allSatisfy { !$0.isEnabled })
            #expect(dressing.allSatisfy { !$0.isEnabled })
            let veil = try #require(coordinator.wings.veils[other])
            #expect(veil.isEnabledInHierarchy && veil.parent === realized.wingProxies[other], "the veil shows and hides with the stand-in")
            #expect(coordinator.wings.veils[active]?.isEnabledInHierarchy == false)
            // The veil is night, blended, in layers.
            let model = try #require(veil.components[ModelComponent.self])
            #expect(model.materials.count == 1 && model.materials[0] is UnlitMaterial)
            // It starts where the stand-in's fade starts and reaches past everything of the proxy that is drawn,
            // also where the stand-in is shorter than the proxy (beside a narrow wing).
            let faded = try #require(ShotPlanner.standIn(beside: active, layout: layout))
            let over = veil.visualBounds(relativeTo: root)
            var drawn = BoundingBox()
            for child in try #require(realized.wingProxies[other]).children where child !== veil && child.components.has(ModelComponent.self) {
                drawn = drawn.union(child.visualBounds(relativeTo: root))
            }
            let begins = abs(faded.fadeTo - faded.fadeFrom) * WingStage.veilStart(0)
            if faded.isTrailing {
                #expect(abs(over.min.x - (faded.fadeFrom + begins)) < 0.01 && over.max.x >= drawn.max.x + 0.1, "\(id) \(other.rawValue): veil \(over.min.x)...\(over.max.x), proxy to \(drawn.max.x)")
            } else {
                #expect(abs(over.max.x - (faded.fadeFrom - begins)) < 0.01 && over.min.x <= drawn.min.x - 0.1, "\(id) \(other.rawValue): veil \(over.min.x)...\(over.max.x), proxy to \(drawn.min.x)")
            }
            #expect(over.min.y <= drawn.min.y && over.max.y >= drawn.max.y && over.min.z <= drawn.min.z && over.max.z >= drawn.max.z,
                    "\(id) \(other.rawValue): the veil is round the proxy")
            // The tap box is the stand-in and the gap, where the planner says.
            let standIn = try #require(ShotPlanner.standIn(beside: active, layout: layout))
            let hit = try #require(realized.interactables[.wing(other)])
            #expect(simd_distance(hit.position(relativeTo: root), standIn.tapBox.center) < 1e-3)
            let bounds = try #require(hit.components[CollisionComponent.self]).shapes[0].bounds
            #expect(simd_distance(bounds.extents, standIn.tapBox.size) < 1e-3, "\(bounds.extents) for \(standIn.tapBox.size)")
            // A tap on it crosses over; a tap past its faded end does not.
            let shot = try #require(coordinator.camera.rendered)
            let aspect = Self.size.x / Self.size.y
            let on = try #require(ShotPlanner.project(standIn.tapBox.center, shot: shot, aspect: aspect))
            #expect(abs(on.x) < 1 && abs(on.y) < 1, "the stand-in is on screen")
        }

        // Back to the title from the second wing.
        coordinator.apply(Self.snapshot(.overview, wing: second), options: options, viewSize: Self.size)
        coordinator.apply(Self.snapshot(.title, wing: second), options: options, viewSize: Self.size)
        #expect(coordinator.wings.active == first && coordinator.wings.alone)
        #expect(realized.wingProxies.values.allSatisfy { !$0.isEnabled })
    }

    /// Without an envelope's plinths and short proxies (the two-wing fixture): the plinth under both wings
    /// stays, and the whole-wing proxy is veiled from the stand-in's fade to its far end.
    @Test func aGeneratedProxyIsVeiledToItsFarEnd() throws {
        StageCache.coordinator = nil
        let blueprint = try KitFixtures.blueprint()
        let layout = blueprint.layout
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let root = coordinator.realized.dioramaRoot
        let shared = root.children.filter { $0.name.hasPrefix("plinth.") }
        #expect(!shared.isEmpty && shared.allSatisfy { $0.isEnabled }, "no wing has a plinth of its own: the shared one stays")
        coordinator.apply(Self.snapshot(.title), options: StageOptions(frozen: true), viewSize: Self.size)
        #expect(coordinator.wings.alone && shared.allSatisfy { $0.isEnabled })
        #expect(coordinator.realized.wingProxies.values.allSatisfy { !$0.isEnabled })
        coordinator.apply(Self.snapshot(.overview, wing: KitFixtures.front), options: StageOptions(frozen: true), viewSize: Self.size)
        let veil = try #require(coordinator.wings.veils[KitFixtures.back])
        let standIn = try #require(ShotPlanner.standIn(beside: KitFixtures.front, layout: layout))
        let far = try #require(layout.wingBounds[KitFixtures.back])
        let bounds = veil.visualBounds(relativeTo: root)
        #expect(abs(bounds.min.x - (standIn.fadeFrom + abs(standIn.fadeTo - standIn.fadeFrom) * WingStage.veilStart(0))) < 0.01)
        #expect(bounds.max.x >= far.center.x + far.size.x / 2 - 0.2, "to the proxy's far end")
        #expect(bounds.min.y <= layout.bounds.center.y - layout.bounds.size.y / 2, "round the plinth too")
    }

    /// The switch to and from a wing standing alone lands at the midpoint of the camera's move, like any wing switch.
    @Test func leavingTheTitleSwitchesAtTheMidpointOfTheMove() throws {
        StageCache.coordinator = nil
        let blueprint = try WideShotTests.blueprint("wren-chart")
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let second = blueprint.layout.wings[1]
        coordinator.apply(Self.snapshot(.title), options: StageOptions(), viewSize: Self.size)
        #expect(coordinator.wings.alone)
        coordinator.apply(Self.snapshot(.overview), options: StageOptions(), viewSize: Self.size)
        #expect(coordinator.wings.alone, "still alone while the camera leaves")
        coordinator.tick(dt: CameraRig.moveDuration / 2 + 0.01)
        #expect(!coordinator.wings.alone && coordinator.realized.wingProxies[second]?.isEnabled == true)
        coordinator.apply(Self.snapshot(.cabinet), options: StageOptions(reduceMotion: true), viewSize: Self.size)
        #expect(coordinator.wings.alone, "Reduce Motion cuts")
    }
}
