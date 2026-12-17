import Foundation
import RealityKit
import Testing
import simd
@testable import Alibi

@MainActor @Suite struct RealizerTests {
    static func countNodes(_ node: NodeSpec) -> Int { 1 + node.children.map(countNodes).reduce(0, +) }
    static func countText(_ node: NodeSpec) -> Int {
        (node.shape.map { if case .text = $0 { return 1 } else { return 0 } } ?? 0) + node.children.map(countText).reduce(0, +)
    }
    static func countEntities(_ e: Entity) -> Int { 1 + e.children.map(countEntities).reduce(0, +) }

    @Test func testCardRealizes() throws {
        let blueprint = StageTestCard.blueprint()
        let scene = try Realizer.realize(blueprint)
        // One entity per node, plus one holder per text node that centres the glyphs.
        let expected = Self.countNodes(blueprint.root) + Self.countText(blueprint.root)
        #expect(scene.entityCount == expected)
        #expect(Self.countEntities(scene.root) == expected)
        #expect(try Realizer.makeEntity(from: blueprint).name == blueprint.root.name)
    }

    @Test func shippedBlueprintRealizesWithinBudget() throws {
        let blueprint = StageFixtures.shippedBlueprint()
        let scene = try Realizer.realize(blueprint)
        #expect(scene.entityCount == Self.countNodes(blueprint.root) + Self.countText(blueprint.root))
        #expect(scene.triangleCount <= 60_000, "triangles read from MeshResource.contents: \(scene.triangleCount)")
        #expect(scene.materialCount <= 16, "\(scene.materialCount)")
        #expect(scene.entityCount <= 400, "\(scene.entityCount)")
        let expected = BlueprintWalk.interactables(blueprint.root).map(\.target)
        #expect(Set(scene.interactables.keys) == Set(expected))
        for (target, entity) in scene.interactables {
            #expect(entity.components[InputTargetComponent.self] != nil, "\(target)")
            #expect(entity.components[CollisionComponent.self] != nil, "\(target)")
        }
        #expect(scene.figures.count == 3)
        for (id, entity) in scene.figures {
            let figure = try #require(entity.components[FigureComponent.self])
            #expect(Set(figure.joints.keys) == Set(FigureJoint.allCases), "\(id)")
        }
        #expect(scene.evidenceProps.count == 5)
        #expect(scene.lamps.count == 6)
        #expect(scene.prize != nil && scene.hidingLid != nil && scene.skyGlow != nil)
        for role in [LightSpec.Role.moon, .hero, .selection, .rim] { #expect(scene.lights[role]?.count == 1, "\(role)") }
    }

    @Test func interactablesHaveInputAndCollision() throws {
        let blueprint = StageTestCard.blueprint()
        let scene = try Realizer.realize(blueprint)
        let expected = BlueprintWalk.interactables(blueprint.root).map(\.target)
        #expect(Set(scene.interactables.keys) == Set(expected))
        for (target, entity) in scene.interactables {
            #expect(entity.components[InputTargetComponent.self] != nil, "\(target)")
            #expect(entity.components[CollisionComponent.self] != nil, "\(target)")
            #expect(entity.components[InteractableComponent.self]?.target == target)
            #expect(StageCoordinator.interactable(above: entity) == target)
        }
    }

    @Test func figuresIndexEveryJoint() throws {
        let scene = try Realizer.realize(StageTestCard.blueprint())
        #expect(Set(scene.figures.keys) == [StageTestCard.vance, StageTestCard.park])
        for (id, entity) in scene.figures {
            let figure = try #require(entity.components[FigureComponent.self])
            #expect(figure.suspect == id)
            #expect(Set(figure.joints.keys) == Set(FigureJoint.allCases), "\(id)")
            #expect(Set(figure.rest.keys) == Set(FigureJoint.allCases))
        }
    }

    @Test func lightRolesAndPartsAreIndexed() throws {
        let scene = try Realizer.realize(StageTestCard.blueprint())
        for role in [LightSpec.Role.moon, .hero, .selection, .rim, .roomLamp(StageTestCard.west), .roomLamp(StageTestCard.east)] {
            #expect(scene.lights[role]?.count == 1, "\(role)")
        }
        #expect(scene.lamps.count == 2)
        #expect(scene.glows[StageTestCard.west]?.count == 1)
        #expect(scene.prize != nil && scene.hidingLid != nil && scene.skyGlow != nil)
        #expect(scene.evidenceProps[StageTestCard.tillLog] != nil)
        #expect(scene.dioramaRoot.name == "diorama")
        let moon = try #require(scene.lights[.moon]?.first)
        #expect(moon.components[DirectionalLightComponent.self] != nil)
        #expect(moon.components[DirectionalLightComponent.Shadow.self] != nil)
        let hero = try #require(scene.lights[.hero]?.first)
        #expect(hero.components[SpotLightComponent.Shadow.self] != nil)
    }

    @Test func trianglesWithinBudgetAndMaterialsCached() throws {
        let scene = try Realizer.realize(StageTestCard.blueprint())
        #expect(scene.triangleCount > 0)
        #expect(scene.triangleCount <= 60_000, "got \(scene.triangleCount)")
        #expect(scene.materialCount <= 16)
        // Same spec, same material instance count: cache works.
        let materials = StageMaterials()
        let spec = MaterialSpec(color: .brass, finish: .metal)
        _ = materials.material(spec)
        _ = materials.material(spec)
        #expect(materials.uniqueCount == 1)
    }

    @Test func meshFactoryShapes() throws {
        let lathe = StageGeometry.lathe(profile: [[0, 0], [1, 0], [1, 1], [0, 1]], segments: 12, sweep: 2 * .pi, smooth: false)
        #expect(lathe.indices.count % 3 == 0)
        #expect(lathe.positions.count == lathe.normals.count)
        // Outward normals on the side wall.
        for (p, n) in zip(lathe.positions, lathe.normals) where abs(p.y - 0.5) < 0.5 && simd_length(SIMD2(p.x, p.z)) > 0.9 {
            #expect(simd_dot(SIMD2(p.x, p.z), SIMD2(n.x, n.z)) >= -1e-4)
        }
        let resource = try MeshFactory.make(.lathe(profile: [[0, 0], [1, 0], [1, 1], [0, 1]], segments: 12,
                                                   sweepRadians: 2 * .pi, smooth: true), node: "t")
        #expect(MeshFactory.triangleCount(resource) == 12 * 3 * 2)
        let tri = try MeshFactory.make(.triangles(positions: [[0, 0, 0], [1, 0, 0], [0, 1, 0]], normals: [], indices: [0, 1, 2]), node: "t")
        #expect(MeshFactory.triangleCount(tri) == 1)
        #expect(throws: RealizeError.badTriangles(node: "x")) {
            try MeshFactory.make(.triangles(positions: [[0, 0, 0]], normals: [], indices: [0, 1, 2]), node: "x")
        }
        #expect(throws: RealizeError.emptyText(node: "y")) { try MeshFactory.make(.text(" ", height: 0.1, depth: 0.01), node: "y") }
        _ = try MeshFactory.make(.extrusion(outline: [[0, 0], [1, 0], [0.5, 1]], depth: 0.1, chamfer: 0.01), node: "e")
        _ = try MeshFactory.make(.text("A", height: 0.1, depth: 0.01), node: "a")
    }

    @Test func poseApplicationAndCaughtBeat() {
        let rest = Transform(scale: [1, 2, 1], rotation: simd_quatf(angle: 0.3, axis: [0, 1, 0]), translation: [1, 2, 3])
        let same = PoseMath.apply(.init(), to: rest)
        #expect(simd_distance(same.translation, rest.translation) < 1e-6)
        #expect(abs(simd_dot(same.rotation.vector, rest.rotation.vector)) > 0.99999)
        #expect(CaughtBeat.pose(at: CaughtBeat.duration + 0.01).joints.isEmpty)
        #expect(CaughtBeat.pose(at: -0.1).joints.isEmpty)
        // Continuous: no jump between neighbouring frames, and near zero at both ends.
        var previous = CaughtBeat.pose(at: 0)
        var t = 0.0
        while t < CaughtBeat.duration {
            t += 1.0 / 120
            let pose = CaughtBeat.pose(at: t)
            let a = previous.joints[.root]?.offset ?? .zero, b = pose.joints[.root]?.offset ?? .zero
            #expect(simd_distance(a, b) < 0.02, "t=\(t)")
            previous = pose
        }
        #expect(simd_length(CaughtBeat.pose(at: 0.599).joints[.root]?.offset ?? .zero) < 0.005)
        let peak = CaughtBeat.pose(at: CaughtBeat.recoil)
        #expect((peak.joints[.root]?.offset.z ?? 0) < -0.11, "hops back 12 cm")
    }

    @Test func figureSystemBlendsWithoutPopping() throws {
        let scene = try Realizer.realize(StageTestCard.blueprint())
        let entity = try #require(scene.figures[StageTestCard.vance])
        var figure = try #require(entity.components[FigureComponent.self])
        let head = try #require(figure.joints[.head])
        figure.mood = .evasive
        var last = head.transform
        // Interrupt the blend half-way with another mood; the head must not jump.
        for frame in 0..<60 {
            if frame == 12 { figure.mood = .nervous }
            if frame == 20 { figure.mood = .caught; figure.caughtStartedAt = figure.clock }
            FigureAnimationSystem.step(&figure, dt: 1.0 / 60, frozen: false, reduceMotion: false)
            let now = head.transform
            #expect(simd_distance(now.translation, last.translation) < 0.05, "frame \(frame)")
            last = now
        }
        // Frozen settles on the resting pose exactly.
        figure.mood = .calm
        FigureAnimationSystem.step(&figure, dt: 0, frozen: true, reduceMotion: false)
        #expect(figure.current == FigurePose.resting(mood: .calm, activity: .idle, rig: figure.rig, subdued: false))
    }

    @Test func coordinatorPicksAndPlaysCaughtOnce() throws {
        StageCache.coordinator = nil
        let coordinator = try StageCoordinator(blueprint: StageTestCard.blueprint())
        let size = SIMD2<Float>(390, 844)
        var snapshot = StageDebug.snapshot(for: "overview", suspects: [StageTestCard.vance, StageTestCard.park],
                                           evidence: [StageTestCard.tillLog])!
        coordinator.apply(snapshot, options: StageOptions(frozen: true), viewSize: size)
        coordinator.tick(dt: 1.0 / 60)
        // Suspect and evidence: a tap on the projected centre picks them.
        for target in [SceneTarget.suspect(StageTestCard.vance), .suspect(StageTestCard.park), .evidence(StageTestCard.tillLog)] {
            let entity = try #require(coordinator.realized.interactables[target])
            let p = try #require(coordinator.camera.project(entity.position(relativeTo: nil), viewSize: size))
            #expect(coordinator.pick(p, in: nil) == target)
            // The snap disc: 20 pt off still picks it.
            #expect(coordinator.pick(p + [20, 0], in: nil) == target)
        }
        #expect(coordinator.pick([5, 60], in: nil) == .background)
        // Covered edge: no tap.
        coordinator.apply(snapshot, options: StageOptions(covered: .init(bottom: 0.4), frozen: true), viewSize: size)
        #expect(coordinator.pick([195, 830], in: nil) == nil)

        // Caught beat: once per change into .caught.
        let before = StageDebug.counters.caughtBeats
        let options = StageOptions()
        snapshot.focus = .suspect(StageTestCard.vance)
        snapshot.lighting = .interrogation(StageTestCard.vance)
        snapshot.suspects[StageTestCard.vance] = SuspectVisual(mood: .caught, activity: .listening, isSelected: true)
        coordinator.apply(snapshot, options: options, viewSize: size)
        coordinator.apply(snapshot, options: options, viewSize: size)
        snapshot.suspects[StageTestCard.vance]?.talkPulse = 3
        coordinator.apply(snapshot, options: options, viewSize: size)
        #expect(StageDebug.counters.caughtBeats == before + 1)
        snapshot.suspects[StageTestCard.vance]?.mood = .calm
        coordinator.apply(snapshot, options: options, viewSize: size)
        snapshot.suspects[StageTestCard.vance]?.mood = .caught
        coordinator.apply(snapshot, options: options, viewSize: size)
        #expect(StageDebug.counters.caughtBeats == before + 2)
    }

    @Test func cameraFliesOrCrossFadesWithReduceMotion() throws {
        StageCache.coordinator = nil
        let coordinator = try StageCoordinator(blueprint: StageTestCard.blueprint())
        let size = SIMD2<Float>(390, 844)
        let ids = (suspects: [StageTestCard.vance, StageTestCard.park], evidence: [StageTestCard.tillLog])
        let overview = StageDebug.snapshot(for: "overview", suspects: ids.suspects, evidence: ids.evidence)!
        let room = StageDebug.snapshot(for: "room-east", suspects: ids.suspects, evidence: ids.evidence)!
        var fades: [Double] = []
        coordinator.onCrossFade = { fades.append($0) }

        // Normal: a 0.6 s fly; half-way the camera is between the two shots.
        coordinator.apply(overview, options: StageOptions(), viewSize: size)
        coordinator.tick(dt: 0.016)
        let start = coordinator.camera.camera.position(relativeTo: nil)
        coordinator.apply(room, options: StageOptions(), viewSize: size)
        coordinator.tick(dt: 0.3)
        let mid = coordinator.camera.camera.position(relativeTo: nil)
        coordinator.tick(dt: 0.4)
        let end = coordinator.camera.camera.position(relativeTo: nil)
        #expect(simd_distance(start, mid) > 0.1 && simd_distance(mid, end) > 0.1)
        #expect(fades.isEmpty)

        // Reduce Motion: a 0.2 s cross-fade and a cut at its midpoint, no fly.
        let reduced = StageOptions(reduceMotion: true)
        coordinator.apply(room, options: reduced, viewSize: size)
        coordinator.apply(overview, options: reduced, viewSize: size)
        #expect(fades == [0.2])
        coordinator.tick(dt: 0.05)
        #expect(simd_distance(coordinator.camera.camera.position(relativeTo: nil), end) < 1e-4, "no movement before the cut")
        coordinator.tick(dt: 0.06)
        coordinator.tick(dt: 0.016)
        let cut = coordinator.camera.camera.position(relativeTo: nil)
        let target = ShotPlanner.cameraPosition(coordinator.shot(for: overview))
        #expect(simd_distance(cut, target) < 1e-3, "cut straight to the new shot")
    }

    @Test func debugStatesAllResolve() {
        for state in StageDebug.allStates() {
            #expect(StageDebug.snapshot(for: state) != nil, "\(state)")
        }
        #expect(StageDebug.snapshot(for: "nonsense") == nil)
        let caught = StageDebug.snapshot(for: "suspect-park-caught")!
        #expect(caught.suspects[SuspectID(rawValue: "park")]?.mood == .caught)
        #expect(caught.focus == .suspect(SuspectID(rawValue: "park")))
        #expect(StageDebug.snapshot(for: "reveal-restored")?.culprit == SuspectID(rawValue: "vance"))
        #expect(StageDebug.snapshot(for: "examine-display-case")?.evidence[EvidenceID(rawValue: "display-case")] == .examining)
    }

    @Test func lightLevelsFollowSnapshot() {
        let layout = StageTestCard.layout()
        var s = StageDebug.snapshot(for: "suspect-vance-evasive", suspects: [StageTestCard.vance, StageTestCard.park],
                                    evidence: [StageTestCard.tillLog])!
        var levels = LightRig.levels(for: s, layout: layout)
        #expect(levels.selection?.target == StageTestCard.vance)
        #expect(levels.selection?.level == 0.7, "evasive beam is 30% dimmer")
        #expect(levels.lamps[StageTestCard.west] == 1 && levels.lamps[StageTestCard.east] == 0.4, "other rooms dim to 40%")
        s = StageDebug.snapshot(for: "lineup", suspects: [StageTestCard.vance, StageTestCard.park], evidence: [])!
        levels = LightRig.levels(for: s, layout: layout)
        #expect(levels.lineup.count == 2)
        #expect(levels.lineup.first { $0.target == StageTestCard.vance }?.hard == true)
        #expect(!levels.lampsEnabled)
    }
}
