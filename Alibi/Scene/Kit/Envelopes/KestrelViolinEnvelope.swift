// Scene/Kit/Envelopes/KestrelViolinEnvelope.swift
// The Aurora Limited's envelope (PLAN-GAME 4.2): the snowed-in track and the running gear under the car, its ends,
// the roof lifted off and floating above like a dollhouse lid, the points lamp at the left end, the drift that
// stopped the train at the right, and a little falling snow. Also the façade panels (SF6) and the wing proxy.
// Owned by DIO-kestrel. Every node is named `building.*`; nothing here is brass.
import Foundation
import simd

enum KestrelViolinEnvelope {
    typealias P = Palette

    /// The car's geometry in world space, from the diorama's grid (see `KestrelViolinDiorama`).
    struct Car {
        var x0: Float              // outer face of the left end wall
        var x1: Float              // outer face of the right end wall
        var floor: Float           // the car's floor (top of its slab)
        var ground: Float          // the plinth's top
        var plinth: (lo: SIMD2<Float>, hi: SIMD2<Float>)   // the plinth's top tier, x and z

        var length: Float { x1 - x0 }
        var mid: Float { (x0 + x1) / 2 }
        var wallTop: Float { floor + RoomBuilder.height }
        var back: Float { RoomBuilder.backFace - RoomBuilder.wallThickness }
        var front: Float { RoomBuilder.front }
        /// The underside of the car's floor slab.
        var slabBottom: Float { floor - RoomBuilder.slabThickness }
    }

    // Track and running gear (world y unless noted).
    static let railGauge: Float = 3.6          // centre to centre: wide, so the wheels show under the open side
    static let railTop: Float = 0
    static let wheelRadius: Float = 0.3
    static let bogieOffsets: [Float] = [-3.55, 3.6]   // from the car's middle
    static let axleSpacing: Float = 1.5
    // The lid.
    static let lidLift: Float = 0.45           // gap between the walls' tops and the lid's eaves
    static let lidOverhang: Float = 0.12
    /// Set when the façade panels have a plugin to open them (DEV's `FacadePlugin`). Until then the realizer would
    /// draw them closed over the cutaway, so they are built and tested but not handed to the builder.
    static let includesFacade = false

    static func envelope(car: Car, wing: WingID) -> DioramaEnvelope {
        var parts = Parts()
        parts.append(snow(car))
        parts.append(track(car))
        parts.append(runningGear(car))
        parts.append(ends(car))
        parts.append(lid(car))
        parts.append(pointsLamp(car))
        var nodes = parts.nodes(prefix: "building")
        nodes.append(NodeSpec(name: "building.flakes", shape: flakes(car).shape, material: P.paper, castsShadow: false))
        return DioramaEnvelope(nodes: nodes, facade: includesFacade ? facade(car) : [], proxies: [wing: proxy(car)])
    }

    // MARK: Snow

    /// A snow blanket over the plinth's top tier, drifts along its front and against the running gear, and the
    /// great drift over the rails beyond the right end.
    static func snow(_ car: Car) -> Parts {
        var p = Parts()
        let (lo, hi) = car.plinth
        let g = car.ground
        p.block(from: [lo.x + 0.05, g, lo.y + 0.05], to: [hi.x - 0.05, g + 0.04, hi.y - 0.05], P.paper, bevel: 0.02)
        // Soft mounds: flattened domes along the front edge and the ends.
        let dome: [SIMD2<Float>] = [[0, 0], [1, 0], [0.92, 0.35], [0.7, 0.7], [0.38, 0.93], [0, 1]]
        var rng = SeededRandom(seed: 1_123)
        var x = lo.x + 0.4
        while x < hi.x - 0.4 {
            let r = 0.25 + rng.next() * 0.3, h = 0.06 + rng.next() * 0.08
            p.add(MeshMath.lathe(profile: dome, segments: 9), P.paper, at: [x, g + 0.02, hi.y - 0.22 - rng.next() * 0.1],
                  scale: [r * 1.6, h, r * 0.55])
            x += 0.55 + rng.next() * 0.5
        }
        // Against the wheels and between the bogies, under the car.
        for bx in bogieOffsets {
            for sx: Float in [-1, 1] {
                p.add(MeshMath.lathe(profile: dome, segments: 9), P.paper,
                      at: [car.mid + bx + sx * 1.15, g + 0.02, railGauge / 2 + 0.3], scale: [0.45, 0.16, 0.3])
            }
        }
        // The drift that stopped the train: over the rails beyond the right end, banked against the buffers.
        p.add(MeshMath.lathe(profile: dome, segments: 12), P.paper, at: [hi.x - 0.15, g + 0.02, 0.1],
              scale: [0.75, 0.62, 2.3])
        p.add(MeshMath.lathe(profile: dome, segments: 10), P.paper, at: [hi.x - 0.05, g + 0.02, -1.6],
              scale: [0.55, 0.4, 1.1])
        // A low bank at the left end behind the points lamp.
        p.add(MeshMath.lathe(profile: dome, segments: 10), P.paper, at: [lo.x + 0.25, g + 0.02, -1.4],
              scale: [0.5, 0.28, 1.3])
        return p
    }

    // MARK: Track

    /// Two rails on half-buried sleepers the length of the plinth, and a set of points diverging at the left end.
    static func track(_ car: Car) -> Parts {
        var p = Parts()
        let (lo, hi) = car.plinth
        let x0 = lo.x + 0.08, x1 = hi.x - 0.08
        var x = x0 + 0.2
        while x < x1 - 0.1 {
            p.block(from: [x - 0.09, car.ground + 0.02, -railGauge / 2 - 0.35], to: [x + 0.09, car.ground + 0.075,
                                                                                    railGauge / 2 + 0.35], P.wood, bevel: 0.01)
            x += 0.62
        }
        for sz: Float in [-1, 1] {
            p.append(rail(from: [x0, 0, sz * railGauge / 2], to: [x1, 0, sz * railGauge / 2], ground: car.ground))
        }
        // The points: a diverging pair of switch rails off the front rail, and the throw rod to the lever.
        let frontRail = railGauge / 2
        p.append(rail(from: [lo.x + 0.1, 0, frontRail + 0.32], to: [car.x0 + 0.55, 0, frontRail + 0.04], ground: car.ground))
        p.append(rail(from: [lo.x + 0.1, 0, -frontRail + 0.32], to: [car.x0 + 0.55, 0, -frontRail + 0.04],
                      ground: car.ground))
        p.block(from: [lo.x + 0.2, car.ground + 0.05, frontRail - 0.02], to: [lo.x + 0.26, car.ground + 0.1, frontRail + 0.7],
                P.trim, bevel: 0)
        return p
    }

    /// One rail from `a` to `b` (x and z; the head's top is at `railTop`), with its foot on the sleepers.
    static func rail(from a: SIMD3<Float>, to b: SIMD3<Float>, ground: Float) -> Parts {
        var p = Parts()
        let d = SIMD2(b.x - a.x, b.z - a.z)
        let length = simd_length(d)
        let angle = atan2(-d.y, d.x) * 180 / .pi
        let centre = SIMD3((a.x + b.x) / 2, 0, (a.z + b.z) / 2)
        let rot = MeshMath.rotation(yaw: angle)
        let web = railTop - (ground + 0.075)
        p.add(MeshMath.box(size: [length, 0.03, 0.12], bevel: 0), P.floor, at: centre + [0, ground + 0.09, 0], rotation: rot)
        p.add(MeshMath.box(size: [length, web, 0.035], bevel: 0), P.floor, at: centre + [0, ground + 0.075 + web / 2, 0],
              rotation: rot)
        p.add(MeshMath.box(size: [length, 0.045, 0.075], bevel: 0.008), P.trim, at: centre + [0, railTop - 0.0225, 0],
              rotation: rot)
        return p
    }

    // MARK: Running gear

    /// Two bogies of two axles, solebars, truss rods and a battery box: everything between the track and the
    /// car's floor slab.
    static func runningGear(_ car: Car) -> Parts {
        var p = Parts()
        let r = wheelRadius, axleY = railTop + r
        let wheel = MeshMath.cylinder(height: 0.07, radius: r, segments: 16, bevel: 0.01)
        let tyre = MeshMath.torus(radius: r - 0.02, tube: 0.025, segments: 16, sides: 4)
        let hub = MeshMath.cylinder(height: 0.09, radius: 0.07, segments: 8, bevel: 0.01)
        let sideways = MeshMath.rotation(pitch: 90)
        let solebarTop = car.slabBottom
        for bx in bogieOffsets {
            let cx = car.mid + bx
            for ax: Float in [-axleSpacing / 2, axleSpacing / 2] {
                for sz: Float in [-1, 1] {
                    let at = SIMD3<Float>(cx + ax, axleY, sz * (railGauge / 2 + 0.02))
                    p.add(wheel, P.floor, at: at, rotation: sideways)
                    p.add(tyre, P.trim, at: at + [0, 0, sz * 0.03], rotation: sideways)
                    p.add(hub, P.trim, at: at + [0, 0, sz * 0.05], rotation: sideways)
                }
                p.rod(from: [cx + ax, axleY, -railGauge / 2], to: [cx + ax, axleY, railGauge / 2], radius: 0.05, P.floor)
            }
            for sz: Float in [-1, 1] {
                let z = sz * (railGauge / 2 + 0.16)
                // Side frame with axle boxes and a pair of leaf springs.
                p.block(from: [cx - axleSpacing / 2 - 0.35, axleY - 0.04, z - 0.04],
                        to: [cx + axleSpacing / 2 + 0.35, axleY + 0.16, z + 0.04], P.floor, bevel: 0.015)
                for ax: Float in [-axleSpacing / 2, axleSpacing / 2] {
                    p.box([0.2, 0.24, 0.12], P.floor, at: [cx + ax, axleY + 0.02, z], bevel: 0.02)
                }
                for k in 0..<3 {
                    let w = 0.7 - Float(k) * 0.16
                    p.box([w, 0.03, 0.1], P.trim, at: [cx, axleY + 0.2 + Float(k) * 0.035, z], bevel: 0)
                }
            }
            // Bolster up to the car's underframe.
            p.block(from: [cx - 0.25, axleY + 0.16, -railGauge / 2 - 0.1], to: [cx + 0.25, solebarTop, railGauge / 2 + 0.1],
                    P.floor, bevel: 0.02)
        }
        // Solebars along both sides, headstocks at the ends.
        for z in [car.front - 0.12, car.back + 0.12] {
            p.block(from: [car.x0, solebarTop - 0.2, z - 0.07], to: [car.x1, solebarTop, z + 0.07], P.floor, bevel: 0.012)
        }
        // Truss rods and queen posts between the bogies, on the open side.
        let inner0 = car.mid + bogieOffsets[0] + 1.1, inner1 = car.mid + bogieOffsets[1] - 1.1
        let trussZ = car.front - 0.2, low = solebarTop - 0.55
        for x in [inner0 + 1.2, inner1 - 1.2] {
            p.rod(from: [x, solebarTop - 0.2, trussZ], to: [x, low, trussZ], radius: 0.022, P.floor, segments: 6)
        }
        p.rod(from: [inner0, solebarTop - 0.18, trussZ], to: [inner0 + 1.2, low, trussZ], radius: 0.016, P.trim, segments: 6)
        p.rod(from: [inner0 + 1.2, low, trussZ], to: [inner1 - 1.2, low, trussZ], radius: 0.016, P.trim, segments: 6)
        p.rod(from: [inner1 - 1.2, low, trussZ], to: [inner1, solebarTop - 0.18, trussZ], radius: 0.016, P.trim, segments: 6)
        // Battery box and the steam-heat pipe.
        p.block(from: [car.mid - 0.55, solebarTop - 0.5, -0.6], to: [car.mid + 0.55, solebarTop - 0.12, 0.4], P.wood, bevel: 0.02)
        p.rod(from: [car.x0 + 0.1, solebarTop - 0.32, car.front - 0.45], to: [car.x1 - 0.1, solebarTop - 0.32, car.front - 0.45],
              radius: 0.035, P.floor, segments: 8)
        return p
    }

    // MARK: Ends

    /// At both ends: the headstock with buffers and a coupling, the gangway bellows and footsteps, a tail lamp.
    static func ends(_ car: Car) -> Parts {
        var p = Parts()
        let solebarTop = car.slabBottom
        for (x, out) in [(car.x0, Float(-1)), (car.x1, Float(1))] {
            p.block(from: [min(x, x + out * 0.14), solebarTop - 0.24, car.back + 0.05],
                    to: [max(x, x + out * 0.14), solebarTop + 0.02, car.front - 0.05], P.floor, bevel: 0.015)
            for sz: Float in [-0.95, 0.95] {
                let base = SIMD3<Float>(x + out * 0.14, solebarTop - 0.11, sz)
                p.rod(from: base, to: base + [out * 0.22, 0, 0], radius: 0.06, P.floor, segments: 10)
                p.add(MeshMath.cylinder(height: 0.04, radius: 0.15, segments: 12, bevel: 0.01), P.trim,
                      at: base + [out * 0.24, 0, 0], rotation: MeshMath.rotation(roll: 90))
            }
            p.rod(from: [x + out * 0.14, solebarTop - 0.13, 0], to: [x + out * 0.34, solebarTop - 0.15, 0], radius: 0.03,
                  P.trim, segments: 6)
            // Gangway bellows: a concertina of alternating frames round the end door.
            let bellowsTop = car.floor + 2.25
            for k in 0..<5 {
                let a = x + out * Float(k) * 0.05, b = x + out * Float(k + 1) * 0.05
                let grow: Float = k % 2 == 0 ? 0.05 : 0
                p.block(from: [min(a, b), car.floor - 0.05 - grow, -0.62 - grow],
                        to: [max(a, b), bellowsTop + grow, 0.62 + grow], k % 2 == 0 ? P.floor : P.wood, bevel: 0.01)
            }
            p.block(from: [min(x + out * 0.25, x + out * 0.29), car.floor - 0.12, -0.72],
                    to: [max(x + out * 0.25, x + out * 0.29), bellowsTop + 0.1, 0.72], P.trim, bevel: 0.012)
            // Footsteps under the end of the open side, and a grab handle.
            for (k, y) in [solebarTop - 0.35, solebarTop - 0.68].enumerated() {
                let inset = Float(k) * 0.04
                p.block(from: [min(x, x - out * (0.55 - inset)), y, car.front - 0.25],
                        to: [max(x, x - out * (0.55 - inset)), y + 0.04, car.front + 0.05], P.trim, bevel: 0)
            }
            p.rod(from: [x + out * 0.03, car.floor + 0.2, car.front - 0.3], to: [x + out * 0.03, car.floor + 1.3, car.front - 0.3],
                  radius: 0.015, P.trim, segments: 6)
            // Tail lamp on the end wall, glowing amber.
            p.box([0.12, 0.16, 0.1], P.floor, at: [x + out * 0.06, car.floor + 0.5, 1.5], bevel: 0.015)
            p.box([0.02, 0.08, 0.08], P.glow, at: [x + out * 0.125, car.floor + 0.5, 1.5], bevel: 0)
        }
        return p
    }

    // MARK: The lid

    /// The roof's cross-section (z, y above the eaves) for an arched roof with a raised clerestory, as a closed
    /// outline running round its edge.
    static func lidSection(halfWidth w: Float) -> [SIMD2<Float>] {
        let eave: Float = 0.12, crown: Float = 0.42, clere: Float = 0.62, cw: Float = 0.72
        var top: [SIMD2<Float>] = []
        // Arc from the front eave up to the clerestory's foot.
        for i in 0...6 {
            let t = Float(i) / 6
            let z = w - (w - cw) * t
            let y = eave + (crown - eave) * sin(t * .pi / 2)
            top.append([z, y])
        }
        top += [[cw, clere - 0.05], [cw - 0.05, clere], [-cw + 0.05, clere], [-cw, clere - 0.05]]
        for i in 0...6 {
            let t = Float(6 - i) / 6
            let z = -(w - (w - cw) * t)
            let y = eave + (crown - eave) * sin(t * .pi / 2)
            top.append([z, y])
        }
        return [[-w, 0], [w, 0]] + top
    }

    /// The lid, lifted clear of the walls: the arched roof with its clerestory, a snow cap and torpedo vents.
    static func lid(_ car: Car) -> Parts {
        var p = Parts()
        let w = (car.front - car.back) / 2 + lidOverhang
        let zMid = (car.front + car.back) / 2
        let eaves = car.wallTop + lidLift
        let length = car.length + 2 * lidOverhang
        // Outline x is -z (the extrusion's local x turns to world -z under a 90 degree yaw), y is up.
        let along = MeshMath.rotation(yaw: 90)
        let section = lidSection(halfWidth: w).map { SIMD2(-$0.x, $0.y) }
        p.add(MeshMath.extrude(outline: section, depth: length, chamfer: 0.03), P.floor, at: [car.mid, eaves, zMid],
              rotation: along)
        // Cream cantrail along the front eave, under the snow.
        p.block(from: [car.x0 - lidOverhang, eaves - 0.02, zMid + w - 0.06], to: [car.x1 + lidOverhang, eaves + 0.14,
                                                                                 zMid + w + 0.02], P.trim, bevel: 0.015)
        // Snow cap: the upper surface, a little inside the edge, thickened.
        let cap = lidSection(halfWidth: w - 0.18).dropFirst(2).map { SIMD2(-$0.x, $0.y + 0.03) }
        let capOutline = Array(cap) + cap.reversed().map { SIMD2($0.x, $0.y + 0.06) }
        p.add(MeshMath.extrude(outline: capOutline, depth: length - 0.3, chamfer: 0.02), P.paper, at: [car.mid, eaves, zMid],
              rotation: along)
        // Torpedo vents along the clerestory, poking through the snow.
        var x = car.x0 + 1.2
        while x < car.x1 - 0.8 {
            for sz: Float in [-1, 1] {
                p.add(MeshMath.lathe(profile: [[0, 0], [0.07, 0], [0.08, 0.08], [0.05, 0.13], [0, 0.14]], segments: 8),
                      P.floor, at: [x, eaves + 0.66, zMid + sz * 0.38])
            }
            x += 1.9
        }
        return p
    }

    // MARK: The points lamp

    /// The points lamp at the left end, beside the front rail: a post, a lamp case with an amber lens (emissive
    /// only, no light), a snow cap, and the ground lever that throws the points.
    static func pointsLamp(_ car: Car) -> Parts {
        var p = Parts()
        let (lo, _) = car.plinth
        let base = SIMD3<Float>((lo.x + car.x0) / 2 - 0.05, car.ground + 0.04, railGauge / 2 + 0.55)
        let top: Float = 2.35
        p.box([0.3, 0.06, 0.3], P.floor, at: base + [0, 0.03, 0], bevel: 0.015)
        p.post(radius: 0.045, height: top - base.y, P.floor, base: base + [0, 0.06, 0], segments: 8)
        let head = SIMD3<Float>(base.x, top, base.z)
        p.box([0.24, 0.3, 0.24], P.wood, at: head + [0, 0.15, 0], bevel: 0.02)
        p.add(MeshMath.lathe(profile: [[0, 0], [0.17, 0], [0.12, 0.08], [0.04, 0.12], [0.04, 0.2], [0, 0.2]], segments: 8),
              P.floor, at: head + [0, 0.3, 0])
        p.add(MeshMath.lathe(profile: [[0, 0], [0.16, 0], [0.1, 0.06], [0, 0.08]], segments: 8), P.paper,
              at: head + [0, 0.36, 0])
        for (dz, sz) in [(Float(0.125), Float(1)), (-0.125, -1)] {
            p.add(MeshMath.cylinder(height: 0.02, radius: 0.07, segments: 10), P.glow, at: head + [0, 0.16, dz],
                  rotation: MeshMath.rotation(pitch: 90))
            p.add(MeshMath.torus(radius: 0.075, tube: 0.012, segments: 10, sides: 4), P.trim, at: head + [0, 0.16, dz + sz * 0.01],
                  rotation: MeshMath.rotation(pitch: 90))
        }
        // Ladder rungs up the post, a ring of ice at its foot.
        for k in 0..<6 {
            let y = base.y + 0.4 + Float(k) * 0.3
            p.rod(from: [base.x - 0.12, y, base.z + 0.06], to: [base.x + 0.12, y, base.z + 0.06], radius: 0.012, P.trim,
                  segments: 6)
        }
        p.add(MeshMath.lathe(profile: [[0.04, 0], [0.22, 0], [0.12, 0.1], [0.05, 0.14], [0.04, 0.14]], segments: 9), P.paper,
              at: base + [0, 0.02, 0])
        // Ground lever frame by the post.
        let lever = base + [0.0, 0, 0.32]
        p.box([0.26, 0.12, 0.16], P.wood, at: lever + [0, 0.06, 0], bevel: 0.015)
        p.rod(from: lever + [0, 0.1, 0], to: lever + [0.12, 0.62, 0.04], radius: 0.018, P.trim, segments: 6)
        p.box([0.05, 0.08, 0.05], P.floor, at: lever + [0.13, 0.66, 0.04], bevel: 0.01)
        return p
    }

    // MARK: Falling snow

    /// About sixty flakes in the still air over the lid and just behind the car (where its windows show them),
    /// beyond the ends, and never in front of the open side.
    static func flakes(_ car: Car) -> Mesh {
        var m = Mesh()
        var rng = SeededRandom(seed: 3_141)
        let flake = MeshMath.box(size: [0.07, 0.07, 0.012], bevel: 0)
        func put(_ at: SIMD3<Float>, _ size: Float) {
            let rot = MeshMath.rotation(yaw: rng.next() * 180, pitch: rng.next() * 90, roll: 45)
            m.append(flake.transformed(by: MeshMath.transform(position: at, rotation: rot, scale: SIMD3(repeating: size))))
        }
        let eaves = car.wallTop + lidLift
        for _ in 0..<34 {
            put([car.x0 - 0.3 + rng.next() * (car.length + 0.6), eaves + 0.95 + rng.next() * 1.3,
                 car.back + rng.next() * (car.front - car.back - 0.6)], 0.8 + rng.next() * 0.7)
        }
        for _ in 0..<18 {
            put([car.x0 + rng.next() * car.length, car.floor + 1.1 + rng.next() * 1.4, car.back - 0.2 - rng.next() * 0.3],
                0.6 + rng.next() * 0.5)
        }
        for k in 0..<8 {
            let x = k < 4 ? car.plinth.lo.x + 0.1 + rng.next() * 0.35 : car.plinth.hi.x - 0.1 - rng.next() * 0.35
            put([x, car.floor + 0.6 + rng.next() * 2.6, car.back + rng.next() * 2.4], 0.7 + rng.next() * 0.5)
        }
        return m
    }

    // MARK: Façade (SF6)

    /// The car's open side as two panels in the livery, hinged at the car's ends: teal below, a cream band with
    /// lit windows, teal above. Each panel's node sits on its hinge, so turning the node about y swings it open.
    static func facade(_ car: Car) -> [NodeSpec] {
        let z = car.front + 0.03, t: Float = 0.025
        let bottom = car.slabBottom, top = car.wallTop
        let bandLo = car.floor + 1.05, bandHi = car.floor + 1.95
        func panel(left: Bool) -> NodeSpec {
            let hinge: Float = left ? car.x0 : car.x1
            let inner = car.mid
            let lo = min(hinge, inner), hi = max(hinge, inner)
            var p = Parts()
            p.block(from: [lo, bottom, z - t / 2], to: [hi, bandLo, z + t / 2], P.wall, bevel: 0)
            p.block(from: [lo, bandHi, z - t / 2], to: [hi, top, z + t / 2], P.wall, bevel: 0)
            let windows = 4
            let span = (hi - lo) / Float(windows)
            for k in 0...windows {
                let x = lo + span * Float(k)
                p.block(from: [max(lo, x - 0.22), bandLo, z - t / 2], to: [min(hi, x + 0.22), bandHi, z + t / 2], P.trim,
                        bevel: 0)
            }
            for k in 0..<windows {
                let x = lo + span * (Float(k) + 0.5)
                p.block(from: [x - span / 2 + 0.22, bandLo + 0.06, z - 0.004], to: [x + span / 2 - 0.22, bandHi - 0.06, z + 0.004],
                        P.glow, bevel: 0)
            }
            let offset = SIMD3<Float>(hinge, 0, 0)
            var shifted = Parts()
            shifted.append(p, at: -offset)
            return shifted.group(left ? "building.facade.left" : "building.facade.right", position: offset,
                                 role: .facade(left: left))
        }
        return [panel(left: true), panel(left: false)]
    }

    // MARK: Proxy

    /// The car at a distance (the cabinet's model, or an inactive wing): body, lid and a lit window band. Three
    /// meshes, a few hundred triangles.
    static func proxy(_ car: Car) -> [NodeSpec] {
        var body = Parts(), lid = Parts(), lit = Parts()
        body.block(from: [car.x0, car.slabBottom, car.back], to: [car.x1, car.wallTop, car.front], P.wall, bevel: 0.03)
        body.block(from: [car.x0 + 0.3, car.ground, -railGauge / 2 - 0.2], to: [car.x1 - 0.3, car.slabBottom, railGauge / 2 + 0.2],
                   P.wall, bevel: 0)
        let w = (car.front - car.back) / 2 + lidOverhang, zMid = (car.front + car.back) / 2
        let section = lidSection(halfWidth: w).map { SIMD2(-$0.x, $0.y) }
        lid.add(MeshMath.extrude(outline: section, depth: car.length + 2 * lidOverhang), P.floor,
                at: [car.mid, car.wallTop + lidLift, zMid], rotation: MeshMath.rotation(yaw: 90))
        lit.block(from: [car.x0 + 0.3, car.floor + 1.1, car.front + 0.005], to: [car.x1 - 0.3, car.floor + 1.9, car.front + 0.015],
                  P.glow, bevel: 0)
        return body.nodes(prefix: "building.proxy.body", castsShadow: false)
            + lid.nodes(prefix: "building.proxy.lid", castsShadow: false)
            + lit.nodes(prefix: "building.proxy.windows", castsShadow: false)
    }
}
