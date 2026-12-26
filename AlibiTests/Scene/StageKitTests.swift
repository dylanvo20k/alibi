import Foundation
import RealityKit
import simd
import Testing
@testable import Alibi

/// The stage side of the kit: openings, wings, the plugin host, the blueprint swap, themes and picking.
@MainActor @Suite(.serialized) struct StageKitTests {
    static let size = SIMD2<Float>(390, 844)

    static func snapshot(_ layout: SceneLayout, focus: CameraFocus = .overview) -> SceneSnapshot {
        var s = SceneSnapshot()
        s.focus = focus
        s.lighting = .gala
        for id in layout.suspects.keys { s.suspects[id] = SuspectVisual() }
        for id in layout.evidence.keys { s.evidence[id] = .undiscovered }
        return s
    }

    static func transforms(_ root: Entity) -> [String: Transform] {
        var out: [String: Transform] = [:]
        func visit(_ e: Entity, _ path: String) {
            let key = path + "/" + e.name
            out[key] = e.transform
            for (i, c) in e.children.enumerated() { visit(c, key + "#\(i)") }
        }
        visit(root, "")
        return out
    }

    static func count(_ e: Entity) -> Int { 1 + e.children.reduce(0) { $0 + count($1) } }

    // MARK: Openings

    @Test func containersOpenAndRevealWhatTheyHide() throws {
        StageCache.coordinator = nil
        let b = try KitFixtures.blueprint()
        let coordinator = try StageCoordinator(blueprint: b)
        let frozen = StageOptions(frozen: true)
        var s = Self.snapshot(b.layout, focus: .room(RoomID("library")))
        coordinator.apply(s, options: frozen, viewSize: Self.size)
        let chest = try #require(coordinator.realized.openings["chest"])
        let rest = chest.transform
        let photo = try #require(coordinator.realized.interactables[.evidence(KitFixtures.item(.photo))])
        #expect(!photo.isEnabled, "hidden while the chest is shut")

        s.opened = ["chest"]
        coordinator.apply(s, options: frozen, viewSize: Self.size)
        #expect(photo.isEnabled, "shown once the chest opens")
        let marker = try #require(chest.parent?.children.first { $0.name == DioramaBuilder.openPoseName("chest") })
        #expect(simd_distance(chest.transform.translation, marker.transform.translation) < 1e-5)
        #expect(simd_distance(chest.transform.translation, rest.translation) > 0.1, "the lid moved")

        s.opened = []
        coordinator.apply(s, options: frozen, viewSize: Self.size)
        #expect(simd_distance(chest.transform.translation, rest.translation) < 1e-5 && !photo.isEnabled)
    }

    @Test func theHidingPlaceOpensForTheReveal() {
        var s = SceneSnapshot()
        #expect(!OpeningsPlugin.isOpen("box", in: s, hidingContainer: "box"))
        s.focus = .reveal(.accused)
        #expect(!OpeningsPlugin.isOpen("box", in: s, hidingContainer: "box"))
        s.focus = .reveal(.hidingPlace)
        #expect(OpeningsPlugin.isOpen("box", in: s, hidingContainer: "box"))
        #expect(!OpeningsPlugin.isOpen("other", in: s, hidingContainer: "box"))
        s.focus = .overview
        s.prize = .onDisplay
        #expect(OpeningsPlugin.isOpen("box", in: s, hidingContainer: "box"))
        s.prize = .hidden
        s.opened = ["other"]
        #expect(OpeningsPlugin.isOpen("other", in: s, hidingContainer: "box"))
        #expect(!OpeningsPlugin.isOpen("", in: s, hidingContainer: ""))
    }

    @Test func halleysChartBoxLidIsTheReplaysHidingLid() throws {
        let scene = try Realizer.realize(try DioramaBuilderTests.halley())
        #expect(scene.openings["starChartBox"] != nil)
        #expect(scene.hidingLid === scene.openings["starChartBox"])
    }

    // MARK: Wings

    @Test func oneWingIsShownAndTheOtherIsItsProxy() throws {
        StageCache.coordinator = nil
        let b = try KitFixtures.blueprint()
        let coordinator = try StageCoordinator(blueprint: b)
        let realized = coordinator.realized
        let front = try #require(realized.wings[KitFixtures.front]), back = try #require(realized.wings[KitFixtures.back])
        let frontProxy = try #require(realized.wingProxies[KitFixtures.front])
        let backProxy = try #require(realized.wingProxies[KitFixtures.back])
        var s = Self.snapshot(b.layout)
        coordinator.apply(s, options: StageOptions(frozen: true), viewSize: Self.size)
        #expect(front.isEnabled && !back.isEnabled && backProxy.isEnabled && !frontProxy.isEnabled)

        // Focusing someone in the service wing switches to it.
        s.focus = .suspect(SuspectID(rawValue: "cy"))
        coordinator.apply(s, options: StageOptions(frozen: true), viewSize: Self.size)
        #expect(!front.isEnabled && back.isEnabled && frontProxy.isEnabled && !backProxy.isEnabled)
        #expect(coordinator.wings.active == KitFixtures.back)
        // Lamps of the hidden wing are off.
        #expect(realized.lamps[RoomID("hall")]?.isEnabled == false)
        #expect(realized.lamps[RoomID("kitchen")]?.isEnabled == true)

        // An explicit wing with a wide focus.
        s.focus = .overview
        s.wing = KitFixtures.front
        coordinator.apply(s, options: StageOptions(frozen: true), viewSize: Self.size)
        #expect(front.isEnabled && !back.isEnabled)
    }

    @Test func aWingSwitchLandsAtTheMidpointOfTheMove() throws {
        StageCache.coordinator = nil
        let b = try KitFixtures.blueprint()
        let coordinator = try StageCoordinator(blueprint: b)
        var s = Self.snapshot(b.layout)
        coordinator.apply(s, options: StageOptions(), viewSize: Self.size)
        #expect(coordinator.wings.active == KitFixtures.front)
        s.focus = .room(RoomID("pantry"))
        coordinator.apply(s, options: StageOptions(), viewSize: Self.size)
        #expect(coordinator.wings.active == KitFixtures.front, "still the old wing while the camera leaves")
        coordinator.tick(dt: CameraRig.moveDuration / 2 + 0.01)
        #expect(coordinator.wings.active == KitFixtures.back)
        // Reduce Motion cuts, so the switch is immediate.
        s.focus = .room(RoomID("hall"))
        coordinator.apply(s, options: StageOptions(reduceMotion: true), viewSize: Self.size)
        #expect(coordinator.wings.active == KitFixtures.front)
    }

    @Test func activeWingFollowsTheFocusThenTheSnapshot() throws {
        let l = try KitFixtures.blueprint().layout
        var s = SceneSnapshot()
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.front)
        s.wing = KitFixtures.back
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.front, "the title shows the first wing alone (decision D37)")
        s.focus = .overview
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.back)
        s.focus = .room(RoomID("hall"))
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.front)
        s.focus = .reveal(.hidingPlace)
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.back, "the crate is in the kitchen")
        s.focus = .reveal(.restored)
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.front, "the prize goes home to the parlour")
        s.focus = .container("chest")
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.front)
        s.focus = .overview
        s.wing = WingID("unknown")
        #expect(ShotPlanner.activeWing(for: s, layout: l) == KitFixtures.front)
    }

    // MARK: Plugins

    @Test func pluginsRunInTheirFixedOrder() {
        let names = StagePlugins.make().map { String(describing: type(of: $0)) }
        #expect(names == ["OpeningsPlugin", "FigureTravelPlugin", "FacadePlugin", "BeaconPlugin", "DarkRoomsPlugin"])
    }

    /// A plugin with nothing to do moves nothing. (Attaching may add its own disabled nodes, such as the
    /// façade's stand-in panels, after the diorama's; everything already there stays put.)
    @Test func idlePluginsLeaveTheSceneAsItIs() throws {
        let b = try DioramaBuilderTests.halley()
        let scene = try Realizer.realize(b)
        let before = Self.transforms(scene.root)
        for plugin in StagePlugins.make() {
            plugin.attach(to: scene, layout: b.layout)
            plugin.apply(old: nil, new: Self.snapshot(b.layout), options: StageOptions(frozen: true))
            plugin.update(deltaTime: 0.1)
        }
        let after = Self.transforms(scene.root)
        #expect(after.count >= before.count)
        for (key, t) in before { #expect(after[key] == t, "\(key) moved or was removed") }
    }

    // MARK: Swap

    /// Cycling six blueprints three times leaves one diorama under the host, the same entity count each time a
    /// blueprint returns, and the same camera entity throughout.
    @Test func swappingBlueprintsLeavesOneDioramaAndNoLeaks() throws {
        StageCache.coordinator = nil
        let halleyFile = try EngineFixtures.shippedHalley()
        var noEvidence = halleyFile
        noEvidence.evidence = []
        var noSuspects = halleyFile
        noSuspects.suspects = []
        let spec = try #require(DioramaCatalog.halleyLens())
        var themed = spec
        themed.theme = .sleeper
        let blueprints: [SceneBlueprint] = [
            try DioramaBuilderTests.halley(),
            try KitFixtures.blueprint(),
            StageTestCard.blueprint(),
            try #require(DioramaBuilder.blueprint(for: spec, caseFile: noEvidence)),
            try #require(DioramaBuilder.blueprint(for: spec, caseFile: noSuspects)),
            try #require(DioramaBuilder.blueprint(for: themed, caseFile: halleyFile)),
        ]
        let holder = StageHolder()
        let anchor = Entity()
        let first = try #require(holder.coordinator(for: blueprints[0]))
        anchor.addChild(first.realized.root)
        anchor.addChild(first.camera.camera)
        let camera = first.camera.camera
        holder.lastApplied = (Self.snapshot(blueprints[0].layout), StageOptions(frozen: true), Self.size)
        var counts: [Int: Int] = [:]
        for cycle in 0..<3 {
            for (i, blueprint) in blueprints.enumerated() where !(cycle == 0 && i == 0) {
                holder.lastApplied?.snapshot = Self.snapshot(blueprint.layout)
                let made = try holder.swap(to: blueprint, in: anchor)
                #expect(holder.coordinator === made && StageCache.coordinator === made)
                #expect(anchor.children.count == 2, "one diorama and the camera")
                #expect(anchor.children.contains { $0 === made.realized.root })
                #expect(made.camera.camera === camera, "the host keeps its camera")
                #expect(made.snapshot != nil, "the swapped stage shows the last snapshot at once")
                let n = Self.count(anchor)
                if let seen = counts[i] { #expect(seen == n, "blueprint \(i): \(seen) then \(n)") } else { counts[i] = n }
            }
        }
        StageCache.coordinator = nil
    }

    @Test func sameDioramaComparesCheaply() throws {
        let a = try DioramaBuilderTests.halley()
        var b = a
        #expect(StageHolder.sameDiorama(a, b))
        b.theme = .theatre
        #expect(!StageHolder.sameDiorama(a, b))
        #expect(!StageHolder.sameDiorama(a, try KitFixtures.blueprint()))
    }

    // MARK: Themes and picking

    @Test func materialsFollowTheBlueprintsTheme() throws {
        let observatory = StageMaterials(theme: .observatory)
        let sleeper = StageMaterials(theme: .sleeper)
        #expect(observatory.theme == .observatory && sleeper.theme == .sleeper)
        for color in PaletteColor.allCases {
            let a = StageMaterials.rgb(color, theme: .glasshouse), b = Palette.rgb(color, theme: .glasshouse)
            #expect(a == b)
        }
        let scene = try Realizer.realize(try KitFixtures.blueprint())
        #expect(scene.theme == .auction)
    }

    @Test func pickingPrefersContainersThenWingsThenRooms() {
        let room = SceneTarget.room(RoomID("a")), wing = SceneTarget.wing(WingID("w")), box = SceneTarget.container("c")
        let who = SceneTarget.suspect(SuspectID(rawValue: "s"))
        #expect(StageCoordinator.resolve(hits: [room, wing, box], snap: nil) == box)
        #expect(StageCoordinator.resolve(hits: [room, wing], snap: nil) == wing)
        #expect(StageCoordinator.resolve(hits: [room, box, who], snap: nil) == who)
        #expect(StageCoordinator.resolve(hits: [room], snap: box) == box)
        #expect(StageCoordinator.resolve(hits: [], snap: nil) == .background)
    }

    @Test func figuresCarryTheirRigs() throws {
        let b = try DioramaBuilderTests.halley()
        let scene = try Realizer.realize(b)
        for (id, golden) in HalleyGolden.rigs {
            let figure = try #require(scene.figures[SuspectID(rawValue: id)]?.components[FigureComponent.self])
            #expect(HalleyGolden.same(figure.rig, golden), "\(id)")
        }
    }
}
