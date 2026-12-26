// Scene/Kit/Envelopes/GhostOrchidEnvelope.swift
// Thornfield Botanic Garden's envelope (PLAN-GAME 4.2): the ribbed glass arches stepping down over the Palm
// House, the Orchid Room and the Gallery, the boiler chimney, the lodge's slate roof and stacks, the glazed link
// between the wings, a gravel path with two clipped bays, a proxy per wing, and the two façade panels. Owned by
// DIO-orchid. World coordinates; the wings are those of `GhostOrchidDiorama`.
//
// Wide shots (decision D37): each wing has a plinth of its own, under the wing and the link, which the stage
// shows in place of the one under both; a proxy is only the near end of its wing, the short stand-in an overview
// shows beside the other wing before it fades into the night; and while the glasshouse stands alone (the title,
// case select) a rail closes the end of the link where the lodge would be.
import Foundation
import simd

enum GhostOrchidEnvelope {
    typealias P = Palette
    typealias Props = GhostOrchidProps

    // MARK: Shared measurements (world)

    /// Wall tops of the upper storey, where the roofs spring.
    static let eaves: Float = 5.8
    static let back: Float = -(RoomBuilder.backFace.magnitude + RoomBuilder.wallThickness)
    static let front: Float = RoomBuilder.front
    /// The palm house arch: over the glasshouse's first column.
    static let palmArch = Arch(x0: -12.4, x1: -8.1, rise: 1.32)
    /// The orchid room's arch, lower, over the second column.
    static let orchidArch = Arch(x0: -8.1, x1: -4.0, rise: 0.98)
    /// The gallery's, lowest, over the third column: the arches step down towards the lodge.
    static let galleryArch = Arch(x0: -4.0, x1: -0.4, rise: 0.72)
    static let arches = [palmArch, orchidArch, galleryArch]
    /// The boiler chimney behind the Boiler Room, inside the plinth's depth.
    static let chimney = (x0: Float(-11.85), x1: Float(-11.35), z0: Float(-2.74), top: Float(7.2))
    /// The lodge: outer walls, roof rise and the ridge.
    static let lodge = (x0: Float(1.0), x1: Float(8.4), rise: Float(1.25), overhang: Float(0.12))
    static let lodgeStacks: [Float] = [2.0, 7.4]
    /// The link between the gallery's right wall and the judges' room's left wall (Reyes's route).
    static let link = (x0: Float(-0.4), x1: Float(1.0), z0: Float(-1.8), z1: Float(-0.6), floor: Float(3.0))

    /// A semi-elliptical arch springing at `eaves` between two wall faces.
    struct Arch {
        var x0: Float
        var x1: Float
        var rise: Float
        var centre: Float { (x0 + x1) / 2 }
        var halfSpan: Float { (x1 - x0) / 2 }
        var top: Float { eaves + rise }

        /// The arch's line at `count + 1` points, left to right (x, y), shrunk by `inset` all round.
        func points(_ count: Int, inset: Float = 0) -> [SIMD2<Float>] {
            (0...count).map { k in
                let a = Float.pi * (1 - Float(k) / Float(count))
                return [centre + (halfSpan - inset) * cos(a), eaves + (rise - inset) * sin(a)]
            }
        }
    }

    /// The plinth's title, as the diorama's spec gives it (each wing's own plinth carries it too).
    static let plinthTitle = "Thornfield Garden"

    static func envelope() -> DioramaEnvelope {
        let wings = [GhostOrchidDiorama.glasshouseShape, GhostOrchidDiorama.lodgeShape]
        return DioramaEnvelope(nodes: sharedNodes() + wings.map(plinth(under:)) + [linkEnd()], facade: [],
                        proxies: [GhostOrchidDiorama.glasshouseID: glasshouseProxy(), GhostOrchidDiorama.lodgeID: lodgeProxy()],
                        wingNodes: [GhostOrchidDiorama.glasshouseID: glasshouseNodes(),
                                    GhostOrchidDiorama.lodgeID: lodgeNodes()])
    }

    // MARK: The glasshouse wing

    static func glasshouseNodes() -> [NodeSpec] {
        var b = Parts()
        let ribZ: [Float] = [back + 0.035, -1.25, 0, 1.25, front - 0.035]
        for arch in arches {
            // Ribs: flat arch bands front to back; the front one is the silhouette the camera sees. Valleys between
            // two arches share the eaves beam.
            let outer = arch.points(16), inner = arch.points(16, inset: 0.09).reversed()
            let band = MeshMath.extrude(outline: outer + inner, depth: 0.07)
            for z in ribZ { b.add(band, P.trim, at: [0, 0, z]) }
            // Purlins along the arch, and the eaves beams it springs from.
            for k in [3, 6, 8, 10, 13] {
                let p = arch.points(16, inset: 0.045)[k]
                b.rod(from: [p.x, p.y, back + 0.03], to: [p.x, p.y, front - 0.03], radius: 0.022, P.trim, segments: 6)
            }
            for x in [arch.x0, arch.x1] {
                b.block(from: [x - 0.09, eaves - 0.02, back], to: [x + 0.09, eaves + 0.08, front], P.trim, bevel: 0.015)
            }
            // A few panes: glass over the crown of the back bay (the kit's glass is lamp-tinted, so a whole roof
            // of it would read as amber boarding), and fan bars across the open back gable.
            b.add(archGlass(arch, z0: back + 0.07, z1: -1.25), P.glass)
            for k in [3, 5, 7, 9, 11] {
                let p = arch.points(14, inset: 0.05)[k]
                b.rod(from: [arch.centre, eaves + 0.05, back + 0.045], to: [p.x, p.y, back + 0.045], radius: 0.014,
                      P.trim, segments: 4)
            }
        }
        // Finials on the palm house crown, front and back.
        for z in [back + 0.04, front - 0.04] {
            b.add(MeshMath.lathe(profile: [[0, 0], [0.05, 0], [0.02, 0.06], [0.035, 0.08], [0, 0.11]], segments: 8),
                  P.trim, at: [palmArch.centre, palmArch.top - 0.02, z])
        }
        // The boiler chimney: brick, a band and a cap.
        let c = chimney
        b.block(from: [c.x0, -RoomBuilder.slabThickness, c.z0], to: [c.x1, c.top - 0.06, back], P.wall, bevel: 0.02)
        b.block(from: [c.x0 - 0.04, 6.2, c.z0 - 0.02], to: [c.x1 + 0.04, 6.28, back], P.trim, bevel: 0.01)
        b.block(from: [c.x0 - 0.06, c.top - 0.08, c.z0 - 0.02], to: [c.x1 + 0.06, c.top, back], P.trim, bevel: 0.015)
        return b.nodes(prefix: "building.glasshouse")
    }

    /// Flat glass facets over an arch's crown (the middle third) between two depths, inset under the ribs, both
    /// sides facing out.
    static func archGlass(_ arch: Arch, z0: Float, z1: Float) -> Mesh {
        var m = Mesh()
        let pts = arch.points(12, inset: 0.05)
        for k in 4..<(pts.count - 5) {
            let a = pts[k], c = pts[k + 1]
            let mid = (a + c) / 2
            let out = simd_normalize(SIMD2<Float>((mid.x - arch.centre) / (arch.halfSpan * arch.halfSpan),
                                                  (mid.y - eaves) / (arch.rise * arch.rise)))
            let n = SIMD3<Float>(out.x, out.y, 0)
            let q = [SIMD3<Float>(a.x, a.y, z0), [c.x, c.y, z0], [c.x, c.y, z1], [a.x, a.y, z1]]
            m.addQuad(q[0], q[1], q[2], q[3], normal: n)
            m.addQuad(q[0], q[3], q[2], q[1], normal: -n)
        }
        return m
    }

    // MARK: The lodge wing

    static func lodgeNodes() -> [NodeSpec] {
        var b = Parts()
        let l = lodge
        let ridgeY = eaves + l.rise
        let slope = atan2(l.rise, front) * 180 / .pi
        let run = (l.rise * l.rise + front * front).squareRoot()
        let width = l.x1 - l.x0 + 2 * l.overhang, cx = (l.x0 + l.x1) / 2
        let thick: Float = 0.12
        let lift = thick / 2 / cos(slope * .pi / 180)
        // Slate slopes, front and back, and the courses of the front slope picked out in trim.
        b.box([width, thick, run], P.floor, at: [cx, (eaves + ridgeY) / 2 + lift, front / 2 - 0.02],
              bevel: 0.02, rotation: MeshMath.rotation(pitch: slope))
        b.box([width, thick, run + l.overhang], P.floor,
              at: [cx, (eaves + ridgeY) / 2 + lift - 0.03, -(front + l.overhang) / 2 + 0.02], bevel: 0.02,
              rotation: MeshMath.rotation(pitch: -slope))
        for k in 1...3 {
            let t = Float(k) / 4
            b.box([width - 0.02, 0.02, 0.04], P.trim,
                  at: [cx, eaves + l.rise * (1 - t) + lift * 2 + 0.005, front * t], bevel: 0,
                  rotation: MeshMath.rotation(pitch: slope))
        }
        b.box([width + 0.04, 0.1, 0.14], P.trim, at: [cx, ridgeY + lift * 2, 0], bevel: 0.02)
        // The fascia sits on the wall tops, never below them, so close-ups into the judges' room see under it.
        b.block(from: [l.x0 - l.overhang, eaves, front - 0.06], to: [l.x1 + l.overhang, eaves + 0.12, front],
                P.trim, bevel: 0.01)
        // Gables at both ends, with bargeboards.
        let gable = MeshMath.extrude(outline: [[back, eaves], [front, eaves], [0, ridgeY]], depth: RoomBuilder.wallThickness)
        for (x, out) in [(l.x0 + RoomBuilder.wallThickness / 2, Float(-1)), (l.x1 - RoomBuilder.wallThickness / 2, 1)] {
            b.add(gable, P.wall, at: [x, 0, 0], rotation: MeshMath.rotation(yaw: -90))
            for (zEnd, sign) in [(front, Float(1)), (back, Float(-1))] {
                b.box([0.04, 0.16, run], P.trim, at: [x + out * 0.11, (eaves + ridgeY) / 2 + 0.02, zEnd / 2],
                      bevel: 0, rotation: MeshMath.rotation(pitch: sign * slope))
            }
        }
        // Two chimney stacks on the ridge with terracotta pots.
        for x in lodgeStacks {
            b.block(from: [x - 0.25, ridgeY - 0.55, -0.25], to: [x + 0.25, 7.14, 0.25], P.wall, bevel: 0.015)
            b.block(from: [x - 0.29, 7.12, -0.29], to: [x + 0.29, 7.2, 0.29], P.trim, bevel: 0.012)
            for dx: Float in [-0.11, 0.11] {
                b.add(MeshMath.lathe(profile: [[0, 0], [0.07, 0], [0.055, 0.07], [0.065, 0.08], [0, 0.08]], segments: 8),
                      Props.terracotta, at: [x + dx, 7.2, 0])
            }
        }
        return b.nodes(prefix: "building.lodge")
    }

    // MARK: Shared: the link and the garden between the wings

    static func sharedNodes() -> [NodeSpec] {
        var b = Parts()
        let k = link
        let ground = -RoomBuilder.slabThickness
        // The link at the upper storey: a railed walkway under a small glass ridge roof on slender posts.
        b.block(from: [k.x0, k.floor - 0.2, k.z0], to: [k.x1, k.floor, k.z1], P.floor)
        b.block(from: [k.x0, k.floor - 0.2, k.z1 - 0.02], to: [k.x1, k.floor - 0.002, k.z1], P.cut, bevel: 0.006)
        for x in [k.x0 + 0.12, k.x1 - 0.12] {
            for z in [k.z0 + 0.06, k.z1 - 0.06] {
                b.block(from: [x - 0.04, ground, z - 0.04], to: [x + 0.04, k.floor - 0.2, z + 0.04], P.trim, bevel: 0.01)
            }
        }
        let roofY = k.floor + 2.35, ridge = roofY + 0.28, mid = (k.z0 + k.z1) / 2
        for x in [k.x0 + 0.05, k.x1 - 0.05] {
            for z in [k.z0 + 0.03, k.z1 - 0.03] {
                b.block(from: [x - 0.025, k.floor, z - 0.025], to: [x + 0.025, roofY, z + 0.025], P.trim, bevel: 0)
            }
        }
        for z in [k.z0 + 0.02, k.z1 - 0.02] {
            b.block(from: [k.x0, roofY - 0.04, z - 0.03], to: [k.x1, roofY + 0.02, z + 0.03], P.trim, bevel: 0)
            b.block(from: [k.x0, k.floor + 0.95, z - 0.025], to: [k.x1, k.floor + 1.0, z + 0.025], P.trim, bevel: 0)
            for x in stride(from: k.x0 + 0.2, through: k.x1 - 0.2, by: 0.25) {
                b.block(from: [x - 0.012, k.floor, z - 0.012], to: [x + 0.012, k.floor + 0.95, z + 0.012], P.trim, bevel: 0)
            }
            // Each half rises towards the ridge: a positive pitch lowers +z, so the back half pitches negative.
            let dz = mid - z
            let pitchDeg = atan2(ridge - roofY, abs(dz)) * 180 / .pi
            let len = ((ridge - roofY) * (ridge - roofY) + dz * dz).squareRoot()
            b.box([k.x1 - k.x0, 0.012, len], P.glass, at: [(k.x0 + k.x1) / 2, (roofY + ridge) / 2, (z + mid) / 2], bevel: 0,
                  rotation: MeshMath.rotation(pitch: dz > 0 ? -pitchDeg : pitchDeg))
        }
        b.block(from: [k.x0, ridge - 0.03, mid - 0.04], to: [k.x1, ridge + 0.04, mid + 0.04], P.trim, bevel: 0)
        // Gravel path and two clipped bays between the wings.
        b.block(from: [k.x0 + 0.05, ground, back], to: [k.x1 - 0.05, ground + 0.02, front + 0.25], P.cut, bevel: 0.006)
        for z: Float in [0.55, 1.85] { b.append(Props.bayCone(height: 1.0), at: [(k.x0 + k.x1) / 2, ground + 0.02, z]) }
        return b.nodes(prefix: "building.grounds")
    }

    // MARK: A plinth for each wing, and the end of the link (decision D37)

    /// The wing's own plinth: under the wing and the link, with the title across its front. The stage shows it
    /// while the wing is the one drawn in full, so no plinth runs on under a wing that is not drawn.
    static func plinth(under wing: WingSpec) -> NodeSpec {
        let x0 = wing.origin.x, x1 = wing.origin.x + wing.width
        let isLeft = (x0 + x1) / 2 < (link.x0 + link.x1) / 2
        let lo = isLeft ? x0 : link.x0, hi = isLeft ? link.x1 : x1
        let slab = WingSpec(id: wing.id, title: wing.title, origin: [lo, wing.origin.y, wing.origin.z],
                            columnWidths: [hi - lo], storeys: 1, rooms: [])
        let nowhere = RoomID("")
        let alone = DioramaSpec(caseID: "", plinthTitle: plinthTitle, theme: .glasshouse, envelope: DioramaEnvelope(),
                                wings: [slab], figures: [], evidence: [],
                                prize: PrizeSpec(name: "", parts: Parts(), homeRoom: nowhere, home: .zero,
                                                 hidingRoom: nowhere, hiddenIn: ""),
                                briefingRoom: nowhere)
        // Named under the wing's plinth, so nothing takes its parts for the plinth under both wings.
        let name = ShotPlanner.wingPlinthName(wing.id)
        return NodeSpec(name: name, children: DioramaBuilder.plinth(alone).map { part in
            var part = part
            part.name = name + part.name.dropFirst("plinth".count)
            return part
        })
    }

    /// Drawn only while the glasshouse stands alone: a rail across the lodge end of the link, like the rails
    /// along its sides, so the walkway ends as a balcony over the garden and not in mid-air.
    static func linkEnd() -> NodeSpec {
        var b = Parts()
        let k = link, x = k.x1 - 0.02
        b.block(from: [x - 0.025, k.floor + 0.95, k.z0], to: [x + 0.025, k.floor + 1.0, k.z1], P.trim, bevel: 0)
        for z in stride(from: k.z0 + 0.2, through: k.z1 - 0.2, by: 0.2) {
            b.block(from: [x - 0.012, k.floor, z - 0.012], to: [x + 0.012, k.floor + 0.95, z + 0.012], P.trim, bevel: 0)
        }
        return NodeSpec(name: ShotPlanner.aloneNamePrefix + "link", children: b.nodes(prefix: "building.link.end"))
    }

    // MARK: Proxies (inactive wing): three meshes each, the near end of the wing

    /// How far a proxy reaches from its wing's end wall. The stand-in is measured from the wing's outermost
    /// edge there (the eaves beam of the glasshouse, the lodge's roof), which stands out a little further.
    static func reach(beyond overhang: Float) -> Float { ShotPlanner.standInLength - overhang }

    /// The glasshouse seen from the lodge (decision D37): the lodge end of the Gallery, its wall and the
    /// springing of its arch. The stage veils its far end.
    static func glasshouseProxy() -> [NodeSpec] {
        var p = Parts()
        let ground = -RoomBuilder.slabThickness
        let arch = galleryArch
        let x1 = arch.x1, x0 = x1 - reach(beyond: 0.09)
        p.block(from: [x0, ground, back], to: [x1, eaves, front], P.wall, bevel: 0)
        // The arch from its springing at the end wall up to where the stand-in stops.
        func height(_ x: Float) -> Float {
            let u = (x - arch.centre) / arch.halfSpan
            return eaves + arch.rise * max(1 - u * u, 0).squareRoot()
        }
        var outline: [SIMD2<Float>] = [[x0, eaves], [x1, eaves]]
        for k in 1...6 {
            let x = x1 + (x0 - x1) * Float(k) / 6
            outline.append([x, height(x)])
        }
        p.add(MeshMath.extrude(outline: outline, depth: front - back), P.trim, at: [0, 0, (front + back) / 2])
        // Lit windows only if the part drawn in full has room for one. The glasshouse is only ever seen from
        // the lodge, which is narrow: the stand-in beside it is a sliver, all of it within a window's width of
        // its fade, and a lamp there would be cut off as it lit.
        let nearEdge = x1 + 0.09, lodgeEdge = lodge.x0 - lodge.overhang - 0.02
        let lodgeWidth = lodge.x1 - lodge.x0 + 2 * (lodge.overhang + 0.02)
        let drawnInFull = ShotPlanner.standInLength(beside: lodgeWidth, gap: lodgeEdge - nearEdge) * (1 - ShotPlanner.standInFade)
        if drawnInFull >= 0.45 { windows(&p, rooms: [(x1 - 0.22, 3, 0.58), (x1 - 0.22, 0, 0.58)]) }
        return p.nodes(prefix: "wingProxy.glasshouse.shape", castsShadow: false)
    }

    /// The lodge seen from the glasshouse (decision D37): its near end, the wall, the roof and a lit window on
    /// each storey. The stage veils its far end.
    static func lodgeProxy() -> [NodeSpec] {
        var p = Parts()
        let l = lodge, ground = -RoomBuilder.slabThickness
        let x0 = l.x0, x1 = x0 + reach(beyond: l.overhang)
        p.block(from: [x0, ground, back], to: [x1, eaves, front], P.wall, bevel: 0)
        let roof = MeshMath.extrude(outline: [[back - l.overhang, eaves], [front, eaves], [0, eaves + l.rise]],
                                    depth: x1 - x0 + l.overhang)
        p.add(roof, P.trim, at: [(x0 - l.overhang + x1) / 2, 0, 0], rotation: MeshMath.rotation(yaw: -90))
        windows(&p, rooms: [(x0 + 0.2, 3, 0.58), (x0 + 0.2, 0, 0.58)])
        return p.nodes(prefix: "wingProxy.lodge.shape", castsShadow: false)
    }

    /// A lit window on the proxy's front face for each room (centre x, floor y, interior width). A proxy's are
    /// narrow and by the corner, in the near half of the stand-in, which is drawn in full: a lamp in the half
    /// that fades would outshine the wall round it.
    static func windows(_ p: inout Parts, rooms: [(Float, Float, Float)]) {
        for (x, floor, w) in rooms {
            p.box([min(w * 0.45, 1.6), 1.1, 0.02], P.glow, at: [x, floor + 1.0, front + 0.012], bevel: 0)
        }
    }

    // MARK: Façade panels (SF6)

    /// The two front panels, closed, each hinged at its wing's outer front edge (the node's origin): glazing
    /// over the glasshouse, boarding over the lodge. Under 300 triangles together. Not yet in `envelope()`:
    /// see docs/specs/DIO-orchid.md, contract change request 2.
    static func facadePanels() -> [NodeSpec] {
        let z = front + 0.03, ground = -RoomBuilder.slabThickness
        let h = eaves - ground
        let bar: Float = 0.08, t: Float = 0.025
        func frame(_ p: inout Parts, width: Float, sign: Float) {
            for y in [bar / 2, h - bar / 2] { p.box([width, bar, t], P.trim, at: [sign * width / 2, y, 0], bevel: 0) }
            for x in [bar / 2, width - bar / 2] { p.box([bar, h, t], P.trim, at: [sign * x, h / 2, 0], bevel: 0) }
        }
        // Left: the glasshouse front, glazed, hinged at x -12.4.
        var left = Parts()
        let lw = galleryArch.x1 - palmArch.x0
        frame(&left, width: lw, sign: 1)
        for x in [4.3, 8.4] as [Float] { left.box([bar, h, t], P.trim, at: [x, h / 2, 0], bevel: 0) }
        for x in [2.15, 6.35, 10.2] as [Float] { left.box([0.04, h, t], P.trim, at: [x, h / 2, 0], bevel: 0) }
        left.box([lw, bar, t], P.trim, at: [lw / 2, 3.1, 0], bevel: 0)
        left.box([lw - 0.1, h - 0.1, 0.008], P.glass, at: [lw / 2, h / 2, -0.012], bevel: 0)
        // Right: the lodge front, boarded, hinged at x 8.4.
        var right = Parts()
        let rw = lodge.x1 - lodge.x0
        frame(&right, width: rw, sign: -1)
        right.box([rw - 0.1, h - 0.1, 0.012], P.wood, at: [-rw / 2, h / 2, -0.01], bevel: 0)
        for y in [1.6, 3.1, 4.6] as [Float] { right.box([rw, 0.05, t], P.trim, at: [-rw / 2, y, 0], bevel: 0) }
        return [
            left.group("facade.left", position: [palmArch.x0, ground, z], role: .facade(left: true)),
            right.group("facade.right", position: [lodge.x1, ground, z], role: .facade(left: false)),
        ]
    }
}
