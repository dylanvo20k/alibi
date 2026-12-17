// Scene/Kit/Props/KestrelViolinProps.swift
// The Aurora Limited's furniture, lamps, containers, bespoke evidence and the violin itself. Owned by DIO-kestrel.
// Same conventions as `PropBuilder`: each prop in its own space, origin at the centre of its footprint on the
// surface it stands on (or, for wall pieces, on the wall face at z = 0), +Y up, front facing +Z. Brass only where
// the eye should go: the containers' and evidence props' fittings.
import Foundation
import simd

enum KestrelViolinProps {
    typealias P = Palette

    static func yaw(_ d: Float) -> simd_quatf { MeshMath.rotation(yaw: d) }
    static func pitch(_ d: Float) -> simd_quatf { MeshMath.rotation(pitch: d) }
    static func roll(_ d: Float) -> simd_quatf { MeshMath.rotation(roll: d) }

    // MARK: Surfaces other props and evidence stand on

    static let counterTop: Float = 0.95
    static let counterDepth: Float = 0.6
    static let tagDeskTop: Float = 1.0
    static let berthTop: Float = 0.52
    static let berthDepth: Float = 0.72
    static let tableTop: Float = 0.76
    static let deskTop: Float = 0.8
    static let deskDepth: Float = 0.5
    static let lockerSize: SIMD3<Float> = [0.5, 1.9, 0.44]
    static let lockerShelf: Float = 1.12
    static let breadBinSize: SIMD3<Float> = [0.66, 0.28, 0.36]

    // MARK: Lamps (globe and halo are separate nodes, so the stage can dim them)

    /// A carriage wall lamp for a wall at z = 0: a mahogany back plate, a cream arm and a frosted tulip.
    static func carriageSconce() -> PropBuilder.Lamp {
        var p = Parts()
        p.box([0.12, 0.2, 0.025], P.wood, at: [0, 0, 0.0125], bevel: 0.008)
        p.rod(from: [0, -0.05, 0.025], to: [0, -0.02, 0.15], radius: 0.012, P.trim)
        p.add(MeshMath.lathe(profile: [[0.02, 0], [0.075, 0.07], [0.082, 0.08], [0.03, 0.012], [0.02, 0]], segments: 10),
              P.paper, at: [0, -0.02, 0.15])
        return PropBuilder.Lamp(parts: p, globeCentre: [0, 0.03, 0.15], globeRadius: 0.05)
    }

    /// A dining-car table lamp with a pleated shade, standing on a table top.
    static func tableLamp() -> PropBuilder.Lamp {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.065, 0], [0.06, 0.02], [0.02, 0.04], [0, 0.04]], segments: 10), P.trim)
        p.post(radius: 0.012, height: 0.22, P.trim, base: [0, 0.04, 0], segments: 6)
        // Eight facets read as pleats.
        p.add(MeshMath.lathe(profile: [[0.06, 0.16], [0.11, 0], [0.115, -0.008], [0.064, 0.165], [0.06, 0.16]],
                             segments: 8), P.paper, at: [0, 0.2, 0])
        return PropBuilder.Lamp(parts: p, globeCentre: [0, 0.25, 0], globeRadius: 0.045)
    }

    // MARK: Luggage van

    /// A steamer trunk: body, two straps, corner caps and a handle. `body` is its leather or canvas.
    static func trunk(_ size: SIMD3<Float>, body: MaterialSpec = P.wood, label: Bool = false) -> Parts {
        var p = Parts()
        p.box(size, body, at: [0, size.y / 2, 0], bevel: 0.015)
        // Lid seam and the two straps.
        p.box([size.x + 0.008, 0.025, size.z + 0.008], P.trim, at: [0, size.y * 0.72, 0], bevel: 0.006)
        for sx: Float in [-0.28, 0.28] {
            p.box([0.04, size.y + 0.008, size.z + 0.01], P.trim, at: [sx * size.x, size.y / 2, 0], bevel: 0.006)
        }
        p.box([0.14, 0.03, 0.03], P.trim, at: [0, size.y * 0.5, size.z / 2 + 0.02], bevel: 0.008)
        if label {
            p.box([0.12, 0.08, 0.006], P.paper, at: [size.x * 0.12, size.y * 0.42, size.z / 2 + 0.006], bevel: 0.002,
                  rotation: roll(6))
        }
        return p
    }

    /// The luggage rack for a back wall: brackets, cream rails and parcels on it. Hangs from y = `height`.
    static func luggageRack(width: Float, height: Float = 1.9) -> Parts {
        var p = Parts()
        let depth: Float = 0.42
        for sx: Float in [-1, 1] {
            p.box([0.04, 0.32, depth], P.wood, at: [sx * (width / 2 - 0.05), height - 0.16, depth / 2], bevel: 0.01)
        }
        for k in 0..<4 {
            let z = 0.06 + Float(k) * (depth - 0.1) / 3
            p.rod(from: [-width / 2 + 0.03, height - 0.3, z], to: [width / 2 - 0.03, height - 0.3, z], radius: 0.013,
                  P.trim, segments: 6)
        }
        p.rod(from: [-width / 2 + 0.03, height - 0.04, depth - 0.02], to: [width / 2 - 0.03, height - 0.04, depth - 0.02],
              radius: 0.013, P.trim, segments: 6)
        // Parcels in brown paper and a hatbox.
        p.box([0.42, 0.2, 0.32], P.cut, at: [-width / 4, height - 0.2, depth / 2], bevel: 0.01)
        p.box([0.3, 0.14, 0.28], P.paper, at: [-width / 4 + 0.05, height - 0.03, depth / 2], bevel: 0.01, rotation: yaw(8))
        p.add(MeshMath.cylinder(height: 0.22, radius: 0.16, segments: 12, bevel: 0.01), P.velvet,
              at: [width / 4, height - 0.18, depth / 2])
        return p
    }

    /// The van's sliding door, run back along the wall to the right of an opening `width` x `height` whose
    /// bottom centre is the origin (wall face at z = 0): planks, battens and the cream top rail.
    static func slidingVanDoor(width: Float, height: Float) -> Parts {
        var p = Parts()
        let shift = width * 0.62
        p.box([width + shift + 0.2, 0.05, 0.06], P.trim, at: [shift / 2, height + 0.06, 0.04], bevel: 0.01)
        p.box([width, height, 0.04], P.wood, at: [shift, height / 2, 0.07], bevel: 0.01)
        for y: Float in [0.25, height / 2, height - 0.25] {
            p.box([width - 0.08, 0.06, 0.02], P.trim, at: [shift, y, 0.1], bevel: 0.006)
        }
        p.box([0.04, 0.5, 0.02], P.trim, at: [shift - width / 2 + 0.08, height / 2, 0.1], bevel: 0.006,
              rotation: roll(-30))
        p.box([0.06, 0.12, 0.04], P.trim, at: [shift - width / 2 + 0.07, height * 0.52, 0.11], bevel: 0.01)
        return p
    }

    /// The tag desk: a clerk's standing desk with a rack of luggage tags. Its flat top is at `tagDeskTop`.
    static func tagDesk() -> Parts {
        var p = Parts()
        let w: Float = 0.62, d: Float = 0.46, h = tagDeskTop
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.045, h - 0.05, 0.045], P.wood, at: [sx * (w / 2 - 0.04), (h - 0.05) / 2, sz * (d / 2 - 0.04)],
                  bevel: 0.01)
        } }
        p.box([w, 0.05, d], P.wood, at: [0, h - 0.025, 0], bevel: 0.012)
        p.box([w - 0.1, 0.03, d - 0.1], P.wood, at: [0, 0.3, 0], bevel: 0.008)
        // A rack of tags at the back of the top.
        p.box([w, 0.2, 0.06], P.wood, at: [0, h + 0.1, -d / 2 + 0.03], bevel: 0.01)
        for k in 0..<6 {
            p.box([0.05, 0.08, 0.004], P.paper, at: [-0.22 + Float(k) * 0.088, h + 0.16, -d / 2 + 0.065], bevel: 0.001,
                  rotation: roll(Float(k % 3) * 6 - 6))
        }
        return p
    }

    /// Three canvas mail sacks, tied at the neck.
    static func mailSacks() -> Parts {
        var p = Parts()
        let profile: [SIMD2<Float>] = [[0, 0], [0.16, 0.01], [0.2, 0.12], [0.17, 0.3], [0.07, 0.4], [0.05, 0.46], [0, 0.46]]
        let spots: [(SIMD3<Float>, Float, Float)] = [([0, 0, 0], 1, 0), ([0.34, 0, 0.05], 0.85, 12), ([0.16, 0.3, -0.04], 0.8, 70)]
        for (at, s, lean) in spots {
            let rot = roll(lean)
            p.add(MeshMath.lathe(profile: profile, segments: 9), P.cut, at: at, rotation: rot, scale: SIMD3(repeating: s))
            p.add(MeshMath.torus(radius: 0.06 * s, tube: 0.014, segments: 8, sides: 4), P.trim, at: at + rot.act([0, 0.4 * s, 0]),
                  rotation: rot)
        }
        return p
    }

    // MARK: Galley

    /// The steward's counter: cupboards, a cream top with a sink and tap, a splashback. Top at `counterTop`.
    static func galleyCounter(length: Float) -> Parts {
        var p = Parts()
        let d = counterDepth, h = counterTop
        p.box([length, h - 0.1, d - 0.04], P.wood, at: [0, (h - 0.1) / 2 + 0.06, -0.02], bevel: 0.012)
        p.box([length - 0.04, 0.06, d - 0.1], P.floor, at: [0, 0.03, -0.04], bevel: 0)
        let doors = max(Int(length / 0.45), 1)
        let dw = (length - 0.08) / Float(doors)
        for k in 0..<doors {
            let x = -length / 2 + 0.04 + dw * (Float(k) + 0.5)
            p.box([dw - 0.04, h - 0.26, 0.02], P.wood, at: [x, 0.52, d / 2 - 0.03], bevel: 0.006)
            p.box([0.02, 0.1, 0.03], P.trim, at: [x + dw / 2 - 0.08, 0.72, d / 2 - 0.005], bevel: 0.006)
        }
        p.box([length + 0.04, 0.04, d], P.trim, at: [0, h - 0.02, 0], bevel: 0.01)
        p.box([length, 0.32, 0.03], P.trim, at: [0, h + 0.16, -d / 2 + 0.015], bevel: 0.008)
        // Sink: a dark well in a cream rim, and a tap.
        let sx = -length / 2 + 0.32
        p.box([0.4, 0.012, 0.34], P.trim, at: [sx, h + 0.006, 0.02], bevel: 0.004)
        p.box([0.34, 0.006, 0.28], P.floor, at: [sx, h + 0.013, 0.02], bevel: 0)
        p.rod(from: [sx, h, -d / 2 + 0.06], to: [sx, h + 0.22, -d / 2 + 0.06], radius: 0.012, P.trim, segments: 6)
        p.rod(from: [sx, h + 0.22, -d / 2 + 0.06], to: [sx, h + 0.17, -d / 2 + 0.2], radius: 0.012, P.trim, segments: 6)
        return p
    }

    /// Two shelves of cups and saucers for a wall at z = 0, its bottom shelf at y = 0.
    static func cupShelf(width: Float) -> Parts {
        var p = Parts()
        for (k, y) in [Float(0), 0.36].enumerated() {
            p.box([width, 0.03, 0.2], P.wood, at: [0, y + 0.015, 0.1], bevel: 0.008)
            p.box([width, 0.04, 0.015], P.trim, at: [0, y + 0.06, 0.195], bevel: 0)
            let n = Int(width / 0.12)
            for i in 0..<n {
                let x = -width / 2 + 0.06 + Float(i) * (width - 0.12) / Float(max(n - 1, 1))
                p.add(MeshMath.lathe(profile: [[0, 0], [0.03, 0], [0.038, 0.06], [0, 0.06]], segments: 8), P.paper,
                      at: [x, y + 0.03, 0.09 + Float((i + k) % 2) * 0.02])
            }
        }
        for sx: Float in [-1, 1] { p.box([0.03, 0.42, 0.2], P.wood, at: [sx * (width / 2 - 0.015), 0.21, 0.1], bevel: 0.006) }
        return p
    }

    /// The steward's locker without its door: a tall mahogany cupboard open at the front, a shelf at
    /// `lockerShelf` where the telegram pad lies, a white jacket on a peg below it.
    static func stewardsLocker() -> Parts {
        var p = Parts()
        let s = lockerSize, t: Float = 0.035
        p.box([s.x, s.y, t], P.wood, at: [0, s.y / 2, -s.z / 2 + t / 2], bevel: 0.008)
        for sx: Float in [-1, 1] {
            p.box([t, s.y, s.z], P.wood, at: [sx * (s.x / 2 - t / 2), s.y / 2, 0], bevel: 0.008)
        }
        p.box([s.x, t, s.z], P.wood, at: [0, s.y - t / 2, 0], bevel: 0.008)
        p.box([s.x, 0.06, s.z], P.wood, at: [0, 0.03, 0], bevel: 0.008)
        p.box([s.x + 0.04, 0.05, s.z + 0.03], P.trim, at: [0, s.y + 0.02, 0.01], bevel: 0.012)
        p.box([s.x - 2 * t, 0.025, s.z - t - 0.02], P.wood, at: [0, lockerShelf - 0.0125, t / 2 - 0.01], bevel: 0)
        // The steward's white jacket on its peg, and a cap on the shelf's far end.
        p.rod(from: [0, 1.02, -s.z / 2 + t], to: [0, 1.02, -s.z / 2 + 0.12], radius: 0.01, P.trim, segments: 6)
        p.add(MeshMath.lathe(profile: [[0.04, 0.42], [0.15, 0.36], [0.16, 0.0], [0.13, 0], [0.04, 0.42]], segments: 8),
              P.paper, at: [0, 0.55, -0.03], scale: [1, 1, 0.55])
        return p
    }

    /// The locker door, closed, in the locker's space: louvred mahogany with a cream pull. Hinged at its right edge.
    static func stewardsLockerDoor() -> Parts {
        var p = Parts()
        let s = lockerSize
        p.box([s.x, s.y - 0.06, 0.03], P.wood, at: [0, s.y / 2 + 0.01, s.z / 2 + 0.015], bevel: 0.008)
        for k in 0..<5 {
            p.box([s.x - 0.16, 0.02, 0.02], P.trim, at: [0, 1.35 + Float(k) * 0.07, s.z / 2 + 0.035], bevel: 0)
        }
        p.box([0.03, 0.14, 0.03], P.trim, at: [-s.x / 2 + 0.06, 1.0, s.z / 2 + 0.04], bevel: 0.008)
        return p
    }

    /// Where the locker door turns: its right edge, at the front face.
    static let lockerHinge = SIMD3<Float>(lockerSize.x / 2, 0, lockerSize.z / 2 + 0.015)

    /// The galley bread bin without its lid: a mahogany box with BREAD lettered on the front and the morning's
    /// rolls in a row along its back. The prize lies in it, wrapped in a tablecloth.
    static func breadBin() -> Parts {
        var p = Parts()
        let s = breadBinSize, t: Float = 0.025
        p.box([s.x, t, s.z], P.wood, at: [0, t / 2, 0], bevel: 0)
        for sz: Float in [-1, 1] { p.box([s.x, s.y, t], P.wood, at: [0, s.y / 2, sz * (s.z / 2 - t / 2)], bevel: 0) }
        for sx: Float in [-1, 1] { p.box([t, s.y, s.z], P.wood, at: [sx * (s.x / 2 - t / 2), s.y / 2, 0], bevel: 0) }
        p.box([s.x + 0.02, 0.03, s.z + 0.02], P.trim, at: [0, 0.015, 0], bevel: 0.008)
        p.add(Lettering.mesh("BREAD", capHeight: 0.06, depth: 0.008, stroke: 0.16), P.paper,
              at: [0, s.y * 0.5, s.z / 2 + 0.004])
        // Rolls and the folded tablecloth the violin is wrapped in.
        for k in 0..<4 {
            p.add(MeshMath.lathe(profile: [[0, 0], [0.05, 0.004], [0.055, 0.03], [0.03, 0.055], [0, 0.06]], segments: 8),
                  P.cut, at: [-0.22 + Float(k) * 0.145, t, -s.z / 2 + 0.07], scale: [1.2, 1, 0.85])
        }
        p.box([s.x - 0.08, 0.02, s.z - 0.16], P.paper, at: [0, t + 0.01, 0.04], bevel: 0)
        return p
    }

    /// The bread bin's lid, closed, in the bin's space: hinged along the back top edge, a cream knob in front.
    static func breadBinLid() -> Parts {
        var p = Parts()
        let s = breadBinSize
        p.box([s.x + 0.03, 0.035, s.z + 0.03], P.wood, at: [0, s.y + 0.0175, 0], bevel: 0.01)
        p.box([s.x - 0.12, 0.02, s.z - 0.12], P.wood, at: [0, s.y + 0.045, 0], bevel: 0.008)
        p.add(MeshMath.cylinder(height: 0.03, radius: 0.025, segments: 8, bevel: 0.006), P.trim,
              at: [0, s.y + 0.02, s.z / 2 + 0.03], rotation: pitch(90))
        return p
    }

    /// Where the bread bin's lid turns: the back top edge.
    static let breadBinHinge = SIMD3<Float>(0, breadBinSize.y, -breadBinSize.z / 2)

    // MARK: Dining saloon

    /// An upright piano against a back wall, keys to the front, with music on its desk and candle brackets.
    static func piano() -> Parts {
        var p = Parts()
        let w: Float = 1.2, d: Float = 0.5, h: Float = 1.25
        p.box([w, h, d - 0.16], P.wood, at: [0, h / 2, -0.08], bevel: 0.015)
        for sx: Float in [-1, 1] {
            p.box([0.06, 0.72, d], P.wood, at: [sx * (w / 2 - 0.03), 0.36, 0], bevel: 0.012)
            p.box([0.05, 0.05, 0.05], P.wood, at: [sx * (w / 2 - 0.08), 0.025, d / 2 - 0.08], bevel: 0.01)
        }
        p.box([w - 0.12, 0.05, 0.24], P.wood, at: [0, 0.7, 0.13], bevel: 0.01)
        p.box([w - 0.14, 0.02, 0.15], P.paper, at: [0, 0.735, 0.15], bevel: 0)
        for k in 0..<14 where k % 7 != 2 && k % 7 != 6 {
            p.box([0.022, 0.014, 0.09], P.floor, at: [-0.48 + Float(k) * 0.074, 0.75, 0.12], bevel: 0)
        }
        p.box([w - 0.12, 0.1, 0.04], P.wood, at: [0, 0.8, 0.05], bevel: 0.008)
        // Music desk with an open score.
        p.box([0.5, 0.025, 0.05], P.wood, at: [0, 0.98, 0.1], bevel: 0.008)
        for sx: Float in [-1, 1] {
            p.box([0.22, 0.3, 0.008], P.paper, at: [sx * 0.115, 1.12, 0.09], bevel: 0, rotation: pitch(-12) * yaw(sx * -8))
        }
        p.box([w + 0.04, 0.04, d - 0.12], P.wood, at: [0, h + 0.02, -0.08], bevel: 0.012)
        for sx: Float in [-1, 1] {
            p.rod(from: [sx * 0.45, 1.0, 0.09], to: [sx * 0.52, 1.0, 0.2], radius: 0.01, P.trim, segments: 6)
            p.post(radius: 0.012, height: 0.1, P.paper, base: [sx * 0.52, 1.0, 0.2], segments: 6)
        }
        return p
    }

    /// A round piano stool on a claret cushion.
    static func pianoStool() -> Parts {
        var p = Parts()
        p.post(radius: 0.05, height: 0.4, P.wood, base: .zero, segments: 8)
        p.add(MeshMath.lathe(profile: [[0, 0], [0.16, 0], [0.18, 0.02], [0.18, 0.05], [0.15, 0.08], [0, 0.085]], segments: 12),
              P.velvet, at: [0, 0.4, 0])
        p.add(MeshMath.lathe(profile: [[0, 0], [0.2, 0], [0.2, 0.03], [0, 0.03]], segments: 12), P.wood)
        return p
    }

    /// A dining table under a window: pedestal, white cloth, two cups of cocoa. The cloth's top is `tableTop`.
    static func saloonTable(width: Float = 0.62, depth: Float = 0.7) -> Parts {
        var p = Parts()
        p.post(radius: 0.05, height: tableTop - 0.04, P.wood, base: .zero, segments: 8)
        p.box([0.4, 0.04, 0.4], P.wood, at: [0, 0.02, 0], bevel: 0.01)
        p.box([width, 0.03, depth], P.wood, at: [0, tableTop - 0.025, 0], bevel: 0.008)
        p.box([width + 0.04, 0.012, depth + 0.04], P.paper, at: [0, tableTop - 0.006, 0], bevel: 0)
        for sz: Float in [-1, 1] {
            p.box([width + 0.04, 0.14, 0.008], P.paper, at: [0, tableTop - 0.08, sz * (depth / 2 + 0.02)], bevel: 0)
        }
        for (x, z) in [(Float(-0.12), Float(0.2)), (0.13, -0.18)] {
            p.add(MeshMath.cylinder(height: 0.008, radius: 0.055, segments: 10), P.trim, at: [x, tableTop + 0.004, z])
            p.add(MeshMath.lathe(profile: [[0, 0], [0.03, 0], [0.036, 0.065], [0, 0.065]], segments: 10), P.paper,
                  at: [x, tableTop + 0.008, z])
        }
        return p
    }

    /// A claret banquette facing +Z, with a high mahogany-framed back.
    static func banquette(width: Float) -> Parts {
        var p = Parts()
        p.box([width, 0.36, 0.46], P.wood, at: [0, 0.18, 0], bevel: 0.012)
        p.box([width - 0.06, 0.1, 0.44], P.velvet, at: [0, 0.41, 0.01], bevel: 0.03)
        p.box([width, 0.86, 0.08], P.wood, at: [0, 0.79, -0.2], bevel: 0.012)
        p.box([width - 0.08, 0.68, 0.06], P.velvet, at: [0, 0.8, -0.15], bevel: 0.025)
        p.box([width + 0.02, 0.04, 0.1], P.trim, at: [0, 1.23, -0.2], bevel: 0.01)
        return p
    }

    /// Claret curtains tied back either side of a window `width` x `height` centred on the origin, with a pelmet.
    /// For a wall at z = 0.
    static func curtains(width: Float, height: Float) -> Parts {
        var p = Parts()
        p.box([width + 0.34, 0.1, 0.08], P.wood, at: [0, height / 2 + 0.13, 0.1], bevel: 0.012)
        for sx: Float in [-1, 1] {
            let x = sx * (width / 2 + 0.07)
            p.add(MeshMath.lathe(profile: [[0.04, -0.05], [0.07, 0.25], [0.05, 0.5], [0.075, height + 0.12],
                                           [0.04, height + 0.12], [0.04, -0.05]], segments: 7),
                  P.velvet, at: [x, -height / 2 - 0.03, 0.12], scale: [1, 1, 0.6])
            p.add(MeshMath.torus(radius: 0.055, tube: 0.012, segments: 8, sides: 4), P.trim, at: [x, -height * 0.1, 0.12],
                  rotation: pitch(90))
        }
        return p
    }

    /// A claret rug with a cream border and a walnut medallion, for the saloon floor.
    static func rug(_ size: SIMD2<Float>) -> Parts {
        var p = Parts()
        p.box([size.x, 0.008, size.y], P.trim, at: [0, 0.004, 0], bevel: 0)
        p.box([size.x - 0.1, 0.012, size.y - 0.1], P.velvet, at: [0, 0.006, 0], bevel: 0)
        p.add(MeshMath.cylinder(height: 0.014, radius: min(size.x, size.y) * 0.22, segments: 8), P.wood, at: [0, 0, 0],
              scale: [size.x / size.y, 1, 1])
        return p
    }

    // MARK: Compartments

    /// The lower berth against a back wall: mahogany base, claret mattress, a pillow and a folded blanket.
    /// Its top is `berthTop`; `length` along x.
    static func berth(length: Float) -> Parts {
        var p = Parts()
        let d = berthDepth
        p.box([length, berthTop - 0.1, d], P.wood, at: [0, (berthTop - 0.1) / 2, 0], bevel: 0.012)
        p.box([length - 0.02, 0.1, d - 0.04], P.velvet, at: [0, berthTop - 0.05, -0.01], bevel: 0.03)
        p.box([0.3, 0.1, d - 0.16], P.paper, at: [-length / 2 + 0.19, berthTop + 0.05, -0.04], bevel: 0.03)
        p.box([0.22, 0.06, d - 0.1], P.trim, at: [length / 2 - 0.14, berthTop + 0.03, -0.02], bevel: 0.015)
        return p
    }

    /// The upper berth folded up against a back wall, its lower edge at y = 0: a panel with straps.
    static func foldedUpperBerth(length: Float) -> Parts {
        var p = Parts()
        p.box([length, 0.5, 0.08], P.wood, at: [0, 0.25, 0.04], bevel: 0.012)
        p.box([length - 0.08, 0.42, 0.02], P.velvet, at: [0, 0.25, 0.085], bevel: 0)
        for sx: Float in [-0.32, 0.32] {
            p.box([0.04, 0.56, 0.02], P.trim, at: [sx * length, 0.25, 0.1], bevel: 0)
        }
        return p
    }

    /// The corridor partition along x at z = 0, from -width/2 to width/2: a mahogany dado, glazing bars above,
    /// a cream head rail, and doorways. Each door is (centre x, width, open, number).
    struct CompartmentDoor {
        var centre: Float
        var width: Float
        var open: Bool
        var number: String
    }

    static let partitionHeight: Float = 2.4
    static let dadoHeight: Float = 0.8
    static let doorHeight: Float = 2.05

    static func corridorPartition(width: Float, doors: [CompartmentDoor]) -> Parts {
        var p = Parts()
        let t: Float = 0.06, h = partitionHeight
        let gaps = doors.map { RoomBuilder.Opening(center: $0.centre, bottom: 0, width: $0.width, height: doorHeight) }
        for (lo, hi) in RoomBuilder.spans(from: -width / 2, to: width / 2, minus: gaps) {
            p.block(from: [lo, 0, -t / 2], to: [hi, dadoHeight, t / 2], P.wood, bevel: 0.008)
            p.block(from: [lo, dadoHeight, -t / 2 - 0.01], to: [hi, dadoHeight + 0.04, t / 2 + 0.01], P.trim, bevel: 0.006)
            // Glazing bars every 0.5 m or so; the glass itself is left out so the compartments read.
            let bays = max(Int(((hi - lo) / 0.5).rounded()), 1)
            for k in 0...bays {
                let x = lo + (hi - lo) * Float(k) / Float(bays)
                p.block(from: [x - 0.025, dadoHeight, -t / 2], to: [x + 0.025, doorHeight, t / 2], P.wood, bevel: 0.006)
            }
        }
        p.block(from: [-width / 2, doorHeight, -t / 2], to: [width / 2, doorHeight + 0.07, t / 2], P.trim, bevel: 0.008)
        p.block(from: [-width / 2, h - 0.05, -t / 2], to: [width / 2, h, t / 2], P.wood, bevel: 0.008)
        for k in 0...Int(width / 0.6) {
            let x = -width / 2 + 0.025 + Float(k) * (width - 0.05) / Float(Int(width / 0.6))
            p.block(from: [x - 0.02, doorHeight + 0.07, -t / 2], to: [x + 0.02, h - 0.05, t / 2], P.wood, bevel: 0)
        }
        for door in doors {
            // Number plate over the doorway.
            p.box([0.16, 0.12, 0.012], P.paper, at: [door.centre, doorHeight + 0.17, t / 2 + 0.006], bevel: 0)
            p.add(Lettering.mesh(door.number, capHeight: 0.07, depth: 0.006, stroke: 0.18), P.wood,
                  at: [door.centre, doorHeight + 0.17, t / 2 + 0.014])
            // An open door is run back to the left, behind the partition, so it never hides the compartment.
            p.append(compartmentDoor(width: door.width), at: [door.centre - (door.open ? door.width * 0.7 : 0), 0,
                                                              door.open ? -t / 2 - 0.03 : 0])
        }
        return p
    }

    /// A sliding compartment door: mahogany frame, a dado panel and a cream handle. The glass is left out.
    static func compartmentDoor(width: Float) -> Parts {
        var p = Parts()
        let h = doorHeight - 0.02, t: Float = 0.035
        for sx: Float in [-1, 1] {
            p.box([0.07, h, t], P.wood, at: [sx * (width / 2 - 0.035), h / 2, 0], bevel: 0.006)
        }
        p.box([width, 0.08, t], P.wood, at: [0, h - 0.04, 0], bevel: 0.006)
        p.box([width, dadoHeight, t], P.wood, at: [0, dadoHeight / 2, 0], bevel: 0.006)
        p.box([0.025, 0.16, 0.03], P.trim, at: [-width / 2 + 0.1, 1.05, t / 2 + 0.012], bevel: 0.006)
        return p
    }

    /// A plain mahogany wall between two compartments, running along z from z = 0 to `length`.
    static func crossPartition(length: Float, height: Float = partitionHeight) -> Parts {
        var p = Parts()
        p.block(from: [-0.03, 0, 0], to: [0.03, height, length], P.wood, bevel: 0.008)
        p.block(from: [-0.04, dadoHeight, 0], to: [0.04, dadoHeight + 0.04, length], P.trim, bevel: 0.006)
        return p
    }

    /// The corridor's claret runner along x, with cream borders.
    static func runner(length: Float, width: Float = 0.62) -> Parts {
        var p = Parts()
        p.box([length, 0.01, width], P.velvet, at: [0, 0.005, 0], bevel: 0)
        for sz: Float in [-1, 1] {
            p.box([length, 0.012, 0.04], P.trim, at: [0, 0.006, sz * (width / 2 - 0.02)], bevel: 0)
        }
        return p
    }

    // MARK: Conductor's cabin

    /// The conductor's flap desk against a back wall, top at `deskTop`, with pigeonholes of forms above it.
    static func conductorDesk(width: Float = 0.9) -> Parts {
        var p = Parts()
        let d = deskDepth
        p.box([width, 0.04, d], P.wood, at: [0, deskTop - 0.02, 0], bevel: 0.01)
        for sx: Float in [-1, 1] {
            p.box([0.04, deskTop - 0.04, 0.04], P.wood, at: [sx * (width / 2 - 0.05), (deskTop - 0.04) / 2, d / 2 - 0.06],
                  bevel: 0.01)
        }
        p.box([width - 0.1, 0.03, 0.04], P.trim, at: [0, 0.18, d / 2 - 0.06], bevel: 0.006)
        // Pigeonholes on the wall above the back of the desk.
        let top = deskTop + 0.62
        p.box([width, 0.025, 0.22], P.wood, at: [0, top, -d / 2 + 0.11], bevel: 0.006)
        p.box([width, 0.025, 0.22], P.wood, at: [0, deskTop + 0.3, -d / 2 + 0.11], bevel: 0.006)
        for k in 0...4 {
            let x = -width / 2 + 0.0125 + Float(k) * (width - 0.025) / 4
            p.box([0.02, 0.62, 0.22], P.wood, at: [x, deskTop + 0.31, -d / 2 + 0.11], bevel: 0)
        }
        for k in 0..<4 {
            let x = -width / 2 + (width / 4) * (Float(k) + 0.5)
            p.box([0.14, 0.1, 0.16], P.paper, at: [x, deskTop + 0.38, -d / 2 + 0.1], bevel: 0, rotation: roll(Float(k % 2) * 5))
            if k != 2 { p.box([0.14, 0.08, 0.16], P.paper, at: [x, deskTop + 0.08, -d / 2 + 0.1], bevel: 0) }
        }
        return p
    }

    /// A small iron stove with a glowing door and its pipe, up to `pipeTop`.
    static func stove(pipeTop: Float = 2.7) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0.12], [0.2, 0.12], [0.23, 0.2], [0.23, 0.62], [0.18, 0.72], [0.07, 0.76],
                                       [0, 0.76]], segments: 12), P.floor)
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3
            p.box([0.04, 0.14, 0.04], P.floor, at: [0.15 * sin(a), 0.07, 0.15 * cos(a)], bevel: 0.01)
        }
        p.box([0.14, 0.12, 0.02], P.glow, at: [0, 0.36, 0.225], bevel: 0)
        p.box([0.2, 0.03, 0.03], P.trim, at: [0, 0.65, 0.2], bevel: 0.008)
        p.post(radius: 0.055, height: pipeTop - 0.76, P.floor, base: [0, 0.76, 0], segments: 8)
        p.add(MeshMath.lathe(profile: [[0, 0], [0.08, 0], [0.085, 0.09], [0.04, 0.13], [0, 0.13]], segments: 10), P.trim,
              at: [0.1, 0.62, 0.06], scale: [0.9, 0.9, 0.9])
        return p
    }

    /// A row of coat hooks for a wall at z = 0 with the conductor's greatcoat and a spare cap. `coat` is the
    /// conductor's coat colour so the coat reads as his.
    static func coatHooks(coat: MaterialSpec) -> Parts {
        var p = Parts()
        p.box([0.7, 0.1, 0.03], P.wood, at: [0, 1.75, 0.015], bevel: 0.008)
        for x: Float in [-0.24, 0, 0.24] {
            p.rod(from: [x, 1.75, 0.03], to: [x, 1.8, 0.12], radius: 0.01, P.trim, segments: 6)
        }
        p.add(MeshMath.lathe(profile: [[0.05, 1.0], [0.17, 0.9], [0.2, 0.2], [0.22, 0], [0.05, 0], [0.05, 1.0]], segments: 9),
              coat, at: [-0.12, 0.75, 0.15], scale: [1, 1, 0.55])
        p.add(MeshMath.lathe(profile: [[0, 0], [0.11, 0], [0.11, 0.08], [0, 0.1]], segments: 10), coat,
              at: [0.24, 1.66, 0.1])
        p.add(MeshMath.cylinder(height: 0.015, radius: 0.12, segments: 10), P.floor, at: [0.24, 1.665, 0.15], scale: [1, 1, 0.8])
        return p
    }

    /// The box of stray gloves the conductor keeps and nobody claims.
    static func strayGloveBox() -> Parts {
        var p = Parts()
        let s: SIMD3<Float> = [0.5, 0.26, 0.36], t: Float = 0.02
        p.box([s.x, t, s.z], P.wood, at: [0, t / 2, 0], bevel: 0)
        for sz: Float in [-1, 1] { p.box([s.x, s.y, t], P.wood, at: [0, s.y / 2, sz * (s.z / 2 - t / 2)], bevel: 0) }
        for sx: Float in [-1, 1] { p.box([t, s.y, s.z], P.wood, at: [sx * (s.x / 2 - t / 2), s.y / 2, 0], bevel: 0) }
        p.box([0.2, 0.08, 0.008], P.paper, at: [0, s.y * 0.6, s.z / 2 + 0.004], bevel: 0)
        var rng = SeededRandom(seed: 47)
        for k in 0..<6 {
            let at: SIMD3<Float> = [-0.15 + Float(k % 3) * 0.15, s.y - 0.02 + rng.next() * 0.04, k < 3 ? -0.06 : 0.07]
            p.add(MeshMath.box(size: [0.16, 0.04, 0.09], bevel: 0.015), k % 2 == 0 ? P.velvet : P.cut, at: at,
                  rotation: yaw(rng.next() * 60 - 30) * roll(rng.next() * 16 - 8))
        }
        return p
    }

    // MARK: Evidence (bespoke)

    /// The outline of a violin case seen from above, length along x (neck end +x).
    static func violinCaseOutline(length: Float = 0.8, wide: Float = 0.3, narrow: Float = 0.17) -> [SIMD2<Float>] {
        let h = length / 2
        return [[-h, -wide / 2 + 0.03], [-h + 0.03, -wide / 2], [-0.05, -wide / 2], [h - 0.03, -narrow / 2],
                [h, -narrow / 2 + 0.03], [h, narrow / 2 - 0.03], [h - 0.03, narrow / 2], [-0.05, wide / 2],
                [-h + 0.03, wide / 2], [-h, wide / 2 - 0.03]]
    }

    /// The Kestrel's case, lying open and empty: a mahogany shell, a claret lining with the violin's hollow,
    /// the lid standing open along the back edge, brass clasps, hinges and handle.
    static func violinCase() -> Parts {
        var p = Parts()
        let shellHeight: Float = 0.1
        let flat = pitch(-90)
        let outline = violinCaseOutline()
        // Shell, then the lining inset a little and a fraction above, then the hollow where the violin lay.
        p.add(MeshMath.extrude(outline: outline, depth: shellHeight, chamfer: 0.01), P.wood, at: [0, shellHeight / 2, 0],
              rotation: flat)
        let lining = violinCaseOutline(length: 0.74, wide: 0.25, narrow: 0.12)
        p.add(MeshMath.extrude(outline: lining, depth: 0.012), P.velvet, at: [0, shellHeight - 0.002, 0], rotation: flat)
        p.add(MeshMath.extrude(outline: violinOutline(scale: 1.05), depth: 0.006), P.wood,
              at: [-0.06, shellHeight + 0.004, 0], rotation: flat)
        // The lid, open past upright and leaning back on its hinges.
        let lidTurn = MeshMath.rotation(pitch: -105)
        let hingeZ: Float = -0.15
        p.add(MeshMath.extrude(outline: outline, depth: 0.05, chamfer: 0.01), P.wood,
              at: [0, shellHeight, hingeZ] + lidTurn.act([0, 0.025, 0.15]), rotation: lidTurn * flat)
        p.add(MeshMath.extrude(outline: lining, depth: 0.01), P.velvet,
              at: [0, shellHeight, hingeZ] + lidTurn.act([0, -0.002, 0.15]), rotation: lidTurn * flat)
        for x: Float in [-0.22, 0.18] {
            p.box([0.04, 0.03, 0.02], P.brass, at: [x, shellHeight - 0.01, 0.14], bevel: 0.005)
            p.box([0.06, 0.02, 0.02], P.brass, at: [x, shellHeight + 0.005, hingeZ - 0.008], bevel: 0.004)
        }
        p.add(MeshMath.torus(radius: 0.05, tube: 0.01, segments: 10, sides: 4), P.brass, at: [-0.05, shellHeight * 0.5, 0.16],
              rotation: pitch(90), scale: [1.4, 1, 1])
        return p
    }

    /// The galley key hook, on a wall at z = 0: a painted label plate reading CARRIAGE KEY above an empty brass
    /// hook. The origin is the plate's centre on the wall.
    static func keyHook() -> Parts {
        var p = Parts()
        p.box([0.26, 0.15, 0.012], P.paper, at: [0, 0.02, 0.006], bevel: 0)
        p.box([0.28, 0.17, 0.006], P.brass, at: [0, 0.02, 0.003], bevel: 0)
        p.add(Lettering.mesh("CARRIAGE", capHeight: 0.026, depth: 0.004, stroke: 0.2), P.brass, at: [0, 0.06, 0.014])
        p.add(Lettering.mesh("KEY", capHeight: 0.026, depth: 0.004, stroke: 0.2), P.brass, at: [0, 0.02, 0.014])
        // The hook: a brass rose, a shank and an upturned tip, nothing hanging on it.
        p.add(MeshMath.cylinder(height: 0.012, radius: 0.022, segments: 10), P.brass, at: [0, -0.04, 0.018],
              rotation: pitch(90))
        p.rod(from: [0, -0.04, 0.02], to: [0, -0.06, 0.085], radius: 0.007, P.brass, segments: 6)
        p.rod(from: [0, -0.06, 0.085], to: [0, -0.03, 0.105], radius: 0.007, P.brass, segments: 6)
        return p
    }

    /// A lady's kid glove lying flat, fingers to +x, with a brass button at the wrist. Built at 1:1.
    static func glove() -> Parts {
        var p = Parts()
        let outline: [SIMD2<Float>] = [
            [-0.12, -0.045], [-0.02, -0.05], [0.02, -0.075], [0.055, -0.09], [0.07, -0.08], [0.03, -0.045],
            [0.11, -0.045], [0.12, -0.035], [0.11, -0.025], [0.04, -0.022],
            [0.125, -0.016], [0.135, -0.004], [0.125, 0.006], [0.045, 0.006],
            [0.12, 0.014], [0.128, 0.026], [0.118, 0.036], [0.04, 0.032],
            [0.1, 0.042], [0.106, 0.052], [0.096, 0.06], [0.02, 0.055], [-0.12, 0.05],
        ]
        p.add(MeshMath.extrude(outline: outline, depth: 0.018, chamfer: 0.005), P.paper, at: [0, 0.009, 0],
              rotation: pitch(-90) * roll(0))
        p.add(MeshMath.cylinder(height: 0.008, radius: 0.012, segments: 8), P.brass, at: [-0.09, 0.02, 0.0])
        p.box([0.012, 0.004, 0.09], P.brass, at: [-0.1, 0.019, 0], bevel: 0)
        return p
    }

    // MARK: The prize

    /// Half the width of a violin's body at a point along its length (x from -0.18 at the bottom to 0.18 at
    /// the shoulders): lower bout, waist and upper bout.
    static func violinHalfWidth(_ x: Float) -> Float {
        let lower = 0.105 * exp(-pow((x + 0.085) / 0.085, 2))
        let upper = 0.085 * exp(-pow((x - 0.1) / 0.075, 2))
        return max(0.055, lower, upper) * (1 - pow(abs(x) / 0.185, 8))
    }

    /// The body outline seen from above, length along x.
    static func violinOutline(scale: Float = 1) -> [SIMD2<Float>] {
        let n = 18
        var top: [SIMD2<Float>] = []
        for i in 0...n {
            let x = -0.18 + 0.36 * Float(i) / Float(n)
            top.append([x * scale, max(violinHalfWidth(x), 0.012) * scale])
        }
        return top + top.reversed().map { SIMD2($0.x, -$0.y) }
    }

    /// The Kestrel Violin, lying flat with its scroll to +x: a honey top on a mahogany body, the neck,
    /// pegbox and scroll (with the little kestrel carved on it), tailpiece, bridge and four pale strings.
    /// The origin is the body's centre.
    static func violin() -> Parts {
        var p = Parts()
        let flat = pitch(-90)
        p.add(MeshMath.extrude(outline: violinOutline(), depth: 0.04, chamfer: 0.006), P.wood, rotation: flat)
        p.add(MeshMath.extrude(outline: violinOutline(scale: 0.97), depth: 0.008), P.cut, at: [0, 0.022, 0], rotation: flat)
        // f-holes.
        for sz: Float in [-1, 1] {
            p.box([0.07, 0.003, 0.008], P.wood, at: [0.0, 0.027, sz * 0.04], bevel: 0, rotation: yaw(sz * 12))
        }
        // Neck and fingerboard, pegbox, scroll, pegs.
        p.box([0.15, 0.025, 0.032], P.wood, at: [0.25, 0.01, 0], bevel: 0.006)
        p.box([0.24, 0.012, 0.04], P.wood, at: [0.16, 0.034, 0], bevel: 0.003)
        p.box([0.07, 0.03, 0.03], P.wood, at: [0.355, 0.012, 0], bevel: 0.006)
        p.add(MeshMath.torus(radius: 0.018, tube: 0.009, segments: 10, sides: 4), P.wood, at: [0.4, 0.015, 0],
              rotation: pitch(90))
        p.add(MeshMath.box(size: [0.02, 0.016, 0.012], bevel: 0.004), P.cut, at: [0.418, 0.03, 0], rotation: roll(20))
        for (x, sz) in [(Float(0.335), Float(1)), (0.335, -1), (0.365, 1), (0.365, -1)] {
            p.rod(from: [x, 0.012, sz * 0.012], to: [x, 0.012, sz * 0.045], radius: 0.006, P.wood, segments: 6)
        }
        // Tailpiece, bridge, chinrest, strings.
        p.box([0.09, 0.012, 0.04], P.wood, at: [-0.13, 0.03, 0], bevel: 0.004)
        p.box([0.012, 0.03, 0.06], P.cut, at: [-0.01, 0.038, 0], bevel: 0.003)
        p.box([0.05, 0.014, 0.07], P.wood, at: [-0.165, 0.03, 0.03], bevel: 0.006)
        for k in 0..<4 {
            let z = -0.012 + Float(k) * 0.008
            p.box([0.43, 0.002, 0.0025], P.paper, at: [0.1, 0.044, z], bevel: 0)
        }
        return p
    }
}
