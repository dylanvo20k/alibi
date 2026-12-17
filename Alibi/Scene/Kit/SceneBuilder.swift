// Scene/Kit/SceneBuilder.swift
// Pinecrest Observatory as a cutaway dollhouse on a walnut plinth (PLAN-3D 1.1, 3.5).
import Foundation
import simd

enum SceneBuilder {
    typealias P = Palette

    static let halleyLensCaseID = "halley-lens"

    // MARK: Plan

    /// Column boundaries in x (outer walls at the ends, partitions between).
    static let columns: [Float] = [-6, -2.5, 3, 6]
    static let lowerFloor: Float = 0
    static let upperFloor: Float = 3
    static let roofBottom: Float = 5.8
    static let roofTop: Float = 6
    static let domeCentre = SIMD3<Float>(0.25, roofTop, 0)
    static let domeRadius: Float = 2.4

    /// Interior x range of a column.
    static func interior(column c: Int) -> (x0: Float, x1: Float) {
        let t = RoomBuilder.wallThickness
        let x0 = columns[c] + (c == 0 ? t : t / 2)
        let x1 = columns[c + 1] - (c == 2 ? t : t / 2)
        return (x0, x1)
    }

    static func room(_ id: RoomID) -> RoomBuilder {
        let (column, storey, title): (Int, Float, String) = switch id {
        case .giftShop: (0, lowerFloor, "GIFT SHOP")
        case .reception: (1, lowerFloor, "RECEPTION")
        case .keyNook: (2, lowerFloor, "KEY NOOK")
        case .archive: (0, upperFloor, "ARCHIVE")
        case .domeRoom: (1, upperFloor, "DOME ROOM")
        case .eastStairs: (2, upperFloor, "EAST STAIRS")
        default: (1, lowerFloor, id.rawValue.uppercased())
        }
        let (x0, x1) = interior(column: column)
        return RoomBuilder(id: id, title: title, origin: [(x0 + x1) / 2, storey, 0], width: x1 - x0,
                           leftEdge: x0 - columns[column], rightEdge: columns[column + 1] - x1)
    }

    static func ev(_ s: String) -> EvidenceID { EvidenceID(rawValue: s) }

    // Placements (room space).
    static let displayCaseBase = SIMD3<Float>(0.15, PropBuilder.rugTop, -0.35)
    static let starChartBoxBase = SIMD3<Float>(-0.95, 0, 0.85)

    // Light intensities (RealityKit units; the stage treats them as 100%).
    static let lampIntensity: Float = 9_000
    static let moonIntensity: Float = 1_400
    static let heroIntensity: Float = 1_200_000
    static let selectionIntensity: Float = 600_000
    static let rimIntensity: Float = 6_000

    // MARK: Build

    static func halleyLens(caseFile: CaseFile) -> SceneBlueprint {
        let evidenceIDs = Set(caseFile.evidence.map(\.id))
        let suspectIDs = Set(caseFile.suspects.map(\.id))
        var rooms: [RoomID: RoomBuilder] = [:]

        // Dome Room: the empty case under the hero spot, the telescope, the lectern, Dr. Vance.
        var dome = room(.domeRoom)
        let domeWindows: [RoomBuilder.Opening] = [.init(center: -0.75, bottom: 1.15, width: 0.62, height: 1.25),
                                                  .init(center: 1.05, bottom: 1.15, width: 0.62, height: 1.25)]
        dome.buildShell(leftWall: true, rightWall: false, backOpenings: domeWindows)
        for w in domeWindows {
            dome.place(PropBuilder.window(width: w.width, height: w.height),
                       at: [w.center, w.bottom + w.height / 2, RoomBuilder.backFace - 0.075])
        }
        dome.place(PropBuilder.rug(radius: 1.05), at: [displayCaseBase.x, 0, displayCaseBase.z])
        dome.place(PropBuilder.velvetRope(radius: 0.86), at: [displayCaseBase.x, PropBuilder.rugTop, displayCaseBase.z])
        dome.place(PropBuilder.telescope(), at: [1.75, 0, -1.3], yaw: -14)
        dome.place(PropBuilder.lectern(), at: [-1.65, 0, -1.2], yaw: 24)
        dome.lamp(PropBuilder.floorLamp(), at: [-2.25, 0, -1.85], intensity: lampIntensity)
        if evidenceIDs.contains(ev("display-case")) {
            dome.evidence(ev("display-case"), PropBuilder.displayCase(), at: displayCaseBase, scale: 1)
        }
        rooms[.domeRoom] = dome

        // Archive: shelves, the curator's desk with the memo, the star-chart box.
        var archive = room(.archive)
        archive.buildShell(leftWall: true, rightWall: false,
                           leftWindows: [.init(center: 0.9, bottom: 1.0, width: 0.9, height: 1.2)])
        archive.place(PropBuilder.bookcase(width: 1.45, height: 2.45, seed: 11), at: [-0.78, 0, RoomBuilder.backFace])
        archive.place(PropBuilder.bookcase(width: 1.45, height: 2.45, seed: 29), at: [0.78, 0, RoomBuilder.backFace])
        let deskAt = SIMD3<Float>(0.42, 0, -0.5)
        archive.place(PropBuilder.desk(), at: deskAt)
        archive.place(PropBuilder.chair(), at: deskAt + [0.05, 0, -0.75], yaw: 8)
        archive.lamp(PropBuilder.deskLamp(), at: deskAt + [-0.45, PropBuilder.deskTop, 0.05], yaw: 30,
                     intensity: lampIntensity)
        archive.place(PropBuilder.starChartBox(), at: starChartBoxBase, yaw: 0)
        archive.place(PropBuilder.chartBin(), at: [-1.3, 0, -0.75])
        if evidenceIDs.contains(ev("sale-memo")) {
            archive.evidence(ev("sale-memo"), PropBuilder.saleMemo(), at: deskAt + [0.22, PropBuilder.deskTop + 0.01, 0.06],
                             yaw: 12)
        }
        rooms[.archive] = archive

        // East stairs: landing around the stairwell, a window over the stairs, the clock and a bench.
        var east = room(.eastStairs)
        let eastX = east.width / 2
        let stairX0: Float = 4.9 - east.origin.x, stairWidth: Float = 0.9
        // Stairwell: from just left of the stairs to the right wall's inner face, from the back wall to z 0.45.
        let holeX0 = stairX0 - 0.05, holeZ1: Float = 0.45
        let hole = SceneLayout.Box(center: [(holeX0 + eastX) / 2, 0, (RoomBuilder.backFace + holeZ1) / 2],
                                   size: [eastX - holeX0, 0, holeZ1 - RoomBuilder.backFace])
        east.buildShell(leftWall: true, rightWall: true,
                        backOpenings: [.init(center: stairX0 + stairWidth / 2, bottom: 0.7, width: 0.7, height: 1.5)],
                        rightWindows: [.init(center: 1.2, bottom: 1.0, width: 0.9, height: 1.2)],
                        floorHoles: [hole])
        east.place(PropBuilder.window(width: 0.7, height: 1.5), at: [stairX0 + stairWidth / 2, 1.45, RoomBuilder.backFace - 0.075])
        east.place(PropBuilder.railing([[stairX0 - 0.1, 0, RoomBuilder.backFace + 0.08], [stairX0 - 0.1, 0, holeZ1 + 0.05],
                                        [eastX - 0.06, 0, holeZ1 + 0.05]]), at: .zero)
        east.place(PropBuilder.clock(), at: [-0.45, 1.95, RoomBuilder.backFace])
        east.place(PropBuilder.bench(width: 1.0), at: [-0.5, 0, -1.92])
        east.place(PropBuilder.window(width: 0.9, height: 1.2), at: [eastX + 0.075, 1.6, 1.2], yaw: 90)
        east.lamp(PropBuilder.sconce(), at: [-1.15, 2.05, RoomBuilder.backFace], intensity: lampIntensity)
        rooms[.eastStairs] = east

        // Reception: the coat check with Marcus Bell, gala tables, the front doors, a chandelier.
        var reception = room(.reception)
        reception.buildShell(leftWall: true, rightWall: false)
        reception.place(PropBuilder.doors(), at: [0.25, 0, RoomBuilder.backFace])
        let coatCounter = SIMD3<Float>(-1.8, 0, -1.3)
        reception.place(PropBuilder.counter(), at: coatCounter)
        reception.place(PropBuilder.coatRack(width: 1.5), at: [-1.8, 0, RoomBuilder.backFace])
        reception.place(PropBuilder.galaTable(), at: [1.45, 0, -1.05])
        reception.place(PropBuilder.galaTable(), at: [1.95, 0, 0.95])
        reception.lamp(PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.7, shadeRadius: 0.32), at: [0.45, 0, -0.1],
                       intensity: lampIntensity)
        if evidenceIDs.contains(ev("coat-ticket")) {
            reception.evidence(ev("coat-ticket"), PropBuilder.coatTicket(), at: coatCounter + [0.38, PropBuilder.counterTop, 0.04])
        }
        rooms[.reception] = reception

        // Gift shop: shutter down, the till with its log, a postcard rack.
        var shop = room(.giftShop)
        shop.buildShell(leftWall: true, rightWall: false,
                        leftWindows: [.init(center: 0.9, bottom: 1.0, width: 0.9, height: 1.2)])
        shop.place(PropBuilder.shutter(width: 1.9), at: [-0.3, 0, RoomBuilder.backFace])
        let till = SIMD3<Float>(0.35, 0, -0.3)
        shop.place(PropBuilder.tillCounter(), at: till)
        shop.place(PropBuilder.postcardRack(), at: [-1.0, 0, 0.8])
        shop.place(PropBuilder.window(width: 0.9, height: 1.2), at: [-shop.width / 2 - 0.075, 1.6, 0.9], yaw: 90)
        shop.lamp(PropBuilder.pendant(ceiling: RoomBuilder.height, drop: 0.75), at: [0.15, 0, -0.2], intensity: lampIntensity)
        if evidenceIDs.contains(ev("till-log")) {
            shop.evidence(ev("till-log"), PropBuilder.tillLog(), at: till + [0.3, PropBuilder.counterTop, 0.04], yaw: -14)
        }
        rooms[.giftShop] = shop

        // Key nook: the stairs, the key cabinet with its log, Theo Park.
        var nook = room(.keyNook)
        let rise = (upperFloor - lowerFloor) / 11, run: Float = 0.32, stairFront: Float = 1.4
        nook.buildShell(leftWall: true, rightWall: true,
                        rightWindows: [.init(center: 0.2, bottom: 1.0, width: 0.9, height: 1.2)])
        nook.place(PropBuilder.stairs(steps: 11, rise: rise, run: run, width: stairWidth, frontZ: stairFront),
                   at: [stairX0, 0, 0])
        var landing = Parts()
        landing.block(from: [stairX0, 0, RoomBuilder.backFace], to: [stairX0 + stairWidth, upperFloor - 0.035,
                                                                      stairFront - run * 11 + 0.001], P.trim, bevel: 0.015)
        nook.place(landing, at: .zero)
        let cabinet = SIMD3<Float>(-0.82, 0, -1.45)
        nook.place(PropBuilder.keyCabinet(), at: cabinet)
        nook.place(PropBuilder.window(width: 0.9, height: 1.2), at: [nook.width / 2 + 0.075, 1.6, 0.2], yaw: 90)
        nook.lamp(PropBuilder.sconce(), at: [-0.15, 2.05, RoomBuilder.backFace], intensity: lampIntensity)
        if evidenceIDs.contains(ev("key-log")) {
            nook.evidence(ev("key-log"), PropBuilder.keyLog(), at: cabinet + [0, PropBuilder.cabinetTop, 0.0], yaw: 8)
        }
        rooms[.keyNook] = nook

        // Figures.
        let placements: [(String, RoomID, SIMD3<Float>, Float)] = [
            ("vance", .domeRoom, [-1.05, 0, 0.45], 20),
            ("park", .keyNook, [-0.02, 0, 0.85], -12),
            ("bell", .reception, [-0.55, 0, -0.1], 14),
        ]
        for (name, roomID, feet, yaw) in placements {
            let id = SuspectID(rawValue: name)
            guard suspectIDs.contains(id), let spec = FigureSpec.spec(for: id) else { continue }
            rooms[roomID]?.figure(spec, at: feet, yaw: yaw)
        }

        // Diorama root.
        var diorama = NodeSpec(name: "diorama", role: .dioramaRoot)
        diorama.children += building()
        for id in RoomID.halleyLens { if let r = rooms[id] { diorama.children.append(r.node()) } }

        // Star-chart box lid and the hidden lens, in diorama space.
        let archiveOrigin = room(.archive).origin
        let boxWorld = archiveOrigin + starChartBoxBase
        diorama.children.append(PropBuilder.starChartLid().group(
            "starChartBox.lid", position: boxWorld + [0, PropBuilder.starChartBoxSize.y, 0], role: .hidingLid))
        diorama.children.append(PropBuilder.lens().group("lens", position: boxWorld + [0, 0.2, 0], role: .prize))

        // Lights that live in the diorama.
        let caseWorld = room(.domeRoom).origin + displayCaseBase
        let caseTarget = caseWorld + PropBuilder.displayCaseGlass.center
        let heroAt = caseTarget + [0, 2.5, 0.6]
        diorama.children.append(NodeSpec(
            name: "light.hero", position: heroAt, rotation: MeshMath.look(along: caseTarget - heroAt),
            light: LightSpec(kind: .spot(innerDegrees: 10, outerDegrees: 19, radius: 7), role: .hero, color: .paper,
                             intensity: heroIntensity, castsShadow: true)))
        let vanceFeet = room(.domeRoom).origin + placements[0].2
        let selAt = vanceFeet + [0, 2.6, 1.7]
        diorama.children.append(NodeSpec(
            name: "light.selection", position: selAt, rotation: MeshMath.look(along: vanceFeet + [0, 1.1, 0] - selAt),
            light: LightSpec(kind: .spot(innerDegrees: 14, outerDegrees: 26, radius: 7), role: .selection, color: .paper,
                             intensity: selectionIntensity, castsShadow: false)))
        diorama.children.append(NodeSpec(
            name: "light.rim", position: vanceFeet + [0, 1.75, -0.6],
            light: LightSpec(kind: .point(radius: 1.8), role: .rim, color: .lampWarm, intensity: rimIntensity,
                             castsShadow: false)))

        // Scene root: sky and moonlight stay fixed while the diorama turns.
        let moonDirection = SIMD3<Float>(-0.5, -0.7, -0.55)
        let root = NodeSpec(name: "scene", children: [
            sky(),
            NodeSpec(name: "light.moon", position: -simd_normalize(moonDirection) * 16,
                     rotation: MeshMath.look(along: moonDirection),
                     light: LightSpec(kind: .directional, role: .moon, color: .moon, intensity: moonIntensity, castsShadow: true)),
            diorama,
        ])
        return SceneBlueprint(root: root, layout: layout(of: root, rooms: rooms), caseID: caseFile.id, theme: .observatory)
    }

    // MARK: Building: plinth, title, roofs, dome

    static func building() -> [NodeSpec] {
        var b = Parts()
        // Plinth: two walnut tiers.
        b.block(from: [-6.3, -0.62, -2.8], to: [6.3, -RoomBuilder.slabThickness, 2.8], P.wood, bevel: 0.04)
        b.block(from: [-6.5, -0.8, -3.0], to: [6.5, -0.6, 3.0], P.wood, bevel: 0.04)
        // Brass rules framing the title.
        for y: Float in [-0.29, -0.53] { b.box([4.6, 0.025, 0.03], P.brass, at: [0, y, 2.81], bevel: 0.008) }
        for sx: Float in [-1, 1] {
            b.add(MeshMath.sphere(radius: 0.035, segments: 8, rings: 5, smooth: false), P.brass, at: [sx * 2.36, -0.41, 2.81])
        }

        // Flat roofs over the side columns, with plywood cut edges and a cornice.
        let cut = RoomBuilder.cutDepth
        for c in [0, 2] {
            let x0 = columns[c], x1 = columns[c + 1]
            b.block(from: [x0, roofBottom, -2.5], to: [x1, roofTop, 2.5 - cut], P.wall)
            b.block(from: [x0, roofBottom, 2.5 - cut], to: [x1, roofTop - 0.002, 2.5], P.cut, bevel: 0.008)
            b.block(from: [x0 - 0.04, roofTop - 0.02, -2.56], to: [x1 + 0.04, roofTop + 0.1, -2.42], P.trim, bevel: 0.03)
            let outer: Float = c == 0 ? x0 : x1
            b.block(from: [outer - 0.07, roofTop - 0.02, -2.56], to: [outer + 0.07, roofTop + 0.1, 2.45], P.trim, bevel: 0.03)
        }
        // Ring roof over the Dome Room: four quarter pieces around the dome's circle.
        let cx = domeCentre.x, x0 = columns[1], x1 = columns[2]
        for (sx, sz) in [(Float(-1), Float(-1)), (1, -1), (-1, 1), (1, 1)] {
            let edgeX: Float = sx < 0 ? x0 : x1
            let edgeZ: Float = sz < 0 ? -2.5 : 2.5 - cut
            var outline: [SIMD2<Float>] = [[edgeX, 0], [edgeX, edgeZ], [cx, edgeZ]]
            for i in 0...8 {
                let a = Float.pi / 2 * Float(i) / 8
                outline.append([cx + sx * domeRadius * sin(a), sz * domeRadius * cos(a)])
            }
            // Outline is in (x, z); extrusion runs along its local z, so lay it flat (local y -> world -z).
            let flat = outline.map { SIMD2<Float>($0.x, -$0.y) }
            b.add(MeshMath.extrude(outline: flat, depth: roofTop - roofBottom, chamfer: 0.02), P.wall,
                  at: [0, (roofTop + roofBottom) / 2, 0], rotation: MeshMath.rotation(pitch: -90))
        }
        b.block(from: [x0, roofBottom, 2.5 - cut], to: [x1, roofTop - 0.002, 2.5], P.cut, bevel: 0.008)
        b.block(from: [x0 - 0.04, roofTop - 0.02, -2.56], to: [x1 + 0.04, roofTop + 0.1, -2.42], P.trim, bevel: 0.03)

        // Dome: a drum and a faceted shell with the front quarter cut away, plywood on the cut faces.
        let sweep: Float = 1.5 * .pi, start: Float = .pi / 4
        let drumProfile: [SIMD2<Float>] = [[domeRadius - 0.1, 0], [domeRadius + 0.04, 0], [domeRadius + 0.04, 0.32],
                                           [domeRadius - 0.1, 0.32], [domeRadius - 0.1, 0]]
        b.add(MeshMath.lathe(profile: drumProfile, segments: 20, sweep: sweep, startAngle: start), P.trim, at: domeCentre)
        b.add(MeshMath.latheCaps(profile: drumProfile, sweep: sweep, startAngle: start), P.cut, at: domeCentre)
        let outerR: Float = domeRadius, innerR: Float = domeRadius - 0.12
        var shell: [SIMD2<Float>] = (0...10).map { i in
            let a = Float.pi / 2 * Float(i) / 10
            return [outerR * cos(a), outerR * sin(a)]
        }
        shell += (0...10).map { i in
            let a = Float.pi / 2 * Float(10 - i) / 10
            return [innerR * cos(a), innerR * sin(a)]
        }
        shell.append(shell[0])
        let shellBase = domeCentre + [0, 0.32, 0]
        b.add(MeshMath.lathe(profile: shell, segments: 18, sweep: sweep, startAngle: start), P.trim, at: shellBase)
        b.add(MeshMath.latheCaps(profile: shell, sweep: sweep, startAngle: start), P.cut, at: shellBase)
        // Paper ribs either side of the slit and at the flanks.
        for deg: Float in [112, 158, 202, 248] {
            let rib: [SIMD2<Float>] = (0...9).map { i -> SIMD2<Float> in
                let a = Float.pi / 2 * Float(i) / 9
                return [(outerR + 0.03) * cos(a), (outerR + 0.03) * sin(a)]
            } + (0...9).map { i -> SIMD2<Float> in
                let a = Float.pi / 2 * Float(9 - i) / 9
                return [(outerR - 0.01) * cos(a), (outerR - 0.01) * sin(a)]
            }
            b.add(MeshMath.lathe(profile: rib + [rib[0]], segments: 1 + 2, sweep: 0.04, startAngle: deg * .pi / 180,
                                 capEnds: true), P.paper, at: shellBase)
        }

        var nodes = b.nodes(prefix: "building")
        nodes.append(NodeSpec(name: "building.title", position: [0, -0.41, 2.8 + 0.018],
                              shape: .text("PINECREST OBSERVATORY", height: 0.17, depth: 0.03), material: P.brass))
        // The slit: a dark opening with a few stars showing through. The stage brightens the stars when judging.
        let (opening, specks) = slit(inner: innerR, outer: outerR)
        nodes.append(NodeSpec(name: "building.slit", position: shellBase, shape: opening.shape, material: P.floor,
                              role: .skyGlow, castsShadow: false, children: [
                                  NodeSpec(name: "building.slit.stars", shape: specks.shape, material: P.glow, castsShadow: false),
                              ]))
        return nodes
    }

    /// The open slit: a constant-width band over the back of the dome, from low on the shell to past the zenith.
    static func slit(inner: Float, outer: Float, width: Float = 0.44) -> (opening: Mesh, stars: Mesh) {
        var m = Mesh()
        let steps = 14
        let r0 = inner - 0.015, r1 = outer + 0.015, w = width / 2
        func p(_ phi: Float, _ r: Float, _ s: Float) -> SIMD3<Float> {
            let radial = SIMD3<Float>(0, sin(phi), -cos(phi))
            return radial * sqrt(max(r * r - w * w * s * s, 0)) + [s * w, 0, 0]
        }
        let lo: Float = 10 * .pi / 180, hi: Float = 100 * .pi / 180
        for i in 0..<steps {
            let a = lo + (hi - lo) * Float(i) / Float(steps), b = lo + (hi - lo) * Float(i + 1) / Float(steps)
            let mid = (a + b) / 2
            let radial = SIMD3<Float>(0, sin(mid), -cos(mid))
            m.addQuad(p(a, r1, -1), p(a, r1, 1), p(b, r1, 1), p(b, r1, -1), normal: radial)
            m.addQuad(p(a, r0, -1), p(a, r0, 1), p(b, r0, 1), p(b, r0, -1), normal: -radial)
            m.addQuad(p(a, r0, 1), p(a, r1, 1), p(b, r1, 1), p(b, r0, 1), normal: [1, 0, 0])
            m.addQuad(p(a, r0, -1), p(a, r1, -1), p(b, r1, -1), p(b, r0, -1), normal: [-1, 0, 0])
        }
        for (phi, sign) in [(lo, Float(-1)), (hi, Float(1))] {
            let tangent = SIMD3<Float>(0, cos(phi), sin(phi)) * sign
            m.addQuad(p(phi, r0, -1), p(phi, r1, -1), p(phi, r1, 1), p(phi, r0, 1), normal: tangent)
        }
        // Star specks just proud of both faces of the opening.
        var stars = Mesh()
        var rng = SeededRandom(seed: 404)
        for k in 0..<9 {
            let phi = lo + (hi - lo) * (Float(k) + 0.3 + 0.4 * rng.next()) / 9
            let s = (rng.next() - 0.5) * 1.4
            let size = 0.025 + 0.02 * rng.next()
            for (r, sign) in [(r1 + 0.004, Float(1)), (r0 - 0.004, Float(-1))] {
                let c = p(phi, r, s)
                let radial = SIMD3<Float>(0, sin(phi), -cos(phi)) * sign
                let u = simd_normalize(simd_cross(radial, [1, 0, 0])), v = SIMD3<Float>(1, 0, 0)
                stars.addQuad(c - u * size, c - v * size, c + u * size, c + v * size, normal: radial)
            }
        }
        return (m, stars)
    }

    // MARK: Sky

    /// About 300 small star quads on a 30 m shell behind and above the diorama, plus the moon. Fixed seed.
    static func sky() -> NodeSpec {
        var stars = Mesh()
        var rng = SeededRandom(seed: 1_985)
        let centre = SIMD3<Float>(0, 2, 0), radius: Float = 30
        var placed = 0
        while placed < 300 {
            let u = rng.next() * 2 - 1, a = rng.next() * 2 * .pi
            let s = sqrt(1 - u * u)
            let dir = SIMD3<Float>(s * cos(a), u, s * sin(a))
            // Behind and above, never low in front of the camera.
            guard dir.y > -0.12, dir.z < 0.35 else { continue }
            placed += 1
            let size = 0.025 + rng.next() * rng.next() * 0.09
            let c = centre + dir * radius
            let right = simd_normalize(simd_cross(dir, [0, 1, 0]) + [0, 0, 0.0001])
            let up = simd_cross(right, dir)
            let spin = Float.pi / 4 + (rng.next() - 0.5) * 0.3
            let r = right * cos(spin) + up * sin(spin), v = -right * sin(spin) + up * cos(spin)
            stars.addQuad(c - r * size - v * size, c + r * size - v * size, c + r * size + v * size, c - r * size + v * size,
                          normal: -dir)
        }
        let moonDir = simd_normalize(SIMD3<Float>(-0.55, 0.42, -0.72))
        let moonAt = centre + moonDir * (radius - 1)
        let moon = MeshMath.cylinder(height: 0.15, radius: 1.5, segments: 24, bevel: 0.05)
            .transformed(by: MeshMath.transform(position: moonAt, rotation: simd_quatf(from: [0, 1, 0], to: -moonDir)))
        return NodeSpec(name: "sky", castsShadow: false, children: [
            NodeSpec(name: "sky.stars", shape: stars.shape, material: P.glow, castsShadow: false),
            NodeSpec(name: "sky.moon", shape: moon.shape, material: P.paper, castsShadow: false),
        ])
    }

    // MARK: Layout (computed from the tree)

    static func layout(of root: NodeSpec, rooms: [RoomID: RoomBuilder]) -> SceneLayout {
        var suspects: [SuspectID: SceneLayout.Box] = [:]
        var suspectRoom: [SuspectID: RoomID] = [:]
        var evidence: [EvidenceID: SceneLayout.Box] = [:]
        var evidenceRoom: [EvidenceID: RoomID] = [:]
        var bounds: SceneLayout.Box?

        func visit(_ node: NodeSpec, _ parent: simd_float4x4, room: RoomID?) {
            let world = parent * MeshMath.transform(of: node)
            var room = room
            switch node.role {
            case .roomShell(let id)?: room = id
            case .dioramaRoot?: bounds = MeshMath.worldBounds(of: node, parent: parent)
            case .interactable(.suspect(let id), _)?:
                suspects[id] = MeshMath.worldBounds(of: node, parent: parent)
                suspectRoom[id] = room
            case .evidenceProp(let id)?:
                evidence[id] = MeshMath.worldBounds(of: node, parent: parent)
                evidenceRoom[id] = room
            default: break
            }
            for child in node.children { visit(child, world, room: room) }
        }
        visit(root, matrix_identity_float4x4, room: nil)

        let archive = room(.archive)
        let boxSize = PropBuilder.starChartBoxSize
        let lensBox = SceneLayout.Box(center: archive.origin + starChartBoxBase + [0, boxSize.y / 2 + 0.02, 0],
                                      size: boxSize + [0.03, 0.05, 0.03])
        let glass = PropBuilder.displayCaseGlass
        let displayCase = SceneLayout.Box(center: room(.domeRoom).origin + displayCaseBase + glass.center, size: glass.size)
        var roomBoxes: [RoomID: SceneLayout.Box] = [:]
        var titles: [RoomID: String] = [:]
        for (id, r) in rooms {
            roomBoxes[id] = r.interior
            titles[id] = r.title.capitalized
        }
        return SceneLayout(bounds: bounds ?? SceneLayout.Box(center: .zero, size: .one), rooms: roomBoxes,
                           suspects: suspects, suspectRoom: suspectRoom, evidence: evidence, evidenceRoom: evidenceRoom,
                           hidingPlace: lensBox, prizeHome: displayCase,
                           roomOrder: RoomID.halleyLens.filter { rooms[$0] != nil }, roomTitles: titles,
                           hidingContainer: "starChartBox", prizeRoom: .domeRoom, hidingRoom: .archive,
                           briefingRoom: .domeRoom)
    }
}
