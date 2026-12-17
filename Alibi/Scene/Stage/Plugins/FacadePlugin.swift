// Scene/Stage/Plugins/FacadePlugin.swift
// SF6: the façade panels swing with `SceneSnapshot.opening` (cosmetic only; layout never depends on the
// hinge), and a brass ring marks the figure a dragged notebook card is over (`snapshot.highlight`).
// Owned by DEV.
//
// Façade nodes come from the diorama's envelope (`NodeRole.facade(left:)`): the node's authored transform
// is the closed pose and its origin lies on the hinge line at the house's outer edge. Opening rotates each
// panel about its own vertical axis, towards the viewer, fading over the last part of the swing. Until an envelope supplies panels, the plugin
// builds a plain pair from the layout (`FacadeFallback`). Fully open and at rest, the panels are disabled,
// so the open house is exactly the cutaway the rest of the game frames.
import Foundation
import RealityKit
import simd

@MainActor final class FacadePlugin: StagePlugin {
    /// How far a panel swings when fully open.
    static let openAngle: Float = 105 * .pi / 180

    private struct Panel {
        let entity: Entity
        let rest: simd_quatf
        let left: Bool
    }

    private var panels: [Panel] = []
    private var spring = FacadeSpring(value: 1)
    private var reduceMotion = false
    private var frozen = false
    private var ring: Entity?
    private var ringSuspect: SuspectID?
    private var layout: SceneLayout?
    private weak var scene: RealizedScene?
    private var clock: Float = 0

    func attach(to scene: RealizedScene, layout: SceneLayout) {
        self.scene = scene
        self.layout = layout
        let builder = Realizer.Builder()
        if scene.facade.isEmpty {
            for spec in FacadeFallback.nodes(layout: layout) {
                guard let entity = try? builder.build(spec) else { continue }
                scene.dioramaRoot.addChild(entity)
                // The layout is in the blueprint root's space; the diorama root may sit under a transform.
                entity.setTransformMatrix(Transform(translation: spec.position).matrix, relativeTo: scene.root)
                if case .facade(let left)? = spec.role { scene.facade[left] = entity }
            }
        }
        panels = scene.facade.map { Panel(entity: $0.value, rest: $0.value.orientation, left: $0.key) }
        if let made = try? builder.build(FacadeFallback.ringNode()) {
            made.isEnabled = false
            scene.dioramaRoot.addChild(made)
            ring = made
        }
        pose()
    }

    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions) {
        reduceMotion = options.reduceMotion
        frozen = options.frozen
        spring.target = new.opening
        if old == nil || reduceMotion || frozen { spring.snap() }
        pose()

        let suspect: SuspectID? = if case .suspect(let id)? = new.highlight { id } else { nil }
        if suspect != ringSuspect {
            ringSuspect = suspect
            placeRing()
        }
    }

    func update(deltaTime: Float) {
        guard deltaTime > 0 else { return }
        clock += deltaTime
        if !spring.isSettled {
            spring.step(deltaTime)
            pose()
        }
        if let ring, ring.isEnabled {
            let pulse: Float = reduceMotion ? 1 : 1 + 0.07 * sin(clock * 4.2)
            ring.scale = SIMD3(repeating: pulse)
        }
    }

    // MARK: Façade

    private func pose() {
        let amount = spring.value
        let visible = amount < 0.995 || !spring.isSettled
        // Over the last part of the swing the panels fade, so they leave the shot instead of popping out
        // (the camera stands to one side, so one panel always swings towards it).
        let opacity = 1 - FacadeSpring.smoothstep(0.55, 0.98, amount)
        for panel in panels {
            let angle = amount * Self.openAngle * (panel.left ? -1 : 1)
            panel.entity.orientation = panel.rest * simd_quatf(angle: angle, axis: [0, 1, 0])
            if panel.entity.isEnabled != visible { panel.entity.isEnabled = visible }
            if opacity < 0.999 {
                panel.entity.components.set(OpacityComponent(opacity: opacity))
            } else if panel.entity.components.has(OpacityComponent.self) {
                panel.entity.components.remove(OpacityComponent.self)
            }
        }
    }

    // MARK: Drop ring

    private func placeRing() {
        guard let ring, let scene else { return }
        guard let suspect = ringSuspect, let box = layout?.suspects[suspect] else {
            ring.isEnabled = false
            return
        }
        // Wide enough to read clearly around the figure's base, scaled to the figure.
        let radius = max(box.size.x, box.size.z) * 0.85 + box.size.y * 0.05
        let feet = SIMD3<Float>(box.center.x, box.center.y - box.size.y / 2 + box.size.y * 0.012, box.center.z)
        ring.setPosition(feet, relativeTo: scene.root)
        ring.scale = .one
        // The ring mesh has a unit radius; its child is sized to the figure, the holder pulses.
        ring.children.first?.scale = SIMD3(radius, 1, radius)
        ring.isEnabled = true
    }
}

/// A critically damped spring towards the target opening: about 1.2 s from closed to open, no overshoot.
struct FacadeSpring: Equatable, Sendable {
    static let stiffness: Float = 5.2
    var value: Float
    var velocity: Float = 0
    var target: Float

    init(value: Float) {
        self.value = value
        self.target = value
    }

    var isSettled: Bool { abs(value - target) < 0.0005 && abs(velocity) < 0.0005 }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    mutating func snap() {
        value = target
        velocity = 0
    }

    mutating func step(_ deltaTime: Float) {
        // Sub-steps keep it stable through a long frame (a hitch, or the first frame after a pause).
        var remaining = min(deltaTime, 0.25)
        let omega = Self.stiffness
        while remaining > 0 {
            let dt = min(remaining, 1 / 120)
            remaining -= dt
            let acceleration = omega * omega * (target - value) - 2 * omega * velocity
            velocity += acceleration * dt
            value += velocity * dt
        }
        value = min(max(value, 0), 1)
        if isSettled { snap() }
    }
}

/// A plain façade built from the layout, for dioramas whose envelope has no `.facade` panels yet: one slab
/// per half over the front of the rooms, a lit window with a brass cross for each room, a brass seam where
/// the halves meet and a brass string course at each floor. Windows and brass are flat quads merged into
/// one mesh each, so a panel is three draws and 12 + 2 per quad triangles: about 110 for six rooms.
enum FacadeFallback {
    /// A flat rectangle facing +Z, centred at `center`.
    struct Quad {
        var center: SIMD3<Float>
        var size: SIMD2<Float>
    }

    static func nodes(layout: SceneLayout) -> [NodeSpec] {
        let rooms = Array(layout.rooms.values)
        guard let first = rooms.first else { return [] }
        var lower = first.center - first.size / 2, upper = first.center + first.size / 2
        for room in rooms {
            lower = simd_min(lower, room.center - room.size / 2)
            upper = simd_max(upper, room.center + room.size / 2)
        }
        let width = upper.x - lower.x, height = upper.y - lower.y
        guard width > 0, height > 0 else { return [] }
        let thickness = max(width * 0.012, 0.004)
        let front = upper.z + thickness / 2 + width * 0.006
        let half = width / 2, middle = (lower.x + upper.x) / 2
        let centerY = (lower.y + upper.y) / 2
        let bar = thickness * 0.5
        let glassZ = thickness / 2 + thickness * 0.08, brassZ = thickness / 2 + thickness * 0.16
        // Floors: every room bottom above the ground floor gets a string course.
        let floors = Set(rooms.map { $0.center.y - $0.size.y / 2 }).filter { $0 > lower.y + height * 0.05 }

        func panel(left: Bool) -> NodeSpec {
            let hingeX = left ? lower.x : upper.x
            let toward: Float = left ? 1 : -1        // from the hinge towards the middle
            var glass: [Quad] = []
            var brass: [Quad] = [Quad(center: [toward * (half - bar / 2), centerY, brassZ], size: [bar, height])]
            for y in floors {
                brass.append(Quad(center: [toward * half / 2, y, brassZ], size: [half, bar * 1.6]))
            }
            // A window per room, kept inside this half (a room under the seam gets its window beside it).
            let panelMin = left ? lower.x : middle, panelMax = left ? middle : upper.x
            for room in rooms where (room.center.x < middle) == left {
                let size = SIMD2<Float>(min(room.size.x * 0.26, half * 0.32), room.size.y * 0.38)
                let margin = thickness * 2 + size.x / 2
                let x = min(max(room.center.x, panelMin + margin), panelMax - margin) - hingeX
                let y = room.center.y + room.size.y * 0.05
                glass.append(Quad(center: [x, y, glassZ], size: size))
                brass.append(Quad(center: [x, y, brassZ], size: [bar, size.y + bar]))                  // mullion
                brass.append(Quad(center: [x, y + size.y * 0.12, brassZ], size: [size.x + bar, bar]))   // transom
                brass.append(Quad(center: [x, y - size.y / 2 - bar / 2, brassZ], size: [size.x + bar * 3, bar])) // sill
            }
            var children = [
                NodeSpec(name: "facade.slab", position: [toward * half / 2, centerY, 0],
                         shape: .box(size: [half, height, thickness], cornerRadius: 0),
                         material: MaterialSpec(color: .slate, finish: .matte)),
                NodeSpec(name: "facade.brass", shape: quads(brass),
                         material: MaterialSpec(color: .brass, finish: .metal), castsShadow: false),
            ]
            if !glass.isEmpty {
                children.append(NodeSpec(name: "facade.windows", shape: quads(glass),
                                         material: MaterialSpec(color: .lampWarm, finish: .emissive), castsShadow: false))
            }
            return NodeSpec(name: left ? "facade.left" : "facade.right", position: [hingeX, 0, front],
                            role: .facade(left: left), children: children)
        }
        return [panel(left: true), panel(left: false)]
    }

    /// One mesh of front-facing rectangles (two triangles each, counter-clockwise seen from +Z).
    static func quads(_ quads: [Quad]) -> ShapeSpec {
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], indices: [UInt32] = []
        for quad in quads {
            let base = UInt32(positions.count)
            let w = quad.size.x / 2, h = quad.size.y / 2, c = quad.center
            positions += [c + [-w, -h, 0], c + [w, -h, 0], c + [w, h, 0], c + [-w, h, 0]]
            normals += Array(repeating: [0, 0, 1], count: 4)
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        return .triangles(positions: positions, normals: normals, indices: indices)
    }

    /// A flat ring of unit radius, lying on the floor (scaled to the figure when shown).
    static func ringNode() -> NodeSpec {
        let profile: [SIMD2<Float>] = [[0.8, 0], [1, 0], [1, 0.004], [0.8, 0.004], [0.8, 0]]
        return NodeSpec(name: "device.dropRing", children: [
            NodeSpec(name: "device.dropRing.mesh",
                     shape: .lathe(profile: profile, segments: 48, sweepRadians: 2 * .pi, smooth: false),
                     material: MaterialSpec(color: .lampWarm, finish: .emissive), castsShadow: false),
        ])
    }
}
