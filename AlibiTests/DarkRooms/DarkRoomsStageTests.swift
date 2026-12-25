// AlibiTests/DarkRooms/DarkRoomsStageTests.swift
// Dark rooms on the stage (D26): the lamp is unlit, nothing in the room glints, its items and containers do
// not take taps, and a figure standing there still does.
import Foundation
import RealityKit
import Testing
import UIKit
import simd
@testable import Alibi

@MainActor
@Suite(.serialized) struct DarkRoomsStageTests {
    typealias F = DarkFixture
    static let size = SIMD2<Float>(390, 844)
    static let frozen = StageOptions(frozen: true)

    static func snapshot(_ layout: SceneLayout, dark: Set<RoomID>, focus: CameraFocus = .overview) -> SceneSnapshot {
        var s = SceneSnapshot()
        s.focus = focus
        s.lighting = .gala
        for id in layout.suspects.keys { s.suspects[id] = SuspectVisual() }
        for id in layout.evidence.keys { s.evidence[id] = .undiscovered }
        s.dark = dark
        return s
    }

    static func intensity(_ lamp: Entity) -> Float { lamp.components[PointLightComponent.self]?.intensity ?? -1 }

    static func sparkle(_ coordinator: StageCoordinator, _ id: EvidenceID) throws -> Entity {
        let prop = try #require(coordinator.realized.evidenceProps[id])
        return try #require(prop.children.first { $0.name == "stage.glint.\(id.rawValue)" })
    }

    /// Every entity under `entity` that draws a mesh, leaving out what the stage itself adds.
    static func drawn(under entity: Entity) -> [Entity] {
        let own: [Entity] = entity.components.has(ModelComponent.self) && !entity.name.hasPrefix("stage.") ? [entity] : []
        return own + entity.children.filter { !$0.name.hasPrefix("stage.") }.flatMap(drawn(under:))
    }

    /// The summed colour of each drawn entity's first material, by entity name (names are unique in a diorama).
    static func brightness(_ root: Entity) -> [String: Float] {
        var out: [String: Float] = [:]
        for entity in drawn(under: root) {
            let material = entity.components[ModelComponent.self]?.materials.first
            let tint = (material as? PhysicallyBasedMaterial)?.baseColor.tint ?? (material as? UnlitMaterial)?.color.tint
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard let tint, tint.getRed(&r, green: &g, blue: &b, alpha: &a) else { continue }
            out[entity.name] = Float(r + g + b)
        }
        return out
    }

    static func point(_ coordinator: StageCoordinator, _ target: SceneTarget) throws -> SIMD2<Float> {
        let entity = try #require(coordinator.realized.interactables[target])
        return try #require(coordinator.camera.project(entity.position(relativeTo: nil), viewSize: size))
    }

    @Test func aDarkRoomIsUnlitAndNothingInItGlintsUntilItsLampIsLit() throws {
        StageCache.coordinator = nil
        let blueprint = try F.stage()
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let plugin = try #require(coordinator.plugins.compactMap { $0 as? DarkRoomsPlugin }.first)
        var s = Self.snapshot(blueprint.layout, dark: Set(F.rooms))
        coordinator.apply(s, options: Self.frozen, viewSize: Self.size)
        coordinator.tick(dt: 1.0 / 60)

        let lamps = coordinator.realized.lamps
        for room in F.rooms {
            let lamp = try #require(lamps[room])
            #expect(Self.intensity(lamp) == 0, "\(room.rawValue): no light")
            #expect(lamp.isEnabled, "\(room.rawValue): the lamp itself stays in view")
            #expect(plugin.showsUnlitLamp(room), "\(room.rawValue)")
            #expect(plugin.gloom(of: room) == 1, "\(room.rawValue): only a fraction of its colour")
        }
        let lit = try #require(lamps[.domeRoom])
        #expect(Self.intensity(lit) > 0 && !plugin.showsUnlitLamp(.domeRoom) && plugin.gloom(of: .domeRoom) == 0)
        // The gloom takes the room's shell and furniture, never the figure standing in it. Measured against
        // the same diorama realized afresh, where every part wears the colours it was built with.
        let fresh = try Realizer.realize(blueprint)
        let dark = Self.brightness(coordinator.realized.root), built = Self.brightness(fresh.root)
        let memoProp = try #require(coordinator.realized.evidenceProps[F.memo])
        let memoParts = Self.drawn(under: memoProp).map(\.name)
        #expect(!memoParts.isEmpty)
        for name in memoParts {
            let was = try #require(built[name]), now = try #require(dark[name])
            #expect(now < was * DarkRoomsPlugin.gloom + 0.01 && now > 0, "\(name): a fraction of its colour, not black")
        }
        let archiveParts = Self.drawn(under: try #require(coordinator.realized.roomShells[.archive])).map(\.name)
        #expect(archiveParts.filter { (dark[$0] ?? 0) < (built[$0] ?? 0) }.count > 3)
        // The frame (the cut edges of the room's floor and walls) keeps more of its colour, so the house keeps
        // its outline, and so does the paper the name plate is lettered in, so the name stays readable.
        for kind in [Palette.cut, Palette.paper] {
            let name = "room.archive.\(Palette.name(kind))"
            let was = try #require(built[name]), now = try #require(dark[name])
            #expect(now > was * DarkRoomsPlugin.gloom && now < was, "\(name)")
        }
        let park = try #require(coordinator.realized.interactables[.suspect(F.park)])
        let parkParts = Self.drawn(under: park).map(\.name)
        #expect(!parkParts.isEmpty && parkParts.allSatisfy { dark[$0] == built[$0] }, "Park keeps his colours")
        let domeParts = Self.drawn(under: try #require(coordinator.realized.roomShells[.domeRoom])).map(\.name)
        #expect(domeParts.allSatisfy { dark[$0] == built[$0] }, "a lit room is as it was built")

        for id in [F.memo, F.till, F.keyLog] {
            #expect(try !Self.sparkle(coordinator, id).isEnabled, "\(id.rawValue) glints in the dark")
            let target = try #require(coordinator.realized.interactables[.evidence(id)])
            #expect(target.components[AccessibilityComponent.self]?.isAccessibilityElement == false)
        }
        for id in [F.displayCase, F.ticket] {
            #expect(try Self.sparkle(coordinator, id).isEnabled, "\(id.rawValue) glints in a lit room")
            let target = try #require(coordinator.realized.interactables[.evidence(id)])
            #expect(target.components[AccessibilityComponent.self]?.isAccessibilityElement == true)
        }

        // Light the archive: its lamp gives light, its item glints, the other dark rooms stay as they were.
        s.dark.remove(.archive)
        coordinator.apply(s, options: Self.frozen, viewSize: Self.size)
        coordinator.tick(dt: 1.0 / 60)
        #expect(Self.intensity(try #require(lamps[.archive])) > 0 && !plugin.showsUnlitLamp(.archive))
        #expect(plugin.gloom(of: .archive) == 0)
        let relit = Self.brightness(coordinator.realized.root)
        #expect(archiveParts.allSatisfy { relit[$0] == built[$0] }, "lit, the archive wears its own colours again")
        #expect(try Self.sparkle(coordinator, F.memo).isEnabled)
        let memo = try #require(coordinator.realized.interactables[.evidence(F.memo)])
        #expect(memo.components[AccessibilityComponent.self]?.isAccessibilityElement == true)
        #expect(try !Self.sparkle(coordinator, F.till).isEnabled && plugin.showsUnlitLamp(.giftShop))

        // A taken item never glints, lit or not.
        s.evidence[F.memo] = .collected
        coordinator.apply(s, options: Self.frozen, viewSize: Self.size)
        #expect(try !Self.sparkle(coordinator, F.memo).isEnabled)
    }

    @Test func tapsDoNotReachItemsInADarkRoomButDoReachAFigureThere() throws {
        StageCache.coordinator = nil
        let blueprint = try F.stage()
        let coordinator = try StageCoordinator(blueprint: blueprint)
        var s = Self.snapshot(blueprint.layout, dark: Set(F.rooms))
        coordinator.apply(s, options: Self.frozen, viewSize: Self.size)
        coordinator.tick(dt: 1.0 / 60)

        for id in [F.memo, F.till, F.keyLog] {
            let p = try Self.point(coordinator, .evidence(id))
            let picked = coordinator.pick(p, in: nil)
            #expect(picked != .evidence(id), "\(id.rawValue) is out of reach")
            #expect(coordinator.snapCandidate(near: p) != .evidence(id), "\(id.rawValue) does not snap")
        }
        // In lit rooms nothing changes.
        for id in [F.displayCase, F.ticket] {
            #expect(coordinator.snapCandidate(near: try Self.point(coordinator, .evidence(id))) == .evidence(id))
        }
        // Park stands in the dark key nook: the tap still finds him.
        #expect(blueprint.layout.suspectRoom[F.park] == .keyNook)
        let park = try Self.point(coordinator, .suspect(F.park))
        #expect(coordinator.snapCandidate(near: park) == .suspect(F.park))
        #expect(coordinator.pick(park, in: nil) == .suspect(F.park))

        // A ray that crosses an item in the dark lands on its room.
        let hits: [SceneTarget] = [.evidence(F.memo), .room(.archive)]
        #expect(StageCoordinator.resolve(hits: hits, snap: nil) == .evidence(F.memo), "lit: the item wins")
        let layout = blueprint.layout
        let reachable = hits.filter { DarkRoomsDirector.darkRoom(of: $0, dark: s.dark, layout: layout) == nil }
        #expect(StageCoordinator.resolve(hits: reachable, snap: nil) == .room(.archive))

        // Lit, the item takes the tap again.
        s.dark = []
        coordinator.apply(s, options: Self.frozen, viewSize: Self.size)
        for id in [F.memo, F.till, F.keyLog] {
            #expect(coordinator.snapCandidate(near: try Self.point(coordinator, .evidence(id))) == .evidence(id))
        }
        #expect(coordinator.pick(try Self.point(coordinator, .evidence(F.memo)), in: nil) == .evidence(F.memo))
    }

    @Test func theLampWarmsUpOverAMomentAndCutsWhenFrozen() throws {
        StageCache.coordinator = nil
        let blueprint = try F.stage()
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let plugin = try #require(coordinator.plugins.compactMap { $0 as? DarkRoomsPlugin }.first)
        var s = Self.snapshot(blueprint.layout, dark: [.archive])
        coordinator.apply(s, options: StageOptions(), viewSize: Self.size)
        coordinator.tick(dt: 1.0 / 60)
        #expect(plugin.showsUnlitLamp(.archive))

        s.dark = []
        coordinator.apply(s, options: StageOptions(), viewSize: Self.size)
        coordinator.tick(dt: 0.1)
        #expect(plugin.isWarming(.archive), "the globe is coming up")
        #expect(plugin.gloom(of: .archive) > 0 && plugin.gloom(of: .archive) < 1, "and the gloom is lifting")
        coordinator.tick(dt: Double(DarkRoomsDirector.warmUp))
        #expect(!plugin.isWarming(.archive) && !plugin.showsUnlitLamp(.archive) && plugin.gloom(of: .archive) == 0)

        // Reduce Motion: no warm-up of the globe, the light simply fades in.
        s.dark = [.giftShop]
        coordinator.apply(s, options: StageOptions(reduceMotion: true), viewSize: Self.size)
        s.dark = []
        coordinator.apply(s, options: StageOptions(reduceMotion: true), viewSize: Self.size)
        #expect(!plugin.isWarming(.giftShop) && !plugin.showsUnlitLamp(.giftShop))
    }

    /// Acceptance 2: a snapshot without dark rooms leaves a shipped stage exactly as it was.
    @Test func withoutDarkRoomsTheStageIsUntouched() throws {
        StageCache.coordinator = nil
        let blueprint = StageFixtures.shippedBlueprint()
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let plugin = try #require(coordinator.plugins.compactMap { $0 as? DarkRoomsPlugin }.first)
        coordinator.apply(Self.snapshot(blueprint.layout, dark: []), options: Self.frozen, viewSize: Self.size)
        coordinator.tick(dt: 1.0 / 60)
        for (room, lamp) in coordinator.realized.lamps {
            #expect(Self.intensity(lamp) > 0 && !plugin.showsUnlitLamp(room) && plugin.gloom(of: room) == 0, "\(room.rawValue)")
            #expect(lamp.children.allSatisfy { $0.name != "stage.lampGlint" })
        }
        for id in blueprint.layout.evidence.keys { #expect(try Self.sparkle(coordinator, id).isEnabled) }
    }
}
