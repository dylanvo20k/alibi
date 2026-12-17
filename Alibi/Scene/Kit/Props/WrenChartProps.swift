// Scene/Kit/Props/WrenChartProps.swift
// Furniture, containers, bespoke evidence and the prize of The Wren Chart (Harrowgate Hall's auction rooms).
// Owned by DIO-wren (docs/specs/DIO-wren.md section 4). Every prop is built in its own space: origin at the
// centre of its footprint on the surface it stands on (or on the wall face it hangs from), +Y up, front +Z.
// Brass appears only on evidence and the prize: in this kit brass means "tap me".
import Foundation
import simd

enum WrenChartProps {
    typealias P = Palette

    static func yaw(_ d: Float) -> simd_quatf { MeshMath.rotation(yaw: d) }
    static func pitch(_ d: Float) -> simd_quatf { MeshMath.rotation(pitch: d) }
    static func roll(_ d: Float) -> simd_quatf { MeshMath.rotation(roll: d) }

    /// The same parts moved by `offset`.
    static func moved(_ parts: Parts, by offset: SIMD3<Float>) -> Parts {
        var p = Parts()
        p.append(parts, at: offset)
        return p
    }

    /// A container whose moving part is a drawer or a lid, in the prop's own space.
    struct Container {
        var body: Parts
        var moving: Parts
        var pivot: SIMD3<Float>
        var openOffset: SIMD3<Float> = .zero
        var openEulerDegrees: SIMD3<Float> = .zero
        /// Where a concealed item rests once the container is open: the open drawer's floor, or the tray under
        /// a lid (prop space, base of the item).
        var restsAt: SIMD3<Float>
        /// The inside of the drawer or tray when open (prop space), for the tests.
        var openVolume: SceneLayout.Box

        func opening(id: String, title: String) -> OpeningSpec {
            OpeningSpec(id: id, title: title, moving: moving, pivot: pivot, openOffset: openOffset,
                        openEulerDegrees: openEulerDegrees)
        }
    }

    // MARK: Lamps

    /// A banker's lamp standing on a desk: a stone-grey stem under a green half-round shade over the globe.
    static func bankersLamp() -> PropBuilder.Lamp {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.09, 0], [0.09, 0.015], [0.05, 0.035], [0, 0.035]], segments: 12), P.wood)
        p.rod(from: [0, 0.035, -0.02], to: [0, 0.27, -0.02], radius: 0.011, P.trim)
        p.rod(from: [0, 0.27, -0.02], to: [0, 0.3, 0.01], radius: 0.009, P.trim)
        // The shade: a half-round shell lying along x, open underneath.
        var arc: [SIMD2<Float>] = []
        for i in 0...8 { let a = Float.pi * Float(i) / 8; arc.append([0.085 * cos(a), 0.085 * sin(a)]) }
        for i in (0...8).reversed() { let a = Float.pi * Float(i) / 8; arc.append([0.07 * cos(a), 0.07 * sin(a)]) }
        p.add(MeshMath.extrude(outline: arc, depth: 0.3, chamfer: 0), P.velvet, at: [0, 0.31, 0.02], rotation: yaw(90))
        for sx: Float in [-1, 1] {
            p.box([0.012, 0.02, 0.17], P.trim, at: [sx * 0.15, 0.315, 0.02], bevel: 0)
        }
        return PropBuilder.Lamp(parts: p, globeCentre: [0, 0.335, 0.02], globeRadius: 0.035)
    }

    /// A caged bulkhead light on a wall whose face is at z = 0.
    static func bulkheadSconce() -> PropBuilder.Lamp {
        var p = Parts()
        p.add(MeshMath.cylinder(height: 0.04, radius: 0.1, segments: 12), P.trim, at: [0, 0, 0.02], rotation: pitch(90))
        for a in stride(from: Float(0), to: 360, by: 60) {
            let r = MeshMath.rotation(roll: a)
            p.rod(from: [0, 0, 0.04] + r.act([0.085, 0, 0]), to: [0, 0, 0.13] + r.act([0.045, 0, 0]), radius: 0.006, P.trim,
                  segments: 4)
        }
        p.add(MeshMath.torus(radius: 0.07, tube: 0.008, segments: 12, sides: 4), P.trim, at: [0, 0, 0.09],
              rotation: pitch(90))
        return PropBuilder.Lamp(parts: p, globeCentre: [0, 0, 0.085], globeRadius: 0.055)
    }

    // MARK: Saleroom

    /// The auctioneer's rostrum: a stepped platform and a panelled pulpit with a green baize front and a sloped
    /// book rest.
    static let rostrumDeck: Float = 0.3
    static func rostrum() -> Parts {
        var p = Parts()
        p.box([1.4, rostrumDeck, 1.1], P.wood, at: [0, rostrumDeck / 2, 0])
        p.box([0.6, rostrumDeck / 2, 0.3], P.wood, at: [-0.35, rostrumDeck / 4, 0.7])
        p.box([1.44, 0.04, 1.14], P.trim, at: [0, rostrumDeck - 0.02, 0], bevel: 0.012)
        let top = rostrumDeck + 1.05
        p.box([1.0, 1.05, 0.08], P.wood, at: [0.15, rostrumDeck + 0.525, 0.38])
        for sx: Float in [-1, 1] { p.box([0.08, 1.05, 0.5], P.wood, at: [0.15 + sx * 0.46, rostrumDeck + 0.525, 0.17]) }
        p.box([0.8, 0.62, 0.02], P.velvet, at: [0.15, rostrumDeck + 0.52, 0.43], bevel: 0.006)
        p.box([1.1, 0.05, 0.62], P.trim, at: [0.15, top + 0.02, 0.15], bevel: 0.015, rotation: pitch(-14))
        p.box([0.5, 0.02, 0.34], P.paper, at: [0.15, top + 0.07, 0.17], bevel: 0, rotation: pitch(-14) * yaw(4))
        // The sounding block.
        p.post(radius: 0.06, height: 0.03, P.wood, base: [0.52, top + 0.08, 0.02], segments: 10)
        return p
    }

    /// A gilt-less sale chair: slim walnut frame, green seat and back pad. Faces +Z.
    static func saleChair() -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.04, 0.44, 0.04], P.wood, at: [sx * 0.18, 0.22, sz * 0.17], bevel: 0)
        } }
        p.box([0.42, 0.04, 0.42], P.wood, at: [0, 0.46, 0], bevel: 0)
        p.box([0.38, 0.04, 0.38], P.velvet, at: [0, 0.5, 0.01], bevel: 0)
        for sx: Float in [-1, 1] { p.box([0.035, 0.46, 0.035], P.wood, at: [sx * 0.18, 0.7, -0.19], bevel: 0) }
        p.box([0.4, 0.05, 0.03], P.wood, at: [0, 0.92, -0.19], bevel: 0)
        p.box([0.3, 0.24, 0.02], P.velvet, at: [0, 0.74, -0.18], bevel: 0)
        return p
    }

    /// Seat height of `saleChair` (top of the pad).
    static let saleChairSeat: Float = 0.52

    /// Chairs side by side along x, centred on the origin.
    static func chairRow(count: Int, spacing: Float = 0.6) -> Parts {
        var p = Parts()
        let first = -Float(count - 1) * spacing / 2
        for i in 0..<count { p.append(saleChair(), at: [first + Float(i) * spacing, 0, 0]) }
        return p
    }

    /// A framed picture hanging on a wall whose face is at z = 0: walnut frame, paper mount and a landscape
    /// blocked in with two flat shapes.
    static func wallPicture(width: Float, height: Float, seed: UInt32) -> Parts {
        var p = Parts()
        let f: Float = 0.06, d: Float = 0.045
        p.box([width, f, d], P.wood, at: [0, height / 2 - f / 2, d / 2], bevel: 0)
        p.box([width, f, d], P.wood, at: [0, -height / 2 + f / 2, d / 2], bevel: 0)
        p.box([f, height - 2 * f, d], P.wood, at: [-width / 2 + f / 2, 0, d / 2], bevel: 0)
        p.box([f, height - 2 * f, d], P.wood, at: [width / 2 - f / 2, 0, d / 2], bevel: 0)
        let iw = width - 2 * f, ih = height - 2 * f
        p.box([iw, ih, 0.012], P.paper, at: [0, 0, 0.012], bevel: 0)
        var rng = SeededRandom(seed: seed)
        let horizon = -ih * 0.1 + rng.next() * ih * 0.2
        p.box([iw * 0.86, ih / 2 + horizon - 0.04, 0.006], P.velvet, at: [0, (-ih / 2 + horizon) / 2 - 0.01, 0.02],
              bevel: 0)
        let w = iw * (0.25 + 0.2 * rng.next())
        p.box([w, ih * 0.22, 0.006], P.trim, at: [(rng.next() - 0.5) * (iw - w) * 0.8, horizon + ih * 0.1, 0.02], bevel: 0)
        return p
    }

    /// A standing easel with a lot card and a small framed picture.
    static func lotEasel() -> Parts {
        var p = Parts()
        let lean = pitch(-10)
        for sx: Float in [-1, 1] {
            p.box([0.04, 1.6, 0.04], P.wood, at: lean.act([sx * 0.24, 0.8, 0]), bevel: 0.01, rotation: lean * roll(sx * -4))
        }
        p.rod(from: [0, 1.4, -0.1], to: [0, 0, -0.5], radius: 0.018, P.wood)
        p.box([0.62, 0.04, 0.1], P.wood, at: lean.act([0, 0.78, 0.04]), bevel: 0.01, rotation: lean)
        var picture = wallPicture(width: 0.56, height: 0.44, seed: 7)
        picture.box([0.18, 0.1, 0.006], P.paper, at: [0.14, -0.3, 0.02], bevel: 0)
        p.append(picture, at: lean.act([0, 1.03, 0.05]), rotation: lean)
        return p
    }

    // MARK: Entrance Hall

    /// An umbrella stand with two umbrellas, a little wet.
    static func umbrellaStand() -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.13, 0], [0.14, 0.04], [0.12, 0.55], [0.13, 0.58], [0.115, 0.58],
                                       [0.105, 0.06], [0, 0.06]], segments: 12), P.trim)
        for (x, z, tilt): (Float, Float, Float) in [(-0.03, 0.02, 8), (0.04, -0.03, -10)] {
            let r = roll(tilt)
            p.add(MeshMath.lathe(profile: [[0.006, 0], [0.05, 0.12], [0.06, 0.55], [0.012, 0.62]], segments: 8),
                  tilt > 0 ? P.floor : P.velvet, at: [x, 0.1, z], rotation: r)
            p.rod(from: [x, 0.1, z] + r.act([0, 0.6, 0]), to: [x, 0.1, z] + r.act([0, 0.85, 0]), radius: 0.008, P.wood,
                  segments: 4)
        }
        return p
    }

    // MARK: Library

    /// The cataloguer's desk: a writing table with turned legs, a card-index box, and one wide drawer under the
    /// top (`catalogueDeskDrawer`). Top at `PropBuilder.deskTop`.
    static func catalogueDesk() -> Container {
        let top = PropBuilder.deskTop, w: Float = 1.3, d: Float = 0.7
        var body = Parts()
        body.box([w, 0.05, d], P.wood, at: [0, top - 0.025, 0])
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            body.add(MeshMath.lathe(profile: [[0, 0], [0.03, 0], [0.024, 0.2], [0.034, 0.36], [0.026, 0.55],
                                              [0.032, top - 0.05], [0, top - 0.05]], segments: 8),
                     P.wood, at: [sx * (w / 2 - 0.06), 0, sz * (d / 2 - 0.06)])
        } }
        // Aprons: back, sides, and the front either side of the drawer.
        let apronY = top - 0.05 - 0.075
        body.box([w - 0.12, 0.15, 0.025], P.wood, at: [0, apronY, -d / 2 + 0.05], bevel: 0.006)
        for sx: Float in [-1, 1] {
            body.box([0.025, 0.15, d - 0.12], P.wood, at: [sx * (w / 2 - 0.05), apronY, 0], bevel: 0.006)
            body.box([0.32, 0.15, 0.025], P.wood, at: [sx * 0.46, apronY, d / 2 - 0.05], bevel: 0.006)
        }
        // On the top: blotter, the card-index box with its cards, a pen tray.
        body.box([0.52, 0.01, 0.34], P.velvet, at: [-0.28, top + 0.005, -0.05], bevel: 0.004)
        body.box([0.3, 0.16, 0.2], P.wood, at: [0.4, top + 0.08, -0.18], bevel: 0.012)
        for i in 0..<6 { body.box([0.004, 0.06, 0.17], P.paper, at: [0.28 + Float(i) * 0.045, top + 0.18, -0.18], bevel: 0) }
        body.box([0.2, 0.02, 0.05], P.trim, at: [-0.28, top + 0.01, -0.29], bevel: 0.006)

        let drawer = drawerBox(width: 0.56, height: 0.12, depth: 0.5)
        let front = d / 2 - 0.04
        let pivot = SIMD3<Float>(0, apronY, front - 0.25)
        let travel: Float = 0.38
        return Container(body: body, moving: moved(drawer.parts, by: pivot), pivot: pivot, openOffset: [0, 0, travel],
                         restsAt: pivot + [0, drawer.floor, travel - 0.03],
                         openVolume: SceneLayout.Box(center: pivot + [0, 0.01, travel], size: drawer.inner))
    }

    /// A drawer box centred on its own volume: front panel with a pull, sides, back and a baize-lined floor.
    /// `floor` is the inner floor's height from the centre; `inner` the usable volume.
    static func drawerBox(width: Float, height: Float, depth: Float) -> (parts: Parts, floor: Float, inner: SIMD3<Float>) {
        var p = Parts()
        let t: Float = 0.018
        p.box([width + 0.04, height + 0.02, 0.025], P.wood, at: [0, 0, depth / 2], bevel: 0)
        p.box([0.1, 0.022, 0.025], P.trim, at: [0, 0, depth / 2 + 0.024], bevel: 0)
        for sx: Float in [-1, 1] { p.box([t, height - 0.02, depth - 0.02], P.wood, at: [sx * (width / 2 - t / 2), -0.01, -0.01], bevel: 0) }
        p.box([width, height - 0.02, t], P.wood, at: [0, -0.01, -depth / 2 + t / 2], bevel: 0)
        p.box([width - 2 * t, 0.01, depth - 0.04], P.velvet, at: [0, -height / 2 + 0.005, -0.01], bevel: 0)
        return (p, -height / 2 + 0.01, [width - 2 * t, height - 0.02, depth - 0.05])
    }

    // MARK: Gallery

    /// The heavy gallery easel that shows Lot 12: two raked uprights, a cross rail and a padded ledge.
    static let easelLedgeTop: Float = 0.82
    static let easelLean: Float = -8
    static func displayEasel() -> Parts {
        var p = Parts()
        let lean = pitch(easelLean)
        for sx: Float in [-1, 1] {
            p.box([0.07, 2.0, 0.07], P.wood, at: lean.act([sx * 0.42, 1.0, 0.03]), bevel: 0.015, rotation: lean)
            p.box([0.12, 0.04, 0.16], P.wood, at: [sx * 0.42, 0.02, 0.03])
        }
        p.box([0.96, 0.06, 0.06], P.wood, at: lean.act([0, 1.86, 0.03]), bevel: 0.015, rotation: lean)
        p.rod(from: lean.act([0, 1.7, -0.1]), to: [0, 0, -0.62], radius: 0.025, P.wood)
        p.box([1.0, 0.05, 0.16], P.wood, at: [0, easelLedgeTop - 0.025, 0.02], bevel: 0.012)
        p.box([1.02, 0.03, 0.04], P.velvet, at: [0, easelLedgeTop - 0.02, 0.1], bevel: 0.008)
        return p
    }

    /// A low stanchion line: three posts and two green ropes, in front of the easel.
    static func ropeLine(width: Float) -> Parts {
        var p = Parts()
        let xs: [Float] = [-width / 2, 0, width / 2]
        for x in xs {
            p.add(MeshMath.lathe(profile: [[0, 0], [0.12, 0], [0.12, 0.03], [0.025, 0.05], [0.02, 0.86], [0.04, 0.9],
                                           [0, 0.94]], segments: 10), P.trim, at: [x, 0, 0])
        }
        for i in 0..<2 {
            let a = SIMD3<Float>(xs[i], 0.86, 0), b = SIMD3<Float>(xs[i + 1], 0.86, 0)
            let mid = (a + b) / 2 - [0, 0.14, 0]
            p.rod(from: a, to: mid, radius: 0.016, P.velvet, segments: 6)
            p.rod(from: mid, to: b, radius: 0.016, P.velvet, segments: 6)
        }
        return p
    }

    /// The insurer's examination table with the frame's backing board (`frameBacking`) lying hinged over a
    /// shallow tray. The board lifts on its back edge.
    static let examTop: Float = 0.78
    static func examinationTable() -> Container {
        var body = Parts()
        let w: Float = 1.1, d: Float = 0.72
        body.box([w, 0.05, d], P.wood, at: [0, examTop - 0.025, 0])
        body.box([w - 0.06, 0.012, d - 0.06], P.velvet, at: [0, examTop + 0.006, 0], bevel: 0)
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            body.box([0.05, examTop - 0.05, 0.05], P.wood, at: [sx * (w / 2 - 0.05), (examTop - 0.05) / 2, sz * (d / 2 - 0.05)],
                     bevel: 0.01)
        } }
        body.box([w - 0.1, 0.03, d - 0.1], P.wood, at: [0, 0.16, 0], bevel: 0.008)
        // The tray the backing board closes over.
        let tray = SIMD3<Float>(0.62, 0.05, 0.5), trayY = examTop + 0.012
        for sx: Float in [-1, 1] {
            body.box([0.02, tray.y, tray.z], P.wood, at: [sx * (tray.x / 2 - 0.01), trayY + tray.y / 2, 0.02], bevel: 0)
        }
        for sz: Float in [-1, 1] {
            body.box([tray.x, tray.y, 0.02], P.wood, at: [0, trayY + tray.y / 2, 0.02 + sz * (tray.z / 2 - 0.01)], bevel: 0)
        }
        body.box([tray.x - 0.04, 0.006, tray.z - 0.04], P.paper, at: [0, trayY + 0.003, 0.02], bevel: 0)
        // A loupe and a screwdriver beside the tray.
        body.add(MeshMath.torus(radius: 0.035, tube: 0.008, segments: 10, sides: 4), P.trim, at: [0.43, examTop + 0.02, 0.18])
        body.rod(from: [0.38, examTop + 0.02, -0.2], to: [0.47, examTop + 0.02, -0.05], radius: 0.008, P.trim, segments: 5)

        // The backing board: plywood, with four screw holes and an old paper label.
        let hinge = SIMD3<Float>(0, trayY + tray.y + 0.01, 0.02 - tray.z / 2 - 0.02)
        var board = Parts()
        let bz = tray.z + 0.04
        board.box([tray.x + 0.04, 0.02, bz], P.cut, at: hinge + [0, 0, bz / 2], bevel: 0.004)
        board.box([0.2, 0.004, 0.12], P.paper, at: hinge + [0.12, 0.012, bz / 2 + 0.06], bevel: 0, rotation: yaw(6))
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            board.box([0.02, 0.004, 0.02], P.floor, at: hinge + [sx * 0.27, 0.012, bz / 2 + sz * 0.22], bevel: 0)
        } }
        let floor = trayY + 0.006
        return Container(body: body, moving: board, pivot: hinge, openOffset: [0, 0.02, 0],
                         openEulerDegrees: [-105, 0, 0], restsAt: [0, floor, 0.02],
                         openVolume: SceneLayout.Box(center: [0, floor + 0.1, 0.02], size: [tray.x, 0.2, tray.z]))
    }

    // MARK: Auctioneer's Office

    /// A small floor safe: stone-grey body, a plywood door panel, a dial and a handle.
    static func safe() -> Parts {
        var p = Parts()
        p.box([0.62, 0.72, 0.56], P.trim, at: [0, 0.4, 0], bevel: 0.03)
        p.box([0.5, 0.58, 0.02], P.floor, at: [0, 0.42, 0.28], bevel: 0.01)
        p.add(MeshMath.cylinder(height: 0.03, radius: 0.07, segments: 12), P.cut, at: [0.05, 0.48, 0.3], rotation: pitch(90))
        p.box([0.03, 0.14, 0.03], P.cut, at: [-0.15, 0.42, 0.31], bevel: 0.008)
        for sx: Float in [-1, 1] { p.box([0.08, 0.04, 0.4], P.floor, at: [sx * 0.24, 0.02, 0], bevel: 0.01) }
        return p
    }

    /// A four-drawer filing cabinet against a wall.
    static func filingCabinet() -> Parts {
        var p = Parts()
        p.box([0.5, 1.3, 0.6], P.wood, at: [0, 0.65, 0.3], bevel: 0)
        for k in 0..<4 {
            let y = 0.18 + Float(k) * 0.31
            p.box([0.42, 0.26, 0.02], P.cut, at: [0, y, 0.605], bevel: 0)
            p.box([0.12, 0.025, 0.025], P.trim, at: [0, y + 0.06, 0.62], bevel: 0)
            p.box([0.08, 0.04, 0.006], P.paper, at: [0, y - 0.03, 0.617], bevel: 0)
        }
        p.box([0.3, 0.05, 0.22], P.paper, at: [0.02, 1.325, 0.3], bevel: 0.01, rotation: yaw(-8))
        return p
    }

    // MARK: Porter's Lodge

    /// The lodge counter: a panelled front, a top at `PropBuilder.counterTop`, a flap and a bell push.
    static func lodgeCounter(width: Float) -> Parts {
        var p = Parts()
        let top = PropBuilder.counterTop
        p.box([width, top - 0.04, 0.5], P.wood, at: [0, (top - 0.04) / 2, 0])
        p.box([width + 0.06, 0.04, 0.6], P.trim, at: [0, top - 0.02, 0.02], bevel: 0.012)
        let panels = max(Int(width / 0.45), 2)
        let pw = (width - 0.1) / Float(panels)
        for i in 0..<panels {
            let x = -width / 2 + 0.05 + pw * (Float(i) + 0.5)
            p.box([pw - 0.08, top - 0.3, 0.02], P.velvet, at: [x, (top - 0.04) / 2, 0.255], bevel: 0.006)
        }
        p.box([width - 0.1, 0.08, 0.04], P.trim, at: [0, 0.04, 0.24], bevel: 0.01)
        p.post(radius: 0.03, height: 0.03, P.trim, base: [width / 2 - 0.15, top, 0.15], segments: 10)
        return p
    }

    /// Pigeonholes and a key board on a wall whose face is at z = 0.
    static func pigeonholes(width: Float, seed: UInt32) -> Parts {
        var p = Parts()
        let h: Float = 0.9, d: Float = 0.3, cols = 5, rows = 4
        p.box([width, h, 0.02], P.wood, at: [0, h / 2, 0.01], bevel: 0)
        for c in 0...cols {
            p.box([0.02, h, d], P.wood, at: [-width / 2 + width * Float(c) / Float(cols), h / 2, d / 2], bevel: 0)
        }
        for r in 0...rows { p.box([width, 0.02, d], P.wood, at: [0, h * Float(r) / Float(rows), d / 2], bevel: 0) }
        var rng = SeededRandom(seed: seed)
        for c in 0..<cols { for r in 0..<rows where rng.next() < 0.6 {
            let x = -width / 2 + width * (Float(c) + 0.5) / Float(cols)
            p.box([width / Float(cols) * 0.7, 0.03 + 0.08 * rng.next(), d * 0.8], P.paper,
                  at: [x, h * Float(r) / Float(rows) + 0.06, d / 2], bevel: 0)
        } }
        return p
    }

    /// The key board: a plywood panel with rows of hooks and grey keys, two hooks empty.
    static func keyBoard() -> Parts {
        var p = Parts()
        p.box([0.7, 0.5, 0.025], P.cut, at: [0, 0, 0.0125], bevel: 0)
        for r in 0..<3 { for c in 0..<6 where !(r == 1 && (c == 2 || c == 3)) {
            let at = SIMD3<Float>(-0.27 + Float(c) * 0.108, 0.15 - Float(r) * 0.15, 0.03)
            p.box([0.016, 0.06, 0.012], P.trim, at: at - [0, 0.03, 0], bevel: 0)
            p.box([0.03, 0.05, 0.004], P.paper, at: at - [0, 0.085, -0.004], bevel: 0)
        } }
        return p
    }

    static func stool() -> Parts {
        var p = Parts()
        p.post(radius: 0.17, height: 0.05, P.wood, base: [0, 0.62, 0], segments: 12)
        for a: Float in [0, 120, 240] {
            let r = yaw(a)
            p.rod(from: r.act([0.12, 0.62, 0]), to: r.act([0.2, 0, 0]), radius: 0.018, P.wood, segments: 6)
        }
        p.add(MeshMath.torus(radius: 0.15, tube: 0.012, segments: 12, sides: 4), P.wood, at: [0, 0.25, 0])
        return p
    }

    // MARK: Strongroom Corridor

    /// A long stone-grey runner with a green border.
    static func runner(length: Float, width: Float = 0.9) -> Parts {
        var p = Parts()
        p.box([width, 0.012, length], P.velvet, at: [0, 0.006, 0], bevel: 0)
        p.box([width - 0.12, 0.014, length - 0.12], P.trim, at: [0, 0.007, 0], bevel: 0)
        return p
    }

    /// A porter's sack truck leaning on its wheels.
    static func sackTrolley() -> Parts {
        var p = Parts()
        let lean = pitch(-18)
        for sx: Float in [-1, 1] {
            p.box([0.04, 1.25, 0.04], P.trim, at: lean.act([sx * 0.2, 0.62, 0]) + [0, 0.08, 0], bevel: 0.01, rotation: lean)
            p.add(MeshMath.cylinder(height: 0.06, radius: 0.12, segments: 12), P.floor, at: [sx * 0.27, 0.12, -0.08],
                  rotation: roll(90))
        }
        for y: Float in [0.45, 0.9] { p.box([0.44, 0.03, 0.03], P.trim, at: lean.act([0, y, 0]) + [0, 0.08, 0], bevel: 0, rotation: lean) }
        p.box([0.48, 0.02, 0.24], P.trim, at: [0, 0.03, 0.1], bevel: 0.006)
        return p
    }

    /// Two fire buckets on a wall bracket (wall face at z = 0).
    static func fireBuckets() -> Parts {
        var p = Parts()
        p.box([0.7, 0.05, 0.2], P.wood, at: [0, 0.9, 0.1], bevel: 0.01)
        for sx: Float in [-1, 1] {
            p.add(MeshMath.lathe(profile: [[0, 0], [0.09, 0], [0.12, 0.25], [0.105, 0.25], [0.08, 0.02], [0, 0.02]],
                                 segments: 10), P.velvet, at: [sx * 0.17, 0.925, 0.11])
            p.box([0.06, 0.02, 0.004], P.paper, at: [sx * 0.17, 1.05, 0.215], bevel: 0)
        }
        return p
    }

    // MARK: Strongroom

    /// The vault door: a thick grey slab with a round boss and a spoked wheel, hinged at x = 0 and lying along +x
    /// (its outside face towards +z).
    static func vaultDoor(width: Float = 1.0, height: Float = 2.05) -> Parts {
        var p = Parts()
        let t: Float = 0.2
        p.box([width, height, t], P.trim, at: [width / 2, height / 2, 0], bevel: 0.03)
        p.box([width - 0.16, height - 0.16, 0.02], P.floor, at: [width / 2, height / 2, t / 2 + 0.005], bevel: 0.01)
        let boss = SIMD3<Float>(width / 2, height * 0.52, t / 2 + 0.02)
        p.add(MeshMath.cylinder(height: 0.05, radius: 0.18, segments: 14), P.trim, at: boss, rotation: pitch(90))
        p.add(MeshMath.torus(radius: 0.16, tube: 0.015, segments: 14, sides: 4), P.cut, at: boss + [0, 0, 0.09],
              rotation: pitch(90))
        for a: Float in [0, 60, 120] {
            let r = roll(a)
            p.rod(from: boss + [0, 0, 0.09] + r.act([-0.16, 0, 0]), to: boss + [0, 0, 0.09] + r.act([0.16, 0, 0]),
                  radius: 0.012, P.cut, segments: 5)
        }
        p.rod(from: boss, to: boss + [0, 0, 0.09], radius: 0.025, P.cut, segments: 6)
        for y: Float in [0.35, height - 0.35] { p.box([0.08, 0.22, t + 0.06], P.floor, at: [0.02, y, 0], bevel: 0.015) }
        return p
    }

    /// Grey steel shelving against a wall at z = 0, with lot boxes and rolled documents.
    static func steelRack(width: Float, seed: UInt32) -> Parts {
        var p = Parts()
        let d: Float = 0.5, h: Float = 2.2
        for sx: Float in [-1, 1] { for z: Float in [0.03, d - 0.03] {
            p.box([0.04, h, 0.04], P.trim, at: [sx * (width / 2 - 0.02), h / 2, z], bevel: 0)
        } }
        var rng = SeededRandom(seed: seed)
        for k in 0..<4 {
            let y = 0.15 + Float(k) * 0.62
            p.box([width, 0.03, d], P.trim, at: [0, y, d / 2], bevel: 0)
            var x = -width / 2 + 0.08
            while x < width / 2 - 0.3 {
                let w = 0.22 + rng.next() * 0.25, bh = 0.18 + rng.next() * 0.25
                if rng.next() < 0.3 {
                    p.add(MeshMath.cylinder(height: d * 0.8, radius: 0.05, segments: 8), P.paper,
                          at: [x + 0.06, y + 0.065, d / 2], rotation: pitch(90))
                    x += 0.16
                } else {
                    p.box([w, bh, d * 0.75], rng.next() < 0.5 ? P.cut : P.wood, at: [x + w / 2, y + 0.015 + bh / 2, d / 2],
                          bevel: 0)
                    p.box([0.08, 0.05, 0.004], P.paper, at: [x + w / 2, y + 0.015 + bh * 0.6, d / 2 + d * 0.375 + 0.003],
                          bevel: 0)
                    x += w + 0.04
                }
            }
        }
        return p
    }

    /// A plan chest: a wide low cabinet of shallow drawers with a bare frame lying on top where Lot 12 waited.
    static func planChest() -> Parts {
        var p = Parts()
        let w: Float = 1.4, d: Float = 0.8, h: Float = 0.86
        p.box([w, h, d], P.wood, at: [0, h / 2, 0], bevel: 0.015)
        for k in 0..<5 {
            let y = 0.1 + Float(k) * 0.15
            p.box([w - 0.1, 0.11, 0.02], P.cut, at: [0, y + 0.05, d / 2], bevel: 0.006)
            for sx: Float in [-1, 1] { p.box([0.12, 0.02, 0.02], P.trim, at: [sx * 0.4, y + 0.05, d / 2 + 0.018], bevel: 0.004) }
        }
        p.box([w + 0.04, 0.04, d + 0.04], P.wood, at: [0, h + 0.02, 0], bevel: 0.01)
        // An empty frame and its tissue, left on the chest.
        let frame = SIMD3<Float>(0.1, h + 0.04, 0.02)
        for sz: Float in [-1, 1] { p.box([0.9, 0.04, 0.06], P.wood, at: frame + [0, 0.02, sz * 0.33], bevel: 0.008) }
        for sx: Float in [-1, 1] { p.box([0.06, 0.04, 0.6], P.wood, at: frame + [sx * 0.42, 0.02, 0], bevel: 0.008) }
        p.box([0.6, 0.004, 0.42], P.paper, at: frame + [-0.05, 0.003, 0.05], bevel: 0, rotation: yaw(9))
        return p
    }

    // MARK: Conservation Workshop

    /// The conservator's bench: a thick top at `benchTop` with a cutting mat, sheets, weights and a brush pot, on
    /// trestle legs, with the drawer (`workshopBenchDrawer`) at the front right.
    static let benchTop: Float = 0.9
    static func workbench() -> Container {
        var body = Parts()
        let w: Float = 1.9, d: Float = 0.8, top = benchTop
        body.box([w, 0.07, d], P.wood, at: [0, top - 0.035, 0])
        for sx: Float in [-1, 1] {
            body.box([0.08, top - 0.07, d - 0.14], P.wood, at: [sx * (w / 2 - 0.12), (top - 0.07) / 2, 0])
        }
        body.box([w - 0.3, 0.05, 0.05], P.wood, at: [0, 0.2, -0.2], bevel: 0.01)
        // The drawer housing under the top, right of centre.
        let housing = SIMD3<Float>(0.6, 0.16, d - 0.08), hx: Float = 0.45
        let hy = top - 0.07 - housing.y / 2
        body.box([housing.x + 0.04, 0.02, housing.z], P.wood, at: [hx, hy - housing.y / 2 - 0.01, 0], bevel: 0)
        for sx: Float in [-1, 1] {
            body.box([0.02, housing.y, housing.z], P.wood, at: [hx + sx * (housing.x / 2 + 0.01), hy, 0], bevel: 0)
        }
        // On the top: cutting mat, sheets of old paper, a weight, a brush pot and a bone folder.
        body.box([0.8, 0.008, 0.52], P.velvet, at: [-0.45, top + 0.004, 0.04], bevel: 0)
        body.box([0.46, 0.006, 0.34], P.paper, at: [-0.42, top + 0.011, 0.06], bevel: 0, rotation: yaw(-5))
        body.box([0.4, 0.004, 0.3], P.cut, at: [-0.48, top + 0.016, 0.02], bevel: 0, rotation: yaw(7))
        body.box([0.12, 0.05, 0.06], P.trim, at: [-0.15, top + 0.025, -0.12], bevel: 0.01)
        body.post(radius: 0.045, height: 0.12, P.trim, base: [0.75, top, -0.25], segments: 10)
        for i in 0..<3 { body.rod(from: [0.74 + Float(i) * 0.012, top + 0.1, -0.25], to: [0.72 + Float(i) * 0.03, top + 0.26, -0.28],
                                  radius: 0.006, P.wood, segments: 4) }
        let drawer = drawerBox(width: housing.x - 0.04, height: housing.y - 0.02, depth: housing.z - 0.06)
        let pivot = SIMD3<Float>(hx, hy, 0.0)
        let travel: Float = 0.36
        return Container(body: body, moving: moved(drawer.parts, by: pivot), pivot: pivot, openOffset: [0, 0, travel],
                         restsAt: pivot + [0, drawer.floor, travel - 0.03],
                         openVolume: SceneLayout.Box(center: pivot + [0, 0.01, travel], size: drawer.inner))
    }

    /// A nipping press: a cast-iron frame with a screw and a wheel on a stand.
    static func nippingPress() -> Parts {
        var p = Parts()
        p.box([0.6, 0.78, 0.5], P.wood, at: [0, 0.39, 0], bevel: 0.015)
        p.box([0.5, 0.06, 0.4], P.trim, at: [0, 0.81, 0], bevel: 0.01)
        for sx: Float in [-1, 1] { p.box([0.07, 0.5, 0.12], P.trim, at: [sx * 0.2, 1.09, 0], bevel: 0.015) }
        p.box([0.5, 0.1, 0.14], P.trim, at: [0, 1.38, 0], bevel: 0.02)
        p.rod(from: [0, 1.0, 0], to: [0, 1.6, 0], radius: 0.03, P.cut, segments: 8)
        p.box([0.34, 0.05, 0.3], P.floor, at: [0, 0.98, 0], bevel: 0.01)
        p.add(MeshMath.torus(radius: 0.2, tube: 0.018, segments: 14, sides: 4), P.trim, at: [0, 1.62, 0])
        return p
    }

    /// A drying line between two posts with sheets pegged on it. Spans x from -length/2 to length/2.
    static func dryingLine(length: Float) -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] {
            p.post(radius: 0.025, height: 1.9, P.wood, base: [sx * length / 2, 0, 0], segments: 6)
            p.box([0.3, 0.03, 0.3], P.wood, at: [sx * length / 2, 0.015, 0], bevel: 0.008)
        }
        p.rod(from: [-length / 2, 1.85, 0], to: [length / 2, 1.85, 0], radius: 0.005, P.trim, segments: 4)
        let n = max(Int(length / 0.45), 2)
        for i in 0..<n {
            let x = -length / 2 + length * (Float(i) + 0.5) / Float(n)
            p.box([0.34, 0.46, 0.006], P.paper, at: [x, 1.6, 0], bevel: 0, rotation: yaw(Float(i % 2) * 6 - 3))
        }
        return p
    }

    /// A tilted drawing board with a half-traced chart and a ruler: where the facsimile was made.
    static func drawingBoard() -> Parts {
        var p = Parts()
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.05, 0.8, 0.05], P.wood, at: [sx * 0.5, 0.4, sz * 0.3], bevel: 0.01)
        } }
        let tilt = pitch(28)
        let c = SIMD3<Float>(0, 0.92, 0)
        p.box([1.2, 0.04, 0.8], P.wood, at: c, bevel: 0.01, rotation: tilt)
        p.box([0.9, 0.006, 0.6], P.paper, at: c + tilt.act([0, 0.024, 0]), bevel: 0, rotation: tilt)
        // Coastline strokes on the copy.
        for (x, z, l, a): (Float, Float, Float, Float) in [(-0.2, -0.1, 0.3, 20), (0.05, 0.05, 0.25, -35), (0.22, -0.12, 0.2, 60)] {
            p.box([l, 0.004, 0.012], P.floor, at: c + tilt.act([x, 0.03, z]), bevel: 0, rotation: tilt * yaw(a))
        }
        p.box([1.0, 0.012, 0.04], P.trim, at: c + tilt.act([0, 0.035, 0.32]), bevel: 0, rotation: tilt)
        return p
    }

    // MARK: Packing Room

    /// The packing bench: a long top with a roll of brown paper on a holder, string and a stack of tube caps.
    static let packingTop: Float = 0.9
    static func packingBench(width: Float) -> Parts {
        var p = Parts()
        let d: Float = 0.75, top = packingTop
        p.box([width, 0.06, d], P.wood, at: [0, top - 0.03, 0])
        for sx: Float in [-1, 1] { for sz: Float in [-1, 1] {
            p.box([0.06, top - 0.06, 0.06], P.wood, at: [sx * (width / 2 - 0.08), (top - 0.06) / 2, sz * (d / 2 - 0.08)],
                  bevel: 0.01)
        } }
        p.box([width - 0.2, 0.03, d - 0.2], P.wood, at: [0, 0.18, 0], bevel: 0.008)
        // Paper roll on two brackets at the left end, a sheet pulled across the top.
        let rollX = -width / 2 + 0.2
        for sz: Float in [-1, 1] { p.box([0.04, 0.2, 0.04], P.trim, at: [rollX, top + 0.1, sz * 0.3], bevel: 0) }
        p.add(MeshMath.cylinder(height: 0.56, radius: 0.08, segments: 12), P.cut, at: [rollX, top + 0.13, 0],
              rotation: pitch(90))
        p.box([0.7, 0.004, 0.55], P.cut, at: [rollX + 0.45, top + 0.003, 0.02], bevel: 0)
        p.post(radius: 0.05, height: 0.08, P.paper, base: [width / 2 - 0.25, top, -0.2], segments: 10)
        // Folded boxes waiting.
        p.box([0.4, 0.14, 0.3], P.cut, at: [-width / 2 + 0.3, 0.27, 0], bevel: 0.01)
        p.box([0.36, 0.12, 0.28], P.cut, at: [-width / 2 + 0.32, 0.4, 0.01], bevel: 0.01, rotation: yaw(8))
        return p
    }

    /// The label cabinet: a low chest of drawers; its top drawer holds the carrier labels (`labelDrawer`).
    static let labelCabinetTop: Float = 0.66
    static func labelCabinet() -> Container {
        var body = Parts()
        let w: Float = 0.9, d: Float = 0.55, h: Float = labelCabinetTop
        body.box([w, 0.04, d], P.wood, at: [0, h - 0.02, 0], bevel: 0.01)
        body.box([w, 0.08, d], P.wood, at: [0, 0.04, 0], bevel: 0.01)
        for sx: Float in [-1, 1] { body.box([0.03, h - 0.12, d], P.wood, at: [sx * (w / 2 - 0.015), h / 2, 0], bevel: 0) }
        body.box([w - 0.06, h - 0.12, 0.02], P.wood, at: [0, h / 2, -d / 2 + 0.01], bevel: 0)
        // The lower drawers (fixed fronts), each with a paper card.
        for k in 0..<2 {
            let y = 0.15 + Float(k) * 0.16
            body.box([w - 0.08, 0.14, 0.02], P.cut, at: [0, y + 0.07, d / 2 - 0.01], bevel: 0.006)
            body.box([0.1, 0.05, 0.004], P.paper, at: [0, y + 0.08, d / 2 + 0.002], bevel: 0)
        }
        // A spike of used labels on the top.
        body.post(radius: 0.05, height: 0.015, P.wood, base: [0.25, h, -0.1], segments: 8)
        body.rod(from: [0.25, h + 0.015, -0.1], to: [0.25, h + 0.2, -0.1], radius: 0.004, P.trim, segments: 4)
        for i in 0..<3 { body.box([0.1, 0.003, 0.06], P.paper, at: [0.25, h + 0.05 + Float(i) * 0.03, -0.1], bevel: 0,
                                  rotation: yaw(Float(i) * 25)) }
        let drawer = drawerBox(width: w - 0.1, height: 0.14, depth: d - 0.06)
        let pivot = SIMD3<Float>(0, 0.15 + 2 * 0.16 + 0.07, 0.02)
        let travel: Float = 0.3
        return Container(body: body, moving: moved(drawer.parts, by: pivot), pivot: pivot, openOffset: [0, 0, travel],
                         restsAt: pivot + [0, drawer.floor, travel - 0.03],
                         openVolume: SceneLayout.Box(center: pivot + [0, 0.01, travel], size: drawer.inner))
    }

    /// The map tube booked for tomorrow's carrier (`mapTube`): a kraft tube standing upright with grey bands and
    /// a paper carrier's label; its cap lifts and tips in the reveal.
    static let tubeHeight: Float = 1.0
    static let tubeRadius: Float = 0.09
    static func mapTube() -> Container {
        var body = Parts()
        let h = tubeHeight, r = tubeRadius
        body.post(radius: r, height: h, P.cut, base: .zero, segments: 14, bevel: 0.006)
        body.post(radius: r + 0.012, height: 0.04, P.trim, base: .zero, segments: 14)
        for y: Float in [0.3, 0.7] {
            body.add(MeshMath.torus(radius: r + 0.002, tube: 0.008, segments: 14, sides: 4), P.trim, at: [0, y, 0])
        }
        // The carrier's label, tied on with string.
        body.box([0.12, 0.17, 0.006], P.paper, at: [0.02, 0.52, r + 0.012], bevel: 0, rotation: roll(-6))
        body.box([0.08, 0.012, 0.004], P.floor, at: [0.02, 0.56, r + 0.017], bevel: 0, rotation: roll(-6))
        body.box([0.06, 0.012, 0.004], P.floor, at: [0.01, 0.52, r + 0.017], bevel: 0, rotation: roll(-6))
        var cap = Parts()
        cap.post(radius: r + 0.014, height: 0.09, P.trim, base: [0, h - 0.06, 0], segments: 14, bevel: 0.008)
        let pivot = SIMD3<Float>(r + 0.014, h - 0.06, 0)
        return Container(body: body, moving: cap, pivot: pivot, openOffset: [0.05, 0.12, 0],
                         openEulerDegrees: [0, 0, -70], restsAt: [0, h * 0.5, 0],
                         openVolume: SceneLayout.Box(center: [0, h / 2, 0], size: [2 * r, h, 2 * r]))
    }

    /// A wicker-coloured bin of map tubes, some leaning.
    static func tubeBin(seed: UInt32) -> Parts {
        var p = Parts()
        p.add(MeshMath.lathe(profile: [[0, 0], [0.24, 0], [0.26, 0.5], [0.23, 0.5], [0.21, 0.04], [0, 0.04]], segments: 12),
              P.wood)
        var rng = SeededRandom(seed: seed)
        for i in 0..<5 {
            let a = Float(i) * 72 + rng.next() * 20
            let base = yaw(a).act([0.1, 0.04, 0])
            let tilt = yaw(a) * roll(-6 - rng.next() * 10)
            let len = 0.8 + rng.next() * 0.35
            p.add(MeshMath.cylinder(height: len, radius: 0.045, segments: 8), i % 2 == 0 ? P.cut : P.paper,
                  at: base + tilt.act([0, len / 2, 0]), rotation: tilt)
        }
        return p
    }

    /// Parcels stacked on the floor, tied with string.
    static func parcelStack(seed: UInt32) -> Parts {
        var p = Parts()
        var rng = SeededRandom(seed: seed)
        var y: Float = 0
        for k in 0..<3 {
            let s = SIMD3<Float>(0.6 - Float(k) * 0.1 + rng.next() * 0.08, 0.22 + rng.next() * 0.12, 0.45 - Float(k) * 0.06)
            let turn = yaw((rng.next() - 0.5) * 20)
            p.box(s, P.cut, at: [0, y + s.y / 2, 0], bevel: 0.012, rotation: turn)
            p.box([0.012, s.y + 0.004, s.z + 0.004], P.floor, at: [0, y + s.y / 2, 0], bevel: 0, rotation: turn)
            p.box([0.12, 0.004, 0.08], P.paper, at: [0.12, y + s.y + 0.002, 0.05], bevel: 0, rotation: turn)
            y += s.y
        }
        return p
    }

    /// A cork board of carrier labels on a wall whose face is at z = 0.
    static func labelBoard(seed: UInt32) -> Parts {
        var p = Parts()
        p.box([0.9, 0.6, 0.03], P.cut, at: [0, 0, 0.015], bevel: 0)
        p.box([0.96, 0.66, 0.02], P.wood, at: [0, 0, 0.005], bevel: 0)
        var rng = SeededRandom(seed: seed)
        for r in 0..<2 { for c in 0..<4 {
            let at = SIMD3<Float>(-0.32 + Float(c) * 0.21 + (rng.next() - 0.5) * 0.04, 0.13 - Float(r) * 0.27, 0.034)
            p.box([0.14, 0.09, 0.004], P.paper, at: at, bevel: 0, rotation: roll((rng.next() - 0.5) * 14))
            p.box([0.08, 0.01, 0.003], P.floor, at: at + [0, 0.015, 0.003], bevel: 0, rotation: roll((rng.next() - 0.5) * 6))
        } }
        return p
    }

    /// The loading door's two plank leaves standing open inside the room. Hinged at x = ±width/2, the leaves
    /// fold back towards -x and +x along the inside of a wall whose face is at x = 0, opening at local z = 0.
    static func loadingDoorLeaves(width: Float, height: Float) -> Parts {
        var p = Parts()
        let leaf = width / 2
        for sz: Float in [-1, 1] {
            let hinge = SIMD3<Float>(-0.04, 0, sz * width / 2)
            let turn = yaw(sz * 100)
            p.box([0.05, height, leaf], P.wood, at: hinge + turn.act([0, height / 2, -sz * leaf / 2]), bevel: 0.01, rotation: turn)
            for y: Float in [0.3, height - 0.3] {
                p.box([0.02, 0.1, leaf - 0.06], P.trim, at: hinge + turn.act([-0.035, y, -sz * leaf / 2]), bevel: 0,
                      rotation: turn)
            }
        }
        return p
    }

    /// A hoist beam through the gable over the loading door, with its chain and hook. Origin on the outside
    /// wall face, beam along +x.
    static func hoistBeam(reach: Float) -> Parts {
        var p = Parts()
        p.box([reach + 0.4, 0.16, 0.16], P.wood, at: [reach / 2 - 0.2, 0, 0], bevel: 0.02)
        p.box([0.12, 0.08, 0.2], P.trim, at: [reach - 0.08, -0.12, 0], bevel: 0.01)
        p.rod(from: [reach - 0.08, -0.16, 0], to: [reach - 0.08, -0.9, 0], radius: 0.01, P.trim, segments: 4)
        p.add(MeshMath.torus(radius: 0.05, tube: 0.012, segments: 8, sides: 4), P.trim, at: [reach - 0.08, -0.95, 0],
              rotation: pitch(90))
        return p
    }

    // MARK: Bespoke evidence and the prize (brass is allowed here)

    /// The framed chart standing on the easel ledge: a brass moulding, a paper slip and the chart's coast in
    /// grey ink (the facsimile; it looks like Lot 12). Leans back with the easel; base at y 0, built 1:1.
    static let frameSize = SIMD2<Float>(0.9, 0.7)
    static func framedChart() -> Parts {
        var p = Parts()
        let lean = pitch(easelLean), w = frameSize.x, h = frameSize.y, m: Float = 0.07, t: Float = 0.05
        func put(_ size: SIMD3<Float>, _ material: MaterialSpec, _ at: SIMD3<Float>) {
            p.box(size, material, at: lean.act(at), bevel: min(0.008, size.z / 3), rotation: lean)
        }
        put([w, m, t], P.brass, [0, m / 2, 0])
        put([w, m, t], P.brass, [0, h - m / 2, 0])
        put([m, h - 2 * m, t], P.brass, [-w / 2 + m / 2, h / 2, 0])
        put([m, h - 2 * m, t], P.brass, [w / 2 - m / 2, h / 2, 0])
        put([w - 2 * m, h - 2 * m, 0.012], P.paper, [0, h / 2, -0.004])
        p.append(chartInk(width: w - 2 * m - 0.08, height: h - 2 * m - 0.08), at: lean.act([0, h / 2, 0.004]), rotation: lean)
        return p
    }

    /// A chart's ink in the plane z = 0, facing +Z: a coastline, rhumb lines and a cartouche box.
    static func chartInk(width: Float, height: Float) -> Parts {
        var p = Parts()
        let coast: [SIMD2<Float>] = [[-0.5, 0.42], [-0.3, 0.3], [-0.22, 0.08], [-0.34, -0.12], [-0.18, -0.3], [0.05, -0.38],
                                     [0.12, -0.5]]
        for i in 0..<(coast.count - 1) {
            let a = coast[i] * [width, height], b = coast[i + 1] * [width, height]
            p.rod(from: [a.x, a.y, 0], to: [b.x, b.y, 0], radius: 0.006, P.trim, segments: 4)
        }
        let rose = SIMD3<Float>(0.18 * width, 0.08 * height, 0)
        for a in stride(from: Float(0), to: 180, by: 45) {
            let r = roll(a)
            p.rod(from: rose + r.act([-0.22 * width, 0, 0]), to: rose + r.act([0.22 * width, 0, 0]), radius: 0.0025, P.trim,
                  segments: 3)
        }
        p.box([0.2 * width, 0.12 * height, 0.004], P.trim, at: [0.3 * width, 0.36 * height, 0], bevel: 0)
        return p
    }

    /// A bidder's paddle lying on the floor or a seat: a paper disc on a brass handle with a stroke-lettered
    /// number. Built 1:1, base at y 0, the disc towards +x.
    static func paddle(number: String) -> Parts {
        var p = Parts()
        let disc = MeshMath.cylinder(height: 0.012, radius: 0.13, segments: 16)
        p.add(disc, P.paper, at: [0.12, 0.006, 0])
        p.add(MeshMath.torus(radius: 0.13, tube: 0.008, segments: 16, sides: 4), P.brass, at: [0.12, 0.008, 0])
        p.box([0.26, 0.016, 0.04], P.brass, at: [-0.13, 0.012, 0], bevel: 0.005)
        p.add(Lettering.mesh(number, capHeight: 0.1, depth: 0.006, stroke: 0.2), P.brass, at: [0.12, 0.015, 0],
              rotation: pitch(-90))
        return p
    }

    /// The Wren Chart itself: a sheet with its top and bottom edges still rolled from the tube, the ink of its
    /// coast and a brass compass rose. Upright, facing +Z, centred on the origin.
    static func wrenChart() -> Parts {
        var p = Parts()
        let w: Float = 0.62, h: Float = 0.46
        p.box([w, h, 0.006], P.paper, at: .zero, bevel: 0)
        for sy: Float in [-1, 1] {
            p.add(MeshMath.cylinder(height: w + 0.02, radius: 0.024, segments: 10), P.paper, at: [0, sy * h / 2, -0.012],
                  rotation: roll(90))
        }
        p.append(chartInk(width: w - 0.06, height: h - 0.08), at: [0, 0, 0.005])
        let rose = SIMD3<Float>(0.18 * (w - 0.06), 0.08 * (h - 0.08), 0.008)
        p.add(MeshMath.torus(radius: 0.045, tube: 0.006, segments: 12, sides: 4), P.brass, at: rose, rotation: pitch(90))
        p.add(MeshMath.extrude(outline: [[0, 0.07], [0.014, 0], [0, -0.07], [-0.014, 0]], depth: 0.006), P.brass, at: rose)
        return p
    }
}

