// Scene/Kit/Props/PromptBookProps.swift
// The Orpheum Theatre's props for The Prompt Book (docs/specs/DIO-prompt.md). Owned by DIO-prompt.
// Built like `PropBuilder` props: origin at the centre of the footprint on its support, +Y up, front +Z; wall
// pieces have the wall face at z 0. A namespace of its own so no two diorama authors share a name.
// Brass is reserved for evidence and the prize (PLAN-3D 3.2 rule 6): nothing here is brass except those.
import Foundation
import simd

enum PromptBookProps {
    typealias P = Palette

    static func yaw(_ deg: Float) -> simd_quatf { MeshMath.rotation(yaw: deg) }
    static func pitch(_ deg: Float) -> simd_quatf { MeshMath.rotation(pitch: deg) }
    static func roll(_ deg: Float) -> simd_quatf { MeshMath.rotation(roll: deg) }

    // MARK: Helpers

    /// The outline without repeated points (a repeated point would give a zero-length edge and no normal).
    static func cleaned(_ outline: [SIMD2<Float>]) -> [SIMD2<Float>] {
        var out: [SIMD2<Float>] = []
        for q in outline where out.last.map({ simd_distance($0, q) > 1e-4 }) ?? true { out.append(q) }
        if out.count > 1, simd_distance(out[0], out[out.count - 1]) <= 1e-4 { out.removeLast() }
        return out
    }

    /// An outline in the floor plane, given as (x, z), extruded from `y0` up to `y1`.
    static func slab(_ outline: [SIMD2<Float>], from y0: Float, to y1: Float, chamfer: Float = 0) -> Mesh {
        let flat = cleaned(outline).map { SIMD2<Float>($0.x, -$0.y) }
        return MeshMath.extrude(outline: flat, depth: y1 - y0, chamfer: chamfer)
            .transformed(by: MeshMath.transform(position: [0, (y0 + y1) / 2, 0], rotation: pitch(-90)))
    }

    /// An outline in a wall plane, given as (x, y), extruded `depth` towards +Z from `z0`.
    static func panel(_ outline: [SIMD2<Float>], z0: Float, depth: Float, chamfer: Float = 0) -> Mesh {
        MeshMath.extrude(outline: cleaned(outline), depth: depth, chamfer: chamfer)
            .transformed(by: MeshMath.transform(position: [0, 0, z0 + depth / 2]))
    }

    /// A thin upright strip along a floor-plane segment (x, z), from `y0` to `y1`.
    static func strip(_ p: inout Parts, from a: SIMD2<Float>, to b: SIMD2<Float>, thickness: Float, y0: Float,
                      y1: Float, _ material: MaterialSpec) {
        let d = b - a
        let length = simd_length(d)
        guard length > 1e-4 else { return }
        let angle = atan2(-d.y, d.x)
        let mid = (a + b) / 2
        p.add(MeshMath.box(size: [length + thickness, y1 - y0, thickness], bevel: 0), material,
              at: [mid.x, (y0 + y1) / 2, mid.y], rotation: simd_quatf(angle: angle, axis: [0, 1, 0]))
    }

    /// The outline scaled towards its centroid (for linings and insets).
    static func inset(_ outline: [SIMD2<Float>], by factor: Float) -> [SIMD2<Float>] {
        let c = outline.reduce(SIMD2<Float>.zero, +) / Float(outline.count)
        return outline.map { c + ($0 - c) * factor }
    }

    /// A small faceted ball (bulbs, finials). Kit mesh, never a system sphere.
    static func ball(_ radius: Float) -> Mesh {
        MeshMath.sphere(radius: radius, segments: 6, rings: 4, smooth: false)
    }

    // MARK: The prize

    /// The prompt book: crimson boards, a thick paper block, brass corners and clasp, paper cue flags out of the
    /// fore edge. Origin at its centre, lying flat, spine to -X.
    static let promptBookSize: SIMD3<Float> = [0.3, 0.075, 0.23]
    static func promptBook() -> Parts {
        var p = Parts()
        let s = promptBookSize, board: Float = 0.012
        p.box([s.x, board, s.z], P.velvet, at: [0, -s.y / 2 + board / 2, 0], bevel: 0.004)
        p.box([s.x, board, s.z], P.velvet, at: [0, s.y / 2 - board / 2, 0], bevel: 0.004)
        p.box([0.026, s.y, s.z + 0.006], P.velvet, at: [-s.x / 2 + 0.013, 0, 0], bevel: 0.008)
        p.box([s.x - 0.03, s.y - 2 * board, s.z - 0.014], P.paper, at: [0.01, 0, 0], bevel: 0.002)
        for sz: Float in [-1, 1] {
            p.box([0.045, 0.006, 0.045], P.brass, at: [s.x / 2 - 0.02, s.y / 2 + 0.002, sz * (s.z / 2 - 0.02)], bevel: 0)
        }
        p.box([0.05, s.y + 0.008, 0.034], P.brass, at: [s.x / 2 - 0.01, 0, 0], bevel: 0.005)
        for (i, z) in [Float(-0.085), -0.05, 0.07].enumerated() {
            p.box([0.034, 0.004, 0.022], P.paper, at: [s.x / 2 + 0.012, -0.015 + 0.012 * Float(i), z], bevel: 0)
        }
        return p
    }

    // MARK: Stage

    /// The prompt desk (evidence, built at 1:1): a walnut standing desk with a raised back ledge, the brass
    /// cue-light panel and its switches, a hooded brass lamp, a brass rail and Maud Ferrier's pencil. The top is
    /// clear where the prompt book lay.
    static let promptDeskTop: Float = 1.02
    static func promptDesk() -> Parts {
        var p = Parts()
        let w: Float = 0.78, d: Float = 0.52, top = promptDeskTop
        p.box([w - 0.06, 0.07, d - 0.04], P.wood, at: [0, 0.035, 0])
        p.box([w - 0.16, top - 0.1, d - 0.14], P.wood, at: [0, 0.06 + (top - 0.1) / 2, -0.02])
        p.box([w, 0.04, d], P.wood, at: [0, top - 0.02, 0])
        p.box([w, 0.17, 0.05], P.wood, at: [0, top + 0.085, -d / 2 + 0.025])
        // Cue lights: a brass plate on the ledge, three paper switch caps.
        p.box([0.36, 0.11, 0.012], P.brass, at: [-0.15, top + 0.09, -d / 2 + 0.056], bevel: 0.003)
        for k in 0..<3 {
            p.box([0.035, 0.035, 0.024], P.wood, at: [-0.26 + Float(k) * 0.11, top + 0.09, -d / 2 + 0.07], bevel: 0.006)
        }
        // Hooded lamp on a brass stem.
        p.rod(from: [0.27, top + 0.17, -d / 2 + 0.03], to: [0.27, top + 0.4, -d / 2 + 0.06], radius: 0.011, P.brass)
        p.add(MeshMath.lathe(profile: [[0.02, 0.07], [0.08, -0.01], [0.086, -0.022], [0.026, 0.075], [0.02, 0.07]],
                             segments: 10), P.brass, at: [0.27, top + 0.39, -d / 2 + 0.1], rotation: pitch(30))
        // Brass rail along the front edge, and the pencil left on the ledge.
        p.box([w - 0.06, 0.02, 0.022], P.brass, at: [0, top + 0.01, d / 2 - 0.012], bevel: 0)
        p.rod(from: [0.14, top + 0.008, d / 2 - 0.05], to: [0.32, top + 0.008, d / 2 - 0.09], radius: 0.007,
              P.wood, segments: 5)
        return p
    }

    /// A painted backcloth on its batten, hung just off a back wall: a dusk sky, rooftops and chimneys with a few
    /// lit windows, a crescent moon and stars. The set of The Lantern Bride.
    static func backcloth(width: Float, height: Float) -> Parts {
        var p = Parts()
        p.box([width, height - 0.04, 0.02], P.trim, at: [0, (height - 0.04) / 2 + 0.02, 0.05], bevel: 0)
        p.box([width + 0.12, 0.07, 0.08], P.wood, at: [0, height + 0.01, 0.05], bevel: 0.012)
        p.box([width + 0.04, 0.05, 0.06], P.wood, at: [0, 0.025, 0.05], bevel: 0.01)
        // Rooftops: gables and chimneys in the boards' black, painted on the cloth.
        var rng = SeededRandom(seed: 31)
        var outline: [SIMD2<Float>] = [[-width / 2 + 0.02, 0.05]]
        var x = -width / 2 + 0.02
        var windows: [SIMD2<Float>] = []
        while x < width / 2 - 0.25 {
            let w = min(0.42 + rng.next() * 0.38, width / 2 - 0.02 - x)
            let eave = 0.62 + rng.next() * 0.5
            outline.append([x, eave])
            if rng.next() < 0.5 {
                let cx = x + w * 0.25
                outline += [[cx, eave + 0.08], [cx, eave + 0.3], [cx + 0.1, eave + 0.3], [cx + 0.1, eave + 0.13]]
            }
            outline.append([x + w / 2, eave + 0.22])
            outline.append([x + w, eave])
            if rng.next() < 0.6 { windows.append([x + w * 0.55, eave * 0.55]) }
            x += w
        }
        outline.append([width / 2 - 0.02, outline.last!.y])
        outline.append([width / 2 - 0.02, 0.05])
        p.add(panel(outline, z0: 0.06, depth: 0.012), P.floor)
        for wpos in windows { p.box([0.09, 0.12, 0.006], P.glow, at: [wpos.x, wpos.y, 0.075], bevel: 0) }
        // Crescent moon: the outer arc, then the inner arc back.
        let r: Float = 0.26, c = SIMD2<Float>(width * 0.28, height * 0.72)
        var moon: [SIMD2<Float>] = (0...10).map { i in
            let a = -Float.pi * 0.62 + Float.pi * 1.24 * Float(i) / 10
            return c + SIMD2(r * cos(a), r * sin(a))
        }
        moon += (0...10).reversed().map { i in
            let a = -Float.pi * 0.5 + Float.pi * Float(i) / 10
            return c + SIMD2(r * 0.35, 0) + SIMD2(r * 0.8 * cos(a), r * 0.92 * sin(a))
        }
        p.add(panel(moon, z0: 0.06, depth: 0.012), P.paper)
        var stars = SeededRandom(seed: 77)
        for _ in 0..<7 {
            let sx = (stars.next() - 0.5) * width * 0.85, sy = height * (0.6 + 0.3 * stars.next())
            guard abs(sx - c.x) > 0.4 else { continue }
            p.box([0.035, 0.035, 0.006], P.paper, at: [sx, sy, 0.074], bevel: 0, rotation: roll(45))
        }
        return p
    }

    /// The set's lamppost, which is also the stage's lamp: a walnut post, a ladder bar, a trim lantern cage.
    static func lamppost() -> PropBuilder.Lamp {
        var p = Parts()
        p.post(radius: 0.17, height: 0.05, P.wood, base: .zero, segments: 10)
        p.post(radius: 0.08, height: 0.3, P.wood, base: [0, 0.05, 0], segments: 8)
        p.post(radius: 0.045, height: 1.48, P.wood, base: [0, 0.35, 0], segments: 8)
        p.box([0.34, 0.035, 0.035], P.wood, at: [0, 1.62, 0], bevel: 0.008)
        let c = SIMD3<Float>(0, 1.98, 0)
        p.box([0.24, 0.035, 0.24], P.trim, at: c + [0, -0.15, 0], bevel: 0.01)
        for (sx, sz) in [(Float(-1), Float(-1)), (1, -1), (-1, 1), (1, 1)] {
            p.box([0.02, 0.27, 0.02], P.trim, at: c + [sx * 0.095, 0, sz * 0.095], bevel: 0)
        }
        p.add(MeshMath.lathe(profile: [[0, 0], [0.18, 0], [0, 0.15]], segments: 4, startAngle: .pi / 4), P.trim,
              at: c + [0, 0.135, 0])
        p.post(radius: 0.02, height: 0.06, P.trim, base: c + [0, 0.28, 0], segments: 6)
        return PropBuilder.Lamp(parts: p, globeCentre: c, globeRadius: 0.07)
    }

    /// Footlights along the stage's front edge: a walnut trough, glowing bulbs, trim hoods towards the house.
    static func footlights(width: Float, count: Int) -> Parts {
        var p = Parts()
        p.box([width, 0.07, 0.16], P.wood, at: [0, 0.035, 0], bevel: 0.012)
        for k in 0..<count {
            let x = -width / 2 + width * (Float(k) + 0.5) / Float(count)
            p.add(ball(0.036), P.glow, at: [x, 0.1, -0.015])
            p.box([0.13, 0.045, 0.012], P.trim, at: [x, 0.08, 0.072], bevel: 0, rotation: pitch(-20))
        }
        return p
    }

    /// The set's park bench: slatted walnut on trim scroll ends.
    static func setBench(width: Float) -> Parts {
        var p = Parts()
        for s: Float in [-1, 1] {
            // In the end's own plane: +x runs to the back once turned.
            let end: [SIMD2<Float>] = [[-0.2, 0], [-0.12, 0], [-0.1, 0.4], [0.18, 0.4], [0.2, 0], [0.27, 0],
                                       [0.25, 0.42], [0.31, 0.9], [0.24, 0.92], [0.19, 0.46], [-0.2, 0.46]]
            p.add(panel(end, z0: -0.025, depth: 0.05, chamfer: 0.008), P.trim, at: [s * (width / 2 - 0.06), 0, 0],
                  rotation: yaw(90))
        }
        for k in 0..<4 {
            p.box([width, 0.035, 0.08], P.wood, at: [0, 0.44, -0.15 + Float(k) * 0.1], bevel: 0.008)
        }
        for k in 0..<3 {
            p.box([width - 0.1, 0.08, 0.03], P.wood, at: [0, 0.58 + Float(k) * 0.11, -0.24 - Float(k) * 0.015],
                  bevel: 0.008, rotation: pitch(-8))
        }
        return p
    }

    /// The stage trap: a walnut panel let into the boards with a trim frame and a ring pull.
    static func trapDoor(size: Float) -> Parts {
        var p = Parts()
        p.box([size, 0.006, size], P.wood, at: [0, 0.003, 0], bevel: 0)
        for s: Float in [-1, 1] {
            p.box([size + 0.04, 0.009, 0.02], P.trim, at: [0, 0.0045, s * size / 2], bevel: 0)
            p.box([0.02, 0.009, size], P.trim, at: [s * size / 2, 0.0045, 0], bevel: 0)
        }
        p.box([0.14, 0.008, 0.035], P.trim, at: [0, 0.01, size / 2 - 0.09], bevel: 0)
        return p
    }

    // MARK: Fly gallery

    /// The gallery's raised deck in room space: walnut boards on trim posts, with braces.
    static func flyDeck(x0: Float, x1: Float, z0: Float, z1: Float, top: Float) -> Parts {
        var p = Parts()
        p.block(from: [x0, top - 0.08, z0], to: [x1, top, z1], P.wood, bevel: 0.012)
        p.block(from: [x0 - 0.02, top - 0.2, z1 - 0.1], to: [x1, top - 0.08, z1], P.trim, bevel: 0.01)
        let posts: [SIMD2<Float>] = [[x0 + 0.05, z1 - 0.05], [x0 + 0.05, (z0 + z1) / 2], [x0 + 0.05, z0 + 0.12],
                                     [x1 - 0.06, z1 - 0.05]]
        for q in posts {
            p.block(from: [q.x - 0.045, 0, q.y - 0.045], to: [q.x + 0.045, top - 0.08, q.y + 0.045], P.trim, bevel: 0.01)
        }
        p.rod(from: [x0 + 0.05, 0.12, z1 - 0.1], to: [x0 + 0.05, top - 0.22, (z0 + z1) / 2 + 0.1], radius: 0.022, P.trim)
        p.rod(from: [x0 + 0.1, 0.12, z1 - 0.05], to: [x1 - 0.12, top - 0.22, z1 - 0.05], radius: 0.022, P.trim)
        return p
    }

    /// A ladder in room space between two floor-to-top centre points, its rails `width` apart along Z.
    static func ladder(from a: SIMD3<Float>, to b: SIMD3<Float>, width: Float = 0.44) -> Parts {
        var p = Parts()
        let side = SIMD3<Float>(0, 0, width / 2)
        for s: Float in [-1, 1] { p.rod(from: a + side * s, to: b + side * s, radius: 0.025, P.wood) }
        let rungs = Int((b.y - a.y) / 0.28)
        for k in 1...max(rungs, 1) {
            let q = a + (b - a) * (Float(k) / Float(rungs + 1))
            p.rod(from: q - side, to: q + side, radius: 0.016, P.wood, segments: 6)
        }
        return p
    }

    /// The pin rail in room space, running along Z at `x`: a walnut beam on two posts, belaying pins in trim,
    /// and hemp lines rising to the grid.
    static func pinRail(x: Float, z0: Float, z1: Float, deck: Float, railY: Float, ropeTop: Float, lines: Int) -> Parts {
        var p = Parts()
        p.block(from: [x - 0.05, railY - 0.05, z0], to: [x + 0.05, railY + 0.05, z1], P.wood, bevel: 0.012)
        for z in [z0 + 0.12, z1 - 0.12] {
            p.block(from: [x - 0.035, deck, z - 0.035], to: [x + 0.035, railY - 0.05, z + 0.035], P.wood, bevel: 0.008)
        }
        for k in 0..<lines {
            let z = z0 + (z1 - z0) * (Float(k) + 0.5) / Float(lines)
            p.rod(from: [x, railY - 0.14, z], to: [x, railY + 0.13, z], radius: 0.014, P.trim, segments: 6)
            p.rod(from: [x + 0.03, railY + 0.06, z + 0.02], to: [x + 0.03, ropeTop, z + 0.02], radius: 0.011, P.cut,
                  segments: 5)
            if k % 2 == 0 {
                p.add(MeshMath.torus(radius: 0.07, tube: 0.016, segments: 10, sides: 4), P.cut,
                      at: [x + 0.06, railY - 0.2, z], rotation: roll(90) * pitch(10))
            }
        }
        return p
    }

    /// A sandbag on its line, hanging from the grid at `ropeTop` with the bag's bottom at `bagBottom`.
    static func sandbag(ropeTop: Float, bagBottom: Float) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.1, 0.02], [0.13, 0.12], [0.1, 0.24], [0.03, 0.3], [0, 0.3]],
                             segments: 8), P.cut, at: [0, bagBottom, 0])
        p.rod(from: [0, bagBottom + 0.29, 0], to: [0, ropeTop, 0], radius: 0.011, P.cut, segments: 5)
        return p
    }

    /// A coil of line on the floor.
    static func ropeCoil() -> Parts {
        var p = Parts()
        for (i, r) in [Float(0.2), 0.17, 0.19].enumerated() {
            p.add(MeshMath.torus(radius: r, tube: 0.028, segments: 14, sides: 4), P.cut, at: [0, 0.028 + Float(i) * 0.05, 0])
        }
        return p
    }

    // MARK: Producer's office

    /// The producer's desk. Its right pedestal's top compartment has a fall-front (the container's moving part,
    /// `producerDeskFront`), hinged at the bottom edge at `producerDeskPivot`; the compartment floor is at
    /// `producerDrawerFloor`.
    static let producerDeskTop: Float = 0.8
    static let producerDeskPedestalX: Float = 0.43
    static let producerDrawerFloor: Float = 0.49
    static let producerDeskPivot = SIMD3<Float>(producerDeskPedestalX, 0.485, 0.3025)
    static func producerDesk() -> Parts {
        var p = Parts()
        let w: Float = 1.3, top = producerDeskTop, d: Float = 0.66, rx = producerDeskPedestalX
        p.box([w, 0.05, d], P.wood, at: [0, top - 0.025, 0])
        // Left pedestal: three drawers.
        p.box([0.4, top - 0.05, d - 0.06], P.wood, at: [-rx, (top - 0.05) / 2, -0.01])
        for k in 0..<3 {
            let y = 0.14 + Float(k) * 0.215
            p.box([0.33, 0.17, 0.02], P.cut, at: [-rx, y, 0.3], bevel: 0.01)
            p.box([0.09, 0.022, 0.02], P.trim, at: [-rx, y + 0.03, 0.318], bevel: 0.006)
        }
        // Right pedestal: a deep drawer below, the compartment above, open at the front behind the fall-front.
        p.box([0.37, 0.48, d - 0.06], P.wood, at: [rx, 0.24, -0.01])
        p.box([0.33, 0.36, 0.02], P.cut, at: [rx, 0.24, 0.3], bevel: 0.01)
        p.box([0.09, 0.022, 0.02], P.trim, at: [rx, 0.36, 0.318], bevel: 0.006)
        for s: Float in [-1, 1] {
            p.box([0.03, top - 0.05, d - 0.06], P.wood, at: [rx + s * 0.185, (top - 0.05) / 2, -0.01], bevel: 0.006)
        }
        p.box([0.37, top - 0.05, 0.03], P.wood, at: [rx, (top - 0.05) / 2, -0.325], bevel: 0.006)
        p.box([0.34, 0.01, d - 0.12], P.velvet, at: [rx, producerDrawerFloor - 0.005, -0.01], bevel: 0)
        // Modesty panel and the desk's dressing: blotter, inkwell, a stack of papers.
        p.box([w - 0.86, 0.46, 0.02], P.cut, at: [0, 0.52, -0.22], bevel: 0.008)
        p.box([0.56, 0.01, 0.36], P.velvet, at: [-0.02, top + 0.005, 0.04], bevel: 0.004)
        p.post(radius: 0.035, height: 0.06, P.trim, base: [0.22, top, -0.2], segments: 8)
        p.rod(from: [0.22, top + 0.05, -0.2], to: [0.27, top + 0.2, -0.26], radius: 0.006, P.paper, segments: 5)
        p.box([0.22, 0.05, 0.28], P.paper, at: [-0.5, top + 0.025, -0.16], bevel: 0.008, rotation: yaw(6))
        return p
    }

    /// The compartment's fall-front, in the desk's space (it swings forward and down about its bottom edge).
    static func producerDeskFront() -> Parts {
        var p = Parts()
        let rx = producerDeskPedestalX
        p.box([0.36, 0.285, 0.025], P.wood, at: [rx, 0.6275, 0.3025], bevel: 0.008)
        p.box([0.28, 0.2, 0.01], P.wood, at: [rx, 0.6275, 0.318], bevel: 0.004)
        p.box([0.09, 0.022, 0.02], P.trim, at: [rx, 0.71, 0.33], bevel: 0.006)
        return p
    }

    /// A glazed office door filling a wall opening `width` x `height` (centre bottom at the origin, face +Z).
    static func glassDoor(width: Float, height: Float) -> Parts {
        var p = Parts()
        let f: Float = 0.07, frameDepth: Float = 0.2
        p.box([f, height + f, frameDepth], P.wood, at: [-width / 2 - f / 2, (height + f) / 2, 0])
        p.box([f, height + f, frameDepth], P.wood, at: [width / 2 + f / 2, (height + f) / 2, 0])
        p.box([width + 2 * f, f, frameDepth], P.wood, at: [0, height + f / 2, 0])
        let leaf = height - 0.01, stile: Float = 0.08, lock: Float = 0.95
        p.box([stile, leaf, 0.05], P.wood, at: [-width / 2 + stile / 2, leaf / 2, 0])
        p.box([stile, leaf, 0.05], P.wood, at: [width / 2 - stile / 2, leaf / 2, 0])
        p.box([width - 2 * stile, 0.11, 0.05], P.wood, at: [0, leaf - 0.055, 0])
        p.box([width - 2 * stile, lock, 0.04], P.wood, at: [0, lock / 2, 0])
        p.box([width - 2 * stile - 0.12, lock - 0.3, 0.012], P.cut, at: [0, lock / 2, 0.025], bevel: 0.004)
        let glassH = leaf - 0.11 - lock
        p.box([width - 2 * stile, glassH, 0.012], P.glass, at: [0, lock + glassH / 2, 0], bevel: 0)
        p.box([0.025, glassH, 0.03], P.wood, at: [0, lock + glassH / 2, 0], bevel: 0)
        p.box([0.32, 0.08, 0.004], P.paper, at: [-0.16, lock + glassH * 0.62, 0.009], bevel: 0)
        p.box([0.03, 0.14, 0.03], P.trim, at: [width / 2 - stile - 0.04, lock, 0.04], bevel: 0.008)
        return p
    }

    /// A framed playbill for The Lantern Bride, on a back wall; origin at its centre on the wall face.
    static func playbill(width: Float = 0.5, height: Float = 0.72) -> Parts {
        var p = Parts()
        p.box([width + 0.07, height + 0.07, 0.03], P.wood, at: [0, 0, 0.015], bevel: 0.01)
        p.box([width, height, 0.012], P.paper, at: [0, 0, 0.032], bevel: 0)
        p.box([width * 0.84, 0.11, 0.006], P.velvet, at: [0, height * 0.3, 0.04], bevel: 0)
        p.box([0.08, 0.08, 0.006], P.trim, at: [0, -0.02, 0.04], bevel: 0, rotation: roll(45))
        for k in 0..<3 {
            p.box([width * (0.7 - 0.12 * Float(k)), 0.02, 0.005], P.wood, at: [0, -height * 0.2 - Float(k) * 0.05, 0.04],
                  bevel: 0)
        }
        return p
    }

    /// A small iron safe: walnut body, trim dial and handle.
    static func safe() -> Parts {
        var p = Parts()
        p.box([0.5, 0.58, 0.46], P.wood, at: [0, 0.31, 0], bevel: 0.02)
        p.box([0.4, 0.46, 0.02], P.cut, at: [0, 0.32, 0.235], bevel: 0.008)
        p.add(MeshMath.cylinder(height: 0.03, radius: 0.06, segments: 10, bevel: 0.008), P.trim, at: [-0.06, 0.38, 0.255],
              rotation: pitch(90))
        p.box([0.03, 0.14, 0.03], P.trim, at: [0.12, 0.32, 0.26], bevel: 0.008)
        for s: Float in [-1, 1] { p.box([0.06, 0.03, 0.06], P.trim, at: [s * 0.19, 0.015, 0.16], bevel: 0.008) }
        return p
    }

    // MARK: Prop store

    /// Prop shelves against a back wall: a walnut frame and shelves of crowns, goblets, lanterns, boxes and rolled
    /// banners. Deterministic for a seed.
    static func propShelves(width: Float, height: Float, seed: UInt32) -> Parts {
        var p = Parts()
        let depth: Float = 0.42, side: Float = 0.06
        for s: Float in [-1, 1] { p.box([side, height, depth], P.wood, at: [s * (width / 2 - side / 2), height / 2, depth / 2]) }
        p.box([width + 0.06, 0.06, depth + 0.03], P.wood, at: [0, height + 0.03, depth / 2])
        p.box([width - 2 * side, height - 0.06, 0.02], P.wall, at: [0, height / 2, 0.02], bevel: 0.006)
        let shelves = 4
        let pitchY = (height - 0.1) / Float(shelves)
        var rng = SeededRandom(seed: seed)
        for s in 0..<shelves {
            let y0 = 0.08 + Float(s) * pitchY
            p.box([width - 2 * side, 0.035, depth - 0.02], P.wood, at: [0, y0 - 0.0175, depth / 2], bevel: 0.008)
            var x = -width / 2 + side + 0.08
            while x < width / 2 - side - 0.12 {
                let z = depth * 0.48
                switch Int(rng.next() * 5) {
                case 0:  // crown
                    p.add(MeshMath.lathe(profile: [[0.07, 0], [0.08, 0], [0.09, 0.09], [0.075, 0.09], [0.065, 0.02],
                                                   [0.065, 0]], segments: 8), P.trim, at: [x, y0, z])
                    x += 0.22
                case 1:  // goblet
                    p.add(MeshMath.lathe(profile: [[0, 0], [0.05, 0], [0.012, 0.02], [0.012, 0.1], [0.055, 0.17],
                                                   [0.045, 0.18], [0, 0.12]], segments: 8), P.trim, at: [x, y0, z])
                    x += 0.16
                case 2:  // a painted box
                    let h = 0.12 + rng.next() * 0.18
                    p.box([0.2, h, 0.24], rng.next() < 0.5 ? P.velvet : P.paper, at: [x + 0.04, y0 + h / 2, z], bevel: 0.01)
                    x += 0.3
                case 3:  // a rolled banner lying along the shelf
                    p.add(MeshMath.cylinder(height: 0.32, radius: 0.045, segments: 8, bevel: 0.01), P.velvet,
                          at: [x + 0.12, y0 + 0.045, z], rotation: roll(90))
                    x += 0.38
                default:  // a stage lantern
                    p.box([0.12, 0.02, 0.12], P.trim, at: [x, y0 + 0.01, z], bevel: 0)
                    p.box([0.09, 0.14, 0.09], P.paper, at: [x, y0 + 0.09, z], bevel: 0.006)
                    p.add(MeshMath.lathe(profile: [[0, 0], [0.08, 0], [0, 0.07]], segments: 4, startAngle: .pi / 4),
                          P.trim, at: [x, y0 + 0.16, z])
                    x += 0.2
                }
            }
        }
        return p
    }

    /// The half-painted throne for the second act: a walnut frame, crimson seat and back, finials; its left half
    /// already in fresh mauve paint.
    static func throne() -> Parts {
        var p = Parts()
        for (sx, sz) in [(Float(-1), Float(-1)), (1, -1), (-1, 1), (1, 1)] {
            p.box([0.07, 0.42, 0.07], P.wood, at: [sx * 0.3, 0.21, sz * 0.24], bevel: 0.012)
        }
        p.box([0.72, 0.09, 0.6], P.wood, at: [0, 0.465, 0], bevel: 0.02)
        p.box([0.6, 0.08, 0.5], P.velvet, at: [0, 0.55, 0.02], bevel: 0.025)
        for s: Float in [-1, 1] {
            p.box([0.08, 0.26, 0.55], s < 0 ? P.trim : P.wood, at: [s * 0.34, 0.64, 0.0], bevel: 0.015)
            p.add(ball(0.045), s < 0 ? P.trim : P.wood, at: [s * 0.34, 0.8, 0.24])
        }
        let back: [SIMD2<Float>] = [[-0.36, 0.5], [0.36, 0.5], [0.36, 1.35], [0.2, 1.5], [0.0, 1.62], [-0.2, 1.5],
                                    [-0.36, 1.35]]
        p.add(panel(back, z0: -0.32, depth: 0.08, chamfer: 0.015), P.wood)
        let painted: [SIMD2<Float>] = [[-0.37, 0.5], [0.0, 0.5], [0.0, 1.625], [-0.2, 1.51], [-0.37, 1.355]]
        p.add(panel(painted, z0: -0.322, depth: 0.084), P.trim)
        p.add(panel(inset(back, by: 0.74), z0: -0.235, depth: 0.012), P.velvet)
        for s: Float in [-1, 1] { p.add(ball(0.05), P.trim, at: [s * 0.36, 1.4, -0.28]) }
        return p
    }

    /// Paint pots and a stirring stick on the dust sheet.
    static func paintPots() -> Parts {
        var p = Parts()
        let pot: [SIMD2<Float>] = [[0, 0], [0.09, 0], [0.095, 0.16], [0.085, 0.16], [0.08, 0.02], [0, 0.02]]
        for (i, at) in [SIMD3<Float>(0, 0, 0), [0.22, 0, 0.08]].enumerated() {
            p.add(MeshMath.lathe(profile: pot, segments: 10), P.trim, at: at)
            p.post(radius: 0.08, height: 0.01, i == 0 ? P.trim : P.velvet, base: at + [0, 0.13, 0], segments: 10)
        }
        p.rod(from: [0.0, 0.12, 0.0], to: [-0.06, 0.42, -0.05], radius: 0.012, P.wood, segments: 5)
        return p
    }

    /// A dust sheet spread on the floor.
    static func dustSheet(width: Float, depth: Float) -> Parts {
        var p = Parts()
        p.box([width, 0.006, depth], P.paper, at: [0, 0.003, 0], bevel: 0)
        p.box([width * 0.3, 0.01, depth * 0.9], P.paper, at: [width * 0.38, 0.008, 0.02], bevel: 0, rotation: yaw(4))
        return p
    }

    /// The store's back door against a back wall, wedged open into the room: a trim frame, the dark passage, the
    /// walnut leaf swung `openDegrees` about its right jamb, and the wedge under it.
    static func storeDoor(width: Float = 0.8, height: Float = 2.1, openDegrees: Float = 68) -> Parts {
        var p = Parts()
        let f: Float = 0.07
        p.box([f, height + f, 0.12], P.trim, at: [-width / 2 - f / 2, (height + f) / 2, 0.06], bevel: 0.012)
        p.box([f, height + f, 0.12], P.trim, at: [width / 2 + f / 2, (height + f) / 2, 0.06], bevel: 0.012)
        p.box([width + 2 * f + 0.06, f + 0.02, 0.14], P.trim, at: [0, height + f / 2, 0.07], bevel: 0.012)
        p.box([width, height, 0.01], P.floor, at: [0, height / 2, 0.006], bevel: 0)
        let hinge = SIMD3<Float>(width / 2 - 0.01, 0, 0.06)
        let turn = yaw(openDegrees)
        let along = turn.act(SIMD3<Float>(-1, 0, 0))
        let leafW = width - 0.02
        p.add(MeshMath.box(size: [leafW, height - 0.02, 0.045], bevel: 0.01), P.wood,
              at: hinge + along * (leafW / 2) + [0, (height - 0.02) / 2 + 0.01, 0], rotation: turn)
        p.add(MeshMath.box(size: [leafW * 0.7, height * 0.36, 0.012], bevel: 0.004), P.cut,
              at: hinge + along * (leafW / 2) + [0, height * 0.7, 0] + turn.act([0, 0, 0.028]), rotation: turn)
        p.add(MeshMath.box(size: [0.04, 0.16, 0.03], bevel: 0.008), P.trim,
              at: hinge + along * (leafW - 0.08) + [0, 1.0, 0] + turn.act([0, 0, 0.035]), rotation: turn)
        // The wedge under the leaf's free end.
        let tip = hinge + along * (leafW - 0.05)
        p.add(MeshMath.extrude(outline: [[-0.09, 0], [0.09, 0], [0.09, 0.05]], depth: 0.06), P.cut,
              at: tip + turn.act([0, 0, 0.07]), rotation: turn)
        return p
    }

    /// The props master's key board on a back wall: walnut, trim hooks, keys with paper tags, and the empty hook
    /// where the trap room key belongs. Origin at the board's centre on the wall face.
    static func keyBoard() -> Parts {
        var p = Parts()
        p.box([0.38, 0.5, 0.025], P.wood, at: [0, 0, 0.0125], bevel: 0.008)
        p.box([0.3, 0.06, 0.006], P.paper, at: [0, 0.2, 0.028], bevel: 0)
        for row in 0..<3 {
            for col in 0..<3 {
                let x = -0.11 + Float(col) * 0.11, y = 0.08 - Float(row) * 0.14
                p.rod(from: [x, y, 0.025], to: [x, y + 0.015, 0.06], radius: 0.006, P.trim, segments: 5)
                if row == 0 && col == 1 { continue }
                p.box([0.018, 0.07, 0.008], P.trim, at: [x, y - 0.045, 0.05], bevel: 0)
                p.box([0.035, 0.026, 0.006], P.paper, at: [x, y - 0.095, 0.052], bevel: 0)
            }
        }
        return p
    }

    /// The black overcoat on its hook (the fixed part of a container), against a back wall: back, shoulders,
    /// sides and left front in black, a crimson lining with a pocket shelf, a velvet collar and two sleeves. The
    /// right front swings open about the side seam (`overcoatFront`, pivot `overcoatPivot`).
    static let coatHem: Float = 0.62
    static let coatShoulder: Float = 1.66
    static let coatWidth: Float = 0.5
    static let coatFrontZ: Float = 0.325
    /// The top of the pocket shelf inside the coat, and the shelf's centre (x, z), in the coat's space.
    static let coatPocketTop: Float = 1.02
    static let coatPocket = SIMD2<Float>(0.1, 0.18)
    static let overcoatPivot = SIMD3<Float>(coatWidth / 2, (coatHem + coatShoulder) / 2, coatFrontZ)
    static func overcoat() -> Parts {
        var p = Parts()
        let w = coatWidth, y0 = coatHem, y1 = coatShoulder, h = y1 - y0
        // Hook rail and peg.
        p.box([0.6, 0.08, 0.03], P.wood, at: [0, 1.88, 0.015], bevel: 0.01)
        p.rod(from: [0, 1.86, 0.03], to: [0, 1.9, 0.15], radius: 0.015, P.trim, segments: 6)
        // The coat's shell.
        p.box([w, h, 0.03], P.floor, at: [0, (y0 + y1) / 2, 0.05], bevel: 0)
        for s: Float in [-1, 1] {
            p.box([0.03, h, 0.25], P.floor, at: [s * (w / 2 - 0.015), (y0 + y1) / 2, 0.19], bevel: 0)
            p.box([0.1, 0.64, 0.14], P.floor, at: [s * (w / 2 + 0.05), y1 - 0.34, 0.15], bevel: 0.02)
        }
        p.box([w + 0.06, 0.1, 0.3], P.floor, at: [0, y1 + 0.03, 0.18], bevel: 0.03)
        p.box([0.3, 0.07, 0.2], P.velvet, at: [0, y1 + 0.1, 0.17], bevel: 0.02)
        // Lining and the inside pocket shelf.
        p.box([w - 0.06, h - 0.06, 0.008], P.velvet, at: [0, (y0 + y1) / 2, 0.069], bevel: 0)
        p.box([0.2, 0.02, 0.225], P.velvet, at: [coatPocket.x, coatPocketTop - 0.01, 0.1775], bevel: 0)
        // Left front with buttons.
        p.box([w / 2, h, 0.03], P.floor, at: [-w / 4, (y0 + y1) / 2, coatFrontZ], bevel: 0)
        for k in 0..<3 {
            p.box([0.03, 0.03, 0.012], P.trim, at: [-0.04, y1 - 0.25 - Float(k) * 0.22, coatFrontZ + 0.02], bevel: 0)
        }
        return p
    }

    /// The overcoat's right front (the moving part), in the coat's space: a black panel with a pocket flap.
    static func overcoatFront() -> Parts {
        var p = Parts()
        let w = coatWidth, y0 = coatHem, y1 = coatShoulder
        p.box([w / 2, y1 - y0, 0.03], P.floor, at: [w / 4, (y0 + y1) / 2, coatFrontZ], bevel: 0)
        p.box([0.16, 0.05, 0.012], P.floor, at: [w / 4 + 0.02, y0 + 0.35, coatFrontZ + 0.02], bevel: 0)
        p.box([0.07, y1 - y0 - 0.2, 0.012], P.velvet, at: [0.04, (y0 + y1) / 2 + 0.05, coatFrontZ - 0.02], bevel: 0)
        return p
    }

    /// The prop table: walnut top on four legs with a velvet runner. Top at `propTableTop`.
    static let propTableTop: Float = 0.85
    static func propTable(width: Float = 0.75, depth: Float = 0.45) -> Parts {
        var p = Parts()
        p.box([width, 0.05, depth], P.wood, at: [0, propTableTop - 0.025, 0])
        for (sx, sz) in [(Float(-1), Float(-1)), (1, -1), (-1, 1), (1, 1)] {
            p.box([0.05, propTableTop - 0.05, 0.05], P.wood, at: [sx * (width / 2 - 0.05), (propTableTop - 0.05) / 2,
                                                                  sz * (depth / 2 - 0.05)], bevel: 0.01)
        }
        p.box([width - 0.1, 0.06, 0.02], P.wood, at: [0, 0.18, -depth / 2 + 0.05], bevel: 0.006)
        p.box([0.16, 0.008, depth + 0.02], P.velvet, at: [-width / 2 + 0.14, propTableTop + 0.004, 0], bevel: 0)
        return p
    }

    // MARK: Trap room

    /// The stage trap's lift, under the trap: four trim guides to the ceiling, the walnut platform part way up,
    /// braces, and the hand wheel with its line.
    static func trapLift(size: Float, platform: Float, ceiling: Float) -> Parts {
        var p = Parts()
        let h = size / 2 + 0.06
        for (sx, sz) in [(Float(-1), Float(-1)), (1, -1), (-1, 1), (1, 1)] {
            p.block(from: [sx * h - 0.045, 0, sz * h - 0.045], to: [sx * h + 0.045, ceiling, sz * h + 0.045], P.trim,
                    bevel: 0.01)
        }
        p.block(from: [-size / 2, platform - 0.08, -size / 2], to: [size / 2, platform, size / 2], P.wood, bevel: 0.012)
        for sz: Float in [-1, 1] {
            p.rod(from: [-h, 0.15, sz * h], to: [h, platform - 0.15, sz * h], radius: 0.02, P.trim)
        }
        // Hand wheel on a stand to the left.
        let hub = SIMD3<Float>(-h - 0.42, 1.0, 0)
        p.block(from: [hub.x - 0.06, 0, -0.18], to: [hub.x + 0.06, hub.y - 0.04, -0.06], P.wood, bevel: 0.01)
        p.add(MeshMath.torus(radius: 0.34, tube: 0.03, segments: 18, sides: 5), P.wood, at: hub, rotation: pitch(90))
        for k in 0..<4 {
            let a = Float(k) * .pi / 4
            let d = SIMD3<Float>(cos(a), sin(a), 0) * 0.33
            p.rod(from: hub - d, to: hub + d, radius: 0.014, P.wood, segments: 5)
        }
        p.add(MeshMath.cylinder(height: 0.14, radius: 0.06, segments: 10, bevel: 0.01), P.trim, at: hub + [0, 0, -0.04],
              rotation: pitch(90))
        p.rod(from: hub + [0, 0.06, -0.06], to: [-h, platform - 0.04, -0.02], radius: 0.011, P.cut, segments: 5)
        return p
    }

    /// The harp case's footprint (x, z): a long tapering case lying on its back, pillar side straight, soundboard
    /// side curved, the neck end rounded.
    static let harpOutline: [SIMD2<Float>] = [
        [-0.86, -0.3], [0.7, -0.3], [0.84, -0.24], [0.88, -0.12], [0.84, 0.0], [0.62, 0.08], [0.3, 0.16],
        [-0.1, 0.26], [-0.5, 0.33], [-0.78, 0.34], [-0.88, 0.24], [-0.9, -0.16],
    ]
    static let harpCaseHeight: Float = 0.32
    static let harpLidThickness: Float = 0.06
    /// The lid's hinge: the case's straight back edge at the top of the walls.
    static let harpCasePivot = SIMD3<Float>(0, harpCaseHeight, -0.3)

    /// The harp case without its lid: a walnut base, walls along the outline, a crimson lining, trim latches and
    /// feet. The prompt book lies inside it.
    static func harpCase() -> Parts {
        var p = Parts()
        let o = harpOutline, top = harpCaseHeight
        p.add(slab(o, from: 0.02, to: 0.07, chamfer: 0.01), P.wood)
        for i in o.indices {
            strip(&p, from: o[i], to: o[(i + 1) % o.count], thickness: 0.04, y0: 0.05, y1: top, P.wood)
        }
        p.add(slab(inset(o, by: 0.9), from: 0.07, to: 0.08), P.velvet)
        p.add(slab(inset(o, by: 0.97), from: top - 0.03, to: top - 0.01), P.trim)
        for x: Float in [-0.45, 0.35] {
            let z = x < 0 ? Float(0.315) : 0.175
            p.box([0.06, 0.07, 0.03], P.trim, at: [x, top - 0.05, z + 0.025], bevel: 0.008)
        }
        for (x, z) in [(Float(-0.7), Float(-0.2)), (0.6, -0.2), (-0.7, 0.24), (0.5, 0.06)] {
            p.box([0.08, 0.02, 0.08], P.cut, at: [x, 0.01, z], bevel: 0)
        }
        return p
    }

    /// The harp case's lid (the moving part), in the case's space: walnut, a crimson lining under it, a crimson
    /// panel on top and a handle.
    static func harpCaseLid() -> Parts {
        var p = Parts()
        let o = harpOutline, y0 = harpCaseHeight, y1 = harpCaseHeight + harpLidThickness
        p.add(slab(o, from: y0, to: y1, chamfer: 0.012), P.wood)
        p.add(slab(inset(o, by: 0.88), from: y0 - 0.008, to: y0), P.velvet)
        p.add(slab(inset(o, by: 0.8), from: y1, to: y1 + 0.008), P.velvet)
        p.box([0.2, 0.03, 0.04], P.wood, at: [0.15, y1 + 0.02, 0.1], bevel: 0.008, rotation: yaw(-14))
        return p
    }

    /// Scenery flats leaning on a back wall at z 0: a frame-backed flat, a painted flat with an arch, and a
    /// cloth-covered one in front.
    static func sceneryFlats(width: Float = 1.15, height: Float = 2.3) -> Parts {
        var p = Parts()
        let lean = pitch(-8)
        let rise = height / 2 * sin(8 * Float.pi / 180)
        let arch: [SIMD2<Float>] = [[-0.3, 0.2], [0.3, 0.2], [0.3, 1.2], [0.2, 1.45], [0.0, 1.55], [-0.2, 1.45],
                                    [-0.3, 1.2]]
        let items: [(dx: Float, z: Float, material: MaterialSpec)] = [(-0.12, 0.08, P.cut), (0.1, 0.2, P.trim),
                                                                      (-0.04, 0.32, P.paper)]
        for item in items {
            var flat = Parts()
            flat.box([width, height, 0.045], item.material, at: .zero, bevel: 0.008)
            if item.material == P.cut {
                for s: Float in [-1, 1] {
                    flat.box([0.07, height, 0.05], P.wood, at: [s * (width / 2 - 0.035), 0, 0.03], bevel: 0.008)
                }
            }
            if item.material == P.paper {
                flat.add(panel(arch, z0: 0.0225, depth: 0.006), P.velvet, at: [0, -height / 2, 0])
            }
            p.append(flat, at: [item.dx, height / 2, item.z + rise], rotation: lean)
        }
        return p
    }

    /// A packing crate: walnut with cut battens and a paper stencil.
    static func crate(_ size: SIMD3<Float>) -> Parts {
        var p = Parts()
        p.box(size, P.wood, at: [0, size.y / 2, 0], bevel: 0.015)
        for s: Float in [-1, 1] {
            p.box([0.05, size.y - 0.04, 0.012], P.cut, at: [s * (size.x / 2 - 0.06), size.y / 2, size.z / 2 + 0.004], bevel: 0)
        }
        p.box([size.x * 0.4, 0.07, 0.006], P.paper, at: [0, size.y * 0.55, size.z / 2 + 0.004], bevel: 0)
        return p
    }

    /// The stage's joists under a ceiling at `ceiling`, running front to back at the given x positions.
    static func joists(at xs: [Float], ceiling: Float, z0: Float, z1: Float) -> Parts {
        var p = Parts()
        for x in xs { p.block(from: [x - 0.06, ceiling - 0.17, z0], to: [x + 0.06, ceiling, z1], P.wood, bevel: 0.01) }
        return p
    }

    // MARK: Dressing rooms

    /// The dressing table along a back wall: a long walnut top, mirrors ringed with glowing bulbs, make-up pots.
    static func dressingTable(width: Float, mirrors: Int) -> Parts {
        var p = Parts()
        let top: Float = 0.76, depth: Float = 0.5
        p.box([width, 0.05, depth], P.wood, at: [0, top - 0.025, depth / 2])
        p.box([width - 0.1, 0.14, 0.03], P.wood, at: [0, top - 0.12, depth - 0.02], bevel: 0.008)
        for s: Float in [-1, 1] {
            p.box([0.05, top - 0.05, depth - 0.06], P.wood, at: [s * (width / 2 - 0.05), (top - 0.05) / 2, depth / 2], bevel: 0.01)
        }
        for m in 0..<mirrors {
            let cx = -width / 2 + width * (Float(m) + 0.5) / Float(mirrors)
            let cy: Float = 1.34, mw: Float = 0.6, mh: Float = 0.72
            p.box([mw + 0.08, mh + 0.08, 0.03], P.wood, at: [cx, cy, 0.015], bevel: 0.01)
            p.box([mw, mh, 0.01], P.trim, at: [cx, cy, 0.034], bevel: 0)
            for k in 0..<4 {
                let t = (Float(k) + 0.5) / 4
                for s: Float in [-1, 1] {
                    p.add(ball(0.028), P.glow, at: [cx + s * (mw / 2 + 0.03), cy - mh / 2 + mh * t, 0.05])
                }
                if k < 3 { p.add(ball(0.028), P.glow, at: [cx - mw / 2 + mw * (Float(k) + 1) / 4, cy + mh / 2 + 0.03, 0.05]) }
            }
            p.post(radius: 0.04, height: 0.06, P.trim, base: [cx - 0.18, top, 0.22], segments: 8)
            p.box([0.12, 0.04, 0.08], P.paper, at: [cx + 0.12, top + 0.02, 0.26], bevel: 0.006, rotation: yaw(10))
        }
        return p
    }

    /// A round dressing stool: walnut legs, a crimson seat.
    static func stool() -> Parts {
        var p = Parts()
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3
            p.rod(from: [0.17 * sin(a), 0, 0.17 * cos(a)], to: [0.1 * sin(a), 0.44, 0.1 * cos(a)], radius: 0.018, P.wood,
                  segments: 6)
        }
        p.post(radius: 0.19, height: 0.07, P.velvet, base: [0, 0.43, 0], segments: 12, bevel: 0.02)
        return p
    }

    /// The stage door, set in an outer wall opening `width` x `height` (centre bottom at the origin, face +Z into
    /// the room): a walnut frame, the leaf ajar about its right jamb, and the STAGE DOOR board above it.
    static func stageDoor(width: Float, height: Float, ajarDegrees: Float = 28) -> Parts {
        var p = Parts()
        let f: Float = 0.08, frameDepth: Float = 0.21
        p.box([f, height + f, frameDepth], P.wood, at: [-width / 2 - f / 2, (height + f) / 2, 0])
        p.box([f, height + f, frameDepth], P.wood, at: [width / 2 + f / 2, (height + f) / 2, 0])
        p.box([width + 2 * f, f, frameDepth], P.wood, at: [0, height + f / 2, 0])
        let hinge = SIMD3<Float>(width / 2 - 0.02, 0, 0.06)
        let turn = yaw(ajarDegrees)
        let along = turn.act(SIMD3<Float>(-1, 0, 0))
        let leafW = width - 0.04
        p.add(MeshMath.box(size: [leafW, height - 0.02, 0.05], bevel: 0.01), P.wood,
              at: hinge + along * (leafW / 2) + [0, height / 2, 0], rotation: turn)
        for (y, hh) in [(height * 0.28, height * 0.34), (height * 0.72, height * 0.34)] {
            p.add(MeshMath.box(size: [leafW * 0.68, hh, 0.012], bevel: 0.004), P.cut,
                  at: hinge + along * (leafW / 2) + [0, y, 0] + turn.act([0, 0, 0.03]), rotation: turn)
        }
        p.add(MeshMath.box(size: [0.035, 0.035, 0.08], bevel: 0.008), P.trim,
              at: hinge + along * (leafW - 0.08) + [0, 1.02, 0] + turn.act([0, 0, 0.05]), rotation: turn)
        // The board: walnut with paper stroke capitals.
        let cap: Float = 0.075, stroke: Float = 0.17
        let words = "STAGE DOOR"
        let boardW = Lettering.width(words, stroke: stroke) * cap + 0.16
        p.box([boardW, 0.16, 0.03], P.wood, at: [0, height + 0.24, 0.12], bevel: 0.01)
        p.add(Lettering.mesh(words, capHeight: cap, depth: 0.01, stroke: stroke), P.paper, at: [0, height + 0.24, 0.14])
        return p
    }

    /// The doorkeeper's high desk by the stage door. Top at `doorkeeperDeskTop`.
    static let doorkeeperDeskTop: Float = 1.0
    static func doorkeeperDesk() -> Parts {
        var p = Parts()
        let top = doorkeeperDeskTop
        p.box([0.56, top - 0.05, 0.42], P.wood, at: [0, (top - 0.05) / 2, -0.02], bevel: 0.012)
        p.box([0.66, 0.05, 0.52], P.wood, at: [0, top - 0.025, 0])
        p.box([0.6, 0.24, 0.05], P.wood, at: [0, top + 0.12, -0.26], bevel: 0.01)
        for k in 0..<4 {
            p.box([0.1, 0.16, 0.012], P.paper, at: [-0.22 + Float(k) * 0.145, top + 0.13, -0.23], bevel: 0)
        }
        p.box([0.4, 0.3, 0.012], P.cut, at: [0, 0.5, 0.195], bevel: 0.004)
        return p
    }
}
