// Scene/Kit/Props/FairweatherCupProps.swift
// Gull Rock Light's props for The Fairweather Cup (docs/specs/DIO-fairweather.md). Owned by DIO-fairweather.
// Built like `PropBuilder` props: origin at the centre of the footprint on its support, +Y up, front +Z; wall
// pieces have the wall face at z 0. A namespace of its own so no two diorama authors share a name.
// Brass is reserved for evidence and the prize (PLAN-3D 3.2 rule 6): nothing here is brass except those.
import Foundation
import simd

enum FairweatherCupProps {
    typealias P = Palette

    static func yaw(_ deg: Float) -> simd_quatf { MeshMath.rotation(yaw: deg) }
    static func pitch(_ deg: Float) -> simd_quatf { MeshMath.rotation(pitch: deg) }
    static func roll(_ deg: Float) -> simd_quatf { MeshMath.rotation(roll: deg) }

    // MARK: Helpers

    /// A small faceted ball (knobs, floats, finials). Kit mesh, never a system sphere.
    static func ball(_ radius: Float) -> Mesh {
        MeshMath.sphere(radius: radius, segments: 6, rings: 4, smooth: false)
    }

    /// An outline in a wall plane, given as (x, y), extruded `depth` towards +Z from `z0`.
    static func panel(_ outline: [SIMD2<Float>], z0: Float, depth: Float, chamfer: Float = 0) -> Mesh {
        MeshMath.extrude(outline: outline, depth: depth, chamfer: chamfer)
            .transformed(by: MeshMath.transform(position: [0, 0, z0 + depth / 2]))
    }

    /// An outline in the floor plane, given as (x, z), extruded from `y0` up to `y1`.
    static func slab(_ outline: [SIMD2<Float>], from y0: Float, to y1: Float) -> Mesh {
        let flat = outline.map { SIMD2<Float>($0.x, -$0.y) }
        return MeshMath.extrude(outline: flat, depth: y1 - y0)
            .transformed(by: MeshMath.transform(position: [0, (y0 + y1) / 2, 0], rotation: pitch(-90)))
    }

    /// A thin upright strip along a floor-plane segment (x, z), from `y0` to `y1`.
    static func strip(_ p: inout Parts, from a: SIMD2<Float>, to b: SIMD2<Float>, thickness: Float, y0: Float,
                      y1: Float, _ material: MaterialSpec) {
        let d = b - a
        let length = simd_length(d)
        guard length > 1e-4 else { return }
        let mid = (a + b) / 2
        p.add(MeshMath.box(size: [length + thickness, y1 - y0, thickness], bevel: 0), material,
              at: [mid.x, (y0 + y1) / 2, mid.y], rotation: simd_quatf(angle: atan2(-d.y, d.x), axis: [0, 1, 0]))
    }

    // MARK: The prize

    /// The Fairweather Cup: a two-handled silver cup on a stepped foot, its lid crowned by a small racing yacht.
    /// The silver is the weathered grey of the theme's trim; the handles, the rim and the yacht are gilt.
    /// Origin at its centre.
    static let cupSize: SIMD3<Float> = [0.34, 0.32, 0.19]
    static func cup() -> Parts {
        var p = Parts()
        let y0 = -cupSize.y / 2
        // Foot, stem, bowl and lid in one silver lathe.
        p.add(MeshMath.lathe(profile: [[0, 0], [0.07, 0], [0.07, 0.014], [0.045, 0.024], [0.02, 0.05], [0.02, 0.07],
                                       [0.05, 0.09], [0.082, 0.13], [0.085, 0.19], [0.07, 0.2], [0.05, 0.225],
                                       [0.018, 0.238], [0.018, 0.25], [0, 0.25]], segments: 12), P.trim, at: [0, y0, 0])
        // Gilt rim, the two handles and the yacht on the lid.
        p.add(MeshMath.torus(radius: 0.086, tube: 0.008, segments: 12, sides: 4), P.brass, at: [0, y0 + 0.192, 0])
        for sx: Float in [-1, 1] {
            p.add(MeshMath.torus(radius: 0.046, tube: 0.009, segments: 10, sides: 4), P.brass,
                  at: [sx * 0.112, y0 + 0.145, 0], rotation: pitch(90))
        }
        let deck = y0 + 0.25
        p.add(panel([[-0.045, 0], [0.04, 0], [0.052, 0.016], [-0.05, 0.016]], z0: -0.011, depth: 0.022), P.brass,
              at: [0, deck, 0])
        p.add(panel([[-0.004, 0.016], [0.034, 0.02], [-0.004, 0.07]], z0: -0.003, depth: 0.006), P.brass, at: [0, deck, 0])
        p.add(panel([[-0.012, 0.02], [-0.04, 0.022], [-0.012, 0.058]], z0: -0.003, depth: 0.006), P.brass, at: [0, deck, 0])
        return p
    }

    // MARK: Lamps

    /// A storm lantern hanging from an iron hook on a back wall (face at z 0; the origin is the middle of the
    /// hook's backplate): the lamp a keeper carries, and the room lamp of every room that starts dark.
    static func handLantern() -> PropBuilder.Lamp {
        var p = Parts()
        let out: Float = 0.17, hook: Float = 0.1
        // Backplate, bracket and hook.
        p.box([0.09, 0.2, 0.025], P.floor, at: [0, 0.02, 0.0125], bevel: 0.006)
        p.rod(from: [0, 0.08, 0.02], to: [0, hook, out], radius: 0.013, P.floor, segments: 6)
        p.rod(from: [0, -0.05, 0.02], to: [0, hook - 0.01, out - 0.03], radius: 0.01, P.floor, segments: 5)
        // Bail, cap, cage and font; the flame is the lamp's globe.
        let y = hook - 0.215
        p.add(MeshMath.torus(radius: 0.05, tube: 0.007, segments: 10, sides: 4), P.trim, at: [0, y + 0.165, out],
              rotation: pitch(90))
        p.add(MeshMath.lathe(profile: [[0, 0.03], [0.022, 0.03], [0.03, 0.012], [0.066, 0], [0.07, -0.012], [0, -0.012]],
                             segments: 10), P.floor, at: [0, y + 0.1, out])
        for k in 0..<4 {
            let a = Float(k) * .pi / 2 + .pi / 4
            let d = SIMD3<Float>(0.066 * sin(a), 0, 0.066 * cos(a))
            p.rod(from: [0, y - 0.08, out] + d, to: [0, y + 0.09, out] + d, radius: 0.005, P.floor, segments: 4)
        }
        p.add(MeshMath.lathe(profile: [[0, 0], [0.07, 0], [0.075, 0.02], [0.06, 0.05], [0.03, 0.06], [0, 0.06]],
                             segments: 10), P.floor, at: [0, y - 0.14, out])
        return PropBuilder.Lamp(parts: p, globeCentre: [0, y, out], globeRadius: 0.058)
    }

    /// A keeper's own lantern set down on the floor with its shutter nearly closed: a slit of light at his feet.
    static func shutteredLantern() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.075, 0], [0.08, 0.02], [0.075, 0.04], [0, 0.04]], segments: 10), P.floor)
        p.post(radius: 0.062, height: 0.16, P.floor, base: [0, 0.04, 0], segments: 10, bevel: 0.004)
        p.add(MeshMath.lathe(profile: [[0, 0.05], [0.02, 0.05], [0.03, 0.03], [0.07, 0], [0, 0]], segments: 10), P.floor,
              at: [0, 0.2, 0])
        p.add(MeshMath.torus(radius: 0.055, tube: 0.006, segments: 10, sides: 4), P.trim, at: [0, 0.29, 0],
              rotation: pitch(90))
        p.box([0.022, 0.1, 0.012], P.glow, at: [0, 0.12, 0.06], bevel: 0)
        return p
    }

    // MARK: Shared fittings

    /// A steep keeper's ladder: two stringers from `a` (the foot) to `b` (the head) and flat treads.
    static func ladder(from a: SIMD3<Float>, to b: SIMD3<Float>, width: Float = 0.46) -> Parts {
        var p = Parts()
        let across = SIMD3<Float>(width / 2, 0, 0)
        for s: Float in [-1, 1] { p.rod(from: a + s * across, to: b + s * across, radius: 0.028, P.wood, segments: 6) }
        let n = max(2, Int(simd_distance(a, b) / 0.3))
        for k in 1..<n {
            let c = a + (b - a) * (Float(k) / Float(n))
            p.box([width, 0.03, 0.12], P.wood, at: c, bevel: 0)
        }
        return p
    }

    /// A sash window's frame and glazing bars for an opening `width` x `height` (centre at the origin) in a
    /// wall facing +Z, in weathered grey paint.
    static func sashWindow(width: Float, height: Float) -> Parts {
        var p = Parts()
        let f: Float = 0.06
        p.box([width + 2 * f, f, 0.2], P.trim, at: [0, height / 2 + f / 2, 0], bevel: 0.01)
        p.box([width + 2 * f + 0.1, f, 0.26], P.trim, at: [0, -height / 2 - f / 2, 0.02], bevel: 0.01)
        for sx: Float in [-1, 1] { p.box([f, height, 0.2], P.trim, at: [sx * (width / 2 + f / 2), 0, 0], bevel: 0.01) }
        p.box([0.028, height, 0.05], P.trim, at: .zero, bevel: 0)
        p.box([width, 0.028, 0.05], P.trim, at: .zero, bevel: 0)
        return p
    }

    /// A plank door standing ajar in a doorway of a wall facing +Z: hinged on its left edge at the origin (the
    /// doorway's left jamb on the floor), swung `ajar` degrees into the room.
    static func plankDoor(width: Float, height: Float, ajar: Float) -> Parts {
        var p = Parts()
        let rot = yaw(-ajar)
        func put(_ size: SIMD3<Float>, _ m: MaterialSpec, _ at: SIMD3<Float>) {
            p.add(MeshMath.box(size: size, bevel: 0), m, at: rot.act(at), rotation: rot)
        }
        put([width, height, 0.045], P.wood, [width / 2, height / 2, 0])
        for y in [height * 0.2, height * 0.8] { put([width - 0.06, 0.09, 0.02], P.wood, [width / 2, y, 0.03]) }
        put([0.03, 0.12, 0.03], P.trim, [width - 0.1, height * 0.48, 0.04])
        return p
    }

    /// A coil of rope lying on the floor.
    static func ropeCoil(radius: Float = 0.2) -> Parts {
        var p = Parts()
        for k in 0..<3 {
            p.add(MeshMath.torus(radius: radius - Float(k) * 0.025, tube: 0.026, segments: 12, sides: 5), P.trim,
                  at: [0, 0.026 + Float(k) * 0.045, 0])
        }
        return p
    }

    // MARK: Lantern room

    /// Lattice glazing bars for a lantern pane `width` x `height` (centre at the origin) in a wall facing +Z:
    /// a frame, uprights and the diagonal astragals of a lighthouse lantern.
    static func lanternGlazing(width: Float, height: Float, bays: Int) -> Parts {
        var p = Parts()
        let f: Float = 0.05
        p.box([width + 2 * f, f, 0.18], P.trim, at: [0, height / 2 + f / 2, 0], bevel: 0.008)
        p.box([width + 2 * f, f, 0.18], P.trim, at: [0, -height / 2 - f / 2, 0], bevel: 0.008)
        for sx: Float in [-1, 1] { p.box([f, height, 0.18], P.trim, at: [sx * (width / 2 + f / 2), 0, 0], bevel: 0.008) }
        let bay = width / Float(bays)
        for k in 0..<bays {
            let x0 = -width / 2 + bay * Float(k), x1 = x0 + bay
            if k > 0 { p.box([0.03, height, 0.06], P.trim, at: [x0, 0, 0], bevel: 0) }
            for (a, b) in [(SIMD3<Float>(x0, -height / 2, 0), SIMD3<Float>(x1, height / 2, 0)),
                           (SIMD3<Float>(x0, height / 2, 0), SIMD3<Float>(x1, -height / 2, 0))] {
                p.rod(from: a, to: b, radius: 0.012, P.trim, segments: 4)
            }
        }
        return p
    }

    /// The lens pedestal: a cast-iron column on a spreading foot with a turntable at `lensTable`, where the
    /// optic turns (the optic itself belongs to the envelope, so the stage can turn it).
    static let lensTable: Float = 1.05
    static func lensPedestal() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.42, 0], [0.42, 0.05], [0.3, 0.1], [0.17, 0.2], [0.15, 0.86],
                                       [0.2, 0.92], [0.46, 0.96], [0.46, lensTable], [0, lensTable]], segments: 14),
              P.floor)
        p.add(MeshMath.torus(radius: 0.44, tube: 0.022, segments: 14, sides: 4), P.trim, at: [0, lensTable - 0.03, 0])
        // The clockwork's winding handle.
        p.rod(from: [0.15, 0.6, 0.05], to: [0.3, 0.6, 0.12], radius: 0.012, P.trim, segments: 5)
        p.rod(from: [0.3, 0.6, 0.12], to: [0.3, 0.7, 0.12], radius: 0.012, P.trim, segments: 5)
        return p
    }

    /// The standby burner: a pressure tank on three feet with its pump and gauge, and the feed pipe that
    /// climbs the pedestal (the prop stands `reach` in front and to the right of the pedestal's axis).
    static func standbyBurner(reach: SIMD3<Float>) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0.06], [0.15, 0.06], [0.17, 0.1], [0.17, 0.42], [0.13, 0.5], [0.04, 0.52],
                                       [0, 0.52]], segments: 12), P.trim)
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3
            p.rod(from: [0.12 * sin(a), 0.08, 0.12 * cos(a)], to: [0.16 * sin(a), 0, 0.16 * cos(a)], radius: 0.014,
                  P.floor, segments: 5)
        }
        p.add(MeshMath.torus(radius: 0.172, tube: 0.012, segments: 12, sides: 4), P.floor, at: [0, 0.26, 0])
        // Pump, gauge and filler cap.
        p.post(radius: 0.02, height: 0.22, P.floor, base: [0.08, 0.5, 0], segments: 6)
        p.box([0.09, 0.02, 0.02], P.wood, at: [0.08, 0.73, 0], bevel: 0)
        p.add(MeshMath.cylinder(height: 0.02, radius: 0.045, segments: 10), P.paper, at: [-0.07, 0.56, 0.06],
              rotation: pitch(70))
        // The feed pipe, back to the pedestal and up to the burner.
        let foot = -reach + SIMD3<Float>(0.14, 0, 0.1)
        p.rod(from: [0, 0.52, -0.02], to: [0, 0.62, -0.06], radius: 0.012, P.floor, segments: 5)
        p.rod(from: [0, 0.62, -0.06], to: foot + [0, 0.62, 0], radius: 0.012, P.floor, segments: 5)
        p.rod(from: foot + [0, 0.62, 0], to: foot + [0, lensTable - 0.08, 0], radius: 0.012, P.floor, segments: 5)
        return p
    }

    /// A kerb round a hatch `size` (x, z) in the floor, with the head of the ladder that comes up through it.
    static func hatchKerb(size: SIMD2<Float>) -> Parts {
        var p = Parts()
        let w = size.x / 2, d = size.y / 2, t: Float = 0.05
        for sz: Float in [-1, 1] { p.box([size.x + 2 * t, 0.09, t], P.trim, at: [0, 0.045, sz * (d + t / 2)], bevel: 0.01) }
        for sx: Float in [-1, 1] { p.box([t, 0.09, size.y], P.trim, at: [sx * (w + t / 2), 0.045, 0], bevel: 0.01) }
        // A guard rail on the two sides away from the ladder.
        let posts: [SIMD3<Float>] = [[-w - t / 2, 0.09, d + t / 2], [-w - t / 2, 0.09, -d - t / 2],
                                     [w + t / 2, 0.09, -d - t / 2]]
        for q in posts { p.post(radius: 0.016, height: 0.78, P.trim, base: q, segments: 5) }
        for i in 0..<(posts.count - 1) {
            p.rod(from: posts[i] + [0, 0.78, 0], to: posts[i + 1] + [0, 0.78, 0], radius: 0.016, P.trim, segments: 5)
        }
        return p
    }

    /// The heaving line (evidence, a decoy): a coil of grey line with its weighted end, a knot round a gilt
    /// thimble, lying on top.
    static func heavingLine() -> Parts {
        var p = Parts()
        for k in 0..<3 {
            p.add(MeshMath.torus(radius: 0.15 - Float(k) * 0.02, tube: 0.02, segments: 12, sides: 5), P.trim,
                  at: [0, 0.02 + Float(k) * 0.036, 0])
        }
        p.rod(from: [0.11, 0.11, 0.02], to: [0.25, 0.012, 0.1], radius: 0.012, P.trim, segments: 5)
        p.add(ball(0.045), P.brass, at: [0.0, 0.15, 0.0])
        p.add(MeshMath.torus(radius: 0.03, tube: 0.008, segments: 8, sides: 4), P.brass, at: [0.27, 0.012, 0.11])
        return p
    }

    // MARK: Watch room

    /// The watch room table: a square deal table on four legs. Top at `watchTableTop`.
    static let watchTableTop: Float = 0.78
    static func watchTable(width: Float = 0.9, depth: Float = 0.7) -> Parts {
        var p = Parts()
        p.box([width, 0.05, depth], P.wood, at: [0, watchTableTop - 0.025, 0])
        p.box([width - 0.12, 0.09, depth - 0.12], P.wood, at: [0, watchTableTop - 0.095, 0], bevel: 0.01)
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.06, watchTableTop - 0.05, 0.06], P.wood,
                  at: [sx * (width / 2 - 0.07), (watchTableTop - 0.05) / 2, sz * (depth / 2 - 0.07)], bevel: 0.012)
        } }
        return p
    }

    /// The oak travelling case (evidence, and the prize's home): open, its lid standing back on its stay, lined
    /// with green baize and empty; gilt corners, clasps and handle. The cup stands on the baize at `caseFloor`.
    static let caseSize: SIMD3<Float> = [0.48, 0.2, 0.32]
    static let caseFloor: Float = 0.05
    static func travellingCase() -> Parts {
        var p = Parts()
        let s = caseSize, t: Float = 0.03
        p.box([s.x, t, s.z], P.wood, at: [0, t / 2, 0], bevel: 0.006)
        for sz: Float in [-1, 1] { p.box([s.x, s.y, t], P.wood, at: [0, s.y / 2, sz * (s.z / 2 - t / 2)], bevel: 0.006) }
        for sx: Float in [-1, 1] { p.box([t, s.y, s.z], P.wood, at: [sx * (s.x / 2 - t / 2), s.y / 2, 0], bevel: 0.006) }
        // The baize: the floor of the case, with the ring the cup's foot has pressed into it.
        p.box([s.x - 2 * t, caseFloor - t, s.z - 2 * t], P.wall, at: [0, (caseFloor + t) / 2, 0], bevel: 0)
        p.add(MeshMath.torus(radius: 0.075, tube: 0.008, segments: 12, sides: 4), P.wood, at: [0, caseFloor, 0])
        // The lid, standing open a little past upright.
        let hinge = SIMD3<Float>(0, s.y, -s.z / 2)
        let lean = pitch(-12)
        p.box([s.x, s.z, 0.05], P.wood, at: hinge + lean.act([0, s.z / 2, -0.025]), bevel: 0.006, rotation: lean)
        p.box([s.x - 2 * t, s.z - 2 * t, 0.012], P.wall, at: hinge + lean.act([0, s.z / 2, 0.006]), bevel: 0,
              rotation: lean)
        // Gilt: corner caps, two clasps on the front and the handle on the lid's edge.
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                p.box([0.05, 0.05, 0.05], P.brass, at: [sx * (s.x / 2 - 0.02), s.y - 0.02, sz * (s.z / 2 - 0.02)],
                      bevel: 0.01)
            }
            p.box([0.05, 0.07, 0.014], P.brass, at: [sx * 0.13, s.y - 0.05, s.z / 2 + 0.006], bevel: 0.004)
            p.box([0.05, 0.05, 0.05], P.brass, at: hinge + lean.act([sx * (s.x / 2 - 0.02), s.z - 0.02, -0.025]),
                  bevel: 0.01, rotation: lean)
        }
        p.box([0.14, 0.03, 0.03], P.brass, at: hinge + lean.act([0, s.z + 0.012, -0.025]), bevel: 0.008, rotation: lean)
        return p
    }

    /// The keeper's desk against a back wall at z 0: a writing top at `keepersDeskTop` on two plank ends, with
    /// a rack of pigeonholes and rolled charts at the back.
    static let keepersDeskTop: Float = 0.8
    static func keepersDesk(width: Float = 1.3, depth: Float = 0.6) -> Parts {
        var p = Parts()
        p.box([width, 0.05, depth], P.wood, at: [0, keepersDeskTop - 0.025, depth / 2])
        for sx: Float in [-1, 1] {
            p.box([0.05, keepersDeskTop - 0.05, depth - 0.06], P.wood,
                  at: [sx * (width / 2 - 0.06), (keepersDeskTop - 0.05) / 2, depth / 2], bevel: 0.01)
        }
        p.box([width - 0.14, 0.3, 0.03], P.wood, at: [0, 0.4, 0.06], bevel: 0)
        // Pigeonholes along the wall.
        let rack: Float = 0.3
        p.box([width, 0.03, 0.2], P.wood, at: [0, keepersDeskTop + rack, 0.1], bevel: 0)
        let cells = 5
        for k in 0...cells {
            let x = -width / 2 + 0.015 + (width - 0.03) * Float(k) / Float(cells)
            p.box([0.03, rack, 0.2], P.wood, at: [x, keepersDeskTop + rack / 2, 0.1], bevel: 0)
        }
        for k in [0, 2, 3] {
            let x = -width / 2 + (width - 0.03) * (Float(k) + 0.5) / Float(cells)
            p.add(MeshMath.cylinder(height: 0.24, radius: 0.04, segments: 6), P.paper, at: [x, keepersDeskTop + 0.06, 0.13],
                  rotation: pitch(90))
        }
        return p
    }

    /// A three-legged stool.
    static func stool(height: Float = 0.46) -> Parts {
        var p = Parts()
        p.post(radius: 0.17, height: 0.04, P.wood, base: [0, height - 0.04, 0], segments: 10, bevel: 0.008)
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3 + 0.3
            p.rod(from: [0.07 * sin(a), height - 0.04, 0.07 * cos(a)], to: [0.16 * sin(a), 0, 0.16 * cos(a)], radius: 0.02,
                  P.wood, segments: 5)
        }
        return p
    }

    /// An aneroid barometer on a back wall at z 0: a paper dial in a grey ring on an oak board, the needle low.
    static func barometer() -> Parts {
        var p = Parts()
        p.add(panel([[-0.12, -0.36], [0.12, -0.36], [0.16, 0], [0.12, 0.3], [0, 0.4], [-0.12, 0.3], [-0.16, 0]],
                    z0: 0, depth: 0.03, chamfer: 0.008), P.wood)
        p.add(MeshMath.cylinder(height: 0.02, radius: 0.12, segments: 14), P.paper, at: [0, 0, 0.04], rotation: pitch(90))
        p.add(MeshMath.torus(radius: 0.125, tube: 0.016, segments: 14, sides: 4), P.trim, at: [0, 0, 0.045],
              rotation: pitch(90))
        p.box([0.012, 0.1, 0.008], P.floor, at: [-0.035, -0.035, 0.056], bevel: 0, rotation: roll(-135))
        p.box([0.05, 0.14, 0.012], P.paper, at: [0, -0.24, 0.036], bevel: 0)
        return p
    }

    /// A long glass on a tripod, pointed out to sea through the watch room window.
    static func telescope() -> Parts {
        var p = Parts()
        let head = SIMD3<Float>(0, 1.12, 0)
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3 + 0.5
            p.rod(from: head, to: [0.36 * sin(a), 0, 0.36 * cos(a)], radius: 0.018, P.wood, segments: 5)
        }
        let axis = simd_normalize(SIMD3<Float>(0.86, 0.12, -0.5))
        p.rod(from: head + [0, 0.04, 0] - axis * 0.34, to: head + [0, 0.04, 0] + axis * 0.2, radius: 0.034, P.trim, segments: 8)
        p.rod(from: head + [0, 0.04, 0] + axis * 0.2, to: head + [0, 0.04, 0] + axis * 0.5, radius: 0.046, P.trim, segments: 8)
        p.rod(from: head + [0, 0.04, 0] - axis * 0.42, to: head + [0, 0.04, 0] - axis * 0.34, radius: 0.024, P.floor,
              segments: 6)
        return p
    }

    // MARK: Quarters

    /// The keepers' bunks: two tiers end-on to the room, heads to the wall behind (the prop's -Z), feet to the
    /// front. The lower berth is slept in; the upper is Tolley's, its blanket folded square on a bare mattress.
    static let bunkSize: SIMD3<Float> = [0.78, 1.72, 1.9]
    static let bunkTiers: [Float] = [0.42, 1.22]
    static func bunks() -> Parts {
        var p = Parts()
        let s = bunkSize, hx = s.x / 2, hz = s.z / 2
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.07, s.y, 0.07], P.wood, at: [sx * (hx - 0.035), s.y / 2, sz * (hz - 0.035)], bevel: 0.012)
        } }
        for (i, top) in bunkTiers.enumerated() {
            p.box([s.x, 0.05, s.z], P.wood, at: [0, top - 0.105, 0], bevel: 0)
            p.box([s.x - 0.02, 0.2, 0.03], P.wood, at: [0, top, hz - 0.015], bevel: 0)
            for sx: Float in [-1, 1] { p.box([0.03, 0.2, s.z - 0.14], P.wood, at: [sx * (hx - 0.015), top, 0], bevel: 0) }
            p.box([s.x - 0.1, 0.09, s.z - 0.1], P.paper, at: [0, top - 0.035, 0], bevel: 0.02)
            p.box([s.x - 0.26, 0.07, 0.3], P.paper, at: [0, top + 0.04, -hz + 0.24], bevel: 0.025)
            if i == 0 {
                // Slept in: the blanket pulled up, a fold turned back.
                p.box([s.x - 0.08, 0.05, s.z * 0.62], P.velvet, at: [0, top + 0.03, hz - 0.06 - s.z * 0.31], bevel: 0.015)
                p.box([s.x - 0.08, 0.035, 0.2], P.paper, at: [0, top + 0.06, hz - 0.06 - s.z * 0.62], bevel: 0.012)
            } else {
                // Not slept in: the blanket folded square at the foot.
                p.box([0.42, 0.13, 0.42], P.velvet, at: [0, top + 0.075, hz - 0.3], bevel: 0.025)
                p.box([0.42, 0.012, 0.06], P.paper, at: [0, top + 0.146, hz - 0.3], bevel: 0)
            }
        }
        // The rung up to the top berth.
        for y: Float in [0.4, 0.8] { p.box([0.3, 0.035, 0.04], P.wood, at: [hx - 0.2, y, hz + 0.01], bevel: 0) }
        return p
    }

    /// The Commodore's cot along a back wall at z 0: an iron-grey frame, a mattress, a blanket turned down. The
    /// blanket's flat top is at `cotTop`.
    static let cotTop: Float = 0.5
    static func cot(length: Float = 1.75, depth: Float = 0.72) -> Parts {
        var p = Parts()
        let hx = length / 2
        for sx: Float in [-1, 1] {
            p.box([0.05, sx < 0 ? 0.95 : 0.7, depth], P.trim, at: [sx * (hx - 0.025), (sx < 0 ? 0.95 : 0.7) / 2, depth / 2],
                  bevel: 0.012)
        }
        p.box([length - 0.08, 0.06, depth - 0.04], P.trim, at: [0, 0.3, depth / 2], bevel: 0)
        p.box([length - 0.1, 0.12, depth - 0.06], P.paper, at: [0, 0.39, depth / 2], bevel: 0.02)
        p.box([length * 0.66, 0.05, depth - 0.04], P.velvet, at: [hx - 0.06 - length * 0.33, cotTop - 0.025, depth / 2],
              bevel: 0.012)
        p.box([0.4, 0.09, depth - 0.2], P.paper, at: [-hx + 0.3, 0.49, depth / 2], bevel: 0.03)
        return p
    }

    /// The keepers' own oilskins, dry on their pegs, against a back wall at z 0: a peg rail at `rail`, two
    /// coats and a sou'wester.
    static func dryOilskins(rail: Float = 1.95) -> Parts {
        var p = Parts()
        p.box([1.0, 0.08, 0.03], P.wood, at: [0, rail, 0.015], bevel: 0.01)
        for (x, len): (Float, Float) in [(-0.28, 0.98), (0.26, 0.9)] {
            p.rod(from: [x, rail, 0.03], to: [x, rail + 0.03, 0.13], radius: 0.014, P.wood, segments: 5)
            p.add(panel([[-0.2, -len], [0.2, -len], [0.19, -0.14], [0.1, 0], [-0.1, 0], [-0.19, -0.14]], z0: 0.04,
                        depth: 0.11, chamfer: 0.02), P.velvet, at: [x, rail, 0])
            for sx: Float in [-1, 1] {
                p.box([0.09, 0.56, 0.1], P.velvet, at: [x + sx * 0.235, rail - 0.4, 0.09], bevel: 0.02, rotation: roll(sx * 5))
            }
            p.box([0.03, len - 0.2, 0.008], P.floor, at: [x, rail - 0.1 - (len - 0.2) / 2, 0.152], bevel: 0)
        }
        p.rod(from: [0, rail, 0.03], to: [0, rail + 0.03, 0.13], radius: 0.014, P.wood, segments: 5)
        p.add(MeshMath.lathe(profile: [[0, 0.1], [0.06, 0.09], [0.1, 0.03], [0.18, 0], [0.19, -0.012], [0, -0.012]],
                             segments: 10), P.floor, at: [0, rail - 0.11, 0.13], rotation: pitch(64))
        return p
    }

    /// A cabin trunk with grey straps. Its lid's top is at `trunkTop`.
    static let trunkTop: Float = 0.44
    static let trunkSize: SIMD2<Float> = [0.78, 0.48]
    static func cabinTrunk() -> Parts {
        var p = Parts()
        let w = trunkSize.x, d = trunkSize.y
        p.box([w, trunkTop - 0.07, d], P.wood, at: [0, (trunkTop - 0.07) / 2, 0])
        p.box([w + 0.02, 0.07, d + 0.02], P.wood, at: [0, trunkTop - 0.035, 0], bevel: 0.015)
        for sx: Float in [-1, 1] {
            p.box([0.05, trunkTop - 0.07, 0.012], P.trim, at: [sx * w * 0.28, (trunkTop - 0.07) / 2, d / 2 + 0.006], bevel: 0)
            p.box([0.05, 0.07, 0.012], P.trim, at: [sx * w * 0.28, trunkTop - 0.035, d / 2 + 0.016], bevel: 0)
        }
        p.box([0.14, 0.09, 0.008], P.paper, at: [0, 0.2, d / 2 + 0.004], bevel: 0)
        return p
    }

    /// A valise standing on the floor, a paper label tied to its handle.
    static func valise() -> Parts {
        var p = Parts()
        p.box([0.52, 0.34, 0.2], P.wood, at: [0, 0.17, 0], bevel: 0.04)
        p.add(MeshMath.torus(radius: 0.07, tube: 0.013, segments: 10, sides: 4), P.floor, at: [0, 0.36, 0],
              rotation: pitch(90))
        for sx: Float in [-1, 1] { p.box([0.04, 0.05, 0.012], P.trim, at: [sx * 0.15, 0.27, 0.102], bevel: 0) }
        p.box([0.07, 0.11, 0.008], P.paper, at: [0.12, 0.3, 0.112], bevel: 0, rotation: roll(-14))
        return p
    }

    /// A round hat box with a grey cord.
    static func hatBox() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.2, 0], [0.2, 0.2], [0.21, 0.2], [0.21, 0.27], [0, 0.27]], segments: 12),
              P.paper)
        p.add(MeshMath.torus(radius: 0.212, tube: 0.008, segments: 12, sides: 4), P.trim, at: [0, 0.235, 0])
        return p
    }

    /// The Commission instrument case (the fixed part of a container): a shallow black tray lined with serge,
    /// its meter and test leads in their beds. The lid (`instrumentCaseLid`) is the deep half and lifts about the
    /// back edge at `instrumentCasePivot`; what lies on the lining at `instrumentCaseFloor` shows once it is up.
    static let instrumentCaseSize: SIMD3<Float> = [0.56, 0.22, 0.36]
    static let instrumentTray: Float = 0.06
    static let instrumentCaseFloor: Float = 0.036
    static let instrumentCasePivot = SIMD3<Float>(0, instrumentTray, -instrumentCaseSize.z / 2)
    static func instrumentCase() -> Parts {
        var p = Parts()
        let s = instrumentCaseSize, t: Float = 0.02
        p.box([s.x, t, s.z], P.floor, at: [0, t / 2, 0], bevel: 0)
        for sz: Float in [-1, 1] { p.box([s.x, instrumentTray, t], P.floor, at: [0, instrumentTray / 2, sz * (s.z / 2 - t / 2)], bevel: 0) }
        for sx: Float in [-1, 1] { p.box([t, instrumentTray, s.z], P.floor, at: [sx * (s.x / 2 - t / 2), instrumentTray / 2, 0], bevel: 0) }
        p.box([s.x - 2 * t, instrumentCaseFloor - t, s.z - 2 * t], P.velvet, at: [0, (instrumentCaseFloor + t) / 2, 0], bevel: 0)
        // The meter in its bed, and a coil of test lead.
        p.box([0.15, 0.05, 0.15], P.trim, at: [-0.16, instrumentCaseFloor + 0.025, -0.05], bevel: 0.012)
        p.add(MeshMath.cylinder(height: 0.012, radius: 0.052, segments: 10), P.paper, at: [-0.16, instrumentCaseFloor + 0.056, -0.05])
        p.add(MeshMath.torus(radius: 0.045, tube: 0.012, segments: 10, sides: 4), P.trim,
              at: [-0.17, instrumentCaseFloor + 0.012, 0.1])
        return p
    }

    /// The instrument case's lid, in the case's space, closed: the deep half, with a name plate on its front and
    /// the handle on top. One material, so the lid is one draw.
    static func instrumentCaseLid() -> Parts {
        var p = Parts()
        let s = instrumentCaseSize, t: Float = 0.02, y0 = instrumentTray, y1 = s.y
        p.box([s.x, t, s.z], P.floor, at: [0, y1 - t / 2, 0], bevel: 0)
        for sz: Float in [-1, 1] { p.box([s.x, y1 - y0, t], P.floor, at: [0, (y0 + y1) / 2, sz * (s.z / 2 - t / 2)], bevel: 0) }
        for sx: Float in [-1, 1] { p.box([t, y1 - y0, s.z], P.floor, at: [sx * (s.x / 2 - t / 2), (y0 + y1) / 2, 0], bevel: 0) }
        // A raised name plate and the handle, in the same black.
        p.box([0.2, 0.08, 0.012], P.floor, at: [0, (y0 + y1) / 2 + 0.01, s.z / 2 + 0.006], bevel: 0)
        for sx: Float in [-1, 1] { p.box([0.02, 0.03, 0.03], P.floor, at: [sx * 0.07, y1 + 0.015, 0], bevel: 0) }
        p.box([0.16, 0.02, 0.03], P.floor, at: [0, y1 + 0.04, 0], bevel: 0)
        return p
    }

    /// The fuse link (evidence): a porcelain carrier with gilt contact blades and the link wire across its back.
    static func fuseLink() -> Parts {
        var p = Parts()
        p.box([0.15, 0.04, 0.06], P.paper, at: [0, 0.02, 0], bevel: 0.01)
        p.box([0.07, 0.03, 0.034], P.paper, at: [0, 0.055, 0], bevel: 0.01)
        for sx: Float in [-1, 1] {
            p.box([0.05, 0.012, 0.05], P.brass, at: [sx * 0.095, 0.012, 0], bevel: 0)
            p.box([0.03, 0.03, 0.05], P.brass, at: [sx * 0.066, 0.045, 0], bevel: 0.006)
        }
        p.rod(from: [-0.066, 0.06, -0.02], to: [0.066, 0.06, -0.02], radius: 0.006, P.brass, segments: 5)
        return p
    }

    // MARK: Lamp store

    /// The switchboard on a back wall at z 0 (origin at the middle of its bottom edge): a marble panel in an oak
    /// cupboard, its door standing open to the left; a meter, the main switch, a row of fuse carriers with one
    /// carrier gone, and the conduit up to the lamp. The cut-out (evidence) sits on the ledge at `switchboardLedge`.
    static let switchboardSize: SIMD3<Float> = [0.86, 1.0, 0.2]
    static let switchboardLedge: Float = 0.04
    static func switchboard() -> Parts {
        var p = Parts()
        let s = switchboardSize, t: Float = 0.04
        p.box([s.x, s.y, 0.02], P.paper, at: [0, s.y / 2, 0.02], bevel: 0)
        p.box([s.x, t, s.z], P.wood, at: [0, t / 2, s.z / 2], bevel: 0.008)
        p.box([s.x, t, s.z], P.wood, at: [0, s.y - t / 2, s.z / 2], bevel: 0.008)
        for sx: Float in [-1, 1] { p.box([t, s.y, s.z], P.wood, at: [sx * (s.x / 2 - t / 2), s.y / 2, s.z / 2], bevel: 0.008) }
        // The door, swung wide on the left.
        let swing = yaw(-118)
        let hinge = SIMD3<Float>(-s.x / 2, s.y / 2, s.z)
        p.add(MeshMath.box(size: [s.x, s.y, 0.03], bevel: 0.008), P.wood, at: hinge + swing.act([s.x / 2, 0, 0]),
              rotation: swing)
        p.add(MeshMath.box(size: [s.x - 0.16, s.y - 0.16, 0.012], bevel: 0), P.trim,
              at: hinge + swing.act([s.x / 2, 0, -0.02]), rotation: swing)
        // On the panel: the meter, the main switch, six fuse carriers (the lamp's is gone) and the labels.
        p.add(MeshMath.cylinder(height: 0.03, radius: 0.1, segments: 12), P.trim, at: [-0.2, 0.76, 0.045], rotation: pitch(90))
        p.add(MeshMath.cylinder(height: 0.012, radius: 0.08, segments: 12), P.wood, at: [-0.2, 0.76, 0.062], rotation: pitch(90))
        p.box([0.1, 0.2, 0.04], P.floor, at: [0.2, 0.74, 0.05], bevel: 0.01)
        p.rod(from: [0.2, 0.7, 0.07], to: [0.2, 0.86, 0.15], radius: 0.012, P.trim, segments: 5)
        for k in 0..<6 {
            let x = -0.3 + Float(k) * 0.12
            if k == 4 {
                p.box([0.07, 0.11, 0.008], P.floor, at: [x, 0.44, 0.034], bevel: 0)
            } else {
                p.box([0.07, 0.11, 0.045], P.trim, at: [x, 0.44, 0.052], bevel: 0.01)
            }
            p.box([0.07, 0.03, 0.006], P.wood, at: [x, 0.34, 0.033], bevel: 0)
        }
        // Conduit to the ceiling.
        for x: Float in [-0.08, 0.06] { p.rod(from: [x, s.y, 0.06], to: [x, s.y + 0.75, 0.06], radius: 0.02, P.floor, segments: 6) }
        return p
    }

    /// The switchboard cut-out (evidence): a porcelain base with its gilt knife blade thrown open and the two
    /// jaws it should sit in.
    static func cutOut() -> Parts {
        var p = Parts()
        p.box([0.26, 0.03, 0.11], P.paper, at: [0, 0.015, 0], bevel: 0.008)
        for sx: Float in [-1, 1] {
            p.box([0.035, 0.06, 0.05], P.brass, at: [sx * 0.095, 0.06, 0], bevel: 0.008)
        }
        let lift = roll(38)
        p.box([0.2, 0.016, 0.03], P.brass, at: SIMD3<Float>(-0.095, 0.075, 0) + lift.act([0.1, 0, 0]), bevel: 0, rotation: lift)
        p.add(ball(0.024), P.paper, at: SIMD3<Float>(-0.095, 0.075, 0) + lift.act([0.21, 0, 0]))
        return p
    }

    /// The lamp store's counter: a standing desk with a sloped back rail and a shelf. Top at `storeCounterTop`.
    static let storeCounterTop: Float = 0.92
    static func storeCounter(width: Float = 0.85, depth: Float = 0.5) -> Parts {
        var p = Parts()
        p.box([width, 0.05, depth], P.wood, at: [0, storeCounterTop - 0.025, 0])
        for sx: Float in [-1, 1] {
            p.box([0.05, storeCounterTop - 0.05, depth - 0.06], P.wood, at: [sx * (width / 2 - 0.05), (storeCounterTop - 0.05) / 2, 0],
                  bevel: 0.01)
        }
        p.box([width - 0.1, 0.03, depth - 0.1], P.wood, at: [0, 0.3, 0], bevel: 0)
        p.box([width - 0.1, storeCounterTop - 0.1, 0.03], P.wood, at: [0, (storeCounterTop - 0.1) / 2 + 0.03, -depth / 2 + 0.04],
              bevel: 0)
        // Boxed mantles on the shelf.
        for k in 0..<3 { p.box([0.16, 0.14, 0.16], P.paper, at: [-0.22 + Float(k) * 0.2, 0.385, 0.02], bevel: 0.012) }
        return p
    }

    /// Store shelves against a back wall at z 0: boxed mantles, lamp glasses and oil cans.
    static func storeShelves(width: Float, height: Float) -> Parts {
        var p = Parts()
        let d: Float = 0.3
        for sx: Float in [-1, 1] { p.box([0.04, height, d], P.wood, at: [sx * (width / 2 - 0.02), height / 2, d / 2], bevel: 0) }
        var rng = SeededRandom(seed: 911)
        let shelves = 4
        for s in 0..<shelves {
            let y = 0.12 + (height - 0.16) * Float(s) / Float(shelves - 1)
            p.box([width, 0.035, d], P.wood, at: [0, y, d / 2], bevel: 0)
            guard s < shelves - 1 else { continue }
            var x = -width / 2 + 0.1
            while x < width / 2 - 0.12 {
                let pick = rng.next()
                if pick < 0.5 {
                    let w = 0.11 + rng.next() * 0.06, h = 0.12 + rng.next() * 0.1
                    p.box([w, h, 0.18], pick < 0.25 ? P.paper : P.cut, at: [x + w / 2, y + 0.0175 + h / 2, d / 2], bevel: 0)
                    x += w + 0.025
                } else if pick < 0.8 {
                    p.add(MeshMath.lathe(profile: [[0, 0], [0.055, 0], [0.055, 0.12], [0.02, 0.17], [0.02, 0.2], [0, 0.2]],
                                         segments: 8), P.trim, at: [x + 0.055, y + 0.0175, d / 2])
                    x += 0.14
                } else {
                    x += 0.12
                }
            }
        }
        return p
    }

    /// The generating set that feeds the lamp circuit: an oil engine with its flywheel and a belt to the dynamo,
    /// on a timber bed. The exhaust rises a little and runs `exhaust` metres to the right, out through the wall,
    /// clear of the window, so it never stands between the camera and the switchboard.
    static func generator(exhaust: Float) -> Parts {
        var p = Parts()
        p.box([1.25, 0.1, 0.5], P.wood, at: [0, 0.05, 0], bevel: 0.015)
        // The engine: crankcase, cylinder, head and tank.
        p.box([0.4, 0.3, 0.34], P.floor, at: [-0.3, 0.25, 0], bevel: 0.03)
        p.post(radius: 0.12, height: 0.36, P.trim, base: [-0.3, 0.4, 0], segments: 10, bevel: 0.015)
        p.post(radius: 0.14, height: 0.06, P.floor, base: [-0.3, 0.76, 0], segments: 10, bevel: 0.012)
        p.rod(from: [-0.3, 0.82, 0], to: [-0.3, 1.24, 0], radius: 0.035, P.floor, segments: 6)
        p.rod(from: [-0.3, 1.24, 0], to: [exhaust, 1.3, -0.9], radius: 0.035, P.floor, segments: 6)
        p.add(ball(0.05), P.floor, at: [-0.3, 1.24, 0])
        p.box([0.2, 0.14, 0.2], P.trim, at: [-0.52, 0.52, 0.02], bevel: 0.03)
        // The flywheel on the near side, its hub and spokes.
        let hub = SIMD3<Float>(-0.3, 0.27, 0.24)
        p.add(MeshMath.torus(radius: 0.24, tube: 0.035, segments: 14, sides: 5), P.floor, at: hub, rotation: pitch(90))
        p.add(MeshMath.cylinder(height: 0.08, radius: 0.05, segments: 8), P.trim, at: hub, rotation: pitch(90))
        for k in 0..<3 {
            let a = Float(k) * .pi / 3 + 0.3
            let d = SIMD3<Float>(cos(a), sin(a), 0) * 0.22
            p.rod(from: hub - d, to: hub + d, radius: 0.014, P.trim, segments: 4)
        }
        // The dynamo and the belt.
        let drum = SIMD3<Float>(0.36, 0.3, 0)
        p.add(MeshMath.cylinder(height: 0.3, radius: 0.16, segments: 12, bevel: 0.02), P.trim, at: drum, rotation: pitch(90))
        p.box([0.3, 0.1, 0.28], P.floor, at: [0.36, 0.15, 0], bevel: 0.015)
        p.add(MeshMath.cylinder(height: 0.06, radius: 0.08, segments: 8), P.floor, at: drum + [0, 0, 0.2], rotation: pitch(90))
        for dy: Float in [-0.07, 0.07] {
            p.rod(from: [hub.x, hub.y + dy * 1.4, 0.2], to: [drum.x, drum.y + dy, 0.2], radius: 0.012, P.wood, segments: 4)
        }
        return p
    }

    /// An oil drum with two hoops and a tap.
    static func oilDrum(height: Float = 0.8) -> Parts {
        var p = Parts()
        p.post(radius: 0.24, height: height, P.trim, base: .zero, segments: 12, bevel: 0.02)
        for y in [height * 0.3, height * 0.7] {
            p.add(MeshMath.torus(radius: 0.243, tube: 0.014, segments: 12, sides: 4), P.floor, at: [0, y, 0])
        }
        p.post(radius: 0.04, height: 0.03, P.floor, base: [0.1, height, 0.05], segments: 6)
        return p
    }

    // MARK: Kitchen

    /// The range against a back wall at z 0: a black iron stove on a stone hearth with a grey hot plate, its
    /// barred firebox door shut, a kettle, and the flue up to `ceiling`. The hot plate is at `rangeTop`. No glow
    /// at the door: it was a draw of its own for a patch that the engineer, who stands at the range, hides in
    /// the overview.
    static let rangeTop: Float = 0.86
    static let rangeFlueX: Float = -0.22
    static func range(ceiling: Float) -> Parts {
        var p = Parts()
        let w: Float = 1.05, d: Float = 0.62
        p.box([w + 0.2, 0.05, d + 0.3], P.trim, at: [0, 0.025, d / 2 + 0.08], bevel: 0.012)
        p.box([w, rangeTop - 0.1, d], P.floor, at: [0, 0.05 + (rangeTop - 0.1) / 2, d / 2], bevel: 0.02)
        p.box([w + 0.06, 0.05, d + 0.05], P.trim, at: [0, rangeTop - 0.025, d / 2 + 0.01], bevel: 0.012)
        // The firebox door behind its bars, the oven door, the rail.
        p.box([0.34, 0.26, 0.02], P.trim, at: [-0.28, 0.52, d + 0.01], bevel: 0.006)
        for k in 0..<4 { p.box([0.016, 0.16, 0.016], P.floor, at: [-0.37 + Float(k) * 0.06, 0.5, d + 0.03], bevel: 0) }
        p.box([0.42, 0.4, 0.02], P.trim, at: [0.24, 0.46, d + 0.01], bevel: 0.006)
        p.rod(from: [0.08, 0.6, d + 0.05], to: [0.4, 0.6, d + 0.05], radius: 0.012, P.floor, segments: 5)
        p.rod(from: [-w / 2 + 0.04, rangeTop - 0.12, d + 0.07], to: [w / 2 - 0.04, rangeTop - 0.12, d + 0.07], radius: 0.012,
              P.trim, segments: 5)
        // The flue.
        p.rod(from: [rangeFlueX, rangeTop, 0.16], to: [rangeFlueX, ceiling, 0.16], radius: 0.07, P.floor, segments: 8)
        p.add(MeshMath.torus(radius: 0.074, tube: 0.012, segments: 8, sides: 4), P.trim, at: [rangeFlueX, rangeTop + 0.5, 0.16])
        // The kettle.
        p.add(MeshMath.lathe(profile: [[0, 0], [0.1, 0], [0.12, 0.05], [0.1, 0.13], [0.04, 0.16], [0, 0.16]], segments: 10),
              P.trim, at: [0.26, rangeTop, 0.3])
        p.add(MeshMath.torus(radius: 0.07, tube: 0.008, segments: 8, sides: 4), P.floor, at: [0.26, rangeTop + 0.17, 0.3],
              rotation: pitch(90))
        p.rod(from: [0.36, rangeTop + 0.07, 0.3], to: [0.45, rangeTop + 0.14, 0.3], radius: 0.014, P.trim, segments: 5)
        return p
    }

    /// The kitchen table: scrubbed deal on four legs, the engineer's readings spread on it with her light
    /// meter and a mug. Top at `kitchenTableTop`.
    static let kitchenTableTop: Float = 0.76
    static let kitchenTableSize: SIMD2<Float> = [1.15, 0.7]
    static func kitchenTable() -> Parts {
        var p = Parts()
        let w = kitchenTableSize.x, d = kitchenTableSize.y
        p.box([w, 0.045, d], P.wood, at: [0, kitchenTableTop - 0.0225, 0])
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.06, kitchenTableTop - 0.045, 0.06], P.wood,
                  at: [sx * (w / 2 - 0.06), (kitchenTableTop - 0.045) / 2, sz * (d / 2 - 0.06)], bevel: 0.012)
        } }
        // Readings, a notebook, the meter and a mug.
        p.box([0.3, 0.008, 0.22], P.paper, at: [0.2, kitchenTableTop + 0.004, 0.05], bevel: 0, rotation: yaw(-8))
        p.box([0.3, 0.008, 0.22], P.paper, at: [0.12, kitchenTableTop + 0.012, -0.02], bevel: 0, rotation: yaw(10))
        p.box([0.2, 0.03, 0.26], P.trim, at: [-0.22, kitchenTableTop + 0.015, 0.06], bevel: 0.006, rotation: yaw(6))
        p.box([0.16, 0.1, 0.12], P.floor, at: [-0.02, kitchenTableTop + 0.05, -0.2], bevel: 0.015)
        p.add(MeshMath.cylinder(height: 0.012, radius: 0.04, segments: 10), P.paper, at: [-0.02, kitchenTableTop + 0.07, -0.134],
              rotation: pitch(90))
        p.post(radius: 0.04, height: 0.09, P.cut, base: [0.42, kitchenTableTop, -0.18], segments: 8, bevel: 0.008)
        return p
    }

    /// The Commission's oilskin, wet, on its peg against a back wall at z 0 (the fixed part of a container): a
    /// stiff blue coat with a darker hem, the Commission's badge on the breast and a sou'wester on the peg above.
    /// Its big patch pocket (`oilskinPocketFlap`) falls open about its bottom edge at `oilskinPivot`; what is in
    /// the pocket lies on the ledge at `oilskinPocketFloor`.
    static let oilskinHem: Float = 0.52
    static let oilskinShoulder: Float = 1.6
    static let oilskinWidth: Float = 0.62
    static let oilskinFront: Float = 0.3
    static let oilskinPocketX: (Float, Float) = (-0.01, 0.3)
    static let oilskinPocketY: (Float, Float) = (0.74, 1.1)
    static let oilskinPocketFloor: Float = 0.8
    static let oilskinPivot = SIMD3<Float>((oilskinPocketX.0 + oilskinPocketX.1) / 2, oilskinPocketY.0, oilskinFront)
    static func wetOilskin() -> Parts {
        var p = Parts()
        let w = oilskinWidth, y0 = oilskinHem, y1 = oilskinShoulder, h = y1 - y0, z1 = oilskinFront
        let (px0, px1) = oilskinPocketX, (py0, py1) = oilskinPocketY
        // The peg rail and the sou'wester.
        p.box([0.7, 0.08, 0.03], P.wood, at: [0, 1.86, 0.015], bevel: 0.01)
        p.rod(from: [0, 1.84, 0.03], to: [0, 1.88, 0.17], radius: 0.015, P.wood, segments: 5)
        p.add(MeshMath.lathe(profile: [[0, 0.11], [0.07, 0.1], [0.11, 0.03], [0.2, 0], [0.21, -0.014], [0, -0.014]],
                             segments: 10), P.floor, at: [0.02, 1.86, 0.17], rotation: pitch(58))
        // The coat's shell: back, sides, shoulders, collar and sleeves.
        p.box([w, h, 0.03], P.velvet, at: [0, (y0 + y1) / 2, 0.055], bevel: 0)
        for s: Float in [-1, 1] {
            p.box([0.03, h, z1 - 0.04], P.velvet, at: [s * (w / 2 - 0.015), (y0 + y1) / 2, (z1 + 0.04) / 2], bevel: 0)
            p.box([0.11, 0.66, 0.15], P.velvet, at: [s * (w / 2 + 0.055), y1 - 0.36, 0.16], bevel: 0.025)
        }
        p.box([w + 0.06, 0.1, z1], P.velvet, at: [0, y1 + 0.03, z1 / 2 + 0.03], bevel: 0.03)
        p.box([0.3, 0.07, 0.2], P.floor, at: [0, y1 + 0.1, 0.17], bevel: 0.02)
        // The front, whole on the left; on the right it leaves the pocket's mouth open.
        p.block(from: [-w / 2, y0, z1 - 0.015], to: [px0, y1, z1 + 0.015], P.velvet, bevel: 0)
        p.block(from: [px0, py1, z1 - 0.015], to: [w / 2, y1, z1 + 0.015], P.velvet, bevel: 0)
        p.block(from: [px0, y0, z1 - 0.015], to: [w / 2, py0, z1 + 0.015], P.velvet, bevel: 0)
        p.block(from: [px1, py0, z1 - 0.015], to: [w / 2, py1, z1 + 0.015], P.velvet, bevel: 0)
        // The pocket's ledge and its dark lining.
        p.block(from: [px0, oilskinPocketFloor - 0.02, 0.07], to: [px1, oilskinPocketFloor, z1 - 0.015], P.floor, bevel: 0)
        p.block(from: [px0, py0, 0.07], to: [px1, py1, 0.078], P.floor, bevel: 0)
        // Wet: the darker hem. The Commission's badge. Toggles down the front.
        p.block(from: [-w / 2 - 0.004, y0 - 0.004, 0.036], to: [w / 2 + 0.004, y0 + 0.1, z1 + 0.02], P.floor, bevel: 0)
        p.add(panel([[-0.06, 0.07], [0.06, 0.07], [0.06, -0.01], [0, -0.07], [-0.06, -0.01]], z0: z1 + 0.015, depth: 0.008),
              P.paper, at: [-0.15, y1 - 0.26, 0])
        p.box([0.07, 0.03, 0.006], P.floor, at: [-0.15, y1 - 0.24, z1 + 0.026], bevel: 0)
        for k in 0..<3 { p.box([0.035, 0.035, 0.014], P.trim, at: [-0.035, y1 - 0.5 - Float(k) * 0.2, z1 + 0.02], bevel: 0) }
        return p
    }

    /// The oilskin's pocket (the moving part), in the coat's space, closed: a patch of the same blue with a
    /// buttoned flap, its piping and button standing proud of it. One material, so the pocket is one draw; the
    /// piping reads by its relief, not by a colour of its own.
    static func oilskinPocketFlap() -> Parts {
        var p = Parts()
        let (px0, px1) = oilskinPocketX, (py0, py1) = oilskinPocketY, z1 = oilskinFront
        p.block(from: [px0, py0, z1 - 0.015], to: [px1, py1, z1 + 0.02], P.velvet, bevel: 0)
        p.block(from: [px0 - 0.01, py1 - 0.1, z1 + 0.02], to: [px1 + 0.01, py1 + 0.01, z1 + 0.034], P.velvet, bevel: 0)
        // Piping round the patch and under the flap, and its button, so the pocket reads on the coat.
        p.box([0.04, 0.04, 0.016], P.velvet, at: [(px0 + px1) / 2, py1 - 0.05, z1 + 0.042], bevel: 0)
        p.block(from: [px0 - 0.01, py1 - 0.112, z1 + 0.02], to: [px1 + 0.01, py1 - 0.1, z1 + 0.036], P.velvet, bevel: 0)
        for x in [px0, px1 - 0.012] { p.block(from: [x, py0, z1 + 0.02], to: [x + 0.012, py1 - 0.112, z1 + 0.026], P.velvet, bevel: 0) }
        p.block(from: [px0, py0, z1 + 0.02], to: [px1, py0 + 0.012, z1 + 0.026], P.velvet, bevel: 0)
        return p
    }

    /// The water that has run off the oilskin: a dark, wet patch on the boards.
    static func puddle(radius: Float = 0.34) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [radius, 0], [radius - 0.02, 0.006], [0, 0.006]], segments: 12), P.wall,
              scale: [1, 1, 0.62])
        p.add(MeshMath.lathe(profile: [[0, 0], [0.1, 0], [0.09, 0.006], [0, 0.006]], segments: 8), P.wall,
              at: [radius * 0.8, 0, 0.16])
        return p
    }

    /// The survey satchel (the fixed part of a container), standing on the floor: a leather back, gussets and a
    /// low front pocket, with its shoulder strap looped behind. The flap (`satchelFlap`) lifts about the top of
    /// the back at `satchelPivot`; what stands in the satchel rests on its bottom at `satchelFloor`.
    static let satchelSize: SIMD3<Float> = [0.44, 0.34, 0.18]
    static let satchelFloor: Float = 0.03
    static let satchelPivot = SIMD3<Float>(0, satchelSize.y, -satchelSize.z / 2)
    static func surveySatchel() -> Parts {
        var p = Parts()
        let s = satchelSize, hz = s.z / 2
        p.box([s.x, satchelFloor, s.z], P.wood, at: [0, satchelFloor / 2, 0], bevel: 0)
        p.box([s.x, s.y, 0.022], P.wood, at: [0, s.y / 2, -hz + 0.011], bevel: 0)
        for sx: Float in [-1, 1] { p.box([0.022, s.y * 0.8, s.z], P.wood, at: [sx * (s.x / 2 - 0.011), s.y * 0.4, 0], bevel: 0) }
        p.box([s.x, 0.12, 0.022], P.wood, at: [0, 0.06, hz - 0.011], bevel: 0)
        // The strap, fallen behind, and its grey buckle.
        p.rod(from: [-s.x / 2, s.y * 0.7, -hz], to: [-s.x / 2 - 0.12, 0.02, -hz - 0.1], radius: 0.014, P.wood, segments: 4)
        p.rod(from: [s.x / 2, s.y * 0.7, -hz], to: [s.x / 2 + 0.14, 0.02, -hz - 0.06], radius: 0.014, P.wood, segments: 4)
        p.box([0.05, 0.04, 0.02], P.trim, at: [s.x / 2 + 0.08, 0.16, -hz - 0.035], bevel: 0)
        return p
    }

    /// The satchel's flap (the moving part), in the satchel's space, closed: over the top and down the front,
    /// with its two straps. One material, so the flap is one draw.
    static func satchelFlap() -> Parts {
        var p = Parts()
        let s = satchelSize, hz = s.z / 2
        p.box([s.x + 0.02, 0.022, s.z + 0.02], P.wood, at: [0, s.y + 0.011, 0.01], bevel: 0)
        p.box([s.x + 0.02, s.y - 0.08, 0.022], P.wood, at: [0, s.y - (s.y - 0.08) / 2, hz + 0.02], bevel: 0)
        for sx: Float in [-1, 1] { p.box([0.045, 0.22, 0.014], P.wood, at: [sx * 0.12, 0.19, hz + 0.038], bevel: 0) }
        return p
    }

    /// The survey report (evidence): a typed sheaf standing in the satchel, held by a gilt clip, its last
    /// section flagged with a gilt tab.
    static let reportHeight: Float = 0.3
    static func surveyReport() -> Parts {
        var p = Parts()
        let lean = pitch(-7)
        p.box([0.23, reportHeight, 0.03], P.paper, at: lean.act([0, reportHeight / 2, 0]), bevel: 0, rotation: lean)
        p.box([0.21, reportHeight - 0.02, 0.012], P.paper, at: lean.act([0.015, reportHeight / 2 + 0.01, 0.02]), bevel: 0,
              rotation: lean)
        p.box([0.1, 0.045, 0.06], P.brass, at: lean.act([0, reportHeight - 0.01, 0.006]), bevel: 0.01, rotation: lean)
        p.box([0.03, 0.05, 0.01], P.brass, at: lean.act([0.118, reportHeight * 0.55, 0.02]), bevel: 0, rotation: lean)
        return p
    }

    /// A shelf of crockery on a back wall at z 0: plates on edge behind a rail, and two jugs.
    static func plateShelf(width: Float) -> Parts {
        var p = Parts()
        p.box([width, 0.035, 0.2], P.wood, at: [0, 0, 0.1], bevel: 0)
        for sx: Float in [-1, 1] { p.box([0.035, 0.16, 0.16], P.wood, at: [sx * (width / 2 - 0.05), -0.09, 0.08], bevel: 0) }
        p.rod(from: [-width / 2, 0.09, 0.19], to: [width / 2, 0.09, 0.19], radius: 0.01, P.wood, segments: 4)
        let plates = max(2, Int((width - 0.5) / 0.2))
        for k in 0..<plates {
            p.add(MeshMath.cylinder(height: 0.018, radius: 0.1, segments: 10), P.cut,
                  at: [-width / 2 + 0.14 + Float(k) * 0.2, 0.115, 0.06], rotation: pitch(78))
        }
        p.add(MeshMath.lathe(profile: [[0, 0], [0.06, 0], [0.075, 0.08], [0.05, 0.16], [0.06, 0.19], [0, 0.19]], segments: 8),
              P.trim, at: [width / 2 - 0.16, 0.0175, 0.1])
        return p
    }

    /// A coal scuttle by the range.
    static func coalScuttle() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.12, 0], [0.17, 0.26], [0.15, 0.26], [0.105, 0.02], [0, 0.02]], segments: 10),
              P.trim)
        p.add(MeshMath.lathe(profile: [[0, 0.02], [0.14, 0.2], [0.1, 0.23], [0, 0.25]], segments: 8), P.floor)
        p.add(MeshMath.torus(radius: 0.15, tube: 0.008, segments: 8, sides: 4), P.floor, at: [0, 0.3, 0], rotation: pitch(90))
        return p
    }

    // MARK: Boathouse

    /// The tender, hauled out and chocked on the slip, her bow to the sea (the prop's -X) and her port side to
    /// the front: a white clinker boat with a sea-green sheer strake, oak thwarts, her oars shipped inside and a
    /// grey canvas patch battened over the port bow. Her keel is `tenderKeel` above the slip.
    static let tenderKeel: Float = 0.14
    static let tenderSheer: Float = 0.6
    /// Half the plan outline from the transom to the stem, as (x, half beam): 2.4 m long, 0.94 m in the beam.
    static let tenderHalf: [SIMD2<Float>] = [[1.05, 0.38], [0.6, 0.46], [0.0, 0.47], [-0.55, 0.38], [-1.0, 0.2], [-1.35, 0]]
    static func tender() -> Parts {
        var p = Parts()
        let k = tenderKeel, sheer = tenderSheer
        let port = tenderHalf, starboard = tenderHalf.map { SIMD2<Float>($0.x, -$0.y) }
        // The planking, the sheer strake and the transom.
        for side in [port, starboard] {
            for i in 0..<(side.count - 1) {
                strip(&p, from: side[i], to: side[i + 1], thickness: 0.035, y0: k, y1: sheer - 0.07, P.cut)
                strip(&p, from: side[i], to: side[i + 1], thickness: 0.05, y0: sheer - 0.07, y1: sheer, P.wall)
            }
        }
        p.box([0.04, sheer - k, 2 * port[0].y], P.cut, at: [port[0].x, (k + sheer) / 2, 0], bevel: 0)
        // The bottom boards, the keel and the stem.
        let plan = port + starboard.reversed().dropFirst()
        p.add(slab(Array(plan), from: k, to: k + 0.04), P.wood)
        p.block(from: [-1.33, k - 0.07, -0.025], to: [1.05, k, 0.025], P.wood, bevel: 0)
        p.rod(from: [-1.35, k - 0.05, 0], to: [-1.4, sheer + 0.06, 0], radius: 0.03, P.wood, segments: 5)
        // Thwarts, and the oars lying along them.
        for (x, half): (Float, Float) in [(0.72, 0.42), (0.05, 0.45), (-0.62, 0.34)] {
            p.box([0.2, 0.035, 2 * half], P.wood, at: [x, sheer - 0.14, 0], bevel: 0)
        }
        for z: Float in [-0.1, 0.12] {
            p.rod(from: [0.95, sheer - 0.1, z], to: [-0.75, sheer - 0.1, z * 0.6], radius: 0.02, P.wood, segments: 5)
            p.box([0.36, 0.02, 0.11], P.wood, at: [-0.9, sheer - 0.1, z * 0.6], bevel: 0)
        }
        // The canvas patch on the port bow, tacked over the sprung plank.
        let a = port[3], b = port[4]
        let mid = (a + b) / 2, d = b - a
        let out = simd_normalize(SIMD2<Float>(-d.y, d.x)) * (d.x < 0 ? -1 : 1)
        let along = simd_quatf(angle: atan2(-d.y, d.x), axis: [0, 1, 0])
        p.add(MeshMath.box(size: [0.36, 0.22, 0.012], bevel: 0), P.trim,
              at: [mid.x + out.x * 0.026, k + 0.2, mid.y + out.y * 0.026], rotation: along)
        for dy: Float in [-0.1, 0.1] {
            p.add(MeshMath.box(size: [0.4, 0.03, 0.02], bevel: 0), P.wood,
                  at: [mid.x + out.x * 0.036, k + 0.2 + dy, mid.y + out.y * 0.036], rotation: along)
        }
        // Chocks under the bilges.
        for x: Float in [-0.6, 0.6] {
            p.box([0.12, k, 0.7], P.wood, at: [x, k / 2, 0], bevel: 0.01)
            for sz: Float in [-1, 1] { p.box([0.12, 0.2, 0.08], P.wood, at: [x, k + 0.06, sz * 0.5], bevel: 0.01, rotation: pitch(sz * -20)) }
        }
        return p
    }

    /// The slip inside the boathouse: two rails on sleepers, running along x from `x0` to `x1`.
    static let slipGauge: Float = 0.62
    static func slip(x0: Float, x1: Float) -> Parts {
        var p = Parts()
        var x = x0 + 0.2
        while x < x1 - 0.1 {
            p.box([0.14, 0.035, slipGauge + 0.36], P.wood, at: [x, 0.0175, 0], bevel: 0)
            x += 0.5
        }
        for sz: Float in [-1, 1] {
            p.block(from: [x0, 0.035, sz * slipGauge / 2 - 0.03], to: [x1, 0.07, sz * slipGauge / 2 + 0.03], P.trim, bevel: 0)
        }
        return p
    }

    /// The winch at the head of the slip: an oak frame, the drum with its wire leading down the slip (the prop's
    /// -X), and the handle still shipped. The slate lies on the frame's top at `winchTop`.
    static let winchTop: Float = 0.8
    static func winch(wire: Float) -> Parts {
        var p = Parts()
        for sz: Float in [-1, 1] {
            p.box([0.56, winchTop - 0.04, 0.07], P.wood, at: [0, (winchTop - 0.04) / 2, sz * 0.3], bevel: 0.012)
        }
        p.box([0.62, 0.04, 0.74], P.wood, at: [0, winchTop - 0.02, 0], bevel: 0.008)
        p.box([0.07, 0.07, 0.6], P.wood, at: [0.2, 0.1, 0], bevel: 0.01)
        // Drum, flanges, and the wire down to the tender's stern.
        p.add(MeshMath.cylinder(height: 0.5, radius: 0.11, segments: 10), P.trim, at: [0, 0.42, 0], rotation: pitch(90))
        for sz: Float in [-1, 1] {
            p.add(MeshMath.cylinder(height: 0.03, radius: 0.17, segments: 10), P.floor, at: [0, 0.42, sz * 0.2], rotation: pitch(90))
        }
        p.rod(from: [-0.08, 0.5, 0], to: [-wire, 0.42, 0], radius: 0.01, P.trim, segments: 4)
        // The crank on the near side.
        p.rod(from: [0, 0.42, 0.33], to: [0, 0.42, 0.42], radius: 0.022, P.floor, segments: 6)
        p.rod(from: [0, 0.42, 0.42], to: [0.16, 0.62, 0.42], radius: 0.018, P.floor, segments: 5)
        p.rod(from: [0.16, 0.62, 0.42], to: [0.16, 0.62, 0.56], radius: 0.024, P.wood, segments: 6)
        return p
    }

    /// The winch tally (evidence): a slate in a gilt frame, the hauls scored up in fives.
    static func tallySlate() -> Parts {
        var p = Parts()
        p.box([0.25, 0.012, 0.33], P.floor, at: [0, 0.008, 0], bevel: 0)
        for sx: Float in [-1, 1] { p.box([0.026, 0.022, 0.36], P.brass, at: [sx * 0.132, 0.011, 0], bevel: 0.004) }
        for sz: Float in [-1, 1] { p.box([0.29, 0.022, 0.026], P.brass, at: [0, 0.011, sz * 0.167], bevel: 0.004) }
        for row in 0..<2 {
            let z = -0.07 + Float(row) * 0.13
            for k in 0..<4 { p.box([0.012, 0.003, 0.08], P.brass, at: [-0.07 + Float(k) * 0.034, 0.0155, z], bevel: 0) }
            p.box([0.15, 0.003, 0.012], P.brass, at: [-0.02, 0.0165, z], bevel: 0, rotation: yaw(28))
        }
        return p
    }

    /// The lifebuoy locker (the fixed part of the prize's container), against a back wall at z 0: an oak chest
    /// with two lifebuoys lying in it and a buoy stencilled on its front. The lid (`buoyLockerLid`) lifts about
    /// its back edge at `buoyLockerPivot`.
    static let buoyLockerSize: SIMD3<Float> = [0.98, 0.42, 0.62]
    static let buoyLockerPivot = SIMD3<Float>(0, buoyLockerSize.y, 0.02)
    static func buoyLocker() -> Parts {
        var p = Parts()
        let s = buoyLockerSize, t: Float = 0.035, zc = s.z / 2 + 0.01
        p.box([s.x, t, s.z], P.wood, at: [0, t / 2, zc], bevel: 0)
        for sz: Float in [-1, 1] { p.box([s.x, s.y, t], P.wood, at: [0, s.y / 2, zc + sz * (s.z / 2 - t / 2)], bevel: 0.006) }
        for sx: Float in [-1, 1] { p.box([t, s.y, s.z], P.wood, at: [sx * (s.x / 2 - t / 2), s.y / 2, zc], bevel: 0.006) }
        // Two buoys in the chest, the hole in the middle left clear.
        for (y, r): (Float, Float) in [(0.1, 0.2), (0.21, 0.195)] {
            p.add(MeshMath.torus(radius: r, tube: 0.055, segments: 12, sides: 5), P.paper, at: [0, y, zc], scale: [1.5, 1, 1])
        }
        // The stencil on the front.
        p.add(MeshMath.torus(radius: 0.1, tube: 0.022, segments: 12, sides: 4), P.paper, at: [0, s.y / 2, zc + s.z / 2 + 0.004],
              rotation: pitch(90), scale: [1, 1, 0.3])
        for sx: Float in [-1, 1] { p.box([0.06, 0.03, 0.03], P.trim, at: [sx * 0.3, 0.05, zc + s.z / 2 + 0.015], bevel: 0) }
        return p
    }

    /// The locker's lid (the moving part), in the locker's space, closed.
    static func buoyLockerLid() -> Parts {
        var p = Parts()
        let s = buoyLockerSize, zc = s.z / 2 + 0.01
        p.box([s.x + 0.05, 0.05, s.z + 0.02], P.wood, at: [0, s.y + 0.025, zc + 0.015], bevel: 0.01)
        for sx: Float in [-1, 1] { p.box([0.06, 0.016, s.z + 0.02], P.wood, at: [sx * 0.3, s.y + 0.058, zc + 0.015], bevel: 0) }
        p.box([0.08, 0.1, 0.016], P.wood, at: [0, s.y - 0.02, zc + s.z / 2 + 0.03], bevel: 0)
        return p
    }

    /// A lifebuoy on its peg on a back wall at z 0 (origin at its centre), with four sea-green bands.
    static func lifebuoy(radius: Float = 0.27) -> Parts {
        var p = Parts()
        p.add(MeshMath.torus(radius: radius, tube: 0.06, segments: 14, sides: 5), P.paper, at: [0, 0, 0.07], rotation: pitch(90))
        for k in 0..<4 {
            let a = Float(k) * .pi / 2 + .pi / 4
            p.add(MeshMath.box(size: [0.1, 0.14, 0.135], bevel: 0.015), P.wall,
                  at: [radius * sin(a), radius * cos(a), 0.07], rotation: roll(-a * 180 / .pi))
        }
        p.rod(from: [0, radius + 0.02, 0], to: [0, radius + 0.05, 0.14], radius: 0.014, P.wood, segments: 5)
        return p
    }

    /// A pair of oars on two brackets on a back wall at z 0, blades to the right.
    static func oarsOnBrackets(length: Float = 2.2) -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] {
            p.box([0.05, 0.2, 0.16], P.wood, at: [sx * length * 0.3, -0.06, 0.08], bevel: 0.01)
        }
        for (y, z): (Float, Float) in [(0.06, 0.07), (0.07, 0.13)] {
            p.rod(from: [-length / 2, y, z], to: [length / 2 - 0.5, y, z], radius: 0.022, P.wood, segments: 5)
            p.box([0.52, 0.11, 0.022], P.wood, at: [length / 2 - 0.26, y, z], bevel: 0)
        }
        return p
    }
}
