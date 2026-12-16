// Scene/Kit/PropBuilder.swift
// Furniture and objects. Every prop is built in its own space: origin at the centre of its footprint on the
// supporting surface, +Y up, its front facing +Z. Every prop has a base, a body and a detail in a second material.
import Foundation
import simd

enum PropBuilder {
    typealias P = Palette
    static let none = simd_quatf(angle: 0, axis: [0, 1, 0])
    static func yaw(_ deg: Float) -> simd_quatf { MeshMath.rotation(yaw: deg) }
    static func pitch(_ deg: Float) -> simd_quatf { MeshMath.rotation(pitch: deg) }
    static func roll(_ deg: Float) -> simd_quatf { MeshMath.rotation(roll: deg) }

    /// Evidence props are built a little larger than life so they read at overview distance.
    static let evidenceScale: Float = 1.35

    // MARK: Lamps (globe and halo are separate so the stage can dim them)

    struct Lamp {
        var parts = Parts()
        var globeCentre: SIMD3<Float>
        var globeRadius: Float
    }

    static func floorLamp() -> Lamp {
        var p = Parts()
        p.post(radius: 0.17, height: 0.04, P.wood, base: .zero, segments: 14)
        p.post(radius: 0.022, height: 1.52, P.wood, base: [0, 0.04, 0], segments: 8)
        // Paper shade open at the bottom, globe beneath it.
        p.add(MeshMath.lathe(profile: [[0.08, 0.2], [0.22, 0], [0.235, -0.01], [0.09, 0.2], [0.08, 0.2]], segments: 14),
              P.paper, at: [0, 1.6, 0])
        p.post(radius: 0.03, height: 0.05, P.trim, base: [0, 1.56, 0], segments: 8)
        return Lamp(parts: p, globeCentre: [0, 1.6, 0], globeRadius: 0.075)
    }

    /// Hangs from a ceiling at local y = `ceiling`.
    static func pendant(ceiling: Float, drop: Float, shadeRadius: Float = 0.26) -> Lamp {
        var p = Parts()
        p.post(radius: 0.09, height: 0.04, P.wood, base: [0, ceiling - 0.04, 0], segments: 12)
        p.rod(from: [0, ceiling - 0.04, 0], to: [0, ceiling - drop, 0], radius: 0.012, P.wood)
        let y = ceiling - drop
        p.add(MeshMath.lathe(profile: [[0.04, 0.16], [shadeRadius, -0.02], [shadeRadius + 0.012, -0.035],
                                        [0.05, 0.17], [0.04, 0.16]], segments: 16), P.paper, at: [0, y, 0])
        p.add(MeshMath.torus(radius: shadeRadius + 0.006, tube: 0.012, segments: 16, sides: 4), P.trim, at: [0, y - 0.03, 0])
        return Lamp(parts: p, globeCentre: [0, y - 0.06, 0], globeRadius: 0.08)
    }

    /// Mounted on a back wall whose face is at local z = 0.
    static func sconce() -> Lamp {
        var p = Parts()
        p.box([0.14, 0.24, 0.03], P.wood, at: [0, 0, 0.015], bevel: 0.01)
        p.rod(from: [0, -0.04, 0.03], to: [0, 0.02, 0.2], radius: 0.014, P.wood)
        p.add(MeshMath.lathe(profile: [[0.03, 0], [0.09, 0.02], [0.095, 0.04], [0.035, 0.03], [0.03, 0]], segments: 12),
              P.trim, at: [0, 0.0, 0.2])
        return Lamp(parts: p, globeCentre: [0, 0.1, 0.2], globeRadius: 0.07)
    }

    /// Stands on a desk top.
    static func deskLamp() -> Lamp {
        var p = Parts()
        p.post(radius: 0.1, height: 0.03, P.wood, base: .zero, segments: 12)
        p.rod(from: [0, 0.03, 0], to: [0.02, 0.36, -0.02], radius: 0.014, P.wood)
        p.rod(from: [0.02, 0.36, -0.02], to: [0.12, 0.42, 0.1], radius: 0.012, P.wood)
        p.add(MeshMath.lathe(profile: [[0.03, 0.1], [0.13, -0.02], [0.14, -0.03], [0.04, 0.11], [0.03, 0.1]], segments: 14),
              P.trim, at: [0.12, 0.4, 0.1], rotation: pitch(18))
        return Lamp(parts: p, globeCentre: [0.12, 0.36, 0.11], globeRadius: 0.06)
    }

    // MARK: Dome Room

    /// The glass volume of the display case in its own space; its centre is where the lens sits on display.
    static let displayCaseGlass = SceneLayout.Box(center: [0, 1.2, 0], size: [0.56, 0.44, 0.56])

    /// The display case: walnut pedestal, velvet cradle, glass cover with a brass frame and lock. Evidence.
    static func displayCase() -> Parts {
        var p = Parts()
        p.box([0.74, 0.08, 0.74], P.wood, at: [0, 0.04, 0])
        p.box([0.54, 0.82, 0.54], P.wood, at: [0, 0.49, 0])
        p.box([0.68, 0.06, 0.68], P.wood, at: [0, 0.93, 0])
        p.box([0.36, 0.5, 0.012], P.velvet, at: [0, 0.5, 0.276], bevel: 0.005)
        // Cradle: the lens rests at the centre of the glass volume (radius 0.12).
        let g = displayCaseGlass
        let floorY = g.center.y - g.size.y / 2
        p.box([0.26, g.center.y - 0.12 - floorY, 0.18], P.velvet, at: [0, (floorY + g.center.y - 0.12) / 2, 0], bevel: 0.02)
        p.box([0.5, 0.02, 0.5], P.velvet, at: [0, floorY + 0.01, 0], bevel: 0.006)
        p.box(g.size - [0.03, 0.01, 0.03], P.glass, at: g.center, bevel: 0.008)
        // Brass frame: corner posts, top and bottom rails, lock plate.
        let h = g.size / 2
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.03, g.size.y, 0.03], P.brass, at: [sx * h.x, g.center.y, sz * h.z], bevel: 0.006)
        } }
        for y in [floorY + 0.015, floorY + g.size.y - 0.015] {
            for sz: Float in [-1, 1] { p.box([g.size.x, 0.03, 0.03], P.brass, at: [0, y, sz * h.z], bevel: 0.006) }
            for sx: Float in [-1, 1] { p.box([0.03, 0.03, g.size.z], P.brass, at: [sx * h.x, y, 0], bevel: 0.006) }
        }
        p.box([0.1, 0.06, 0.02], P.brass, at: [0, 0.93, 0.345], bevel: 0.006)
        return p
    }

    static func lectern() -> Parts {
        var p = Parts()
        p.box([0.5, 0.06, 0.4], P.wood, at: [0, 0.03, 0])
        p.box([0.16, 0.92, 0.16], P.wood, at: [0, 0.52, 0], bevel: 0.02)
        p.box([0.58, 0.06, 0.44], P.wood, at: [0, 1.04, 0], rotation: pitch(22))
        p.box([0.6, 0.04, 0.04], P.trim, at: [0, 0.94, 0.23], bevel: 0.01)
        p.box([0.34, 0.012, 0.25], P.paper, at: [0.03, 1.085, 0.01], bevel: 0.003, rotation: pitch(22) * yaw(-6))
        p.box([0.03, 0.004, 0.2], P.velvet, at: [0.12, 1.095, 0.06], bevel: 0.001, rotation: pitch(22))
        return p
    }

    /// Pier, fork mount and a cream tube pointing up and back at the dome slit.
    static func telescope() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.3, 0], [0.3, 0.06], [0.16, 0.14], [0.12, 0.95], [0.16, 1.0],
                                       [0, 1.0]], segments: 14), P.trim)
        p.box([0.34, 0.12, 0.3], P.wood, at: [0, 1.06, 0])
        for sx: Float in [-1, 1] { p.box([0.05, 0.4, 0.14], P.wood, at: [sx * 0.2, 1.3, 0], bevel: 0.015) }
        let tilt = pitch(-48)
        let pivot: SIMD3<Float> = [0, 1.38, 0]
        let axis = tilt.act([0, 1, 0])
        let tube = MeshMath.lathe(profile: [[0, -0.55], [0.12, -0.55], [0.13, -0.5], [0.15, 1.1], [0.17, 1.12],
                                            [0.17, 1.22], [0, 1.22]], segments: 16)
        p.add(tube, P.trim, at: pivot, rotation: tilt)
        for t: Float in [-0.45, 0.3, 1.0] {
            p.add(MeshMath.torus(radius: 0.135 + 0.02 * (t + 0.5), tube: 0.022, segments: 12, sides: 4),
                  P.paper, at: pivot + axis * t, rotation: tilt)
        }
        // Eyepiece and finder.
        p.rod(from: pivot + axis * -0.45, to: pivot + axis * -0.45 + [0, -0.06, 0.18], radius: 0.03, P.wood)
        p.rod(from: pivot + axis * 0.0 + [0.19, 0.0, 0.0], to: pivot + axis * 0.55 + [0.19, 0, 0], radius: 0.035, P.trim)
        return p
    }

    /// A ring of velvet rope on walnut stanchions around `centre`, open at the front.
    static func velvetRope(radius: Float) -> Parts {
        var p = Parts()
        let angles: [Float] = [50, 140, 220, 310].map { $0 * .pi / 180 }
        let posts = angles.map { SIMD3<Float>(radius * sin($0), 0, radius * cos($0)) }
        for b in posts {
            p.post(radius: 0.12, height: 0.04, P.wood, base: b, segments: 10)
            p.post(radius: 0.028, height: 0.86, P.wood, base: b + [0, 0.04, 0], segments: 8)
            p.add(MeshMath.sphere(radius: 0.05, segments: 10, rings: 6, smooth: false), P.trim, at: b + [0, 0.93, 0])
        }
        for i in 0..<(posts.count - 1) {
            let a = posts[i] + [0, 0.84, 0], b = posts[i + 1] + [0, 0.84, 0]
            let mid = (a + b) / 2 - [0, 0.16, 0]
            let q1 = (a + mid) / 2 - [0, 0.04, 0], q2 = (mid + b) / 2 - [0, 0.04, 0]
            for (u, v) in [(a, q1), (q1, mid), (mid, q2), (q2, b)] {
                p.rod(from: u, to: v, radius: 0.022, P.velvet, segments: 6)
            }
        }
        return p
    }

    /// A flat velvet rug with a paper border.
    static func rug(radius: Float) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [radius - 0.06, 0], [radius - 0.06, 0.014], [0, 0.014]], segments: 24),
              P.velvet)
        p.add(MeshMath.lathe(profile: [[radius - 0.07, 0], [radius, 0], [radius, 0.012], [radius - 0.07, 0.012],
                                       [radius - 0.07, 0]], segments: 24), P.paper)
        return p
    }

    static let rugTop: Float = 0.014

    // MARK: Reception

    /// Double doors set against a back wall whose face is at z = 0. Centre bottom at the origin.
    static func doors(width: Float = 1.5, height: Float = 2.3) -> Parts {
        var p = Parts()
        let leaf = width / 2 - 0.02
        for sx: Float in [-1, 1] {
            let cx = sx * (leaf / 2 + 0.01)
            p.box([leaf, height, 0.06], P.wood, at: [cx, height / 2, 0.03])
            for (y, h) in [(height * 0.3, height * 0.36), (height * 0.73, height * 0.36)] {
                p.box([leaf * 0.66, h, 0.025], P.wood, at: [cx, y, 0.07], bevel: 0.012)
            }
            p.post(radius: 0.022, height: 0.24, P.trim, base: [sx * 0.07, height * 0.45, 0.085], segments: 8)
        }
        // Frame and pediment.
        p.box([0.1, height + 0.1, 0.1], P.trim, at: [-width / 2 - 0.05, (height + 0.1) / 2, 0.05])
        p.box([0.1, height + 0.1, 0.1], P.trim, at: [width / 2 + 0.05, (height + 0.1) / 2, 0.05])
        p.box([width + 0.34, 0.12, 0.14], P.trim, at: [0, height + 0.12, 0.07])
        p.add(MeshMath.extrude(outline: [[-width / 2 - 0.12, 0], [width / 2 + 0.12, 0], [0, 0.26]], depth: 0.08,
                               chamfer: 0.015), P.trim, at: [0, height + 0.18, 0.05])
        return p
    }

    /// Coat-check counter. Top at `counterTop`.
    static let counterTop: Float = 1.0
    static func counter(width: Float = 1.3, depth: Float = 0.56, panel: MaterialSpec = Palette.velvet) -> Parts {
        var p = Parts()
        p.box([width, 0.08, depth - 0.06], P.trim, at: [0, 0.04, -0.02])
        p.box([width - 0.04, counterTop - 0.13, depth - 0.04], P.wood, at: [0, 0.08 + (counterTop - 0.13) / 2, 0])
        p.box([width + 0.08, 0.05, depth + 0.06], P.trim, at: [0, counterTop - 0.025, 0.01])
        p.box([width - 0.24, counterTop - 0.36, 0.02], panel, at: [0, 0.48, depth / 2 + 0.005], bevel: 0.008)
        return p
    }

    /// Rail with coats, against a back wall at z = 0. Spans `width` centred on the origin.
    static func coatRack(width: Float) -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] {
            p.post(radius: 0.15, height: 0.04, P.wood, base: [sx * width / 2, 0, 0.3], segments: 10)
            p.post(radius: 0.025, height: 1.8, P.wood, base: [sx * width / 2, 0.04, 0.3], segments: 8)
        }
        p.rod(from: [-width / 2, 1.78, 0.3], to: [width / 2, 1.78, 0.3], radius: 0.018, P.trim)
        let coats: [(MaterialSpec, Float)] = [(P.trim, 1.0), (P.velvet, 0.9), (P.wood, 1.05), (P.paper, 0.85)]
        for (i, (m, len)) in coats.enumerated() {
            let x = -width / 2 + width * (Float(i) + 0.75) / (Float(coats.count) + 0.5)
            let prof: [SIMD2<Float>] = [[0, -len], [0.17, -len], [0.19, -len + 0.05], [0.19, -0.4], [0.22, -0.16],
                                        [0.17, -0.07], [0.05, -0.03], [0, -0.03]]
            p.add(MeshMath.lathe(profile: prof, segments: 10), m, at: [x, 1.72, 0.3], scale: [1, 1, 0.42])
            p.rod(from: [x - 0.12, 1.7, 0.3], to: [x + 0.12, 1.7, 0.3], radius: 0.01, P.wood, segments: 6)
        }
        return p
    }

    /// Round gala table with a velvet cloth, candle and glasses.
    static func galaTable() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.56, 0], [0.56, 0.03], [0.5, 0.72], [0.5, 0.76], [0, 0.77]],
                             segments: 18), P.velvet)
        p.add(MeshMath.lathe(profile: [[0, 0.765], [0.36, 0.765], [0.36, 0.78], [0, 0.78]], segments: 18), P.paper)
        p.post(radius: 0.06, height: 0.03, P.trim, base: [0, 0.78, 0], segments: 10)
        p.post(radius: 0.022, height: 0.16, P.paper, base: [0, 0.81, 0], segments: 8)
        p.add(MeshMath.sphere(radius: 0.022, segments: 8, rings: 5, smooth: false), P.glow, at: [0, 1.0, 0],
              scale: [1, 1.6, 1])
        for (x, z) in [(Float(0.22), Float(0.12)), (-0.16, -0.2)] {
            p.append(flute(), at: [x, 0.78, z])
        }
        return p
    }

    /// Champagne flute, glass with glowing champagne. Base at the origin.
    static func flute(scale: Float = 1) -> Parts {
        var p = Parts()
        let s = scale
        p.add(MeshMath.lathe(profile: [[0, 0], [0.035 * s, 0], [0.035 * s, 0.006 * s], [0.006 * s, 0.014 * s],
                                       [0.006 * s, 0.09 * s], [0.026 * s, 0.11 * s], [0.03 * s, 0.22 * s],
                                       [0, 0.22 * s]], segments: 8), P.glass)
        p.add(MeshMath.lathe(profile: [[0, 0.1 * s], [0.022 * s, 0.115 * s], [0.026 * s, 0.18 * s], [0, 0.18 * s]],
                             segments: 8), P.glow)
        return p
    }

    // MARK: Gift shop

    /// Till counter with a register on the left of its top. Top at `counterTop`.
    static func tillCounter() -> Parts {
        var p = counter(width: 1.4, depth: 0.6, panel: Palette.trim)
        let top = counterTop
        p.box([0.4, 0.16, 0.32], P.trim, at: [-0.38, top + 0.08, -0.02])
        p.box([0.38, 0.1, 0.18], P.wood, at: [-0.38, top + 0.19, 0.02], rotation: pitch(28))
        p.box([0.2, 0.12, 0.06], P.trim, at: [-0.38, top + 0.3, -0.12], bevel: 0.015)
        p.box([0.15, 0.06, 0.01], P.paper, at: [-0.38, top + 0.3, -0.085], bevel: 0.004)
        p.post(radius: 0.03, height: 0.08, P.paper, base: [-0.2, top + 0.16, -0.1], segments: 8)
        for i in 0..<3 {
            p.box([0.07, 0.012, 0.045], P.paper, at: [-0.48 + Float(i) * 0.1, top + 0.245, 0.06], bevel: 0.004,
                  rotation: pitch(28))
        }
        return p
    }

    /// Roll-down shutter over a display niche, in front of a back wall at z = 0. Spans `width`.
    static func shutter(width: Float, top: Float = 2.3, bottom: Float = 0.95) -> Parts {
        var p = Parts()
        p.box([width + 0.12, 0.24, 0.26], P.trim, at: [0, top + 0.12, 0.13])
        let slats = 12
        let h = (top - bottom) / Float(slats)
        for i in 0..<slats {
            let y = bottom + h * (Float(i) + 0.5)
            p.box([width, h * 0.86, 0.05], i % 2 == 0 ? P.trim : P.wall, at: [0, y, 0.12], bevel: 0.012)
        }
        p.box([width + 0.02, 0.06, 0.08], P.wood, at: [0, bottom, 0.12], bevel: 0.015)
        p.box([0.08, 0.1, 0.04], P.wood, at: [0, bottom - 0.08, 0.16], bevel: 0.012)
        for sx: Float in [-1, 1] {
            p.box([0.08, top - bottom + 0.1, 0.1], P.trim, at: [sx * (width / 2 + 0.04), (top + bottom) / 2, 0.1])
        }
        // Display cabinet beneath the shutter.
        p.box([width, bottom - 0.04, 0.5], P.wood, at: [0, (bottom - 0.04) / 2, 0.3])
        p.box([width + 0.06, 0.04, 0.54], P.trim, at: [0, bottom - 0.02, 0.31])
        return p
    }

    /// Postcard spinner: base, pole and four racks of cards.
    static func postcardRack() -> Parts {
        var p = Parts()
        p.post(radius: 0.18, height: 0.04, P.wood, base: .zero, segments: 10)
        p.post(radius: 0.02, height: 1.5, P.trim, base: [0, 0.04, 0], segments: 8)
        for (i, y) in [Float(0.6), 0.95, 1.3].enumerated() {
            for k in 0..<4 {
                let a = Float(k) * .pi / 2 + Float(i) * 0.4
                let dir = SIMD3<Float>(sin(a), 0, cos(a))
                p.box([0.16, 0.22, 0.012], k % 2 == 0 ? P.paper : P.velvet, at: dir * 0.1 + [0, y, 0], bevel: 0.004,
                      rotation: yaw(a * 180 / .pi) * pitch(-8))
            }
        }
        p.add(MeshMath.sphere(radius: 0.04, segments: 8, rings: 5, smooth: false), P.wood, at: [0, 1.56, 0])
        return p
    }

    // MARK: Archive

    /// A tall bookcase against a back wall at z = 0, filled with chunky books. Deterministic for a given seed.
    static func bookcase(width: Float, height: Float, seed: UInt32) -> Parts {
        var p = Parts()
        let depth: Float = 0.42, side: Float = 0.06
        p.box([side, height, depth], P.wood, at: [-width / 2 + side / 2, height / 2, depth / 2])
        p.box([side, height, depth], P.wood, at: [width / 2 - side / 2, height / 2, depth / 2])
        p.box([width + 0.08, 0.08, depth + 0.04], P.wood, at: [0, height + 0.04, depth / 2 + 0.01])
        p.box([width, 0.1, depth], P.wood, at: [0, 0.05, depth / 2])
        p.box([width - 2 * side, height - 0.1, 0.02], P.wall, at: [0, height / 2 + 0.05, 0.02], bevel: 0.008)
        let shelves = 4
        let pitchY = (height - 0.12) / Float(shelves)
        var rng = SeededRandom(seed: seed)
        let bookMaterials = [P.velvet, P.paper, P.trim, P.cut, P.velvet, P.paper]
        for s in 0..<shelves {
            let y0 = 0.1 + Float(s) * pitchY
            if s > 0 { p.box([width - 2 * side, 0.035, depth - 0.02], P.wood, at: [0, y0 - 0.017, depth / 2], bevel: 0.01) }
            var x = -width / 2 + side + 0.03
            let xEnd = width / 2 - side - 0.03
            while x < xEnd - 0.07 {
                let w = 0.05 + rng.next() * 0.05
                let h = pitchY * (0.55 + rng.next() * 0.3)
                let m = bookMaterials[Int(rng.next() * Float(bookMaterials.count)) % bookMaterials.count]
                if rng.next() < 0.12 {
                    // A leaning book, then a gap.
                    p.box([w, h, depth * 0.7], m, at: [x + h * 0.25, y0 + h / 2 - 0.01, depth * 0.45], bevel: 0,
                          rotation: roll(-22))
                    x += h * 0.45 + w
                } else {
                    p.box([w, h, depth * 0.72], m, at: [x + w / 2, y0 + h / 2, depth * 0.46], bevel: 0)
                    x += w + 0.006
                }
                if rng.next() < 0.08 { x += 0.12 }
            }
        }
        return p
    }

    static let deskTop: Float = 0.8
    /// Curator's desk with two drawer pedestals and a paper stack.
    static func desk(width: Float = 1.4, depth: Float = 0.72) -> Parts {
        var p = Parts()
        p.box([width, 0.06, depth], P.wood, at: [0, deskTop - 0.03, 0])
        for sx: Float in [-1, 1] {
            let cx = sx * (width / 2 - 0.22)
            p.box([0.4, deskTop - 0.06, depth - 0.06], P.wood, at: [cx, (deskTop - 0.06) / 2, 0])
            for k in 0..<3 {
                let y = 0.13 + Float(k) * 0.22
                p.box([0.32, 0.17, 0.02], P.cut, at: [cx, y, depth / 2 - 0.02], bevel: 0.01)
                p.box([0.08, 0.02, 0.02], P.trim, at: [cx, y, depth / 2], bevel: 0.006)
            }
        }
        p.box([width - 0.9, 0.1, 0.02], P.cut, at: [0, deskTop - 0.11, depth / 2 - 0.04], bevel: 0.01)
        // Blotter, books and an inkwell.
        p.box([0.6, 0.01, 0.36], P.velvet, at: [-0.05, deskTop + 0.005, 0.04], bevel: 0.004)
        p.box([0.22, 0.06, 0.3], P.paper, at: [-0.52, deskTop + 0.03, -0.15], bevel: 0.01)
        p.box([0.2, 0.05, 0.28], P.trim, at: [-0.52, deskTop + 0.085, -0.15], bevel: 0.01, rotation: yaw(8))
        p.post(radius: 0.035, height: 0.06, P.trim, base: [0.22, deskTop, -0.18], segments: 8)
        p.rod(from: [0.22, deskTop + 0.05, -0.18], to: [0.26, deskTop + 0.2, -0.24], radius: 0.006, P.paper, segments: 5)
        return p
    }

    static func chair() -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.05, 0.46, 0.05], P.wood, at: [sx * 0.2, 0.23, sz * 0.2], bevel: 0.012)
        } }
        p.box([0.5, 0.05, 0.5], P.wood, at: [0, 0.48, 0])
        p.box([0.44, 0.05, 0.44], P.velvet, at: [0, 0.53, 0], bevel: 0.02)
        p.box([0.5, 0.5, 0.05], P.wood, at: [0, 0.78, -0.23])
        p.box([0.36, 0.3, 0.02], P.velvet, at: [0, 0.8, -0.2], bevel: 0.01)
        return p
    }

    /// The star-chart box (open top) without its lid. Lid sits at `starChartBoxSize.y`.
    static let starChartBoxSize: SIMD3<Float> = [0.74, 0.36, 0.48]
    static func starChartBox() -> Parts {
        var p = Parts()
        let s = starChartBoxSize, t: Float = 0.04
        p.box([s.x, t, s.z], P.wood, at: [0, t / 2, 0])
        p.box([s.x, s.y, t], P.wood, at: [0, s.y / 2, -s.z / 2 + t / 2])
        p.box([s.x, s.y, t], P.wood, at: [0, s.y / 2, s.z / 2 - t / 2])
        p.box([t, s.y, s.z], P.wood, at: [-s.x / 2 + t / 2, s.y / 2, 0])
        p.box([t, s.y, s.z], P.wood, at: [s.x / 2 - t / 2, s.y / 2, 0])
        p.box([s.x - 2 * t, 0.02, s.z - 2 * t], P.velvet, at: [0, t + 0.01, 0], bevel: 0.006)
        // Paper label on the front and feet.
        p.box([0.26, 0.1, 0.01], P.paper, at: [0, s.y * 0.55, s.z / 2 + 0.004], bevel: 0.004)
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.06, 0.03, 0.06], P.trim, at: [sx * (s.x / 2 - 0.05), -0.0, sz * (s.z / 2 - 0.05)], bevel: 0.01)
        } }
        return p
    }

    /// Lid of the star-chart box, origin at its bottom centre.
    static func starChartLid() -> Parts {
        var p = Parts()
        let s = starChartBoxSize
        p.box([s.x + 0.03, 0.05, s.z + 0.03], P.wood, at: [0, 0.025, 0])
        p.box([s.x - 0.16, 0.025, s.z - 0.16], P.wood, at: [0, 0.06, 0], bevel: 0.012)
        p.box([0.3, 0.008, 0.16], P.paper, at: [0, 0.076, 0.02], bevel: 0.003, rotation: yaw(-4))
        return p
    }

    /// Rolled star charts standing in a low bin.
    static func chartBin() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.2, 0], [0.22, 0.4], [0.19, 0.4], [0.17, 0.03], [0, 0.03]],
                             segments: 12), P.wood)
        var rng = SeededRandom(seed: 7)
        for i in 0..<5 {
            let a = Float(i) * 1.3
            let lean = rng.next() * 10 - 5
            let base = SIMD3<Float>(0.08 * sin(a), 0.03, 0.08 * cos(a))
            p.add(MeshMath.cylinder(height: 0.7 + rng.next() * 0.2, radius: 0.035, segments: 8, bevel: 0.01),
                  i == 2 ? P.trim : P.paper, at: base + [0, 0.4, 0], rotation: roll(lean) * pitch(lean * 0.6))
        }
        return p
    }

    // MARK: Key nook and stairs

    static let cabinetTop: Float = 1.3
    /// Key cabinet, doors open, rows of hooks with keys and one empty hook.
    static func keyCabinet() -> Parts {
        var p = Parts()
        let w: Float = 0.82, d: Float = 0.38, h = cabinetTop
        p.box([w, 0.1, d], P.wood, at: [0, 0.05, 0])
        p.box([0.05, h - 0.1, d], P.wood, at: [-w / 2 + 0.025, 0.1 + (h - 0.1) / 2, 0])
        p.box([0.05, h - 0.1, d], P.wood, at: [w / 2 - 0.025, 0.1 + (h - 0.1) / 2, 0])
        p.box([w + 0.04, 0.05, d + 0.04], P.wood, at: [0, h - 0.025, 0.0])
        p.box([w - 0.1, h - 0.15, 0.03], P.wall, at: [0, 0.1 + (h - 0.15) / 2, -d / 2 + 0.03], bevel: 0.01)
        // Doors swung open.
        for sx: Float in [-1, 1] {
            let hinge = SIMD3<Float>(sx * w / 2, 0, d / 2)
            let door = MeshMath.box(size: [w / 2 - 0.02, h - 0.14, 0.03], bevel: 0.012)
            let rot = yaw(sx * 115)
            let centre = hinge + rot.act([-sx * (w / 4), 0, 0]) + [0, 0.1 + (h - 0.14) / 2, 0]
            p.add(door, P.wood, at: centre, rotation: rot)
            p.add(MeshMath.box(size: [w / 2 - 0.12, h - 0.34, 0.012], bevel: 0.004), P.cut,
                  at: centre + rot.act([0, 0, 0.018]), rotation: rot)
        }
        // Hooks and keys: three rows of four, the master key's hook empty.
        for row in 0..<3 {
            for col in 0..<4 {
                let x = -0.26 + Float(col) * 0.17
                let y = h - 0.3 - Float(row) * 0.3
                let z = -d / 2 + 0.05
                p.rod(from: [x, y, z], to: [x, y + 0.02, z + 0.06], radius: 0.008, P.trim, segments: 5)
                if row == 0 && col == 1 { continue }
                p.box([0.025, 0.11, 0.01], P.trim, at: [x, y - 0.07, z + 0.06], bevel: 0.004)
                p.box([0.05, 0.035, 0.008], row == 2 && col == 3 ? P.velvet : P.paper, at: [x, y - 0.15, z + 0.062],
                      bevel: 0.003)
            }
        }
        p.box([0.12, 0.05, 0.01], P.paper, at: [-0.09, h - 0.2, -d / 2 + 0.05], bevel: 0.003)
        return p
    }

    /// Solid stairs rising towards -z from `frontZ`. Origin: left front corner on the floor.
    static func stairs(steps: Int, rise: Float, run: Float, width: Float, frontZ: Float) -> Parts {
        var p = Parts()
        for i in 0..<steps {
            let top = rise * Float(i + 1)
            let z1 = frontZ - run * Float(i), z0 = z1 - run
            p.block(from: [0, 0, z0], to: [width, top - 0.03, z1], P.trim, bevel: 0.015)
            p.block(from: [0.0, top - 0.035, z0 - 0.0], to: [width, top, z1 + 0.025], P.wood, bevel: 0.01)
        }
        // Handrail on the open (left) side.
        let posts = stride(from: 0, to: steps, by: 3).map { $0 } + [steps - 1]
        var tops: [SIMD3<Float>] = []
        for i in posts {
            let z = frontZ - run * (Float(i) + 0.5)
            let base = SIMD3<Float>(0.05, rise * Float(i + 1), z)
            p.post(radius: 0.022, height: 0.9, P.wood, base: base, segments: 8)
            tops.append(base + [0, 0.9, 0])
        }
        for i in 0..<(tops.count - 1) { p.rod(from: tops[i], to: tops[i + 1], radius: 0.028, P.wood) }
        return p
    }

    /// Walnut railing through the given floor points.
    static func railing(_ points: [SIMD3<Float>], height: Float = 0.95) -> Parts {
        var p = Parts()
        for (i, a) in points.enumerated() {
            p.post(radius: 0.035, height: height, P.wood, base: a, segments: 8)
            p.add(MeshMath.sphere(radius: 0.05, segments: 8, rings: 5, smooth: false), P.trim, at: a + [0, height + 0.03, 0])
            guard i + 1 < points.count else { continue }
            let b = points[i + 1]
            p.rod(from: a + [0, height, 0], to: b + [0, height, 0], radius: 0.03, P.wood)
            p.rod(from: a + [0, height * 0.45, 0], to: b + [0, height * 0.45, 0], radius: 0.015, P.wood)
            let n = max(1, Int(simd_distance(a, b) / 0.3))
            for k in 1..<n {
                let q = a + (b - a) * (Float(k) / Float(n))
                p.rod(from: q + [0, 0.02, 0], to: q + [0, height * 0.45, 0], radius: 0.012, P.wood, segments: 5)
            }
        }
        return p
    }

    /// A wall clock reading ten to nine, for a back wall at z = 0.
    static func clock() -> Parts {
        var p = Parts()
        let face = MeshMath.cylinder(height: 0.04, radius: 0.22, segments: 18, bevel: 0.01)
        p.add(face, P.paper, at: [0, 0, 0.03], rotation: pitch(90))
        p.add(MeshMath.torus(radius: 0.23, tube: 0.035, segments: 18, sides: 5), P.wood, at: [0, 0, 0.04], rotation: pitch(90))
        for k in 0..<12 {
            let a = Float(k) * .pi / 6
            p.box([0.016, 0.04, 0.01], P.wood, at: [0.18 * sin(a), 0.18 * cos(a), 0.055], bevel: 0.003,
                  rotation: roll(-a * 180 / .pi))
        }
        let hour: Float = (8 + 50.0 / 60) / 12 * 360, minute: Float = 50 / 60 * 360
        p.box([0.022, 0.11, 0.01], P.wood, at: [0.055 * sin(hour * .pi / 180), 0.055 * cos(hour * .pi / 180), 0.065],
              bevel: 0.004, rotation: roll(-hour))
        p.box([0.016, 0.16, 0.01], P.wood, at: [0.08 * sin(minute * .pi / 180), 0.08 * cos(minute * .pi / 180), 0.07],
              bevel: 0.004, rotation: roll(-minute))
        return p
    }

    static func bench(width: Float = 1.1) -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] { p.box([0.08, 0.42, 0.36], P.wood, at: [sx * (width / 2 - 0.08), 0.21, 0]) }
        p.box([width, 0.06, 0.42], P.wood, at: [0, 0.45, 0])
        p.box([width - 0.1, 0.06, 0.36], P.velvet, at: [0, 0.51, 0], bevel: 0.025)
        return p
    }

    /// Window frame for an opening `width` x `height` (centre at the origin) in a wall facing +Z.
    static func window(width: Float, height: Float) -> Parts {
        var p = Parts()
        let f: Float = 0.06
        p.box([width + 2 * f, f, 0.2], P.wood, at: [0, height / 2 + f / 2, 0])
        p.box([width + 2 * f, f, 0.2], P.wood, at: [0, -height / 2 - f / 2, 0])
        p.box([f, height, 0.2], P.wood, at: [-width / 2 - f / 2, 0, 0])
        p.box([f, height, 0.2], P.wood, at: [width / 2 + f / 2, 0, 0])
        p.box([0.03, height, 0.05], P.wood, at: [0, 0, 0], bevel: 0.008)
        p.box([width, 0.03, 0.05], P.wood, at: [0, height * 0.1, 0], bevel: 0.008)
        p.box([width + 0.24, 0.05, 0.3], P.trim, at: [0, -height / 2 - f - 0.025, 0.06])
        return p
    }

    // MARK: Evidence (built at 1:1, scaled by `evidenceScale` where placed)

    /// The gift shop till log: a brass-bound ledger with a velvet ribbon.
    static func tillLog() -> Parts {
        var p = Parts()
        p.box([0.3, 0.014, 0.22], P.brass, at: [0, 0.007, 0], bevel: 0.004)
        p.box([0.285, 0.036, 0.205], P.paper, at: [0.004, 0.032, 0], bevel: 0.004)
        p.box([0.3, 0.014, 0.22], P.brass, at: [0, 0.057, 0], bevel: 0.004)
        p.box([0.03, 0.066, 0.226], P.brass, at: [-0.145, 0.032, 0], bevel: 0.006)
        p.box([0.022, 0.004, 0.08], P.velvet, at: [0.06, 0.066, 0.13], bevel: 0.001, rotation: pitch(-40))
        return p
    }

    /// The key cabinet log: a brass clipboard with a paper sheet and a pencil.
    static func keyLog() -> Parts {
        var p = Parts()
        p.box([0.24, 0.012, 0.32], P.brass, at: [0, 0.006, 0], bevel: 0.004)
        p.box([0.2, 0.004, 0.26], P.paper, at: [0, 0.014, 0.012], bevel: 0.001)
        for k in 0..<6 {
            p.box([0.14, 0.002, 0.008], P.velvet, at: [-0.01, 0.017, -0.06 + Float(k) * 0.035], bevel: 0.0005)
        }
        p.box([0.1, 0.03, 0.045], P.brass, at: [0, 0.027, -0.135], bevel: 0.008)
        p.rod(from: [0.07, 0.022, -0.06], to: [0.1, 0.022, 0.12], radius: 0.007, P.wood, segments: 6)
        return p
    }

    /// The coat-check ticket on a brass spike, with a velvet stamp mark.
    static func coatTicket() -> Parts {
        var p = Parts()
        p.post(radius: 0.065, height: 0.022, P.brass, base: .zero, segments: 12)
        p.add(MeshMath.lathe(profile: [[0, 0], [0.008, 0], [0, 0.2]], segments: 8), P.brass, at: [0, 0.022, 0])
        p.box([0.1, 0.004, 0.06], P.paper, at: [0, 0.06, 0], bevel: 0.001, rotation: yaw(10) * roll(4))
        p.box([0.1, 0.004, 0.06], P.paper, at: [0, 0.075, 0], bevel: 0.001, rotation: yaw(-14) * roll(-3))
        p.box([0.11, 0.004, 0.065], P.paper, at: [0, 0.09, 0], bevel: 0.001, rotation: yaw(28) * pitch(-6))
        p.box([0.04, 0.002, 0.024], P.velvet, at: [0.022, 0.093, 0.012], bevel: 0.0005, rotation: yaw(28) * pitch(-6))
        return p
    }

    /// The board sale memo in a brass letter tray, sealed with velvet wax.
    static func saleMemo() -> Parts {
        var p = Parts()
        p.box([0.34, 0.012, 0.26], P.brass, at: [0, 0.006, 0], bevel: 0.004)
        for sx: Float in [-1, 1] { p.box([0.012, 0.035, 0.26], P.brass, at: [sx * 0.164, 0.0175, 0], bevel: 0.004) }
        p.box([0.34, 0.035, 0.012], P.brass, at: [0, 0.0175, -0.124], bevel: 0.004)
        p.box([0.21, 0.008, 0.28], P.paper, at: [0.0, 0.017, 0.02], bevel: 0.002, rotation: yaw(-7))
        p.box([0.21, 0.008, 0.28], P.paper, at: [0.01, 0.026, 0.03], bevel: 0.002, rotation: yaw(5))
        p.post(radius: 0.022, height: 0.01, P.velvet, base: [0.05, 0.03, 0.12], segments: 10)
        return p
    }

    /// The Halley lens: brass cell with a glass disc, standing upright (disc facing +Z). Origin at its centre.
    static let lensRadius: Float = 0.12
    static func lens() -> Parts {
        var p = Parts()
        let r = lensRadius
        let cell = MeshMath.lathe(profile: [[r - 0.025, -0.03], [r, -0.03], [r + 0.008, -0.015], [r + 0.008, 0.015],
                                            [r, 0.03], [r - 0.025, 0.03], [r - 0.025, -0.03]], segments: 20)
        p.add(cell, P.brass, rotation: pitch(90))
        p.add(MeshMath.cylinder(height: 0.02, radius: r - 0.02, segments: 20, bevel: 0.006), P.glass, rotation: pitch(90))
        p.box([0.05, 0.04, 0.03], P.brass, at: [0, r + 0.02, 0], bevel: 0.008)
        return p
    }
}

/// Small deterministic generator (xorshift) so the art is identical on every build.
struct SeededRandom {
    private var state: UInt32
    init(seed: UInt32) { state = seed == 0 ? 0x9E37_79B9 : seed }
    /// Uniform in 0..<1.
    mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return Float(state % 1_000_000) / 1_000_000
    }
}
