import Foundation
import RealityKit
import Testing
@testable import Alibi

@MainActor
@Suite("Façade and drop ring")
struct FacadeTests {
    func halleyBlueprint() throws -> SceneBlueprint {
        let caseFile = try EngineFixtures.shippedHalley()
        return try #require(DioramaCatalog.blueprint(for: caseFile))
    }

    static func triangles(_ node: NodeSpec) -> Int {
        let own: Int = switch node.shape {
        case .box: 12
        case .triangles(_, _, let indices): indices.count / 3
        case nil: 0
        default: 1_000
        }
        return own + node.children.map(triangles).reduce(0, +)
    }

    @Test func theSpringOpensWithoutOvershootAndSettles() {
        var spring = FacadeSpring(value: 0)
        spring.target = 1
        var last: Float = 0
        var elapsed: Float = 0
        while !spring.isSettled && elapsed < 5 {
            spring.step(1 / 60)
            elapsed += 1 / 60
            #expect(spring.value >= last - 0.0001)
            #expect(spring.value <= 1)
            last = spring.value
        }
        #expect(spring.isSettled)
        #expect(spring.value == 1)
        #expect(elapsed > 0.6 && elapsed < 2.5)
    }

    @Test func aLongFrameDoesNotBlowUp() {
        var spring = FacadeSpring(value: 1)
        spring.target = 0
        spring.step(3)
        #expect((0...1).contains(spring.value))
        spring.snap()
        #expect(spring.value == 0 && spring.isSettled)
        #expect(FacadeSpring.smoothstep(0.5, 1, 0.2) == 0)
        #expect(FacadeSpring.smoothstep(0.5, 1, 1) == 1)
    }

    @Test func fallbackPanelsCoverTheFrontOfTheRoomsWithinBudget() throws {
        let layout = try halleyBlueprint().layout
        let nodes = FacadeFallback.nodes(layout: layout)
        #expect(nodes.count == 2)
        #expect(Set(nodes.compactMap { if case .facade(let left)? = $0.role { left } else { nil } }) == [true, false])
        #expect(nodes.map(Self.triangles).reduce(0, +) <= 300)
        // Still within budget for the largest diorama: ten rooms on two floors.
        var big = layout
        big.rooms = Dictionary(uniqueKeysWithValues: (0..<10).map { index in
            (RoomID("room\(index)"), SceneLayout.Box(center: [Float(index % 5) * 0.4, Float(index / 5) * 0.3 + 0.15, 0],
                                                      size: [0.4, 0.3, 0.5]))
        })
        #expect(FacadeFallback.nodes(layout: big).map(Self.triangles).reduce(0, +) <= 300)

        let rooms = Array(layout.rooms.values)
        let minX = rooms.map { $0.center.x - $0.size.x / 2 }.min()!, maxX = rooms.map { $0.center.x + $0.size.x / 2 }.max()!
        let maxZ = rooms.map { $0.center.z + $0.size.z / 2 }.max()!
        let left = nodes.first { $0.role == .facade(left: true) }!, right = nodes.first { $0.role == .facade(left: false) }!
        // Hinges at the outer edges, in front of the rooms.
        #expect(abs(left.position.x - minX) < 0.001)
        #expect(abs(right.position.x - maxX) < 0.001)
        #expect(left.position.z > maxZ && right.position.z > maxZ)
        // Each slab spans half the width; together they meet in the middle.
        for panel in [left, right] {
            let slab = try #require(panel.children.first { $0.name == "facade.slab" })
            guard case .box(let size, _)? = slab.shape else { Issue.record("slab is not a box"); continue }
            #expect(abs(size.x - (maxX - minX) / 2) < 0.001)
            #expect(slab.castsShadow)
        }
        // A window for every room, each inside its own half; two triangles each.
        var windows = 0
        for panel in nodes {
            let glass = try #require(panel.children.first { $0.name == "facade.windows" })
            guard case .triangles(let positions, let normals, let indices)? = glass.shape else {
                Issue.record("windows are not a quad mesh")
                continue
            }
            #expect(normals.allSatisfy { $0 == [0, 0, 1] })
            windows += indices.count / 6
            for position in positions {
                let x = panel.position.x + position.x
                if panel.role == .facade(left: true) { #expect(x <= (minX + maxX) / 2) } else { #expect(x >= (minX + maxX) / 2) }
            }
        }
        #expect(windows == rooms.count)
        // Nothing to build from: no panels.
        var empty = layout
        empty.rooms = [:]
        #expect(FacadeFallback.nodes(layout: empty).isEmpty)
    }

    @Test func thePluginSwingsHidesAndRingsTheDropTarget() throws {
        let blueprint = try halleyBlueprint()
        let scene = try Realizer.realize(blueprint)
        #expect(scene.facade.isEmpty)                 // Halley's envelope has no panels yet
        let plugin = FacadePlugin()
        plugin.attach(to: scene, layout: blueprint.layout)
        let left = try #require(scene.facade[true]), right = try #require(scene.facade[false])

        var closed = SceneSnapshot()
        closed.opening = 0
        plugin.apply(old: nil, new: closed, options: StageOptions())
        #expect(left.isEnabled && right.isEnabled)
        #expect(!left.components.has(OpacityComponent.self))
        let rest = left.orientation

        // Opening animates over frames, then the panels are switched off.
        var open = closed
        open.opening = 1
        plugin.apply(old: closed, new: open, options: StageOptions())
        plugin.update(deltaTime: 1 / 60)
        #expect(left.isEnabled)
        #expect(left.orientation != rest)
        for _ in 0..<300 { plugin.update(deltaTime: 1 / 60) }
        #expect(!left.isEnabled && !right.isEnabled)

        // Reduce Motion snaps straight back.
        plugin.apply(old: open, new: closed, options: StageOptions(reduceMotion: true))
        #expect(left.isEnabled)
        #expect(abs(left.orientation.angle - rest.angle) < 0.001)

        // The drop ring follows a highlighted figure and goes away after.
        let vance = SuspectID(rawValue: "vance")
        let ring = try #require(scene.dioramaRoot.children.first { $0.name == "device.dropRing" })
        #expect(!ring.isEnabled)
        var hovering = open
        hovering.highlight = .suspect(vance)
        plugin.apply(old: open, new: hovering, options: StageOptions())
        #expect(ring.isEnabled)
        let feet = try #require(blueprint.layout.suspects[vance])
        let position = ring.position(relativeTo: scene.root)
        #expect(abs(position.x - feet.center.x) < 0.001 && abs(position.z - feet.center.z) < 0.001)
        hovering.highlight = .room(RoomID("domeRoom"))
        plugin.apply(old: open, new: hovering, options: StageOptions())
        #expect(!ring.isEnabled)
    }
}
