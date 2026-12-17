// Scene/Kit/Envelopes/HalleyLensEnvelope.swift
// Pinecrest Observatory's envelope (PLAN-GAME 4.2): flat roofs over the side columns, the ring roof and the
// cut-away dome over the Dome Room, and the slit whose stars brighten while the jury is out. Owned by KIT.
import Foundation
import simd

enum HalleyLensEnvelope {
    typealias P = Palette

    static let columns: [Float] = [-6, -2.5, 3, 6]
    static let roofBottom: Float = 5.8
    static let roofTop: Float = 6
    static let domeCentre = SIMD3<Float>(0.25, roofTop, 0)
    static let domeRadius: Float = 2.4

    static func envelope() -> DioramaEnvelope {
        DioramaEnvelope(nodes: nodes())
    }

    static func nodes() -> [NodeSpec] {
        var b = Parts()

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
}
