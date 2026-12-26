// AlibiTests/Scene/SkyTests.swift
// The moon on the title (decision D21): never under the wordmark or its tagline, drawn where the rule puts
// it whatever the camera does, and in open sky beside the model. And the sky a theme chooses (decision D36):
// a storm has cloud and neither stars nor a moon, and a moon is drawn whole or not at all.
import Foundation
import RealityKit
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
        var spots = [try #require(Sky.titleMoonSpot(viewSize: display.size, covered: display.covered))]
        for (blueprint, outline) in try Self.outlines() {
            let skyline = Sky.skyline(of: outline, shot: Self.titleShot(blueprint, display), viewSize: display.size)
            if let spot = Sky.titleMoonSpot(viewSize: display.size, covered: display.covered, skyline: skyline) {
                spots.append(spot)
            }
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
            let spot = try #require(Sky.titleMoonSpot(viewSize: display.size, covered: display.covered))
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
        let spot = try #require(Sky.titleMoonSpot(viewSize: display.size, covered: display.covered))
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

    @Test func theMoonSlidesToOpenSky() throws {
        let size = SIMD2<Float>(440, 956)
        let covered = Covered(top: 0.2, bottom: 0.3)
        let usual = try #require(Sky.titleMoonSpot(viewSize: size, covered: covered))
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
        let moved = try #require(Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: tower))
        #expect(moved.centre.y == usual.centre.y && moved.radius == usual.radius)
        #expect(abs(moved.centre.x - usual.centre.x) >= 30 + usual.radius + Sky.titleMoonSkyGap - 4)
        #expect(abs(moved.centre.x - usual.centre.x) < 30 + usual.radius + Sky.titleMoonSkyGap + 12, "no farther than it must")

        // A roof across the whole width that rises to the right, low enough on the left to hide little of the
        // disc there: the moon goes where least of it is hidden, and stays whole on screen.
        let roof = skyline { usual.centre.y + usual.radius * 0.7 - $0 * 0.05 }
        let least = try #require(Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: roof))
        #expect(least.centre.x < usual.centre.x)
        #expect(least.centre.x - least.radius >= Sky.titleMoonClearance - 0.01)
        #expect(least.centre.y == usual.centre.y, "it never rises towards the wordmark to get clear")
        #expect(roof.hidden(of: least) < roof.hidden(of: usual))
        #expect(roof.hidden(of: least) > 0 && roof.hidden(of: least) <= Sky.titleMoonMostHidden)
    }

    // MARK: Whole or not drawn (decision D36)

    /// The rule on made-up skylines: where the best place still hides more than 40% of the disc, and where
    /// there is no room for a whole disc at all, the title has no moon.
    @Test func aTitleWithNoPlaceForAWholeMoonHasNone() throws {
        let size = SIMD2<Float>(440, 956)
        let covered = Covered(top: 0.2, bottom: 0.3)
        let usual = try #require(Sky.titleMoonSpot(viewSize: size, covered: covered))
        func wall(_ top: Float) -> Sky.Skyline { Sky.Skyline(columnWidth: 4, tops: [Float](repeating: top, count: 110)) }

        // A model across the whole width whose top runs through the disc.
        let through = usual.centre.y + usual.radius
        #expect(wall(through - usual.radius * 0.4).hidden(of: usual) < Sky.titleMoonMostHidden)
        #expect(Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: wall(through - usual.radius * 0.4)) != nil)
        #expect(wall(through - usual.radius * 1.1).hidden(of: usual) > Sky.titleMoonMostHidden)
        #expect(Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: wall(through - usual.radius * 1.1)) == nil,
                "more than 40% behind the model everywhere: not drawn")
        #expect(Sky.titleMoonSpot(viewSize: size, covered: covered, skyline: wall(0)) == nil)

        // No room between what covers the two sides: it is never pushed off an edge.
        #expect(Sky.titleMoonSpot(viewSize: [120, 400], covered: Covered(top: 0.1, leading: 0.3, trailing: 0.3)) == nil)
        let narrow = try #require(Sky.titleMoonSpot(viewSize: [120, 400], covered: Covered(top: 0.1)))
        #expect(narrow.centre.x - narrow.radius >= Sky.titleMoonClearance && narrow.centre.x + narrow.radius <= 120 - Sky.titleMoonClearance)
        // No room between the wordmark and the card under it.
        #expect(Sky.titleMoonSpot(viewSize: size, covered: Covered(top: 0.5, bottom: 0.45)) == nil)
        #expect(Sky.titleMoonSpot(viewSize: size, covered: Covered(top: 0.5, bottom: 0.3)) != nil)

        // The decision: a storm never draws it, a title draws it only with a place.
        let shot = CameraShot(target: Sky.centre, yaw: 0, pitch: 0, distance: 40, fieldOfViewDegrees: 34)
        #expect(Sky.drawsMoon(.clear, onTitle: true, spot: usual, shot: shot, viewSize: size))
        #expect(!Sky.drawsMoon(.clear, onTitle: true, spot: nil, shot: shot, viewSize: size))
        #expect(!Sky.drawsMoon(.storm, onTitle: true, spot: usual, shot: shot, viewSize: size))
        #expect(!Sky.drawsMoon(.storm, onTitle: false, spot: nil, shot: shot, viewSize: size))
    }

    /// The view sizes the dioramas' own tests check their wide shots at: the Duo's outer display, the two
    /// phones upright, and the Duo's split stage pane.
    static let viewSizes: [SIMD2<Float>] = [[466, 678], [390, 844], [440, 956], [466, 363]]

    /// On every title of the six dioramas the disc is whole or absent: inside the screen with its clearance,
    /// under the wordmark, above the card, and with at most 40% of it behind the model. Under the storm there
    /// is none.
    @Test func theTitlesMoonIsWholeOrNotDrawn() throws {
        var displays = Self.displays
        // The bare view sizes too, with nothing covered and with a card over the bottom.
        for size in Self.viewSizes {
            displays.append(Display(name: "\(size) bare", size: size, covered: Covered()))
            displays.append(Display(name: "\(size) card", size: size, covered: Covered(top: 0.2, bottom: 0.45)))
        }
        for (blueprint, outline) in try Self.outlines() {
            for display in displays {
                let shot = Self.titleShot(blueprint, display)
                let skyline = Sky.skyline(of: outline, shot: shot, viewSize: display.size)
                let spot = Sky.titleMoonSpot(viewSize: display.size, covered: display.covered, skyline: skyline)
                let label = "\(blueprint.caseID) on \(display)"
                guard blueprint.theme.sky == .clear else {
                    #expect(!Sky.drawsMoon(blueprint.theme.sky, onTitle: true, spot: spot, shot: shot, viewSize: display.size),
                            "\(label): a storm has no moon")
                    continue
                }
                #expect(Sky.drawsMoon(.clear, onTitle: true, spot: spot, shot: shot, viewSize: display.size) == (spot != nil))
                guard let spot else { continue }
                let left = display.covered.leading * display.size.x, right = display.size.x * (1 - display.covered.trailing)
                let top = display.covered.top * display.size.y, bottom = display.size.y * (1 - display.covered.bottom)
                #expect(spot.centre.x - spot.radius >= left + Sky.titleMoonClearance - 0.01, "\(label): cut on the leading side")
                #expect(spot.centre.x + spot.radius <= right - Sky.titleMoonClearance + 0.01, "\(label): cut on the trailing side")
                #expect(spot.centre.y - spot.radius >= top + Sky.titleMoonClearance, "\(label): under the wordmark")
                #expect(spot.centre.y + spot.radius <= bottom - Sky.titleMoonClearance + 0.01, "\(label): under the card")
                #expect(skyline.hidden(of: spot) <= Sky.titleMoonMostHidden + 0.001, "\(label): \(skyline.hidden(of: spot)) hidden")
                // The drawn disc is that circle: every point of its rim is on screen.
                let pose = Sky.titleMoonPose(spot: spot, shot: shot, viewSize: display.size)
                for k in 0..<12 {
                    let a = Float(k) / 12 * 2 * .pi
                    let rim = pose.position + pose.rotation.act([cos(a), 0, sin(a)] * Sky.moonRadius * pose.scale)
                    let point = try #require(Self.viewPoint(rim, shot, display.size))
                    #expect(point.x >= 0 && point.x <= display.size.x && point.y >= 0 && point.y <= display.size.y, "\(label)")
                }
            }
        }
    }

    /// At rest the disc is cut when part of its rim is on screen and part is off.
    @Test func aRestingMoonCutByTheScreenIsNotDrawn() throws {
        let size = SIMD2<Float>(400, 800)
        let aspect = size.x / size.y
        // Looking straight at the moon from the middle of the scene: whole.
        let toMoon = Sky.moonRestPosition - Sky.centre
        let yaw = atan2(-toMoon.x, -toMoon.z)
        let pitch = -atan2(toMoon.y, simd_length(SIMD2(toMoon.x, toMoon.z)))
        let facing = CameraShot(target: Sky.centre, yaw: yaw, pitch: pitch, distance: 0.1, fieldOfViewDegrees: 34)
        let centre = try #require(ShotPlanner.project(Sky.moonRestPosition, shot: facing, aspect: aspect))
        #expect(abs(centre.x) < 0.01 && abs(centre.y) < 0.01)
        #expect(!Sky.restingMoonIsCut(shot: facing, viewSize: size))
        #expect(Sky.drawsMoon(.clear, onTitle: false, spot: nil, shot: facing, viewSize: size))
        #expect(!Sky.drawsMoon(.storm, onTitle: false, spot: nil, shot: facing, viewSize: size))
        // Turned until the disc's middle is on the screen's side edge: cut.
        let halfWidth = atan(tan(Float(17) * .pi / 180) * aspect)
        var edge = facing
        edge.yaw += halfWidth
        #expect(Sky.restingMoonIsCut(shot: edge, viewSize: size))
        #expect(!Sky.drawsMoon(.clear, onTitle: false, spot: nil, shot: edge, viewSize: size))
        // Turned well past it, or looking the other way: off screen, which is not cut.
        var past = facing
        past.yaw += halfWidth * 2
        #expect(!Sky.restingMoonIsCut(shot: past, viewSize: size))
        var away = facing
        away.yaw += .pi
        #expect(!Sky.restingMoonIsCut(shot: away, viewSize: size))
        #expect(!Sky.restingMoonIsCut(shot: facing, viewSize: .zero))
    }

    // MARK: A theme chooses its sky (decision D36)

    @Test func theLighthouseStandsInAStormAndTheOthersUnderAClearSky() throws {
        for theme in PaletteTheme.allCases {
            #expect(theme.sky == (theme == .lighthouse ? .storm : .clear), "\(theme)")
        }
        let skies = Dictionary(uniqueKeysWithValues: try Self.blueprints().map { ($0.caseID, $0.theme.sky) })
        #expect(skies == ["halley-lens": .clear, "kestrel-violin": .clear, "prompt-book": .clear, "ghost-orchid": .clear,
                          "wren-chart": .clear, "fairweather-cup": .storm])
        // The moonlight is the same light under both: one shadowed directional light in every blueprint.
        for blueprint in try Self.blueprints() {
            var moonlights = 0
            MeshMath.walk(blueprint.root) { node, _ in if node.light?.role == .moon { moonlights += 1 } }
            #expect(moonlights == 1, "\(blueprint.caseID)")
        }
    }

    /// A few low bands, behind the model and inside the stars, each one mesh, in the theme's night colours.
    @Test func stormCloudIsAFewLowBandsInTheNightsColours() throws {
        let meshes = Sky.cloudMeshes()
        #expect(meshes.count == Sky.cloudBands.count && (2...3).contains(meshes.count), "a few bands")
        #expect(Palette.cloudLift.count == meshes.count)
        #expect(meshes == Sky.cloudMeshes(), "the same cloud every time")
        for (index, mesh) in meshes.enumerated() {
            let band = Sky.cloudBands[index]
            #expect(mesh.triangleCount > 100 && mesh.triangleCount < 2_500, "band \(index): \(mesh.triangleCount) triangles")
            let box = try #require(MeshMath.box(around: mesh.positions))
            // Low: the whole band within its own thickness of its height, and none of it above the tallest model.
            #expect(abs(box.center.y - (Sky.centre.y + band.height)) < band.thickness)
            #expect(box.size.y <= band.thickness * 1.4 && box.center.y + box.size.y / 2 < 15.5, "band \(index) is low")
            for p in mesh.positions {
                let flat = SIMD2<Float>(p.x - Sky.centre.x, p.z - Sky.centre.z)
                #expect(simd_length(flat) < Sky.shellRadius - 1 && simd_length(flat) > Sky.shellRadius - 4, "inside the stars")
                #expect(p.z < 1, "behind the model, never in front of the camera")
            }
            // Every face looks at the middle of the scene.
            for t in stride(from: 0, to: mesh.indices.count, by: 3) {
                let a = mesh.positions[Int(mesh.indices[t])], b = mesh.positions[Int(mesh.indices[t + 1])]
                let c = mesh.positions[Int(mesh.indices[t + 2])]
                let normal = simd_cross(b - a, c - a)
                guard simd_length(normal) > 1e-6 else { continue }
                #expect(simd_dot(normal, Sky.centre - a) > 0, "band \(index) faces inward")
            }
        }
        // Lowest first, and each a little farther out than the one under it.
        let heights = Sky.cloudBands.map(\.height)
        #expect(heights == heights.sorted())
        // The colours: between the theme's night and its moonlight, lightest at the horizon, none of them the night.
        let night = Palette.rgb(.night, theme: .lighthouse), moon = Palette.rgb(.moon, theme: .lighthouse)
        func luminance(_ c: SIMD3<Float>) -> Float { simd_dot(c, [0.2126, 0.7152, 0.0722]) }
        var last = luminance(moon)
        for index in meshes.indices {
            let tone = Palette.cloud(band: index, theme: .lighthouse)
            #expect(luminance(tone) < last && luminance(tone) > luminance(night) + 0.02, "band \(index)")
            #expect(luminance(tone) < 0.25, "band \(index) stays dark")
            for axis in 0..<3 { #expect(tone[axis] >= min(night[axis], moon[axis]) && tone[axis] <= max(night[axis], moon[axis])) }
            last = luminance(tone)
        }
    }

    /// The swatches the cloud's mesh points at: one flat colour per band, exactly the palette's.
    @MainActor @Test func theCloudsSwatchesAreThePalettesColours() throws {
        let tones = Sky.cloudBands.indices.map { Palette.cloud(band: $0, theme: .lighthouse) }
        let image = try #require(Effects.swatches(tones))
        #expect(image.width == 8 * tones.count && image.height == 8)
        let data = try #require(image.dataProvider?.data as Data?)
        for (index, tone) in tones.enumerated() {
            // The middle of each swatch.
            let offset = 4 * image.bytesPerRow + (index * 8 + 4) * 4
            for channel in 0..<3 {
                #expect(abs(Float(data[offset + channel]) - tone[channel] * 255) <= 1, "band \(index) channel \(channel)")
            }
        }
        #expect(Effects.swatches([]) == nil)
    }

    static func snapshot(_ focus: CameraFocus) -> SceneSnapshot {
        var snapshot = SceneSnapshot()
        snapshot.focus = focus
        snapshot.lighting = focus == .title ? .title : .gala
        return snapshot
    }

    /// On the stage, for the six dioramas: under the storm no star and no moon is drawn in any wide shot at any
    /// size, and the cloud is; under a clear sky the stars are drawn, there is no cloud, and the moon is whole
    /// on screen, or off it, or not drawn.
    @MainActor @Test func theStageDrawsTheSkyItsThemeChose() throws {
        let coverings = [Covered(), Covered(top: 0.2, bottom: 0.45), Covered(top: 0.24, bottom: 0.35, trailing: 0.21)]
        for blueprint in try Self.blueprints() {
            let coordinator = try StageCoordinator(blueprint: blueprint)
            let root = coordinator.realized.root
            let stars = try #require(root.findEntity(named: Sky.starsName))
            let moon = try #require(root.findEntity(named: Sky.moonName))
            let storm = blueprint.theme.sky == .storm
            #expect(stars.isEnabled == !storm, "\(blueprint.caseID): stars")
            #expect((coordinator.effects.cloud != nil) == storm, "\(blueprint.caseID): cloud")
            #expect((root.findEntity(named: Sky.cloudName) != nil) == storm)
            if let cloud = coordinator.effects.cloud {
                // One draw for the whole sky, in place of the two it takes out.
                let model = try #require(cloud.components[ModelComponent.self])
                #expect(cloud.isEnabledInHierarchy && cloud.children.isEmpty && model.materials.count == 1)
                #expect(model.materials[0] is UnlitMaterial, "drawn in the palette's colours, not lit")
                #expect(cloud.parent?.name == Sky.skyName, "outside the diorama: the turntable never spins it")
                let drawn = cloud.visualBounds(relativeTo: nil)
                let all = try #require(MeshMath.box(around: Sky.cloudMeshes().flatMap(\.positions)))
                #expect(simd_distance(drawn.center, all.center) < 0.01 && simd_distance(drawn.extents, all.size) < 0.01, "every band")
            }
            for size in Self.viewSizes { for covered in coverings { for focus in [CameraFocus.title, .overview, .cabinet, .reveal(.restored)] {
                var snapshot = Self.snapshot(focus)
                snapshot.culprit = blueprint.layout.suspects.keys.sorted { $0.rawValue < $1.rawValue }.first
                coordinator.apply(snapshot, options: StageOptions(covered: covered, frozen: true), viewSize: size)
                coordinator.tick(dt: 1.0 / 60)
                coordinator.tick(dt: 1.0 / 60)
                let label = "\(blueprint.caseID) \(focus) at \(size)"
                if storm {
                    #expect(!moon.isEnabled && !stars.isEnabled, "\(label): a storm has no moon and no stars")
                    continue
                }
                #expect(stars.isEnabled, "\(label)")
                guard moon.isEnabled else { continue }
                // Whole, or wholly off screen: never cut by an edge.
                let shot = try #require(coordinator.camera.rendered)
                var inside = 0, outside = 0
                for k in 0..<16 {
                    let a = Float(k) / 16 * 2 * .pi
                    let rim = moon.position + moon.orientation.act([cos(a), 0, sin(a)] * Sky.moonRadius * moon.scale.x)
                    if let p = Self.viewPoint(rim, shot, size), p.x >= -0.5, p.x <= size.x + 0.5, p.y >= -0.5, p.y <= size.y + 0.5 {
                        inside += 1
                    } else {
                        outside += 1
                    }
                }
                #expect(inside == 0 || outside == 0, "\(label): the screen's edge cuts the moon (\(inside) of 16 rim points on screen)")
                if focus == .title { #expect(outside == 0, "\(label): the title's moon is on screen") }
            } } }
        }
    }

    /// On every campaign title and every display most of the disc is in open sky, and wherever the usual
    /// place would have hidden it the chosen place hides less. Under a clear sky each of these titles has a
    /// place for it.
    @Test func theMoonStaysInTheSkyOnEveryTitle() throws {
        var clear = 0, total = 0
        for (blueprint, outline) in try Self.outlines() where blueprint.theme.sky == .clear {
            for display in Self.displays {
                let skyline = Sky.skyline(of: outline, shot: Self.titleShot(blueprint, display), viewSize: display.size)
                let spot = try #require(Sky.titleMoonSpot(viewSize: display.size, covered: display.covered, skyline: skyline),
                                        "\(blueprint.caseID) on \(display): no moon")
                let hidden = skyline.hidden(of: spot)
                let usual = skyline.hidden(of: try #require(Sky.titleMoonSpot(viewSize: display.size, covered: display.covered)))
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
            // The whole of what the title draws: with two wings, the first one alone (decision D37).
            let whole = Sky.outline(of: blueprint, withInteriors: true)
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
