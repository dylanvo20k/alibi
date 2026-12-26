// Scene/Kit/Envelopes/WrenChartEnvelope.swift
// Harrowgate Hall's envelope (PLAN-GAME 4.2): a slate roof with brick chimneys over each wing (culled with its
// wing), a glazed lantern over the Gallery, the portico that joins the wings, both wings' proxies, and the two
// façade panels. World space. Owned by DIO-wren (docs/specs/DIO-wren.md section 5).
//
// Wide shots (decision D37): each wing has a plinth of its own, under the wing and the portico, which the stage
// shows in place of the one under both; and a proxy is only the near end of its wing, the short stand-in an
// overview shows beside the other wing before it fades into the night.
import Foundation
import simd

enum WrenChartEnvelope {
    typealias P = Palette

    /// The façade panels are built and tested but not attached until the façade's pose convention exists
    /// (docs/specs/DIO-wren.md, request 2): closed panels would hide every room while `FacadePlugin` is a stub.
    static let attachFacade = false

    static let ceilingBottom: Float = 5.8
    static let eaves: Float = 6.0
    static let ridge: Float = 6.95
    static let zBack: Float = RoomBuilder.backFace - RoomBuilder.wallThickness   // the back wall's outer face
    static let zFront: Float = RoomBuilder.front
    static let overhang: Float = 0.12
    /// Chimneys: x positions (world) per wing, on the back slope.
    static let chimneys: [WingID: [Float]] = [WrenChartDiorama.sale: [-11.2, -3.3],
                                              WrenChartDiorama.service: [3.0, 10.9]]
    /// The portico between the wings.
    static let porticoX: (Float, Float) = (-0.4, 1.2)

    /// The plinth's title, as the diorama's spec gives it (each wing's own plinth carries it too).
    static let plinthTitle = "Harrowgate Hall"

    static func envelope(wings: [WingSpec]) -> DioramaEnvelope {
        var env = DioramaEnvelope(nodes: portico())
        for wing in wings {
            env.wingNodes[wing.id] = roof(for: wing)
            env.proxies[wing.id] = proxy(for: wing)
            env.nodes.append(plinth(under: wing))
        }
        if attachFacade { env.facade = facadePanels(wings: wings) }
        return env
    }

    // MARK: Roofs

    /// The x range of a wing's outer walls.
    static func span(_ wing: WingSpec) -> (Float, Float) { (wing.origin.x, wing.origin.x + wing.width) }

    /// The skylit column of a wing, if any (the Gallery's laylight; the hero spot shines through it).
    static func skylight(_ wing: WingSpec) -> (Float, Float)? {
        guard wing.id == WrenChartDiorama.sale else { return nil }
        let b = wing.boundaries
        return (b[1], b[2])
    }

    /// Ceiling over the first floor (plywood front edge), two slate slopes with a ridge, brick gables, a cornice
    /// and gutter, chimneys with pots, and over the Gallery a laylight and a glazed lantern on the ridge.
    static func roof(for wing: WingSpec) -> [NodeSpec] {
        var p = Parts()
        let (x0, x1) = span(wing)
        let cut = RoomBuilder.cutDepth
        // Ceiling slab, leaving the Gallery's laylight open.
        var pieces: [(Float, Float)] = [(x0, x1)]
        if let (s0, s1) = skylight(wing) { pieces = [(x0, s0 + 0.075), (s1 - 0.075, x1)] }
        for (a, b) in pieces {
            p.block(from: [a, ceilingBottom, zBack], to: [b, eaves, zFront - cut], P.wall)
            p.block(from: [a, ceilingBottom, zFront - cut], to: [b, eaves - 0.002, zFront], P.cut, bevel: 0.008)
        }
        // Gables: the roof's triangular section in brick, flush with the end walls.
        let gable = MeshMath.extrude(outline: [[zBack, eaves], [zFront, eaves], [(zBack + zFront) / 2, ridge]], depth: 0.15)
        for x in [x0 + 0.075, x1 - 0.075] {
            p.add(gable, P.wall, at: [x, 0, 0], rotation: MeshMath.rotation(yaw: -90))
        }
        // Slopes, ridge and cornice.
        p.append(slopes(x0: x0, x1: x1))
        p.block(from: [x0 - overhang, eaves - 0.08, zFront - 0.02], to: [x1 + overhang, eaves + 0.04, zFront + 0.1], P.trim,
                bevel: 0.02)
        // Gutter and a downpipe at each outer corner.
        p.add(MeshMath.cylinder(height: x1 - x0 + 2 * overhang, radius: 0.05, segments: 8), P.trim,
              at: [(x0 + x1) / 2, eaves - 0.04, zFront + 0.16], rotation: MeshMath.rotation(roll: 90))
        for x in [x0 + 0.06, x1 - 0.06] {
            p.rod(from: [x, eaves - 0.06, zFront + 0.16], to: [x, 0.05, zFront + 0.16], radius: 0.035, P.trim)
        }
        // Chimneys on the back slope, with pots.
        for cx in chimneys[wing.id] ?? [] {
            p.box([0.62, 1.25, 0.5], P.wall, at: [cx, ridge - 0.43, -0.85], bevel: 0.02)
            p.box([0.72, 0.08, 0.6], P.trim, at: [cx, ridge + 0.22, -0.85], bevel: 0.02)
            for dx: Float in [-0.14, 0.14] {
                p.post(radius: 0.065, height: 0.06, P.cut, base: [cx + dx, ridge + 0.26, -0.85], segments: 8)
            }
        }
        var nodes = p.nodes(prefix: "building.\(wing.id.rawValue)")
        if let (s0, s1) = skylight(wing) { nodes += lantern(from: s0, to: s1) }
        return nodes
    }

    /// The two roof slopes and the ridge over x0...x1, overhanging the gables and the eaves.
    static func slopes(x0: Float, x1: Float) -> Parts {
        var p = Parts()
        let run = (zFront - zBack) / 2, rise = ridge - eaves
        let length = (run * run + rise * rise).squareRoot() + overhang
        let angle = atan2(rise, run) * 180 / .pi
        let midZ = (zBack + zFront) / 2, t: Float = 0.1
        let width = x1 - x0 + 2 * overhang
        // Front slope descends towards +z; its local +z runs from the ridge to the eave.
        let front = MeshMath.rotation(pitch: angle)
        p.box([width, t, length], P.trim, at: [(x0 + x1) / 2, (eaves + ridge) / 2 + t / 2, (midZ + zFront + overhang) / 2],
              bevel: 0.02, rotation: front)
        let backSlope = MeshMath.rotation(pitch: -angle)
        p.box([width, t, length], P.trim, at: [(x0 + x1) / 2, (eaves + ridge) / 2 + t / 2, (midZ + zBack - overhang) / 2],
              bevel: 0.02, rotation: backSlope)
        p.box([width, 0.1, 0.16], P.trim, at: [(x0 + x1) / 2, ridge + 0.08, midZ], bevel: 0.03)
        return p
    }

    /// The Gallery's laylight (glass panes in a stone grid at ceiling height) and a glazed lantern on the ridge.
    /// Neither casts shadows, so the hero spot reaches Lot 12.
    static func lantern(from s0: Float, to s1: Float) -> [NodeSpec] {
        var glass = Parts(), frame = Parts()
        let inner0 = s0 + 0.075, inner1 = s1 - 0.075
        glass.block(from: [inner0, ceilingBottom + 0.08, zBack + 0.1], to: [inner1, ceilingBottom + 0.1, zFront - 0.05],
                    P.glass, bevel: 0)
        for k in 0...4 {
            let x = inner0 + (inner1 - inner0) * Float(k) / 4
            frame.block(from: [x - 0.03, ceilingBottom, zBack], to: [x + 0.03, ceilingBottom + 0.14, zFront], P.trim, bevel: 0)
        }
        frame.block(from: [inner0, ceilingBottom, zFront - 0.06], to: [inner1, ceilingBottom + 0.14, zFront], P.trim, bevel: 0)
        // The lantern: a glazed box with a little hipped cap astride the ridge.
        let c = SIMD3<Float>((s0 + s1) / 2, ridge - 0.22, -0.1)
        glass.box([2.2, 0.45, 1.1], P.glass, at: c + [0, 0.225, 0], bevel: 0)
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            frame.box([0.06, 0.45, 0.06], P.trim, at: c + [sx * 1.1, 0.225, sz * 0.55], bevel: 0)
        } }
        frame.box([2.4, 0.08, 1.25], P.trim, at: c + [0, 0.49, 0], bevel: 0.02)
        let nodes = glass.nodes(prefix: "building.lantern", castsShadow: false)
            + frame.nodes(prefix: "building.lantern.frame", castsShadow: false)
        return nodes
    }

    // MARK: Portico

    /// Paving, steps, four columns, an entablature with a pediment and two lanterns.
    static func portico() -> [NodeSpec] {
        var p = Parts()
        let (x0, x1) = porticoX
        let cx = (x0 + x1) / 2
        p.block(from: [x0, -RoomBuilder.slabThickness, zBack], to: [x1, 0, zFront - RoomBuilder.cutDepth], P.floor)
        p.block(from: [x0, -RoomBuilder.slabThickness, zFront - RoomBuilder.cutDepth], to: [x1, -0.002, zFront], P.cut,
                bevel: 0.008)
        p.block(from: [x0 + 0.1, -0.12, zFront], to: [x1 - 0.1, -0.02, zFront + 0.18], P.trim, bevel: 0.015)
        let top: Float = 2.75
        for x in [x0 + 0.3, x1 - 0.3] { for z: Float in [-1.6, 1.9] {
            p.add(MeshMath.lathe(profile: [[0, 0], [0.17, 0], [0.17, 0.08], [0.12, 0.14], [0.1, top - 0.2], [0.15, top - 0.1],
                                           [0.15, top], [0, top]], segments: 12), P.trim, at: [x, 0, z])
        } }
        // Entablature, a flat lead roof and the pediment facing the street.
        p.block(from: [x0 - 0.02, top, -1.85], to: [x1 + 0.02, top + 0.3, 2.15], P.wall)
        p.block(from: [x0 - 0.06, top + 0.3, -1.9], to: [x1 + 0.06, top + 0.38, 2.22], P.trim, bevel: 0.02)
        let pediment = MeshMath.extrude(outline: [[x0 - 0.06, 0], [x1 + 0.06, 0], [cx, 0.5]], depth: 0.18, chamfer: 0.02)
        p.add(pediment, P.wall, at: [0, top + 0.38, 2.1])
        p.add(MeshMath.extrude(outline: [[x0 - 0.12, -0.04], [x1 + 0.12, -0.04], [cx, 0.54]], depth: 0.06), P.trim,
              at: [0, top + 0.38, 2.22])
        // Lanterns either side of the opening.
        var glow = Parts()
        for x in [x0 + 0.08, x1 - 0.08] {
            p.box([0.14, 0.04, 0.14], P.trim, at: [x, 2.0, 2.3], bevel: 0.01)
            glow.box([0.1, 0.18, 0.1], P.glow, at: [x, 2.13, 2.3], bevel: 0.01)
            p.box([0.16, 0.04, 0.16], P.trim, at: [x, 2.24, 2.3], bevel: 0.01)
        }
        return p.nodes(prefix: "building.portico") + glow.nodes(prefix: "building.portico.lamps", castsShadow: false)
    }

    // MARK: A plinth for each wing (decision D37)

    /// The wing's own plinth: under the wing and the portico, with the title across its front. The stage shows
    /// it while the wing is the one drawn in full, so no plinth runs on under a wing that is not drawn.
    static func plinth(under wing: WingSpec) -> NodeSpec {
        let (x0, x1) = span(wing)
        let isLeft = (x0 + x1) / 2 < (porticoX.0 + porticoX.1) / 2
        let lo = isLeft ? x0 : porticoX.0, hi = isLeft ? porticoX.1 : x1
        let slab = WingSpec(id: wing.id, title: wing.title, origin: [lo, wing.origin.y, wing.origin.z],
                            columnWidths: [hi - lo], storeys: 1, rooms: [])
        let nowhere = RoomID("")
        let alone = DioramaSpec(caseID: "", plinthTitle: plinthTitle, theme: .auction, envelope: DioramaEnvelope(),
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

    // MARK: Proxies

    /// A wing seen from the other wing (decision D37): only its near end, the stand-in an overview shows beside
    /// the active wing. End wall and gable, the roof, the string course and one narrow lit sash per storey by
    /// the corner (three meshes, well under 1,500 triangles). The stage veils its far end, so it fades into
    /// the night; nothing of the wing beyond that is drawn.
    static func proxy(for wing: WingSpec) -> [NodeSpec] {
        var walls = Parts(), roof = Parts(), windows = Parts()
        let (w0, w1) = span(wing)
        // The end that faces the portico, and the stand-in's reach from it.
        let nearIsLow = (w0 + w1) / 2 > (porticoX.0 + porticoX.1) / 2
        // The stand-in is measured from the roof's edge, which overhangs the end wall.
        let reach = min(ShotPlanner.standInLength - overhang, w1 - w0)
        let x0 = nearIsLow ? w0 : w1 - reach, x1 = nearIsLow ? w0 + reach : w1
        walls.block(from: [x0, -RoomBuilder.slabThickness, zBack], to: [x1, eaves, zFront], P.wall, bevel: 0)
        let gable = MeshMath.extrude(outline: [[zBack, eaves], [zFront, eaves], [(zBack + zFront) / 2, ridge]], depth: x1 - x0)
        walls.add(gable, P.wall, at: [(x0 + x1) / 2, 0, 0], rotation: MeshMath.rotation(yaw: -90))
        // The roof overhangs the near end only; the far end is cut square where the veil takes over.
        let r0 = nearIsLow ? x0 - overhang : x0, r1 = nearIsLow ? x1 : x1 + overhang
        roof.append(slopes(x0: r0 + overhang, x1: r1 - overhang))
        roof.block(from: [r0, eaves - 0.08, zFront - 0.02], to: [r1, eaves + 0.04, zFront + 0.1], P.trim, bevel: 0)
        for k in 1..<wing.storeys {
            let y = wing.floor(storey: k)
            roof.block(from: [x0, y - 0.2, zFront], to: [x1, y, zFront + 0.05], P.trim, bevel: 0)
        }
        // A narrow lit sash by the corner on each storey, split by a glazing bar so it reads as a window, not a
        // panel. It stands in the near half of the stand-in, which is drawn in full: a lamp in the half that
        // fades would outshine the wall round it.
        let x = nearIsLow ? x0 + 0.2 : x1 - 0.2
        for storey in 0..<wing.storeys {
            let y = wing.floor(storey: storey) + 1.0
            for half: Float in [-1, 1] {
                windows.box([0.11, 1.3, 0.02], P.glow, at: [x + half * 0.065, y + 0.65, zFront + 0.012], bevel: 0)
            }
        }
        let name = "wingProxy.\(wing.id.rawValue)"
        return walls.nodes(prefix: name, castsShadow: false) + roof.nodes(prefix: name, castsShadow: false)
            + windows.nodes(prefix: name, castsShadow: false)
    }

    // MARK: Façade

    /// Two closed front panels, one over each wing's open front, hinged at the diorama's outer edges: the node's
    /// position is the hinge and its mesh runs inward from it. Brick with a stone band at each floor.
    static func facadePanels(wings: [WingSpec]) -> [NodeSpec] {
        guard let left = wings.first, let right = wings.last, wings.count == 2 else { return [] }
        func panel(_ wing: WingSpec, isLeft: Bool) -> NodeSpec {
            let (x0, x1) = span(wing)
            let w = x1 - x0, h = wing.height, dir: Float = isLeft ? 1 : -1
            var p = Parts()
            p.box([w, h, 0.06], P.wall, at: [dir * w / 2, h / 2, 0], bevel: 0)
            for k in 1..<wing.storeys {
                p.box([w, 0.12, 0.08], P.wall, at: [dir * w / 2, Float(k) * wing.storeyHeight, 0.02], bevel: 0)
            }
            let hinge = SIMD3<Float>(isLeft ? x0 : x1, 0, zFront + 0.05)
            return p.group("building.facade.\(isLeft ? "left" : "right")", position: hinge, role: .facade(left: isLeft))
        }
        return [panel(left, isLeft: true), panel(right, isLeft: false)]
    }
}
