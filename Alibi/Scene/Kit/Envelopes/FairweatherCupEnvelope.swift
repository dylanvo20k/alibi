// Scene/Kit/Envelopes/FairweatherCupEnvelope.swift
// Gull Rock Light's envelope (PLAN-GAME 4.2, docs/specs/DIO-fairweather.md section 7): the white skin of the
// tower, the gallery with its rail and the grey line, the glazed lantern under its lead cupola, the optic that
// turns in it and the beam it throws, the slate and tarred roofs at the tower's foot, the rock, the sea with a
// swell at the foot of the slip, the rain, and the two façade panels (SF6). World space. Owned by
// DIO-fairweather. Every static node is named `building.*`; nothing here is brass.
import Foundation
import simd

/// The name the stage's beacon plugin looks for (kept here: Scene/Kit never imports the stage).
enum BeaconNode {
    static let name = "building.beacon"
}

enum FairweatherCupEnvelope {
    typealias P = Palette
    typealias D = FairweatherCupDiorama
    typealias Props = FairweatherCupProps

    /// The grid in world space, from the diorama's wing.
    static let columns: [Float] = D.wingShape.boundaries
    static let back: Float = RoomBuilder.backFace - RoomBuilder.wallThickness     // the back wall's outer face
    static let front: Float = RoomBuilder.front
    static let eaves: Float = RoomBuilder.height
    static let storey: Float = D.wingShape.storeyHeight
    static let towerTop: Float = 3 * storey + RoomBuilder.height
    static let lanternFloor: Float = 3 * storey
    /// The tower column's outer faces and the middle of its interior.
    static var towerLeft: Float { columns[2] }
    static var towerRight: Float { columns[3] }
    static let towerAxis: Float = {
        let i = D.wingShape.interior(column: D.towerColumn)
        return (i.x0 + i.x1) / 2
    }()

    static let skin: Float = 0.1               // the cladding's thickness
    static let galleryReach: Float = 0.62      // how far the gallery stands out from the cladding
    static let railHeight: Float = 0.95
    static let cupolaRise: Float = 1.0
    /// The sea's surface, the plinth's top and base, and how far the sea reaches beyond the wing's seaward end.
    static let seaLevel: Float = -0.14
    static let plinthTop: Float = -RoomBuilder.slabThickness
    static let plinthBase: Float = -0.8
    static let seaReach: Float = 1.75

    static func envelope() -> DioramaEnvelope {
        DioramaEnvelope(nodes: nodes(), facade: facade())
    }

    static func nodes() -> [NodeSpec] {
        var b = Parts()
        lowRoofs(&b)
        cladding(&b)
        gallery(&b)
        lantern(&b)
        optic(&b)
        sea(&b)
        rock(&b)
        b.add(rain(), P.trim)
        return b.nodes(prefix: "building") + [beacon()]
    }

    // MARK: Helpers

    /// A wall slab across x in `x` over the (z, y) rectangle, with rectangular holes cut in it.
    static func sideWall(_ b: inout Parts, x: (Float, Float), z: (Float, Float), y: (Float, Float),
                         holes: [(z: (Float, Float), y: (Float, Float))], _ material: MaterialSpec) {
        let boxes = holes.map { h in
            SceneLayout.Box(center: [(h.z.0 + h.z.1) / 2, 0, (h.y.0 + h.y.1) / 2], size: [h.z.1 - h.z.0, 1, h.y.1 - h.y.0])
        }
        for r in RoomBuilder.subtract(rect: (z.0, y.0, z.1, y.1), holes: boxes) {
            b.block(from: [x.0, r.1, r.0], to: [x.1, r.3, r.2], material, bevel: 0)
        }
    }

    /// A wall slab across z in `z` over the (x, y) rectangle, with rectangular holes cut in it.
    static func backWall(_ b: inout Parts, z: (Float, Float), x: (Float, Float), y: (Float, Float),
                         holes: [(x: (Float, Float), y: (Float, Float))], _ material: MaterialSpec) {
        let boxes = holes.map { h in
            SceneLayout.Box(center: [(h.x.0 + h.x.1) / 2, 0, (h.y.0 + h.y.1) / 2], size: [h.x.1 - h.x.0, 1, h.y.1 - h.y.0])
        }
        for r in RoomBuilder.subtract(rect: (x.0, y.0, x.1, y.1), holes: boxes) {
            b.block(from: [r.0, r.1, z.0], to: [r.2, r.3, z.1], material, bevel: 0)
        }
    }

    /// The hole the cladding leaves round an opening of a tower room on `storey`: the opening grown by its frame.
    static func hole(_ o: RoomBuilder.Opening, storey s: Int, grow: Float = 0.07) -> (along: (Float, Float), y: (Float, Float)) {
        let floor = Float(s) * storey
        return ((o.center - o.width / 2 - grow, o.center + o.width / 2 + grow),
                (floor + o.bottom - grow, floor + o.bottom + o.height + grow))
    }

    /// The low roofs stop this far back from the open front (a cut face shows their thickness): the selection
    /// spot hangs above and in front of the figure it lights and casts no shadow, so a roof over the front of a
    /// room would catch a bright disc of it. Cut back, the spot falls into the room.
    static let roofCut: Float = 1.3

    /// The height of a gabled roof with its ridge at `ridge` over the middle of the house, at depth `z`.
    static func roofHeight(ridge: Float, z: Float) -> Float {
        eaves + (ridge - eaves) * (1 - abs(z) / front)
    }

    /// A gabled roof over x in `x0...x1`, its ridge along x over the middle of the house, eaves at `eaves` at the
    /// back and cut off at `roofCut` at the front.
    static func gable(x0: Float, x1: Float, ridge: Float, overhang: Float = 0.1) -> Mesh {
        // Under a quarter turn the outline's x runs along world -z and the extrusion along world x.
        let outline: [SIMD2<Float>] = [[-roofCut, eaves], [-back + overhang, eaves], [0, ridge],
                                       [-roofCut, roofHeight(ridge: ridge, z: roofCut)]]
        return MeshMath.extrude(outline: outline, depth: x1 - x0)
            .transformed(by: MeshMath.transform(position: [(x0 + x1) / 2, 0, 0], rotation: MeshMath.rotation(yaw: 90)))
    }

    /// The whitewashed cut face of a roof at `roofCut`.
    static func roofCutFace(_ b: inout Parts, x0: Float, x1: Float, ridge: Float) {
        b.block(from: [x0, eaves, roofCut], to: [x1, roofHeight(ridge: ridge, z: roofCut), roofCut + RoomBuilder.cutDepth], P.cut,
                bevel: 0.008)
    }

    // MARK: The roofs at the tower's foot

    static let kitchenRidge: Float = eaves + 0.95
    static let boathouseRidge: Float = eaves + 0.6
    /// The kitchen chimney stands over the range's flue.
    static var chimneyX: Float {
        let i = D.wingShape.interior(column: 1)
        return (i.x0 + i.x1) / 2 + D.rangeAt.x + Props.rangeFlueX
    }

    /// Sea-green slates over the kitchen with the range's chimney; tarred boards over the boathouse, carried at the open
    /// seaward end on two posts and a beam, with the slip door slid back. Both are cut back from the front.
    static func lowRoofs(_ b: inout Parts) {
        let k0 = columns[1], k1 = towerLeft - skin
        // Sea-green slates, dark like the boathouse's boards: see `roofCut`.
        b.add(gable(x0: k0, x1: k1, ridge: kitchenRidge), P.wall)
        roofCutFace(&b, x0: k0, x1: k1, ridge: kitchenRidge)
        b.rod(from: [k0 - 0.05, kitchenRidge, 0], to: [k1, kitchenRidge, 0], radius: 0.05, P.trim, segments: 6)
        b.rod(from: [k0, eaves + 0.02, back - 0.1 + 0.012], to: [k1, eaves + 0.02, back - 0.1 + 0.012], radius: 0.035, P.trim,
              segments: 5)
        // Chimney: a whitewashed stack with a grey cap and a black pot.
        let cz: Float = RoomBuilder.backFace + 0.16
        b.block(from: [chimneyX - 0.22, eaves, cz - 0.22], to: [chimneyX + 0.22, eaves + 1.6, cz + 0.22], P.cut, bevel: 0.02)
        b.block(from: [chimneyX - 0.27, eaves + 1.6, cz - 0.27], to: [chimneyX + 0.27, eaves + 1.7, cz + 0.27], P.trim, bevel: 0.02)
        b.post(radius: 0.1, height: 0.26, P.floor, base: [chimneyX, eaves + 1.7, cz], segments: 8)

        let b0 = columns[0] - 0.22
        b.add(gable(x0: b0, x1: k0, ridge: boathouseRidge), P.floor)
        roofCutFace(&b, x0: b0, x1: k0, ridge: boathouseRidge)
        b.rod(from: [b0 - 0.04, boathouseRidge, 0], to: [k0, boathouseRidge, 0], radius: 0.045, P.trim, segments: 6)
        // Battens down the tarred slopes.
        var x = b0 + 0.3
        while x < k0 - 0.2 {
            b.rod(from: [x, boathouseRidge + 0.012, 0], to: [x, roofHeight(ridge: boathouseRidge, z: roofCut) + 0.012, roofCut - 0.03],
                  radius: 0.022, P.trim, segments: 4)
            b.rod(from: [x, boathouseRidge + 0.012, 0], to: [x, eaves + 0.03, -(front - 0.04)], radius: 0.022, P.trim, segments: 4)
            x += 0.62
        }
        // The seaward end: posts, the beam, the slip door slid back along its rail.
        let px = columns[0] + 0.07
        for z in [back + 0.1, front - 0.09] {
            b.block(from: [px - 0.07, 0, z - 0.07], to: [px + 0.07, eaves, z + 0.07], P.floor, bevel: 0.015)
        }
        b.block(from: [px - 0.07, eaves - 0.16, back + 0.1], to: [px + 0.07, eaves, front - 0.09], P.floor, bevel: 0.015)
        b.block(from: [px - 0.11, 0.08, back + 0.18], to: [px - 0.07, eaves - 0.3, -0.75], P.floor, bevel: 0)
        for y: Float in [0.5, 1.9] {
            b.block(from: [px - 0.13, y, back + 0.18], to: [px - 0.11, y + 0.12, -0.75], P.trim, bevel: 0)
        }
    }

    // MARK: The tower's skin

    /// White cladding outside the tower's walls with the rooms' windows cut in it, a grey base course and
    /// string courses at each floor.
    static func cladding(_ b: inout Parts) {
        let z = (back - skin, front)
        let side = hole(D.lanternSidePane, storey: 3, grow: 0.06)
        // Right: one hole per room.
        let rightHoles = [hole(D.storeWindow, storey: 0), hole(D.quartersWindow, storey: 1), hole(D.watchWindow, storey: 2), side]
        sideWall(&b, x: (towerRight, towerRight + skin), z: z, y: (-RoomBuilder.slabThickness, towerTop),
                 holes: rightHoles.map { (z: $0.along, y: $0.y) }, P.cut)
        // Left: from the kitchen's roof up.
        sideWall(&b, x: (towerLeft - skin, towerLeft), z: z, y: (eaves, towerTop), holes: [(z: side.along, y: side.y)], P.cut)
        // Back.
        let seaward = hole(D.seawardWindow, storey: 2), pane = hole(D.lanternBackPane, storey: 3, grow: 0.06)
        backWall(&b, z: (back - skin, back), x: (towerLeft - skin, towerRight + skin), y: (-RoomBuilder.slabThickness, towerTop),
                 holes: [seaward, pane].map { (x: ($0.along.0 + towerAxis, $0.along.1 + towerAxis), y: $0.y) }, P.cut)
        // Base course and string courses on the right and the back.
        let courses: [(y0: Float, y1: Float, out: Float)] = [(-RoomBuilder.slabThickness, 0.5, 0.07), (storey - 0.16, storey - 0.04, 0.04),
                                                             (2 * storey - 0.16, 2 * storey - 0.04, 0.04)]
        for c in courses {
            b.block(from: [towerRight + skin, c.y0, back - skin - c.out], to: [towerRight + skin + c.out, c.y1, front], P.trim,
                    bevel: 0.015)
            b.block(from: [towerLeft - skin, c.y0, back - skin - c.out], to: [towerRight + skin, c.y1, back - skin], P.trim,
                    bevel: 0.015)
        }
    }

    // MARK: The gallery

    static var galleryOuter: (x0: Float, x1: Float, z: Float) {
        (towerLeft - skin - galleryReach, towerRight + skin + galleryReach, back - skin - galleryReach)
    }

    /// The gallery round the lantern, on three sides: a grey deck on white brackets, an iron rail, and the grey
    /// line that hangs from the rail on the seaward side.
    static func gallery(_ b: inout Parts) {
        let g = galleryOuter
        let y0 = lanternFloor - 0.16, y1 = lanternFloor
        b.block(from: [towerRight + skin, y0, g.z], to: [g.x1, y1, front], P.trim, bevel: 0.02)
        b.block(from: [g.x0, y0, g.z], to: [towerLeft - skin, y1, front], P.trim, bevel: 0.02)
        b.block(from: [towerLeft - skin, y0, g.z], to: [towerRight + skin, y1, back - skin], P.trim, bevel: 0.02)
        // Brackets under the two side walks.
        for z: Float in [-2.1, -0.6, 0.9, 2.3] {
            b.add(Props.panel([[towerRight + skin, y0], [g.x1 - 0.06, y0], [towerRight + skin, y0 - 0.6]], z0: z - 0.05,
                              depth: 0.1), P.cut)
            b.add(Props.panel([[towerLeft - skin, y0], [g.x0 + 0.06, y0], [towerLeft - skin, y0 - 0.6]], z0: z - 0.05,
                              depth: 0.1), P.cut)
        }
        // The rail: stanchions along the three outer edges, two rails.
        let inset: Float = 0.06
        let corners: [SIMD3<Float>] = [[g.x0 + inset, y1, front - 0.05], [g.x0 + inset, y1, g.z + inset],
                                       [g.x1 - inset, y1, g.z + inset], [g.x1 - inset, y1, front - 0.05]]
        for i in 0..<(corners.count - 1) {
            let a = corners[i], c = corners[i + 1]
            let n = max(1, Int((simd_distance(a, c) / 0.66).rounded()))
            for k in 0...n where k < n || i == corners.count - 2 {
                b.post(radius: 0.02, height: railHeight, P.trim, base: a + (c - a) * (Float(k) / Float(n)), segments: 5, bevel: 0)
            }
            for h in [railHeight, railHeight * 0.5] {
                b.rod(from: a + [0, h, 0], to: c + [0, h, 0], radius: 0.018, P.trim, segments: 5)
            }
        }
        // The grey line: made fast to the seaward rail, hanging down the tower's side.
        let knot = SIMD3<Float>(g.x0 + inset, y1 + railHeight, 1.3)
        let run: [SIMD3<Float>] = [knot, knot + [-0.05, -0.5, 0.02], knot + [-0.06, -railHeight - 0.2, 0.04],
                                   knot + [-0.02, -railHeight - 1.5, 0.1], knot + [0.05, -railHeight - 2.6, 0.02]]
        for i in 0..<(run.count - 1) { b.rod(from: run[i], to: run[i + 1], radius: 0.016, P.trim, segments: 4) }
        b.add(MeshMath.torus(radius: 0.035, tube: 0.014, segments: 8, sides: 4), P.trim, at: knot, rotation: MeshMath.rotation(roll: 90))
    }

    // MARK: The lantern

    static let cupolaBase: Float = towerTop + 0.16
    /// The tip of the lightning rod: the highest point of the model.
    static var lanternTop: Float { cupolaBase + cupolaRise + 0.75 }

    /// Glass in the lantern's three panes, the roof plate, and the lead cupola with its ball vent and rod.
    static func lantern(_ b: inout Parts) {
        let back0 = D.lanternBackPane, side0 = D.lanternSidePane
        let y = lanternFloor + back0.bottom + back0.height / 2
        b.box([back0.width, back0.height, 0.012], P.glass, at: [towerAxis + back0.center, y, RoomBuilder.backFace - 0.09], bevel: 0)
        for x in [towerLeft + 0.03, towerRight - 0.06] {
            b.box([0.012, side0.height, side0.width], P.glass, at: [x, y, side0.center], bevel: 0)
        }
        // Roof plate with its white cut edge, and a grey cornice on three sides.
        let x0 = towerLeft - skin, x1 = towerRight + skin, cut = RoomBuilder.cutDepth
        b.block(from: [x0, towerTop, back - skin], to: [x1, cupolaBase, front - cut], P.trim, bevel: 0)
        b.block(from: [x0, towerTop, front - cut], to: [x1, cupolaBase - 0.002, front], P.cut, bevel: 0.008)
        b.block(from: [x0 - 0.1, cupolaBase - 0.07, back - skin - 0.1], to: [x1 + 0.1, cupolaBase + 0.05, back - skin + 0.08], P.trim,
                bevel: 0.025)
        for x in [x0, x1] {
            b.block(from: [x - 0.1, cupolaBase - 0.07, back - skin - 0.1], to: [x + 0.1, cupolaBase + 0.05, front - 0.04], P.trim,
                    bevel: 0.025)
        }
        // The cupola, the ball vent, the lightning rod.
        let r = (x1 - x0) / 2 - 0.12, h = cupolaRise
        let crown = SIMD3<Float>(towerAxis, cupolaBase, 0)
        b.add(MeshMath.lathe(profile: [[0, 0], [r, 0], [r, 0.07], [r * 0.9, h * 0.32], [r * 0.66, h * 0.66], [r * 0.34, h * 0.9],
                                       [0.2, h], [0.2, h + 0.14], [0, h + 0.14]], segments: 16), P.trim, at: crown)
        b.add(MeshMath.sphere(radius: 0.19, segments: 8, rings: 5, smooth: false), P.floor, at: crown + [0, h + 0.3, 0])
        b.rod(from: crown + [0, h + 0.45, 0], to: crown + [0, h + 0.75, 0], radius: 0.02, P.floor, segments: 5)
    }

    // MARK: The beacon

    /// The stage's `BeaconPlugin` turns this node about its own vertical axis (and leaves it alone under Reduce
    /// Motion). Its origin is on the tower's axis at the lens table.
    static let beaconName = BeaconNode.name
    static let beamLength: Float = 7.2
    static let lensHeight: Float = 1.2
    static var beaconAt: SIMD3<Float> { [towerAxis + D.lensAt.x, lanternFloor + Props.lensTable, D.lensAt.z] }

    /// The optic on its table: a drum lens in a grey cage. A drum looks the same from every side, so it stands
    /// still and only the beam turns.
    static func optic(_ b: inout Parts) {
        let mid = lensHeight / 2, at = beaconAt
        b.add(MeshMath.lathe(profile: [[0, 0.04], [0.33, 0.04], [0.48, 0.3], [0.54, mid], [0.48, lensHeight - 0.3],
                                       [0.33, lensHeight - 0.04], [0, lensHeight - 0.04]], segments: 12), P.glass, at: at)
        for y in [0.04, mid, lensHeight - 0.04] {
            b.add(MeshMath.torus(radius: y == mid ? 0.55 : 0.34, tube: 0.022, segments: 12, sides: 4), P.trim, at: at + [0, y, 0])
        }
        for k in 0..<6 {
            let a = Float(k) * .pi / 3
            let d = SIMD3<Float>(sin(a), 0, cos(a))
            b.rod(from: at + d * 0.34 + [0, 0.04, 0], to: at + d * 0.55 + [0, mid, 0], radius: 0.014, P.trim, segments: 4)
            b.rod(from: at + d * 0.55 + [0, mid, 0], to: at + d * 0.34 + [0, lensHeight - 0.04, 0], radius: 0.014, P.trim,
                  segments: 4)
        }
        b.add(MeshMath.lathe(profile: [[0, 0], [0.36, 0], [0.12, 0.16], [0, 0.18]], segments: 12), P.trim,
              at: at + [0, lensHeight - 0.04, 0])
    }

    /// How wide the beam is `t` metres from the lens.
    static func beamRadius(_ t: Float) -> Float { 0.26 + 0.62 * max(t - 0.5, 0) / (beamLength - 0.5) }

    /// The beam. Authored out to sea (-x), over the roofs at the tower's foot, with a short stub landward. It has
    /// no skin (a lit transparent cone reads as a brown solid): it is the rain it catches, about 180 lit streaks
    /// thick near the tower and thinning out to sea, with the mantle of the standby burner at its root. It lights
    /// the weather. One emissive draw.
    static func beacon() -> NodeSpec {
        let mid = lensHeight / 2
        var glow = Mesh()
        glow.append(MeshMath.lathe(profile: [[0, 0], [0.06, 0.02], [0.08, 0.1], [0.05, 0.2], [0, 0.22]], segments: 8)
            .translated([0, mid - 0.12, 0]))
        var rng = SeededRandom(seed: 2_113)
        let drop = MeshMath.box(size: [0.014, 0.16, 0.014], bevel: 0)
        /// A lit streak `t` metres out along -x (or +x landward), somewhere in the beam's width.
        func streak(_ t: Float, seaward: Bool) {
            let r = beamRadius(t) * 0.95 * sqrt(rng.next()), a = rng.next() * 2 * .pi
            let scale = SIMD3<Float>(1, 0.6 + rng.next() * 0.8, 1)
            glow.append(drop.transformed(by: MeshMath.transform(position: [seaward ? -t : t, mid + r * cos(a), r * sin(a)],
                                                                rotation: MeshMath.rotation(roll: rainSlant), scale: scale)))
        }
        // Only outside the lantern's glass: there is no rain in the lantern room.
        let nearSea = towerAxis - (towerLeft - skin) + 0.12, nearLand = towerRight + skin - towerAxis + 0.12
        for _ in 0..<170 { streak(nearSea + powf(rng.next(), 1.4) * (beamLength - nearSea), seaward: true) }
        for _ in 0..<9 { streak(nearLand + rng.next() * (galleryReach - 0.2), seaward: false) }
        return NodeSpec(name: beaconName, position: beaconAt, castsShadow: false, children: [
            NodeSpec(name: "\(beaconName).glow", shape: glow.shape, material: P.glow, castsShadow: false),
        ])
    }

    // MARK: Rain

    /// The rain falls slanting from the sea (degrees of roll).
    static let rainSlant: Float = 13

    /// About 160 streaks (they go into the grey batch: no draw of their own) in the air over the low roofs, behind the station and over the sea; never in front of
    /// the open side, and never out past the model's ends.
    static func rain() -> Mesh {
        var m = Mesh()
        var rng = SeededRandom(seed: 7_717)
        let streak = MeshMath.box(size: [0.012, 0.4, 0.012], bevel: 0)
        func put(_ at: SIMD3<Float>) {
            let scale = SIMD3<Float>(1, 0.7 + rng.next() * 0.7, 1)
            m.append(streak.transformed(by: MeshMath.transform(position: at, rotation: MeshMath.rotation(roll: rainSlant),
                                                               scale: scale)))
        }
        let sea0 = columns[0] - seaReach + 0.15
        for _ in 0..<92 {
            put([sea0 + rng.next() * (towerLeft - skin - galleryReach - 0.2 - sea0), eaves + 1.2 + rng.next() * (towerTop - eaves),
                 back + 0.1 + rng.next() * (front - back - 0.4)])
        }
        for _ in 0..<44 {
            put([sea0 + rng.next() * (towerRight - sea0), 0.4 + rng.next() * (towerTop - 0.4), back - 0.25 - rng.next() * 0.4])
        }
        for _ in 0..<24 {
            put([sea0 + rng.next() * (seaReach - 0.5), 0.4 + rng.next() * 3.4, back + rng.next() * (front - back - 0.3)])
        }
        return m
    }

    // MARK: Sea and rock

    /// The sea's seaward edge and the plinth's edges it meets.
    static var seaEdge: Float { columns[0] - seaReach }
    static let plinthDepth: Float = 3.05

    /// A block of sea at the seaward end of the plinth, the swell that runs up the foot of the slip, foam, and
    /// the slip's stone ramp and rails running down into the water.
    static func sea(_ b: inout Parts) {
        let x0 = seaEdge, x1 = columns[0]
        b.block(from: [x0, plinthBase, -plinthDepth], to: [x1, seaLevel, plinthDepth], P.wall, bevel: 0.03)
        // Swells: long low backs running in from the sea, the biggest breaking over the slip.
        let dome: [SIMD2<Float>] = [[0, 0], [1, 0], [0.92, 0.35], [0.7, 0.7], [0.38, 0.93], [0, 1]]
        let slipZ = D.slipZ
        let swells: [(x: Float, z: Float, size: SIMD3<Float>)] = [
            (x0 + 0.55, -1.7, [0.36, 0.1, 1.1]), (x0 + 0.5, 1.5, [0.34, 0.09, 1.2]), (x0 + 1.0, -0.4, [0.3, 0.12, 1.5]),
            (x1 - 0.5, slipZ, [0.42, 0.24, 0.85]), (x1 - 0.3, 2.3, [0.3, 0.1, 0.6]), (x1 - 0.35, -2.2, [0.3, 0.12, 0.7]),
        ]
        for s in swells {
            b.add(MeshMath.lathe(profile: dome, segments: 9), P.wall, at: [s.x, seaLevel - 0.01, s.z], scale: s.size)
            // Foam along the crest.
            b.box([0.07, 0.02, s.size.z * 1.1], P.cut, at: [s.x + 0.05, seaLevel + s.size.y * 0.96, s.z], bevel: 0,
                  rotation: MeshMath.rotation(yaw: 6))
        }
        // Foam where the swell runs up the slip, and spray thrown up at the seaward end.
        var rng = SeededRandom(seed: 4_409)
        for _ in 0..<9 {
            b.box([0.12 + rng.next() * 0.2, 0.014, 0.05 + rng.next() * 0.08], P.cut,
                  at: [x1 - 0.75 + rng.next() * 0.7, seaLevel + 0.012, slipZ - 0.75 + rng.next() * 1.5], bevel: 0,
                  rotation: MeshMath.rotation(yaw: rng.next() * 60 - 30))
        }
        for _ in 0..<16 {
            let s = 0.03 + rng.next() * 0.04
            b.add(MeshMath.box(size: SIMD3(repeating: s), bevel: 0), P.cut,
                  at: [x0 + 0.1 + rng.next() * 0.5, seaLevel + 0.15 + rng.next() * 0.9, -2.4 + rng.next() * 4.8],
                  rotation: MeshMath.rotation(yaw: rng.next() * 90, pitch: rng.next() * 90))
        }
        // The slip below the boathouse: a stone ramp into the water with the two rails on it.
        let foot = SIMD2<Float>(x1 - 1.45, seaLevel - 0.2)
        b.add(Props.panel([[x1, 0], [foot.x, foot.y], [x1, foot.y]], z0: slipZ - 0.6, depth: 1.2), P.floor)
        for s: Float in [-1, 1] {
            b.rod(from: [x1 + 0.02, 0.045, slipZ + s * Props.slipGauge / 2], to: [foot.x + 0.1, foot.y + 0.07, slipZ + s * Props.slipGauge / 2],
                  radius: 0.032, P.trim, segments: 4)
        }
    }

    /// Wet black rock: tumbled blocks either side of the slip, behind the station and at the tower's foot.
    static func rock(_ b: inout Parts) {
        var rng = SeededRandom(seed: 6_151)
        func boulder(_ at: SIMD3<Float>, _ size: SIMD3<Float>) {
            b.add(MeshMath.box(size: size, bevel: min(size.x, size.y, size.z) * 0.22), P.floor, at: at,
                  rotation: MeshMath.rotation(yaw: rng.next() * 70 - 35, pitch: rng.next() * 16 - 8, roll: rng.next() * 16 - 8))
        }
        let x1 = columns[0], slipZ = D.slipZ
        // Either side of the slip, where the sea meets the station.
        for side: Float in [-1, 1] {
            var z = slipZ + side * 0.95
            while abs(z) < plinthDepth - 0.3 {
                let w = 0.45 + rng.next() * 0.4
                boulder([x1 - 0.25 - rng.next() * 0.35, seaLevel + 0.05, z], [0.6 + rng.next() * 0.4, 0.3 + rng.next() * 0.35, w])
                z += side * (w * 0.8 + 0.1)
            }
        }
        // Along the back, and round the tower's foot.
        var x = x1 + 0.3
        while x < towerRight + 0.2 {
            let w = 0.5 + rng.next() * 0.5
            boulder([x, plinthTop + 0.1, back - skin - 0.18], [w, 0.24 + rng.next() * 0.3, 0.3])
            x += w * 0.9 + rng.next() * 0.5
        }
        var z = back + 0.4
        while z < front - 0.2 {
            let w = 0.4 + rng.next() * 0.4
            boulder([towerRight + skin + 0.22, plinthTop + 0.1, z], [0.3, 0.22 + rng.next() * 0.28, w])
            z += w * 0.9 + rng.next() * 0.6
        }
    }

    // MARK: Façade (SF6)

    /// The front of the station, in two panels authored closed (`FacadePlugin` swings each about its own vertical
    /// axis, the node's origin, at the station's outer edges): the low front of the boathouse and the kitchen,
    /// hinged at the seaward end, and the tower's front, hinged at its landward edge. Whitewash. The tower's
    /// windows and the lantern are openings in its panel, barred like sashes, and what shows through them is
    /// the lit rooms behind: no glowing panes of the façade's own, so each panel is one draw. Two draws, under
    /// 300 triangles together.
    static let facadeZ: Float = front + 0.05
    static func facade() -> [NodeSpec] {
        let t: Float = 0.06
        func plate(_ lo: SIMD2<Float>, _ hi: SIMD2<Float>, depth: Float = t, z: Float = 0) -> Mesh {
            MeshMath.box(size: [hi.x - lo.x, hi.y - lo.y, depth], bevel: 0)
                .translated([(lo.x + hi.x) / 2, (lo.y + hi.y) / 2, z])
        }
        // Left panel, in its own space: x runs from the hinge (the wing's seaward edge) towards the tower.
        let lowWidth = towerLeft - columns[0], boat = columns[1] - columns[0]
        var lowWall = plate([0, 0], [lowWidth, eaves])
        lowWall.append(plate([0.5, 0], [boat - 0.5, 2.35], depth: 0.03, z: t / 2 + 0.015))          // the boathouse doors
        lowWall.append(plate([boat / 2 - 0.03, 0], [boat / 2 + 0.03, 2.35], depth: 0.03, z: t / 2 + 0.04))
        lowWall.append(plate([boat + 0.5, 0], [boat + 1.3, 2.05], depth: 0.03, z: t / 2 + 0.015))   // the kitchen door
        for (x0, x1): (Float, Float) in [(boat + 1.7, boat + 1.78), (boat + 2.57, boat + 2.65)] {      // the kitchen's shutters
            lowWall.append(plate([x0, 1.15], [x1, 2.15], depth: 0.03, z: t / 2 + 0.015))
        }
        lowWall.append(plate([boat + 1.7, 1.07], [boat + 2.65, 1.15], depth: 0.05, z: t / 2 + 0.025))
        // Right panel: x runs from the hinge (the tower's landward edge) back towards the kitchen, so negative.
        // The wall is built in bands round its openings: a window on each of the two middle storeys and the
        // lantern's wide pane.
        let w = towerRight - towerLeft
        var openings: [(x0: Float, x1: Float, y0: Float, y1: Float)] = (1...2).map { s in
            let y = Float(s) * storey + 1.2
            return (-w / 2 - 0.35, -w / 2 + 0.35, y, y + 0.95)
        }
        openings.append((-w + 0.35, -0.35, lanternFloor + 0.95, lanternFloor + 2.6))
        var tower = Mesh()
        var y: Float = 0
        for o in openings {
            tower.append(plate([-w, y], [0, o.y0]))                 // the band under the opening
            tower.append(plate([-w, o.y0], [o.x0, o.y1]))           // and the wall either side of it
            tower.append(plate([o.x1, o.y0], [0, o.y1]))
            y = o.y1
        }
        tower.append(plate([-w, y], [0, towerTop]))
        // A glazing bar down each window, two astragals in the lantern.
        for o in openings.dropLast() { tower.append(plate([(o.x0 + o.x1) / 2 - 0.02, o.y0], [(o.x0 + o.x1) / 2 + 0.02, o.y1], depth: 0.03)) }
        if let lantern = openings.last {
            for k: Float in [1, 2] {
                let x = lantern.x0 + (lantern.x1 - lantern.x0) * k / 3
                tower.append(plate([x - 0.02, lantern.y0], [x + 0.02, lantern.y1], depth: 0.03))
            }
        }
        tower.append(plate([-w / 2 - 0.45, 0], [-w / 2 + 0.45, 2.1], depth: 0.03, z: t / 2 + 0.015))   // the tower door
        tower.append(plate([-w, lanternFloor - 0.16], [0, lanternFloor], depth: 0.05, z: t / 2 + 0.025))   // the gallery's line
        func panel(left: Bool, wall: Mesh) -> NodeSpec {
            NodeSpec(name: left ? "facade.left" : "facade.right", position: [left ? columns[0] : towerRight, 0, facadeZ],
                     role: .facade(left: left), children: [NodeSpec(name: "facade.wall", shape: wall.shape, material: P.cut)])
        }
        return [panel(left: true, wall: lowWall), panel(left: false, wall: tower)]
    }
}
