// AlibiTests/Scene/SkyTests.swift
// The moon on the title (decision D21): never under the wordmark or its tagline, drawn where the rule puts
// it whatever the camera does, and in open sky beside the model.
import Foundation
import Testing
import simd
@testable import Alibi

@Suite struct SkyTests {
    typealias Covered = ShotPlanner.Covered

    /// A title as one display shows it: the view in points and what the wordmark, the menu and the display's
    /// own furniture cover. Measured on the simulators; the menu grows with Continue and the star tally.
    struct Display: CustomStringConvertible, Sendable {
        var name: String
        var size: SIMD2<Float>
        var covered: Covered
        var description: String { name }
    }

    static let displays: [Display] = [
        Display(name: "Duo outer", size: [466, 678], covered: Covered(top: 162 / 678, bottom: 0.35, trailing: 0.21)),
        Display(name: "Duo outer, stars", size: [466, 678], covered: Covered(top: 162 / 678, bottom: 0.40, trailing: 0.21)),
        Display(name: "Duo outer, Continue and stars", size: [466, 678], covered: Covered(top: 162 / 678, bottom: 0.52, trailing: 0.21)),
        Display(name: "Duo outer, split", size: [466, 322], covered: Covered(top: 24 / 322, trailing: 0.21)),
        Display(name: "16 Pro Max", size: [440, 956], covered: Covered(top: 225 / 956, bottom: 0.25)),
        Display(name: "16 Pro Max, Continue and stars", size: [440, 956], covered: Covered(top: 225 / 956, bottom: 0.37)),
        Display(name: "17e", size: [390, 844], covered: Covered(top: 205 / 844, bottom: 0.27)),
        Display(name: "17e, Continue and stars", size: [390, 844], covered: Covered(top: 205 / 844, bottom: 0.40)),
        Display(name: "17e, large text", size: [390, 844], covered: Covered(top: 300 / 844, bottom: 0.48)),
        Display(name: "Duo inner", size: [1024, 1200], covered: Covered(top: 30 / 1200)),
        Display(name: "Duo on its side, menu beside", size: [678, 466], covered: Covered(top: 0.02, trailing: 0.5)),
    ]

    static func blueprints() throws -> [SceneBlueprint] {
        try DioramaCatalog.caseIDs.map { id in
            try #require(DioramaCatalog.blueprint(for: try CaseRepository().loadCase(id: id)), "no diorama for \(id)")
        }
    }

    /// Each campaign diorama with its outline, gathered once for the whole suite.
    static func outlines() throws -> [(SceneBlueprint, Sky.Outline)] {
        try OutlineCache.shared.value { try blueprints().map { ($0, Sky.outline(of: $0)) } }
    }

    final class OutlineCache: @unchecked Sendable {
        static let shared = OutlineCache()
        private let lock = NSLock()
        private var cached: [(SceneBlueprint, Sky.Outline)]?

        func value(_ make: () throws -> [(SceneBlueprint, Sky.Outline)]) rethrows -> [(SceneBlueprint, Sky.Outline)] {
            lock.lock()
            defer { lock.unlock() }
            if let cached { return cached }
            let made = try make()
            cached = made
            return made
        }
    }

    static func titleShot(_ blueprint: SceneBlueprint, _ display: Display) -> CameraShot {
        ShotPlanner.shot(for: .title, layout: blueprint.layout, aspect: display.size.x / display.size.y,
                         covered: display.covered, wing: blueprint.layout.wings.first)
    }

    static func viewPoint(_ world: SIMD3<Float>, _ shot: CameraShot, _ size: SIMD2<Float>) -> SIMD2<Float>? {
        ShotPlanner.project(world, shot: shot, aspect: size.x / size.y).map { ShotPlanner.viewPoint(ndc: $0, viewSize: size) }
    }

    // MARK: The node

    @Test func theMoonIsItsOwnNodeAtRest() throws {
        let sky = Sky.node()
        let moon = try #require(sky.children.first { $0.name == Sky.moonName })
        #expect(moon.position == Sky.moonRestPosition)
        #expect(simd_distance(moon.position, Sky.centre) < Sky.shellRadius, "inside the stars")
        // The disc is modelled about its own origin, so moving the node moves the moon.
        let shape = try #require(moon.shape)
        let box = try #require(MeshMath.localBounds(of: shape))
        #expect(simd_length(box.center) < 0.001)
        #expect(abs(box.size.x - 2 * Sky.moonRadius) < 0.01 && abs(box.size.z - 2 * Sky.moonRadius) < 0.01)
        // At rest it faces the middle of the scene, as it always has.
        let facing = moon.rotation.act([0, 1, 0])
        #expect(simd_dot(facing, simd_normalize(Sky.centre - moon.position)) > 0.999)
        #expect(Sky.MoonPose.rest.position == moon.position && Sky.MoonPose.rest.scale == 1)
    }

    // MARK: The place on screen

    @Test(arguments: displays)
    func theMoonIsNeverUnderTheWordmark(_ display: Display) throws {
        let wordmarkBottom = display.covered.top * display.size.y
        var spots = [Sky.titleMoonSpot(viewSize: display.size, covered: display.covered)]
        for (blueprint, outline) in try Self.outlines() {
            let skyline = Sky.skyline(of: outline, shot: Self.titleShot(blueprint, display), viewSize: display.size)
            spots.append(Sky.titleMoonSpot(viewSize: display.size, covered: display.covered, skyline: skyline))
        }
        let left = display.covered.leading * display.size.x
        let right = display.size.x * (1 - display.covered.trailing)
        for spot in spots {
            #expect(spot.centre.y - spot.radius >= wordmarkBottom + Sky.titleMoonClearance,
                    "\(display): the disc starts \(spot.centre.y - spot.radius - wordmarkBottom) pt under the wordmark")
            #expect(spot.centre.x - spot.radius >= left + Sky.titleMoonClearance - 0.01, "\(display): off the leading edge")
            #expect(spot.centre.x + spot.radius <= right - Sky.titleMoonClearance + 0.01, "\(display): off the trailing edge")
            #expect(spot.radius >= 18 && spot.radius <= 30)
        }
    }

    @Test func theMoonIsDrawnWhereTheRulePutsIt() throws {
        let blueprint = try #require(try Self.blueprints().first)
        for display in Self.displays {
            let spot = Sky.titleMoonSpot(viewSize: display.size, covered: display.covered)
            let settled = Self.titleShot(blueprint, display)
            // The title's camera drifts by up to 0.12 rad either way; the moon holds its place through it.
            for drift: Float in [-0.12, -0.05, 0, 0.07, 0.12] {
                var shot = settled
                shot.yaw += drift
                let pose = Sky.titleMoonPose(spot: spot, shot: shot, viewSize: display.size)
                let centre = try #require(Self.viewPoint(pose.position, shot, display.size))
                #expect(simd_distance(centre, spot.centre) < 0.5, "\(display) drift \(drift): centre \(centre) for \(spot.centre)")
                // A point on the disc's rim lands one radius from the centre: the disc faces the picture plane.
                for rim in [SIMD3<Float>(1, 0, 0), SIMD3<Float>(0, 0, 1), simd_normalize(SIMD3<Float>(1, 0, -1))] {
                    let world = pose.position + pose.rotation.act(rim * Sky.moonRadius * pose.scale)
                    let edge = try #require(Self.viewPoint(world, shot, display.size))
                    #expect(abs(simd_distance(edge, centre) - spot.radius) < 0.5, "\(display) drift \(drift)")
                }
                // Behind the whole model, in front of the stars.
                let camera = ShotPlanner.cameraPosition(shot)
                let farthest = ShotPlanner.corners(blueprint.layout.bounds).map { simd_distance($0, camera) }.max() ?? 0
                #expect(simd_distance(pose.position, camera) > farthest, "\(display): the moon is in front of the model")
                #expect(simd_distance(pose.position, Sky.centre) < Sky.shellRadius)
            }
        }
    }

    @Test func theMoonEasesBetweenItsRestAndTheTitle() throws {
        let blueprint = try #require(try Self.blueprints().first)
        let display = Self.displays[0]
        let shot = Self.titleShot(blueprint, display)
        let spot = Sky.titleMoonSpot(viewSize: display.size, covered: display.covered)
        let placed = Sky.titleMoonPose(spot: spot, shot: shot, viewSize: display.size)
        #expect(Sky.moonPose(title: 0, spot: spot, shot: shot, viewSize: display.size) == .rest)
        #expect(Sky.moonPose(title: -1, spot: spot, shot: shot, viewSize: display.size) == .rest)
        #expect(Sky.moonPose(title: 1, spot: spot, shot: shot, viewSize: display.size) == placed)
        #expect(Sky.moonPose(title: 2, spot: spot, shot: shot, viewSize: display.size) == placed)
        let half = Sky.moonPose(title: 0.5, spot: spot, shot: shot, viewSize: display.size)
        #expect(simd_distance(half.position, (Sky.moonRestPosition + placed.position) / 2) < 0.001)
        #expect(abs(half.scale - (1 + placed.scale) / 2) < 0.001)
        // No view yet: nothing to place it by.
        #expect(Sky.titleMoonPose(spot: spot, shot: shot, viewSize: .zero) == .rest)
    }

    // MARK: The outline

    @Test func theSkylineFollowsTheModel() throws {
        // A 2 m cube on the ground and, off to one side, one large triangle whose top edge slopes.
        var slope = Mesh()
        slope.addTriangle([4, 0, 0], [8, 0, 0], [8, 3, 0], normal: [0, 0, 1])
        let root = NodeSpec(name: "scene", children: [
            Sky.node(),
            NodeSpec(name: "block", position: [0, 1, 0], shape: .box(size: [2, 2, 2], cornerRadius: 0)),
            NodeSpec(name: "slope", shape: slope.shape),
        ])
        let size = SIMD2<Float>(400, 400)
        let shot = CameraShot(target: [3, 1, 0], yaw: 0, pitch: 0, distance: 24, fieldOfViewDegrees: 34)
        let skyline = Sky.skyline(of: root, shot: shot, viewSize: size, columnWidth: 4)
        #expect(skyline.tops.count == 100)

        // Above the block the outline is the block's top front edge; the sky's own stars and moon never count.
        let blockTop = try #require(Self.viewPoint([0, 2, 1], shot, size))
        #expect(abs(skyline.top(from: blockTop.x - 2, to: blockTop.x + 2) - blockTop.y) < 1)
        let gap = try #require(Self.viewPoint([2.5, 0, 0], shot, size))
        #expect(skyline.top(from: gap.x - 2, to: gap.x + 2) == .infinity, "open sky between the two")
        #expect(skyline.top(from: 0, to: 12) == .infinity)

        // Half way along the slope the outline is half way up, though no vertex is there.
        let middle = try #require(Self.viewPoint([6, 1.5, 0], shot, size))
        let found = skyline.top(from: middle.x, to: middle.x)
        #expect(abs(found - middle.y) < 3, "the slope's edge at its middle: \(found) for \(middle.y)")
        let high = try #require(Self.viewPoint([8, 3, 0], shot, size))
        #expect(abs(skyline.top(from: high.x - 6, to: high.x + 6) - high.y) < 1)
        // A wider question takes the highest point in it.
        #expect(skyline.top(from: 0, to: 400) == skyline.tops.min())
        #expect(Sky.Skyline(columnWidth: 4, tops: []).top(from: 0, to: 10) == .infinity)
    }

    @Test func theMoonSlidesToOpenSky() {
        let size = SIMD2<Float>(440, 956)
        let covered = Covered(top: 0.2, bottom: 0.3)
        let usual = Sky.titleMoonSpot(viewSize: size, covered: covered)
        let columns = 110
        func skyline(_ top: (Float) -> Float) -> Sky.Skyline {
            Sky.Skyline(columnWidth: 4, tops: (0..<columns).map { top(Float($0) * 4 + 2) })
        }

        // Open sky, or a model that stays well under the disc: the usual place.
        #expect(Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: skyline { _ in .infinity }) == usual)
        let low = usual.centre.y + usual.radius + 40
        #expect(Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: skyline { _ in low }) == usual)

        // A tower right where the moon would hang: it moves to the nearest clear place at the same height.
        let tower = skyline { abs($0 - usual.centre.x) < 30 ? usual.centre.y - 20 : .infinity }
        let moved = Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: tower)
        #expect(moved.centre.y == usual.centre.y && moved.radius == usual.radius)
        #expect(abs(moved.centre.x - usual.centre.x) >= 30 + usual.radius + Sky.titleMoonSkyGap - 4)
        #expect(abs(moved.centre.x - usual.centre.x) < 30 + usual.radius + Sky.titleMoonSkyGap + 12, "no farther than it must")

        // A roof across the whole width that rises to the right: the moon goes where least of it is hidden.
        let roof = skyline { usual.centre.y + 10 - $0 * 0.05 }
        let least = Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: roof)
        #expect(least.centre.x < usual.centre.x)
        #expect(least.centre.x - least.radius >= Sky.titleMoonClearance - 0.01)
        #expect(least.centre.y == usual.centre.y, "it never rises towards the wordmark to get clear")
        #expect(roof.hidden(of: least) < roof.hidden(of: usual))
    }

    /// On every campaign title and every display most of the disc is in open sky, and wherever the usual
    /// place would have hidden it the chosen place hides less.
    @Test func theMoonStaysInTheSkyOnEveryTitle() throws {
        var clear = 0, total = 0
        for (blueprint, outline) in try Self.outlines() {
            for display in Self.displays {
                let skyline = Sky.skyline(of: outline, shot: Self.titleShot(blueprint, display), viewSize: display.size)
                let spot = Sky.titleMoonSpot(viewSize: display.size, covered: display.covered, skyline: skyline)
                let hidden = skyline.hidden(of: spot)
                let usual = skyline.hidden(of: Sky.titleMoonSpot(viewSize: display.size, covered: display.covered))
                total += 1
                if hidden == 0 { clear += 1 }
                #expect(hidden <= 0.4, "\(blueprint.caseID) on \(display): \(Int(hidden * 100))% of the moon is behind the model at x \(spot.centre.x)")
                #expect(hidden <= usual + 0.001, "\(blueprint.caseID) on \(display): \(hidden) hidden, \(usual) at the usual place")
            }
        }
        // The tight cases are the two-wing models under the tallest menus; everywhere else the moon is whole.
        #expect(clear * 10 >= total * 8, "\(clear) of \(total) titles show the whole moon")
    }

    @Test func aDiscBehindTheModelCountsAsHidden() {
        let spot = Sky.MoonSpot(centre: [100, 100], radius: 20)
        func skyline(_ top: Float) -> Sky.Skyline { Sky.Skyline(columnWidth: 4, tops: [Float](repeating: top, count: 60)) }
        #expect(skyline(.infinity).hidden(of: spot) == 0)
        #expect(skyline(121).hidden(of: spot) == 0)
        #expect(skyline(0).hidden(of: spot) == 1)
        #expect(abs(skyline(100).hidden(of: spot) - 0.5) < 0.01, "a roof through the middle hides half")
        let quarter = skyline(110).hidden(of: spot)
        #expect(quarter > 0.1 && quarter < 0.3)
        // A wall that covers only the right half of the disc.
        let wall = Sky.Skyline(columnWidth: 4, tops: (0..<60).map { $0 >= 25 ? 0 : .infinity })
        #expect(abs(wall.hidden(of: spot) - 0.5) < 0.02)
        #expect(Sky.Skyline(columnWidth: 4, tops: []).hidden(of: spot) == 0)
    }

    /// The outline is gathered once per blueprint; after that a skyline is one pass, asked once per framing.
    @Test func aSkylineIsOnePassOverTheOutline() throws {
        let display = Self.displays[0]
        let clock = ContinuousClock()
        for (blueprint, outline) in try Self.outlines() {
            #expect(outline.triangles.count % 3 == 0 && !outline.points.isEmpty)
            #expect(outline.triangles.allSatisfy { Int($0) < outline.points.count })
            let shot = Self.titleShot(blueprint, display)
            var skyline = Sky.Skyline(columnWidth: 4, tops: [])
            let took = clock.measure { skyline = Sky.skyline(of: outline, shot: shot, viewSize: display.size) }
            #expect(took < .milliseconds(250), "\(blueprint.caseID): \(took) for \(outline.triangles.count / 3) triangles")
            #expect(skyline.tops.contains { $0 < .infinity }, "\(blueprint.caseID): the title shows the model")
        }
    }

    /// The outline leaves out what stands inside the rooms. That must never change the skyline: on every
    /// campaign title and display it is the same as the skyline of the whole model.
    @Test func whatTheRoomsHideNeverShapesTheSkyline() throws {
        for (blueprint, outline) in try Self.outlines() {
            let whole = Sky.outline(of: blueprint.root)
            #expect(outline.triangles.count * 10 < whole.triangles.count * 8,
                    "\(blueprint.caseID): \(outline.triangles.count / 3) of \(whole.triangles.count / 3) triangles kept")
            // One display of each shape is enough here: a tall phone, the outer display, a wide view.
            for display in [Self.displays[0], Self.displays[4], Self.displays[10]] {
                let shot = Self.titleShot(blueprint, display)
                let lean = Sky.skyline(of: outline, shot: shot, viewSize: display.size)
                let full = Sky.skyline(of: whole, shot: shot, viewSize: display.size)
                let worst = zip(lean.tops, full.tops).map { $0 == $1 ? 0 : abs($0 - $1) }.max() ?? 0
                #expect(worst < 0.01, "\(blueprint.caseID) on \(display): the skylines differ by \(worst) pt")
            }
        }
    }
}
