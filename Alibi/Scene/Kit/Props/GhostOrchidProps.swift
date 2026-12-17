// Scene/Kit/Props/GhostOrchidProps.swift
// The Ghost Orchid's furniture, plants, containers and prize (PLAN-GAME 4.2). Owned by DIO-orchid.
// Same conventions as `PropBuilder`: each prop is built in its own space, origin at the centre of its footprint
// on the surface it stands on, +Y up, its front facing +Z. A namespace of its own so no other diorama's props can
// collide with these names. Brass appears only where it is a fitting too small to read as "tap me".
import Foundation
import simd

enum GhostOrchidProps {
    typealias P = Palette

    // MARK: Materials this case gives a role

    /// Terracotta pots and chimney pots: the mid skin tone is the warm clay the theme lacks.
    static let terracotta = Palette.skinMid
    /// The Orchid Room's blue show pots.
    static let showBlue = Palette.coat(.coat8)
    /// New growth, lit leaves; the theme's velvet is the darker, older foliage.
    static let leafBright = Palette.coat(.coat5)
    static let leaf = Palette.velvet
    /// Cast iron: the boiler, the coal.
    static let iron = Palette.floor

    static func yaw(_ deg: Float) -> simd_quatf { MeshMath.rotation(yaw: deg) }
    static func pitch(_ deg: Float) -> simd_quatf { MeshMath.rotation(pitch: deg) }
    static func roll(_ deg: Float) -> simd_quatf { MeshMath.rotation(roll: deg) }

    // MARK: Foliage

    /// A leaf, frond or strap blade: a ribbon from `base` heading at `yawDegrees` (from +Z towards +X), rising at
    /// `riseDegrees`, sagging by `droop` of its length at the tip, widest a third of the way out and pointed at
    /// both ends. `fold` lifts the midrib (a fraction of the half-width) so the blade reads as a V. Two-sided.
    static func blade(base: SIMD3<Float>, yawDegrees: Float, riseDegrees: Float, length: Float, width: Float,
                      droop: Float, fold: Float = 0, segments: Int = 4) -> Mesh {
        let yawR = yawDegrees * .pi / 180, rise = riseDegrees * .pi / 180
        let heading = SIMD3<Float>(sin(yawR), 0, cos(yawR))
        let start = heading * cos(rise) + SIMD3<Float>(0, sin(rise), 0)
        let side = simd_normalize(simd_cross([0, 1, 0], heading))
        func point(_ t: Float) -> SIMD3<Float> { base + start * (length * t) - SIMD3<Float>(0, droop * length * t * t, 0) }
        func halfWidth(_ t: Float) -> Float { width / 2 * sin(.pi * powf(t, 0.6)) }
        var m = Mesh()
        func face(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>) {
            let n = simd_cross(c - a, d - b)
            guard simd_length(n) > 1e-9 else { return }
            m.addQuad(a, b, c, d, normal: n)
            m.addQuad(a, d, c, b, normal: -n)
        }
        var previous: (l: SIMD3<Float>, mid: SIMD3<Float>, r: SIMD3<Float>)?
        for i in 0...segments {
            let t = Float(i) / Float(segments)
            let p = point(t)
            let tangent = simd_normalize(point(min(t + 0.01, 1)) - point(max(t - 0.01, 0)))
            let up = simd_normalize(simd_cross(tangent, side))
            let w = halfWidth(t)
            let current = (l: p - side * w, mid: p + up * (fold * w), r: p + side * w)
            if let prev = previous {
                face(prev.l, prev.mid, current.mid, current.l)
                face(prev.mid, prev.r, current.r, current.mid)
            }
            previous = current
        }
        return m
    }

    /// A crown of fronds from `centre`, spread evenly around with seeded jitter. Older fronds (velvet) droop,
    /// the youngest (bright) stand up in the middle.
    static func crown(_ p: inout Parts, centre: SIMD3<Float>, count: Int, length: Float, width: Float,
                      rise: ClosedRange<Float>, droop: Float, fold: Float, seed: UInt32, young: Int = 2,
                      segments: Int = 5) {
        var rng = SeededRandom(seed: seed)
        for i in 0..<count {
            let yawDeg = Float(i) * 360 / Float(count) + (rng.next() - 0.5) * 24
            let r = rise.lowerBound + (rise.upperBound - rise.lowerBound) * rng.next()
            let l = length * (0.82 + 0.3 * rng.next())
            p.add(blade(base: centre, yawDegrees: yawDeg, riseDegrees: r, length: l, width: width, droop: droop,
                        fold: fold, segments: segments), leaf)
        }
        for i in 0..<young {
            let yawDeg = Float(i) * 360 / Float(max(young, 1)) + 40 + rng.next() * 30
            p.add(blade(base: centre, yawDegrees: yawDeg, riseDegrees: 68, length: length * 0.55, width: width * 0.7,
                        droop: droop * 0.3, fold: fold, segments: 3), leafBright)
        }
    }

    /// A palm in a banded teak tub; the trunk leans a little and carries leaf scars, the crown at `height`.
    static func palm(height: Float, spread: Float = 1.2, fronds: Int = 10, lean: Float = 0.12, seed: UInt32) -> Parts {
        var p = tub(width: 0.62, height: 0.55)
        let tubTop: Float = 0.55
        let rings = 7
        var last = SIMD3<Float>(0, tubTop - 0.04, 0)
        for k in 1...rings {
            let t = Float(k) / Float(rings)
            let next = SIMD3<Float>(lean * t * t * 1.4, tubTop + (height - tubTop) * t, lean * 0.4 * t)
            let r = 0.1 - 0.035 * t
            p.rod(from: last, to: next, radius: r, P.wood, segments: 8)
            p.add(MeshMath.cylinder(height: 0.05, radius: r + 0.018, segments: 8), P.wood, at: next - [0, 0.04, 0])
            last = next
        }
        crown(&p, centre: last, count: fronds, length: spread, width: 0.42, rise: 18...46, droop: 0.95, fold: 0.45,
              seed: seed, young: 2, segments: 5)
        return p
    }

    /// A square teak planting tub with two pale bands and a compost top.
    static func tub(width: Float, height: Float) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [width * 0.4, 0], [width * 0.5, height], [0, height]], segments: 4,
                             startAngle: .pi / 4), P.wood)
        for y in [height * 0.22, height * 0.8] {
            let r = width * (0.4 + 0.1 * y / height) + 0.012
            p.add(MeshMath.lathe(profile: [[r - 0.02, -0.025], [r, -0.025], [r, 0.025], [r - 0.02, 0.025],
                                           [r - 0.02, -0.025]], segments: 4, startAngle: .pi / 4), P.trim, at: [0, y, 0])
        }
        return p
    }

    /// A tree fern: a thick fibrous trunk and a wide crown of finely arching fronds.
    static func treeFern(height: Float, seed: UInt32) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.2, 0], [0.16, 0.25], [0.13, height * 0.6], [0.15, height],
                                       [0, height]], segments: 9), P.wood)
        crown(&p, centre: [0, height, 0], count: 11, length: 1.05, width: 0.34, rise: 10...38, droop: 1.15, fold: 0.15,
              seed: seed, young: 3)
        return p
    }

    /// A low clump of ferns arching out of a stone or a pot.
    static func fernClump(radius: Float, seed: UInt32, inPot: Bool = false) -> Parts {
        var p = Parts()
        var base: Float = 0.02
        if inPot {
            p.add(pot(radius: radius * 0.42, height: radius * 0.55), terracotta)
            base = radius * 0.5
        }
        crown(&p, centre: [0, base, 0], count: 8, length: radius * 1.15, width: radius * 0.42, rise: 32...62,
              droop: 1.1, fold: 0.1, seed: seed, young: 2, segments: 4)
        return p
    }

    /// A flower pot (tapered, with a rim) of `radius` at the rim, standing on y 0.
    static func pot(radius: Float, height: Float) -> Mesh {
        MeshMath.lathe(profile: [[0, 0], [radius * 0.72, 0], [radius * 0.92, height * 0.82], [radius, height],
                                 [radius * 0.86, height], [0, height * 0.9]], segments: 8)
    }

    /// Fernery rockwork: pale tufa boulders piled against the back wall with ferns rooted in the top.
    static func rockwork(seed: UInt32) -> Parts {
        var p = Parts()
        var rng = SeededRandom(seed: seed)
        let stones: [(SIMD3<Float>, SIMD3<Float>)] = [
            ([-0.55, 0.22, 0], [0.6, 0.44, 0.5]), ([0.05, 0.3, -0.05], [0.7, 0.6, 0.55]), ([0.62, 0.18, 0.04], [0.5, 0.36, 0.45]),
            ([-0.15, 0.66, -0.1], [0.45, 0.3, 0.4]), ([0.36, 0.06, 0.3], [0.3, 0.12, 0.22]),
        ]
        for (centre, size) in stones {
            p.add(MeshMath.box(size: size, bevel: 0.06), P.trim, at: centre,
                  rotation: yaw(rng.next() * 40 - 20) * roll(rng.next() * 10 - 5))
        }
        p.append(fernClump(radius: 0.3, seed: seed &+ 1), at: [-0.55, 0.44, 0])
        p.append(fernClump(radius: 0.26, seed: seed &+ 2), at: [-0.1, 0.8, -0.1])
        p.append(fernClump(radius: 0.22, seed: seed &+ 3), at: [0.62, 0.36, 0.04])
        return p
    }

    /// A small pool sunk in the fernery floor: a pale stone kerb round still, dark water, a fern at its edge.
    static func pool(width: Float, depth: Float) -> Parts {
        var p = Parts()
        let k: Float = 0.1, h: Float = 0.16
        p.block(from: [-width / 2, 0, -depth / 2], to: [width / 2, h, -depth / 2 + k], P.trim, bevel: 0.02)
        p.block(from: [-width / 2, 0, depth / 2 - k], to: [width / 2, h, depth / 2], P.trim, bevel: 0.02)
        for sx: Float in [-1, 1] {
            p.block(from: [sx * width / 2 - (sx > 0 ? k : 0), 0, -depth / 2 + k], to: [sx * width / 2 + (sx < 0 ? k : 0), h, depth / 2 - k],
                    P.trim, bevel: 0.02)
        }
        p.box([width - 2 * k, 0.02, depth - 2 * k], iron, at: [0, h - 0.05, 0], bevel: 0)
        p.append(fernClump(radius: 0.24, seed: 71), at: [width / 2 - 0.05, h, -depth / 2 + 0.05])
        return p
    }

    /// A stack of nested terracotta pots on the floor.
    static func potStack(count: Int) -> Parts {
        var p = Parts()
        for k in 0..<count { p.add(pot(radius: 0.12, height: 0.17), terracotta, at: [0, Float(k) * 0.045, 0]) }
        return p
    }

    /// A clipped bay cone in a terracotta pot.
    static func bayCone(height: Float) -> Parts {
        var p = Parts()
        p.add(pot(radius: 0.22, height: 0.32), terracotta)
        p.add(MeshMath.lathe(profile: [[0, 0.3], [0.28, 0.36], [0.24, 0.3 + height * 0.45], [0.03, 0.3 + height],
                                       [0, 0.3 + height]], segments: 9), leaf)
        return p
    }

    // MARK: Orchids

    /// The ghost orchid's flower: a pale, flat five-pointed star with two long trailing tendrils (its "legs"),
    /// facing +Z and seen from both sides.
    static func ghostFlower(size: Float) -> Mesh {
        var m = Mesh()
        func twoSided(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
            m.addTriangle(a, b, c, normal: [0, 0, 1])
            m.addTriangle(a, c, b, normal: [0, 0, -1])
        }
        let rim = (0..<10).map { k -> SIMD3<Float> in
            let a = Float(k) * .pi / 5 + .pi / 2
            let r = k % 2 == 0 ? size : size * 0.34
            return [r * cos(a), r * sin(a), 0]
        }
        for k in 0..<10 { twoSided(.zero, rim[k], rim[(k + 1) % 10]) }
        for sx: Float in [-1, 1] {
            let a = SIMD3<Float>(sx * size * 0.12, -size * 0.2, 0), b = SIMD3<Float>(sx * size * 0.32, -size * 0.25, 0)
            let c = SIMD3<Float>(sx * size * 0.9, -size * 2.3, -size * 0.3), d = SIMD3<Float>(sx * size * 0.78, -size * 2.3, -size * 0.3)
            twoSided(a, b, c)
            twoSided(a, c, d)
        }
        return m
    }

    /// An orchid in a pot: strap leaves, a stake and an arching spike of pale flowers. `scale` 1 is a show plant.
    static func orchid(potMaterial: MaterialSpec, flowers: Int, scale: Float = 1, seed: UInt32) -> Parts {
        var p = Parts()
        var rng = SeededRandom(seed: seed)
        let potH: Float = 0.15 * scale, potR: Float = 0.085 * scale
        p.add(pot(radius: potR, height: potH), potMaterial)
        // White bark on top, as only the Orchid Room uses.
        p.add(MeshMath.cylinder(height: 0.012, radius: potR * 0.86, segments: 10), P.paper, at: [0, potH * 0.92, 0])
        for i in 0..<3 {
            p.add(blade(base: [0, potH * 0.95, 0], yawDegrees: Float(i) * 120 + 30 + rng.next() * 30, riseDegrees: 22,
                        length: 0.21 * scale, width: 0.08 * scale, droop: 0.55, fold: 0.3, segments: 2), leaf)
        }
        // Stake and spike.
        let top = SIMD3<Float>(0.02, potH + 0.32 * scale, 0)
        p.rod(from: [0, potH * 0.9, 0], to: top, radius: 0.005 * scale, P.wood, segments: 4)
        let tip = top + SIMD3<Float>(0.16, -0.04, 0.05) * scale
        p.rod(from: top - [0, 0.04 * scale, 0], to: top + [0.07 * scale, 0.02 * scale, 0.02 * scale],
              radius: 0.004 * scale, leafBright, segments: 4)
        p.rod(from: top + [0.07 * scale, 0.02 * scale, 0.02 * scale], to: tip, radius: 0.004 * scale, leafBright,
              segments: 4)
        for k in 0..<flowers {
            let t = (Float(k) + 0.6) / Float(flowers)
            let at = top + (tip - top) * t + SIMD3<Float>(0, -0.03 * scale * t, 0.02 * scale)
            p.add(ghostFlower(size: 0.036 * scale * (1 - 0.25 * t)), P.paper, at: at, rotation: yaw(-10 + 25 * t) * roll(8))
        }
        return p
    }

    /// A glass bell jar on a teak foot, open at the bottom; `height` includes the knob.
    static func bellJar(radius: Float, height: Float) -> Parts {
        var p = Parts()
        let shoulder = height * 0.62, crown = height - 0.03
        var outer: [SIMD2<Float>] = [[radius, 0], [radius, shoulder]]
        for k in 1...5 {
            let a = Float(k) / 5 * .pi / 2
            outer.append([radius * cos(a), shoulder + (crown - shoulder) * sin(a)])
        }
        let t: Float = 0.006
        let inner = outer.reversed().map { SIMD2<Float>(max($0.x - t, 0), max($0.y - t, 0)) }
        p.add(MeshMath.lathe(profile: outer + inner + [outer[0]], segments: 16), P.glass)
        p.add(MeshMath.lathe(profile: [[0, 0], [0.025, 0], [0.032, 0.02], [0, 0.034]], segments: 8), P.glass,
              at: [0, crown - 0.004, 0])
        p.add(MeshMath.cylinder(height: 0.022, radius: radius + 0.025, segments: 16, bevel: 0.006), P.wood,
              at: [0, -0.011, 0])
        return p
    }

    /// The true Thornfield ghost orchid in its blue show pot under a bell jar. Origin at its centre, as the reveal
    /// raises and displays the prize by its centre.
    static let prizeHeight: Float = 0.42
    static func prize() -> Parts {
        var p = Parts()
        p.append(bellJar(radius: 0.15, height: prizeHeight - 0.022), at: [0, 0.022, 0])
        p.append(orchid(potMaterial: showBlue, flowers: 4, scale: 0.85, seed: 77), at: [-0.03, 0.022, 0])
        var centred = Parts()
        centred.append(p, at: [0, -prizeHeight / 2, 0])
        return centred
    }

    // MARK: Glasshouse fittings

    /// Glazing bars for a wall opening `width` x `height` (centre at the origin) in a wall facing +Z: slender pale
    /// bars `bays` across and a transom a quarter of the way down. The night shows between the bars; the kit's
    /// glass is lamp-tinted, and a sheet of it here reads as amber panelling, so a sheet is optional.
    static func glazing(width: Float, height: Float, bays: Int, glass: Bool = false) -> Parts {
        var p = Parts()
        let f: Float = 0.045, d: Float = 0.16
        p.box([width + 2 * f, f, d], P.trim, at: [0, height / 2 + f / 2, 0], bevel: 0.008)
        p.box([width + 2 * f, f * 1.4, d + 0.06], P.trim, at: [0, -height / 2 - f * 0.7, 0.03], bevel: 0.01)
        for sx: Float in [-1, 1] { p.box([f, height, d], P.trim, at: [sx * (width / 2 + f / 2), 0, 0], bevel: 0.008) }
        for k in 1..<bays {
            let x = -width / 2 + width * Float(k) / Float(bays)
            p.box([0.022, height, 0.05], P.trim, at: [x, 0, 0], bevel: 0)
        }
        p.box([width, 0.022, 0.05], P.trim, at: [0, height * 0.25, 0], bevel: 0)
        if glass { p.box([width, height, 0.008], P.glass, at: [0, 0, -0.03], bevel: 0) }
        return p
    }

    /// Victorian hot-water pipes: two runs along x on brackets, `length` long, for a back wall at z = 0.
    static func heatingPipes(length: Float) -> Parts {
        var p = Parts()
        let x0 = -length / 2, x1 = length / 2
        for (y, z) in [(Float(0.2), Float(0.13)), (0.36, 0.11)] {
            p.rod(from: [x0, y, z], to: [x1, y, z], radius: 0.045, P.trim, segments: 8)
        }
        let n = max(2, Int(length / 0.9))
        for k in 0...n {
            let x = x0 + 0.1 + (length - 0.2) * Float(k) / Float(n)
            p.box([0.05, 0.42, 0.05], P.trim, at: [x, 0.21, 0.03], bevel: 0)
        }
        return p
    }

    /// A slatted garden bench with pale iron ends. Seat top at `benchSeat`.
    static let benchSeat: Float = 0.46
    static func gardenBench(width: Float) -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] {
            let x = sx * (width / 2 - 0.05)
            p.box([0.05, 0.44, 0.06], P.trim, at: [x, 0.22, 0.17], bevel: 0)
            p.box([0.05, 0.84, 0.06], P.trim, at: [x, 0.42, -0.17], bevel: 0)
            p.box([0.05, 0.05, 0.42], P.trim, at: [x, 0.42, 0], bevel: 0)
        }
        for k in 0..<4 {
            p.box([width, 0.028, 0.085], P.wood, at: [0, benchSeat - 0.014, -0.15 + Float(k) * 0.1], bevel: 0)
        }
        for k in 0..<3 {
            p.box([width, 0.075, 0.025], P.wood, at: [0, 0.6 + Float(k) * 0.1, -0.19], bevel: 0, rotation: pitch(-8))
        }
        return p
    }

    /// Slatted staging in `tiers` steps rising towards the back, `depth` deep, with potted plants on each tier.
    /// `orchids` fills it with show orchids in blue pots, else ferns in terracotta. Plants within `clearCentre`
    /// of the middle are left out, so something can be set down there.
    static func staging(width: Float, depth: Float, tiers: Int, firstTop: Float, step: Float, orchids: Bool,
                        seed: UInt32, clearCentre: Float = 0) -> Parts {
        var p = Parts()
        var rng = SeededRandom(seed: seed)
        let tierDepth = depth / Float(tiers)
        for t in 0..<tiers {
            let top = firstTop + step * Float(t)
            let z = depth / 2 - tierDepth * (Float(t) + 0.5)
            for k in 0..<3 {
                p.box([width, 0.025, tierDepth / 3 - 0.02], P.wood,
                      at: [0, top - 0.0125, z - tierDepth / 3 + Float(k) * tierDepth / 3], bevel: 0)
            }
            for sx: Float in [-1, 1] {
                p.box([0.05, top, 0.05], P.wood, at: [sx * (width / 2 - 0.04), top / 2, z + tierDepth / 2 - 0.05], bevel: 0)
                p.box([0.05, top, 0.05], P.wood, at: [sx * (width / 2 - 0.04), top / 2, z - tierDepth / 2 + 0.05], bevel: 0)
            }
            p.box([width, 0.04, 0.03], P.trim, at: [0, top - 0.06, z + tierDepth / 2 - 0.02], bevel: 0)
            let count = max(2, Int(width / 0.6))
            for k in 0..<count {
                let x = -width / 2 + width * (Float(k) + 0.5) / Float(count) + (rng.next() - 0.5) * 0.08
                let s = rng.next()
                if abs(x) < clearCentre { continue }
                if orchids {
                    p.append(orchid(potMaterial: s < 0.75 ? showBlue : terracotta, flowers: s < 0.4 ? 3 : 2,
                                    scale: 1.0 + 0.25 * rng.next(), seed: seed &+ UInt32(t * 31 + k)),
                             at: [x, top, z], rotation: yaw(rng.next() * 360))
                } else {
                    p.append(fernClump(radius: 0.16 + 0.06 * s, seed: seed &+ UInt32(t * 31 + k), inPot: true),
                             at: [x, top, z])
                }
            }
        }
        return p
    }

    /// The Best in Show stand: a broad teak step and a cloth-draped pedestal. The prize's place is the pedestal's
    /// top; the step holds the lookalike and its label.
    static let standStepTop: Float = 0.28
    static let standTop: Float = 0.94
    static let standStep = SIMD2<Float>(1.3, 0.72)
    static func showStand() -> Parts {
        var p = Parts()
        p.box([standStep.x, standStepTop, standStep.y], P.wood, at: [0, standStepTop / 2, 0], bevel: 0.02)
        p.box([standStep.x + 0.04, 0.03, standStep.y + 0.04], P.trim, at: [0, standStepTop - 0.015, 0], bevel: 0.008)
        // Pedestal, then the cloth over it with a deep skirt and a paper rosette card on the front.
        p.box([0.42, standTop - standStepTop - 0.02, 0.42], P.wood, at: [0.1, (standTop + standStepTop) / 2 - 0.01, -0.06])
        p.box([0.52, 0.03, 0.52], leaf, at: [0.1, standTop - 0.015, -0.06], bevel: 0.01)
        p.box([0.53, 0.26, 0.53], leaf, at: [0.1, standTop - 0.15, -0.06], bevel: 0.01)
        p.add(MeshMath.torus(radius: 0.055, tube: 0.016, segments: 12, sides: 4), P.paper,
              at: [0.1, standTop - 0.16, 0.215], rotation: pitch(90))
        for sx: Float in [-1, 1] {
            p.box([0.03, 0.12, 0.006], P.paper, at: [0.1 + sx * 0.025, standTop - 0.27, 0.215], bevel: 0,
                  rotation: roll(sx * 12))
        }
        return p
    }

    /// The place on the stand where the prize stands (stand space).
    static let standPrizeSpot = SIMD3<Float>(0.1, standTop, -0.06)

    /// An iron gallery railing along x from `x0` to `x1`, in pale trim.
    static func ironRailing(from x0: Float, to x1: Float, height: Float = 0.85) -> Parts {
        var p = Parts()
        p.box([x1 - x0, 0.04, 0.06], P.trim, at: [(x0 + x1) / 2, height, 0], bevel: 0)
        p.box([x1 - x0, 0.025, 0.03], P.trim, at: [(x0 + x1) / 2, 0.12, 0], bevel: 0)
        let n = max(2, Int((x1 - x0) / 0.24))
        for k in 0...n {
            let x = x0 + (x1 - x0) * Float(k) / Float(n)
            let big = k % 4 == 0
            p.box([big ? 0.045 : 0.016, height, big ? 0.045 : 0.016], P.trim, at: [x, height / 2, 0], bevel: 0)
        }
        return p
    }

    /// A hanging basket on three chains from `ceiling`, trailing fern.
    static func hangingBasket(ceiling: Float, drop: Float, seed: UInt32) -> Parts {
        var p = Parts()
        let y = ceiling - drop
        p.add(MeshMath.lathe(profile: [[0, 0], [0.12, 0.02], [0.2, 0.16], [0.17, 0.16], [0, 0.06]], segments: 10),
              P.wood, at: [0, y, 0])
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3
            p.rod(from: [0.18 * sin(a), y + 0.16, 0.18 * cos(a)], to: [0, ceiling, 0], radius: 0.006, P.trim, segments: 4)
        }
        crown(&p, centre: [0, y + 0.14, 0], count: 7, length: 0.42, width: 0.16, rise: -10...20, droop: 1.6, fold: 0,
              seed: seed, young: 1, segments: 4)
        return p
    }

    /// The long gallery planter: a teak trough, raked so its front is lower than its back and ends (a close-up
    /// from the walkway still sees into it), with soil inside, ferns at both ends and space in the middle for the
    /// moss mat (the opening). The soil's top is at `planterSoil`.
    static let planterSize = SIMD3<Float>(1.7, 0.46, 0.42)
    static let planterFront: Float = 0.26
    static let planterSoil: Float = 0.27
    static func planterTrough() -> Parts {
        var p = Parts()
        let s = planterSize, t: Float = 0.04
        p.block(from: [-s.x / 2, 0.06, -s.z / 2], to: [s.x / 2, 0.06 + t, s.z / 2], P.wood, bevel: 0.01)
        p.block(from: [-s.x / 2, 0.06, s.z / 2 - t], to: [s.x / 2, planterFront, s.z / 2], P.wood, bevel: 0.01)
        p.block(from: [-s.x / 2, 0.06, -s.z / 2], to: [s.x / 2, s.y, -s.z / 2 + t], P.wood, bevel: 0.01)
        for sx: Float in [-1, 1] {
            let end = MeshMath.extrude(outline: [[-s.z / 2, 0.06], [s.z / 2, 0.06], [s.z / 2, planterFront], [-s.z / 2, s.y]],
                                       depth: t)
            p.add(end, P.wood, at: [sx * (s.x / 2 - t / 2), 0, 0], rotation: yaw(-90))
            p.box([0.08, 0.06, s.z - 0.04], P.trim, at: [sx * (s.x / 2 - 0.1), 0.03, 0], bevel: 0)
        }
        p.box([s.x - 2 * t, 0.02, s.z - 2 * t], P.wood, at: [0, planterSoil - 0.01, 0], bevel: 0)
        p.box([s.x + 0.02, 0.025, 0.05], P.trim, at: [0, planterFront - 0.04, s.z / 2 + 0.01], bevel: 0)
        for sx: Float in [-1, 1] {
            p.append(fernClump(radius: 0.32, seed: sx < 0 ? 41 : 43), at: [sx * 0.58, planterSoil, 0])
        }
        return p
    }

    /// The moss mat that hides the pen, in planter space (it rests on the soil in the middle of the trough).
    static func mossMat() -> Parts {
        var p = Parts()
        p.box([0.66, 0.07, 0.32], leaf, at: [0, planterSoil + 0.035, 0], bevel: 0.025)
        p.box([0.4, 0.05, 0.2], leafBright, at: [0.06, planterSoil + 0.085, 0.02], bevel: 0.02, rotation: yaw(8))
        return p
    }

    /// Glass shards and a fallen bar under a cracked pane, lying on the floor.
    static func brokenPane() -> Parts {
        var p = Parts()
        for (at, turn, s) in [(SIMD3<Float>(0, 0.004, 0), Float(20), Float(0.16)), ([0.18, 0.004, 0.08], -35, 0.11),
                              ([-0.12, 0.004, 0.12], 70, 0.08)] {
            p.add(MeshMath.extrude(outline: [[-s, -s * 0.4], [s, -s * 0.2], [s * 0.1, s * 0.6]], depth: 0.008), P.glass,
                  at: at, rotation: yaw(turn) * pitch(-90))
        }
        return p
    }

    // MARK: Boiler Room

    /// The boiler: an iron shell on a brick setting, its end plate facing the room with a glowing fire door,
    /// a gauge, a valve wheel and a steam pipe; the flue leaves at the back. Its axis runs along z.
    static let boilerRadius: Float = 0.5
    static let boilerLength: Float = 1.5
    static let boilerAxisY: Float = 0.95
    static func boiler() -> Parts {
        var p = Parts()
        let r = boilerRadius, len = boilerLength, y = boilerAxisY
        // Brick setting.
        p.block(from: [-r - 0.18, 0, -len / 2 - 0.05], to: [r + 0.18, y - 0.1, len / 2 - 0.05], P.wall, bevel: 0.02)
        p.box([2 * r + 0.42, 0.06, len + 0.02], P.trim, at: [0, y - 0.1, -0.05], bevel: 0.01)
        // Shell, front plate with rivet ring, the fire door glowing under it.
        p.add(MeshMath.cylinder(height: len, radius: r, segments: 16, bevel: 0.02), iron, at: [0, y, -0.05],
              rotation: pitch(90))
        p.add(MeshMath.cylinder(height: 0.05, radius: r + 0.03, segments: 16, bevel: 0.01), iron,
              at: [0, y, len / 2 - 0.04], rotation: pitch(90))
        p.add(MeshMath.torus(radius: r - 0.04, tube: 0.014, segments: 16, sides: 4), P.trim, at: [0, y, len / 2 - 0.01],
              rotation: pitch(90))
        p.box([0.42, 0.3, 0.04], P.trim, at: [0, y - 0.62, len / 2 - 0.02], bevel: 0.01)
        p.box([0.32, 0.2, 0.03], P.glow, at: [0, y - 0.62, len / 2 + 0.005], bevel: 0)
        for k in 0..<4 {
            p.box([0.3, 0.012, 0.012], iron, at: [0, y - 0.7 + Float(k) * 0.05, len / 2 + 0.024], bevel: 0)
        }
        // Gauge on a stalk, the valve wheel, the steam pipe up to the ceiling and the flue to the back.
        p.rod(from: [0.22, y + r - 0.05, len / 2 - 0.15], to: [0.22, y + r + 0.22, len / 2 - 0.15], radius: 0.018, P.trim)
        p.add(MeshMath.cylinder(height: 0.04, radius: 0.08, segments: 12), P.trim, at: [0.22, y + r + 0.3, len / 2 - 0.15],
              rotation: pitch(90))
        p.add(MeshMath.cylinder(height: 0.01, radius: 0.065, segments: 12), P.paper, at: [0.22, y + r + 0.3, len / 2 - 0.125],
              rotation: pitch(90))
        p.box([0.008, 0.05, 0.004], iron, at: [0.235, y + r + 0.31, len / 2 - 0.118], bevel: 0, rotation: roll(-35))
        p.add(MeshMath.torus(radius: 0.11, tube: 0.014, segments: 12, sides: 4), P.trim, at: [-0.24, y + 0.18, len / 2 + 0.06],
              rotation: pitch(90))
        p.rod(from: [-0.35, y + 0.18, len / 2 + 0.06], to: [-0.13, y + 0.18, len / 2 + 0.06], radius: 0.01, P.trim, segments: 4)
        p.rod(from: [-0.24, y + 0.07, len / 2 + 0.06], to: [-0.24, y + 0.29, len / 2 + 0.06], radius: 0.01, P.trim, segments: 4)
        p.rod(from: [-0.24, y + 0.18, len / 2 - 0.02], to: [-0.24, y + 0.18, len / 2 + 0.06], radius: 0.02, P.trim, segments: 6)
        p.rod(from: [0, y + r - 0.02, 0.1], to: [0, 2.8, 0.1], radius: 0.05, P.trim)
        p.add(MeshMath.cylinder(height: 0.12, radius: 0.08, segments: 10), P.trim, at: [0, y + r + 0.06, 0.1])
        p.rod(from: [0, y + 0.2, -len / 2 - 0.02], to: [0, y + 0.2, -len / 2 - 0.3], radius: 0.13, iron, segments: 10)
        return p
    }

    /// A heap of coal: faceted lumps on the floor with a shovel leaning in.
    static func coalHeap(seed: UInt32) -> Parts {
        var p = Parts()
        var rng = SeededRandom(seed: seed)
        for k in 0..<9 {
            let a = Float(k) * 0.7, r = 0.08 + 0.22 * rng.next()
            let s = 0.12 + 0.1 * rng.next()
            p.add(MeshMath.box(size: [s, s * 0.8, s], bevel: 0.02), iron,
                  at: [r * cos(a), s * 0.35 + (0.3 - r) * 0.4, r * sin(a)],
                  rotation: yaw(rng.next() * 90) * pitch(rng.next() * 30))
        }
        p.rod(from: [0.1, 0.05, 0.2], to: [0.32, 0.95, -0.05], radius: 0.018, P.wood, segments: 6)
        p.box([0.2, 0.01, 0.24], P.trim, at: [0.06, 0.06, 0.26], bevel: 0, rotation: pitch(-60) * yaw(-20))
        return p
    }

    /// The speaking tube up the back wall (at z = 0) with its mouthpiece at head height.
    static func speakingTube(height: Float) -> Parts {
        var p = Parts()
        p.rod(from: [0, 1.3, 0.06], to: [0, height, 0.06], radius: 0.025, P.trim, segments: 8)
        p.add(MeshMath.lathe(profile: [[0.025, 0], [0.06, 0.08], [0.065, 0.1], [0.03, 0.02]], segments: 10), P.trim,
              at: [0, 1.3, 0.06], rotation: pitch(180))
        for y: Float in [1.6, 2.2] { p.box([0.08, 0.03, 0.07], P.trim, at: [0, y, 0.03], bevel: 0) }
        return p
    }

    /// A clerk's standing desk for the boiler log, its flat top at `logDeskTop`.
    static let logDeskTop: Float = 1.02
    static func logDesk() -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.05, logDeskTop - 0.05, 0.05], P.wood, at: [sx * 0.3, (logDeskTop - 0.05) / 2, sz * 0.2], bevel: 0.01)
        } }
        p.box([0.7, 0.05, 0.5], P.wood, at: [0, logDeskTop - 0.025, 0])
        p.box([0.64, 0.04, 0.44], P.wood, at: [0, 0.3, 0])
        p.box([0.7, 0.12, 0.04], P.wood, at: [0, logDeskTop + 0.04, -0.23])
        p.rod(from: [-0.28, logDeskTop + 0.1, -0.22], to: [-0.28, logDeskTop + 0.55, -0.22], radius: 0.01, P.trim, segments: 4)
        p.box([0.14, 0.18, 0.01], P.paper, at: [-0.28, logDeskTop + 0.42, -0.215], bevel: 0)
        return p
    }

    // MARK: Potting Shed

    /// The potting bench: a deep teak top at `pottingBenchTop` with a backboard, a shelf of stacked pots and
    /// a spill of compost at the left end.
    static let pottingBenchTop: Float = 0.9
    static func pottingBench(width: Float, depth: Float) -> Parts {
        var p = Parts()
        let top = pottingBenchTop
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.07, top - 0.05, 0.07], P.wood, at: [sx * (width / 2 - 0.06), (top - 0.05) / 2, sz * (depth / 2 - 0.06)])
        } }
        p.box([width, 0.05, depth], P.wood, at: [0, top - 0.025, 0])
        p.box([width - 0.1, 0.03, depth - 0.12], P.wood, at: [0, 0.22, 0], bevel: 0.01)
        p.box([width, 0.7, 0.04], P.wood, at: [0, top + 0.35, -depth / 2 + 0.02])
        p.box([width, 0.03, 0.22], P.wood, at: [0, top + 0.5, -depth / 2 + 0.13])
        for sx: Float in [-1, 1] { p.box([0.05, 0.12, 0.05], P.trim, at: [sx * (width / 2 - 0.1), top + 0.44, -depth / 2 + 0.06], bevel: 0) }
        // Stacks of pots on the shelf and under the bench.
        for (i, x) in [-0.6, -0.2, 0.5].enumerated() {
            for k in 0..<(3 - i % 2) {
                p.add(pot(radius: 0.075, height: 0.11), terracotta, at: [Float(x), top + 0.515 + Float(k) * 0.04, -depth / 2 + 0.13])
            }
        }
        for k in 0..<4 {
            p.add(pot(radius: 0.11, height: 0.16), terracotta, at: [-width / 2 + 0.35 + Float(k) * 0.03, 0.235 + Float(k) * 0.05, 0.02])
        }
        // Compost spilled at the left end, a dibber and a pair of seed trays.
        p.add(MeshMath.lathe(profile: [[0, 0], [0.3, 0], [0.18, 0.08], [0, 0.11]], segments: 9), P.wood,
              at: [-width / 2 + 0.38, top, 0.02])
        p.rod(from: [-0.15, top + 0.012, 0.18], to: [0.05, top + 0.012, 0.22], radius: 0.012, P.wood, segments: 5)
        return p
    }

    /// The compost patch the sack lies on (the pot ring is pressed into it). Its top is at `compostTop`.
    static let compostTop: Float = 0.05
    static func compostPatch() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.32, 0], [0.28, compostTop * 0.8], [0, compostTop]], segments: 10),
              P.wood)
        return p
    }

    /// The burlap sack lying over the compost patch, in patch space (the opening).
    static func sack() -> Parts {
        var p = Parts()
        p.box([0.5, 0.2, 0.38], P.cut, at: [0, compostTop + 0.1, 0], bevel: 0.07, rotation: yaw(-6))
        p.box([0.36, 0.08, 0.28], P.cut, at: [0.04, compostTop + 0.22, 0], bevel: 0.035, rotation: yaw(-10))
        p.add(MeshMath.lathe(profile: [[0, 0], [0.07, 0], [0.035, 0.12], [0.05, 0.16], [0, 0.17]], segments: 8), P.cut,
              at: [0.26, compostTop + 0.08, 0.02], rotation: roll(-80))
        p.add(MeshMath.torus(radius: 0.04, tube: 0.01, segments: 8, sides: 4), P.wood, at: [0.31, compostTop + 0.08, 0.02],
              rotation: roll(-80))
        return p
    }

    /// The pot ring: a fresh brass-bright ring as wide as a blue show pot, with flakes of the Orchid Room's white
    /// bark. Built to size, base on y 0.
    static func potRing() -> Parts {
        var p = Parts()
        p.add(MeshMath.torus(radius: 0.09, tube: 0.012, segments: 16, sides: 4), P.brass, at: [0, 0.012, 0])
        p.add(MeshMath.cylinder(height: 0.006, radius: 0.08, segments: 12), P.brass, at: [0, 0.004, 0])
        var rng = SeededRandom(seed: 9)
        for k in 0..<6 {
            let a = Float(k) * 1.1, r = 0.12 + 0.05 * rng.next()
            p.box([0.04, 0.006, 0.025], P.paper, at: [r * cos(a), 0.008, r * sin(a)], bevel: 0, rotation: yaw(rng.next() * 180))
        }
        return p
    }

    /// The cold frame: a teak box on the floor, higher at the back, with seed trays at both ends and the middle
    /// left clear. Its glazed lid (`coldFrameLid`) hinges on the back edge.
    static let coldFrameSize = SIMD3<Float>(1.12, 0.62, 0.62)
    static let coldFrameFront: Float = 0.44
    static func coldFrame() -> Parts {
        var p = Parts()
        let s = coldFrameSize, t: Float = 0.05
        let back = s.y, front = coldFrameFront
        p.block(from: [-s.x / 2, 0, -s.z / 2], to: [s.x / 2, back, -s.z / 2 + t], P.wood, bevel: 0.01)
        p.block(from: [-s.x / 2, 0, s.z / 2 - t], to: [s.x / 2, front, s.z / 2], P.wood, bevel: 0.01)
        for sx: Float in [-1, 1] {
            let x = sx * (s.x / 2 - t / 2)
            let side = MeshMath.extrude(outline: [[-s.z / 2, 0], [s.z / 2, 0], [s.z / 2, front], [-s.z / 2, back]], depth: t)
            p.add(side, P.wood, at: [x, 0, 0], rotation: yaw(-90))
        }
        p.box([s.x - 2 * t, 0.03, s.z - 2 * t], P.cut, at: [0, 0.015, 0], bevel: 0)
        for sx: Float in [-1, 1] {
            p.box([0.24, 0.05, s.z - 0.16], P.wood, at: [sx * 0.36, 0.055, 0], bevel: 0.008)
            for k in 0..<3 {
                p.add(blade(base: [sx * 0.36, 0.08, -0.12 + Float(k) * 0.12], yawDegrees: Float(k) * 70, riseDegrees: 60,
                            length: 0.09, width: 0.05, droop: 0.3, segments: 2), leafBright)
            }
        }
        return p
    }

    /// The glazed lid, in lid space: its back edge (the hinge) at the origin, sloping down to the front at +z.
    static func coldFrameLid() -> Parts {
        var p = Parts()
        let s = coldFrameSize
        let drop = s.y - coldFrameFront, run = s.z
        let slope = atan2(drop, run) * 180 / .pi
        let length = (drop * drop + run * run).squareRoot()
        var lid = Parts()
        lid.box([s.x, 0.04, 0.05], P.trim, at: [0, 0.02, 0.025], bevel: 0)
        lid.box([s.x, 0.04, 0.05], P.trim, at: [0, 0.02, length - 0.025], bevel: 0)
        for k in 0...3 {
            let x = -s.x / 2 + 0.025 + (s.x - 0.05) * Float(k) / 3
            lid.box([0.035, 0.04, length], P.trim, at: [x, 0.02, length / 2], bevel: 0)
        }
        lid.box([s.x - 0.05, 0.008, length - 0.05], P.glass, at: [0, 0.03, length / 2], bevel: 0)
        lid.box([0.12, 0.03, 0.03], P.trim, at: [0, 0.055, length - 0.06], bevel: 0)
        p.append(lid, rotation: pitch(slope))
        return p
    }

    /// Garden tools hanging on a rail on a back wall (at z = 0): a rake, a spade, a fork and a long spanner.
    static func toolRack(width: Float) -> Parts {
        var p = Parts()
        p.box([width, 0.08, 0.04], P.wood, at: [0, 1.7, 0.02], bevel: 0.01)
        let xs: [Float] = [-0.42, -0.14, 0.14, 0.42].map { $0 * width / 1.0 }
        for (k, x) in xs.enumerated() {
            p.box([0.03, 0.06, 0.06], P.trim, at: [x, 1.72, 0.06], bevel: 0)
            switch k {
            case 3:
                p.box([0.05, 0.42, 0.03], P.trim, at: [x, 1.45, 0.08], bevel: 0)
                p.add(MeshMath.torus(radius: 0.05, tube: 0.015, segments: 8, sides: 4), P.trim, at: [x, 1.22, 0.08],
                      rotation: pitch(90))
            default:
                p.rod(from: [x, 1.75, 0.08], to: [x, 0.45, 0.08], radius: 0.018, P.wood, segments: 6)
                switch k {
                case 0:
                    p.box([0.34, 0.03, 0.03], P.trim, at: [x, 0.43, 0.08], bevel: 0)
                    for t in 0..<7 { p.box([0.012, 0.06, 0.012], P.trim, at: [x - 0.15 + Float(t) * 0.05, 0.39, 0.08], bevel: 0) }
                case 1:
                    p.box([0.2, 0.26, 0.02], P.trim, at: [x, 0.32, 0.08], bevel: 0)
                default:
                    for t in 0..<4 { p.box([0.016, 0.26, 0.016], P.trim, at: [x - 0.07 + Float(t) * 0.047, 0.32, 0.08], bevel: 0) }
                }
            }
        }
        return p
    }

    // MARK: Seed Office and Judges' Room

    /// The seed cabinet: a tall teak case of small drawers with paper labels and pale knobs.
    static func seedCabinet(width: Float, height: Float) -> Parts {
        var p = Parts()
        let d: Float = 0.42
        p.box([width, height, d], P.wood, at: [0, height / 2, 0], bevel: 0.02)
        p.box([width + 0.06, 0.05, d + 0.04], P.wood, at: [0, height + 0.025, 0], bevel: 0.015)
        let cols = 4, rows = 6
        let cw = (width - 0.12) / Float(cols), rh = (height - 0.2) / Float(rows)
        for c in 0..<cols { for r in 0..<rows {
            let x = -width / 2 + 0.06 + cw * (Float(c) + 0.5), y = 0.12 + rh * (Float(r) + 0.5)
            p.box([cw - 0.03, rh - 0.03, 0.02], P.cut, at: [x, y, d / 2 + 0.005], bevel: 0)
            p.box([cw * 0.45, rh * 0.22, 0.006], P.paper, at: [x, y + rh * 0.18, d / 2 + 0.017], bevel: 0)
            p.box([0.03, 0.03, 0.025], P.trim, at: [x, y - rh * 0.12, d / 2 + 0.025], bevel: 0)
        } }
        return p
    }

    /// Bunches of seed heads drying on a rail along a back wall (at z = 0), hung at `height`.
    static func dryingBunches(width: Float, height: Float, seed: UInt32) -> Parts {
        var p = Parts()
        var rng = SeededRandom(seed: seed)
        p.rod(from: [-width / 2, height, 0.12], to: [width / 2, height, 0.12], radius: 0.015, P.wood, segments: 6)
        let n = max(3, Int(width / 0.16))
        for k in 0..<n {
            let x = -width / 2 + width * (Float(k) + 0.5) / Float(n)
            let l = 0.22 + 0.12 * rng.next()
            p.rod(from: [x, height, 0.12], to: [x, height - 0.06, 0.12], radius: 0.004, P.paper, segments: 4)
            p.add(MeshMath.lathe(profile: [[0, 0], [0.05 + 0.02 * rng.next(), 0.05], [0.02, l], [0, l]], segments: 6),
                  k % 3 == 0 ? P.cut : leaf, at: [x, height - 0.06 - l, 0.12])
        }
        return p
    }

    /// Two burlap seed sacks standing on the floor, tops rolled down, with paper labels, and a scoop.
    static func seedSacks() -> Parts {
        var p = Parts()
        for (x, z, h, turn) in [(Float(-0.24), Float(0), Float(0.55), Float(8)), (0.22, 0.12, 0.46, -14)] {
            p.box([0.38, h, 0.32], P.cut, at: [x, h / 2, z], bevel: 0.07, rotation: yaw(turn))
            p.box([0.42, 0.07, 0.36], P.cut, at: [x, h - 0.02, z], bevel: 0.03, rotation: yaw(turn))
            p.box([0.3, 0.02, 0.24], P.wood, at: [x, h + 0.005, z], bevel: 0, rotation: yaw(turn))
            p.box([0.16, 0.1, 0.006], P.paper, at: [x, h * 0.55, z + 0.165], bevel: 0, rotation: yaw(turn))
        }
        p.add(MeshMath.lathe(profile: [[0, 0], [0.05, 0], [0.06, 0.06], [0.05, 0.06], [0, 0.01]], segments: 8), P.trim,
              at: [-0.24, 0.556, 0])
        return p
    }

    /// The judges' long table: a paper cloth, entry cards in rows, a water jug and glasses. Top at `tableTop`.
    static let tableTop: Float = 0.76
    static func judgesTable(width: Float, depth: Float) -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.07, tableTop - 0.04, 0.07], P.wood, at: [sx * (width / 2 - 0.1), (tableTop - 0.04) / 2, sz * (depth / 2 - 0.1)])
        } }
        p.box([width, 0.05, depth], P.wood, at: [0, tableTop - 0.025, 0])
        p.box([width + 0.04, 0.012, depth + 0.04], P.paper, at: [0, tableTop + 0.006, 0], bevel: 0)
        p.box([width + 0.04, 0.2, 0.01], P.paper, at: [0, tableTop - 0.09, depth / 2 + 0.02], bevel: 0)
        var rng = SeededRandom(seed: 5)
        for k in 0..<5 {
            let x = -width / 2 + 0.35 + Float(k) * (width - 0.7) / 4
            p.box([0.16, 0.006, 0.11], P.cut, at: [x, tableTop + 0.015, -0.22], bevel: 0, rotation: yaw((rng.next() - 0.5) * 20))
        }
        p.add(MeshMath.lathe(profile: [[0, 0], [0.06, 0], [0.07, 0.12], [0.045, 0.2], [0.05, 0.22], [0, 0.22]],
                             segments: 10), P.glass, at: [width / 2 - 0.35, tableTop + 0.012, 0.08])
        for k in 0..<2 {
            p.add(MeshMath.cylinder(height: 0.1, radius: 0.03, segments: 8), P.glass,
                  at: [width / 2 - 0.55 - Float(k) * 0.14, tableTop + 0.062, 0.14])
        }
        return p
    }

    /// The fireplace on a back wall (at z = 0): a teak surround, a glowing grate, a mantel, and the board of
    /// show rosettes above it.
    static func fireplace(width: Float) -> Parts {
        var p = Parts()
        let h: Float = 1.15
        p.box([width, h, 0.18], P.wood, at: [0, h / 2, 0.09], bevel: 0.02)
        p.box([width * 0.55, h * 0.6, 0.06], P.floor, at: [0, h * 0.32, 0.16], bevel: 0)
        p.box([width * 0.4, 0.12, 0.08], P.glow, at: [0, 0.18, 0.17], bevel: 0.01)
        p.box([width * 0.45, 0.04, 0.12], P.trim, at: [0, 0.12, 0.22], bevel: 0)
        p.box([width + 0.14, 0.05, 0.28], P.wood, at: [0, h + 0.025, 0.14], bevel: 0.015)
        p.box([width * 0.9 + 0.2, 0.06, 0.5], P.floor, at: [0, 0.03, 0.34], bevel: 0.01)
        // The rosette board.
        p.box([width * 0.85, 0.62, 0.03], P.wood, at: [0, h + 0.55, 0.015], bevel: 0.01)
        for k in 0..<4 {
            let x = -width * 0.3 + Float(k) * width * 0.2
            let colour = k == 1 ? leaf : P.paper
            p.add(MeshMath.torus(radius: 0.06, tube: 0.02, segments: 12, sides: 4), colour, at: [x, h + 0.68, 0.05],
                  rotation: pitch(90))
            p.add(MeshMath.cylinder(height: 0.02, radius: 0.04, segments: 10), P.velvet, at: [x, h + 0.68, 0.05],
                  rotation: pitch(90))
            for sx: Float in [-1, 1] {
                p.box([0.035, 0.16, 0.006], colour, at: [x + sx * 0.025, h + 0.52, 0.045], bevel: 0, rotation: roll(sx * 10))
            }
        }
        return p
    }

    /// A small side table, top at `sideTableTop`.
    static let sideTableTop: Float = 0.74
    static func sideTable(width: Float, depth: Float) -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.045, sideTableTop - 0.04, 0.045], P.wood,
                  at: [sx * (width / 2 - 0.05), (sideTableTop - 0.04) / 2, sz * (depth / 2 - 0.05)], bevel: 0.01)
        } }
        p.box([width, 0.04, depth], P.wood, at: [0, sideTableTop - 0.02, 0], bevel: 0.012)
        p.box([width - 0.1, 0.1, 0.02], P.cut, at: [0, sideTableTop - 0.09, depth / 2 - 0.02], bevel: 0.008)
        return p
    }

    /// The judges' key board on a back wall (at z = 0): two hooks, one key; pass key 2's hook is empty.
    static func keyBoard() -> Parts {
        var p = Parts()
        p.box([0.42, 0.3, 0.03], P.wood, at: [0, 0, 0.015], bevel: 0.01)
        p.box([0.3, 0.05, 0.006], P.paper, at: [0, 0.09, 0.032], bevel: 0)
        for (k, x) in [Float(-0.1), 0.1].enumerated() {
            p.rod(from: [x, -0.02, 0.03], to: [x, -0.02, 0.08], radius: 0.007, P.trim, segments: 4)
            if k == 0 {
                p.add(MeshMath.torus(radius: 0.025, tube: 0.006, segments: 8, sides: 4), P.trim, at: [x, -0.05, 0.07],
                      rotation: pitch(90))
                p.box([0.016, 0.07, 0.006], P.trim, at: [x, -0.1, 0.07], bevel: 0)
            }
        }
        return p
    }

    /// A coat stand: a turned teak pole on three feet with pale hooks, a straw hat on top.
    static let coatHookY: Float = 1.68
    static func coatStand() -> Parts {
        var p = Parts()
        p.post(radius: 0.03, height: 1.82, P.wood, base: .zero, segments: 8)
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3 + .pi / 6
            p.rod(from: [0, 0.22, 0], to: [0.3 * sin(a), 0.01, 0.3 * cos(a)], radius: 0.02, P.wood, segments: 5)
            p.rod(from: [0, coatHookY, 0], to: [0.13 * sin(a + .pi / 3), coatHookY + 0.08, 0.13 * cos(a + .pi / 3)],
                  radius: 0.012, P.trim, segments: 4)
        }
        p.add(MeshMath.lathe(profile: [[0, 0], [0.19, 0], [0.19, 0.012], [0.11, 0.015], [0.1, 0.09], [0, 0.095]],
                             segments: 12), P.cut, at: [0.06, 1.8, 0.02], rotation: roll(8))
        return p
    }

    /// The coat hanging on the stand, in stand space, minus its front: shoulders over the hook, back, sides and
    /// an inner pocket ledge at `coatPocketY` (where the certificate lies, `coatPocketZ` out from the pole).
    static let coatColour = Palette.coat(.coat6)
    static let coatPocketY: Float = 1.06
    static let coatPocketZ: Float = 0.17
    static let coatWidth: Float = 0.56
    static func coatBody() -> Parts {
        var p = Parts()
        let w = coatWidth
        p.box([w, 0.1, 0.32], coatColour, at: [0, coatHookY - 0.02, 0.15], bevel: 0.04)
        p.box([w, 1.0, 0.04], coatColour, at: [0, coatHookY - 0.55, 0.0], bevel: 0.015)
        for sx: Float in [-1, 1] {
            p.box([0.05, 0.96, 0.3], coatColour, at: [sx * (w / 2 - 0.025), coatHookY - 0.53, 0.15], bevel: 0.015)
            p.box([0.12, 0.62, 0.12], coatColour, at: [sx * (w / 2 + 0.04), coatHookY - 0.36, 0.18], bevel: 0.04)
        }
        p.box([w - 0.1, 0.02, 0.27], coatColour, at: [0, coatPocketY - 0.01, 0.155], bevel: 0)
        return p
    }

    /// The coat's front (the opening), in stand space: two panels with lapels and buttons, closed over the body.
    static let coatFrontZ: Float = 0.32
    static func coatFront() -> Parts {
        var p = Parts()
        let w = coatWidth
        p.box([w, 0.96, 0.04], coatColour, at: [0, coatHookY - 0.55, coatFrontZ], bevel: 0.015)
        for sx: Float in [-1, 1] {
            let lapel = MeshMath.extrude(outline: [[0, 0], [sx * 0.16, 0.04], [sx * 0.04, 0.34]], depth: 0.02)
            p.add(lapel, coatColour, at: [sx * 0.02, coatHookY - 0.42, coatFrontZ + 0.03])
        }
        for k in 0..<3 {
            p.add(MeshMath.cylinder(height: 0.015, radius: 0.018, segments: 8), P.paper,
                  at: [0.06, coatHookY - 0.55 - Float(k) * 0.16, coatFrontZ + 0.025], rotation: pitch(90))
        }
        return p
    }

    /// A plain timber door frame for an opening in a side wall, built facing +Z (yaw it into the wall).
    static func doorFrame(width: Float, height: Float) -> Parts {
        var p = Parts()
        let f: Float = 0.06, d: Float = 0.2
        p.box([width + 2 * f, f, d], P.trim, at: [0, height + f / 2, 0], bevel: 0.01)
        for sx: Float in [-1, 1] { p.box([f, height, d], P.trim, at: [sx * (width / 2 + f / 2), height / 2, 0], bevel: 0.01) }
        return p
    }
}
