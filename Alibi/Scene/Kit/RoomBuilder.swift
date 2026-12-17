// Scene/Kit/RoomBuilder.swift
// One room of the dollhouse: a shell with thick walls and plywood cut edges, props merged into one mesh per
// material, a lamp, a name plate, an invisible hit box, and the figures and evidence that live there.
// Room space: origin on the floor at the interior's x centre and z = 0; the interior spans
// x -width/2...width/2, z backFace...front, y 0...height.
import Foundation
import simd

struct RoomBuilder {
    typealias P = Palette

    static let height: Float = 2.8
    static let backFace: Float = -2.35
    static let front: Float = 2.5
    static let wallThickness: Float = 0.15
    static let slabThickness: Float = 0.2
    static let cutDepth: Float = 0.025

    /// An opening in a wall: centre along the wall, bottom, width, height.
    struct Opening {
        var center: Float
        var bottom: Float
        var width: Float
        var height: Float
    }

    let id: RoomID
    let title: String
    /// World position of the room origin.
    let origin: SIMD3<Float>
    let width: Float
    /// Distance from each interior side face to the column boundary (under the wall).
    let leftEdge: Float
    let rightEdge: Float

    private(set) var statics = Parts()
    private(set) var lamps: [NodeSpec] = []
    private(set) var actors: [NodeSpec] = []

    init(id: RoomID, title: String, origin: SIMD3<Float>, width: Float, leftEdge: Float, rightEdge: Float) {
        self.id = id
        self.title = title
        self.origin = origin
        self.width = width
        self.leftEdge = leftEdge
        self.rightEdge = rightEdge
    }

    var interior: SceneLayout.Box {
        let depth = Self.front - Self.backFace
        return SceneLayout.Box(center: origin + [0, Self.height / 2, (Self.front + Self.backFace) / 2],
                               size: [width, Self.height, depth])
    }

    // MARK: Shell

    /// Floor slab with a plywood front edge, back wall (with openings), owned side walls, skirting and rails.
    mutating func buildShell(leftWall: Bool, rightWall: Bool, backOpenings: [Opening] = [],
                             leftWindows: [Opening] = [], rightWindows: [Opening] = [], floorHoles: [SceneLayout.Box] = []) {
        let x0 = -width / 2 - leftEdge, x1 = width / 2 + rightEdge
        let h = Self.height, t = Self.wallThickness, cut = Self.cutDepth
        let zBack = Self.backFace - t, zFront = Self.front - cut

        // Floor slab, minus any holes (rectangles in room space, given by x/z extents).
        let slabRects = Self.subtract(rect: (x0, zBack, x1, zFront), holes: floorHoles)
        for r in slabRects {
            statics.block(from: [r.0, -Self.slabThickness, r.1], to: [r.2, 0, r.3], P.floor)
        }
        for r in Self.subtract(rect: (x0, zFront, x1, Self.front), holes: floorHoles) {
            statics.block(from: [r.0, -Self.slabThickness, r.1], to: [r.2, -0.002, r.3], P.cut, bevel: 0.008)
        }

        // Back wall with openings.
        addWall(alongX: true, from: x0, to: x1, fixed: (zBack, Self.backFace), openings: backOpenings)
        // Side walls.
        if leftWall {
            addWall(alongX: false, from: Self.backFace, to: zFront, fixed: (-width / 2 - leftEdge, -width / 2),
                    openings: leftWindows)
            statics.block(from: [-width / 2 - leftEdge, 0, zFront], to: [-width / 2, h, Self.front], P.cut, bevel: 0.008)
        }
        if rightWall {
            addWall(alongX: false, from: Self.backFace, to: zFront, fixed: (width / 2, width / 2 + rightEdge),
                    openings: rightWindows)
            statics.block(from: [width / 2, 0, zFront], to: [width / 2 + rightEdge, h, Self.front], P.cut, bevel: 0.008)
        }

        // Skirting, chair rail and crown on the back wall; skirting on both sides.
        let bx0 = -width / 2, bx1 = width / 2
        statics.block(from: [bx0, 0, Self.backFace], to: [bx1, 0.13, Self.backFace + 0.035], P.trim, bevel: 0.012)
        statics.block(from: [bx0, h - 0.12, Self.backFace], to: [bx1, h, Self.backFace + 0.05], P.trim, bevel: 0.015)
        for (lo, hi) in Self.spans(from: bx0, to: bx1, minus: backOpenings.filter { $0.bottom < 0.97 && $0.bottom + $0.height > 0.92 }) {
            statics.block(from: [lo, 0.92, Self.backFace], to: [hi, 0.97, Self.backFace + 0.03], P.trim, bevel: 0.01)
        }
        for sx: Float in [-1, 1] {
            let x = sx * width / 2
            statics.block(from: [sx < 0 ? x : x - 0.035, 0, Self.backFace], to: [sx < 0 ? x + 0.035 : x, 0.13, zFront],
                          P.trim, bevel: 0.012)
        }
    }

    /// A wall slab with rectangular openings. `alongX`: the wall runs along x at z in `fixed`; otherwise it runs
    /// along z at x in `fixed`.
    private mutating func addWall(alongX: Bool, from a: Float, to b: Float, fixed: (Float, Float), openings: [Opening]) {
        let h = Self.height
        func put(_ u0: Float, _ u1: Float, _ y0: Float, _ y1: Float) {
            guard u1 - u0 > 0.005, y1 - y0 > 0.005 else { return }
            if alongX {
                statics.block(from: [u0, y0, fixed.0], to: [u1, y1, fixed.1], P.wall)
            } else {
                statics.block(from: [fixed.0, y0, u0], to: [fixed.1, y1, u1], P.wall)
            }
        }
        let sorted = openings.sorted { $0.center < $1.center }
        var cursor = a
        for o in sorted {
            let o0 = o.center - o.width / 2, o1 = o.center + o.width / 2
            put(cursor, o0, 0, h)
            put(o0, o1, 0, o.bottom)
            put(o0, o1, o.bottom + o.height, h)
            cursor = o1
        }
        put(cursor, b, 0, h)
    }

    /// Splits [a, b] around the openings' horizontal extents.
    static func spans(from a: Float, to b: Float, minus openings: [Opening]) -> [(Float, Float)] {
        var out: [(Float, Float)] = []
        var cursor = a
        for o in openings.sorted(by: { $0.center < $1.center }) {
            let o0 = o.center - o.width / 2, o1 = o.center + o.width / 2
            if o0 > cursor { out.append((cursor, o0)) }
            cursor = max(cursor, o1)
        }
        if b > cursor { out.append((cursor, b)) }
        return out
    }

    /// A rectangle (x0, z0, x1, z1) minus axis-aligned holes, as disjoint rectangles (holes given as boxes).
    static func subtract(rect: (Float, Float, Float, Float), holes: [SceneLayout.Box]) -> [(Float, Float, Float, Float)] {
        var pieces = [rect]
        for hole in holes {
            let hx0 = hole.center.x - hole.size.x / 2, hx1 = hole.center.x + hole.size.x / 2
            let hz0 = hole.center.z - hole.size.z / 2, hz1 = hole.center.z + hole.size.z / 2
            var next: [(Float, Float, Float, Float)] = []
            for r in pieces {
                let (x0, z0, x1, z1) = r
                if hx1 <= x0 || hx0 >= x1 || hz1 <= z0 || hz0 >= z1 { next.append(r); continue }
                let cx0 = max(x0, hx0), cx1 = min(x1, hx1), cz0 = max(z0, hz0), cz1 = min(z1, hz1)
                if cx0 > x0 { next.append((x0, z0, cx0, z1)) }
                if cx1 < x1 { next.append((cx1, z0, x1, z1)) }
                if cz0 > z0 { next.append((cx0, z0, cx1, cz0)) }
                if cz1 < z1 { next.append((cx0, cz1, cx1, z1)) }
            }
            pieces = next
        }
        return pieces
    }

    // MARK: Contents

    /// Static furniture, merged into the room's batches.
    mutating func place(_ parts: Parts, at position: SIMD3<Float>, yaw: Float = 0) {
        statics.append(parts, at: position, rotation: MeshMath.rotation(yaw: yaw))
    }

    /// A lamp: its fittings are static; the globe, halo and light form one node so the stage can dim them.
    mutating func lamp(_ lamp: PropBuilder.Lamp, at position: SIMD3<Float>, yaw: Float = 0, intensity: Float) {
        let rot = MeshMath.rotation(yaw: yaw)
        statics.append(lamp.parts, at: position, rotation: rot)
        let centre = position + rot.act(lamp.globeCentre)
        let globe = MeshMath.sphere(radius: lamp.globeRadius, segments: 10, rings: 6)
        let halo = MeshMath.sphere(radius: lamp.globeRadius * 1.9, segments: 10, rings: 6)
        lamps.append(NodeSpec(
            name: "lamp.\(id.rawValue)", position: centre,
            light: LightSpec(kind: .point(radius: 3.5), role: .roomLamp(id), color: .lampWarm,
                             intensity: intensity, castsShadow: false),
            castsShadow: false,
            children: [
                NodeSpec(name: "lamp.\(id.rawValue).globe", shape: globe.shape, material: P.glow, castsShadow: false),
                NodeSpec(name: "lamp.\(id.rawValue).halo", shape: halo.shape, material: P.glass,
                         role: .lampGlow(id), castsShadow: false),
            ]))
    }

    /// An evidence prop standing on a surface at `base` (room space).
    mutating func evidence(_ evidenceID: EvidenceID, _ parts: Parts, at base: SIMD3<Float>, yaw: Float = 0,
                           scale: Float = PropBuilder.evidenceScale) {
        let rot = MeshMath.rotation(yaw: yaw)
        let m = MeshMath.transform(position: base, rotation: rot, scale: SIMD3(repeating: scale))
        let corners = parts.bounds.map(MeshMath.corners(of:)) ?? [base]
        let placed = MeshMath.box(around: corners.map { p in
            let v = m * SIMD4(p, 1)
            return SIMD3(v.x, v.y, v.z)
        }) ?? SceneLayout.Box(center: base, size: .zero)
        let pad: Float = 0.08
        let collision = simd_max(placed.size + SIMD3(repeating: 2 * pad), SIMD3(repeating: 0.36))
        let name = "evidence.\(evidenceID.rawValue)"
        var prop = parts.group("\(name).prop", position: base - placed.center, rotation: rot, role: .evidenceProp(evidenceID))
        prop.scale = SIMD3(repeating: scale)
        actors.append(NodeSpec(name: name, position: placed.center,
                               role: .interactable(.evidence(evidenceID), collision: .box(size: collision, cornerRadius: 0)),
                               children: [prop]))
    }

    mutating func figure(_ spec: FigureSpec, at feet: SIMD3<Float>, yaw: Float = 0) {
        actors.append(FigureBuilder.node(spec, feet: feet, yaw: yaw))
    }

    /// Any other node that lives in the room (an opening's moving part, a container's hit box). Room space.
    mutating func actor(_ node: NodeSpec) {
        actors.append(node)
    }

    /// The room's static geometry so far (room space), for clearance checks.
    var staticMeshes: [Mesh] { statics.materials.compactMap { statics[$0] } }

    /// True when a disc of `radius` around `point` (room space, floor level) is bare floor up to `clearHeight`:
    /// five rays down from that height all land on the floor.
    func isClearFloor(at point: SIMD3<Float>, radius: Float, clearHeight: Float = 1.9) -> Bool {
        let meshes = staticMeshes
        let probes: [SIMD3<Float>] = [.zero, [radius, 0, 0], [-radius, 0, 0], [0, 0, radius], [0, 0, -radius]]
        for offset in probes {
            let origin = SIMD3<Float>(point.x + offset.x, clearHeight, point.z + offset.z)
            let hit = meshes.compactMap { MeshMath.raycast(origin: origin, direction: [0, -1, 0], mesh: $0) }.min()
            guard let hit, abs(hit - clearHeight) < 0.02 else { return false }
        }
        return true
    }

    // MARK: Output

    func node() -> NodeSpec {
        // Name plate on the slab's cut edge: a walnut plaque with paper strip capitals, merged into the batches.
        let plateY = -Self.slabThickness / 2
        let cap: Float = 0.075, stroke: Float = 0.17
        let plaqueWidth = Lettering.width(title, stroke: stroke) * cap + 0.24
        var merged = statics
        merged.box([plaqueWidth, 0.15, 0.03], P.wood, at: [0, plateY, Self.front + 0.015], bevel: 0.012)
        merged.add(Lettering.mesh(title, capHeight: cap, depth: 0.012, stroke: stroke), P.paper,
                   at: [0, plateY, Self.front + 0.036])
        var children = merged.nodes(prefix: "room.\(id.rawValue)")
        let inner = interior
        children.append(NodeSpec(name: "room.\(id.rawValue).hit", position: inner.center - origin,
                                 role: .interactable(.room(id), collision: .box(size: inner.size, cornerRadius: 0)),
                                 castsShadow: false))
        children += lamps
        children += actors
        return NodeSpec(name: "room.\(id.rawValue)", position: origin, role: .roomShell(id), children: children)
    }
}
