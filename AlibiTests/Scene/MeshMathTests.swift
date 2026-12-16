import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct MeshMathTests {
    /// Every triangle's winding agrees with its vertex normals (cross(b - a, c - a) along the normal).
    static func windingAgrees(_ m: Mesh) -> Bool {
        for t in stride(from: 0, to: m.indices.count, by: 3) {
            let i = Int(m.indices[t]), j = Int(m.indices[t + 1]), k = Int(m.indices[t + 2])
            let g = simd_cross(m.positions[j] - m.positions[i], m.positions[k] - m.positions[i])
            if simd_length(g) < 1e-10 { continue }
            if simd_dot(g, m.normals[i] + m.normals[j] + m.normals[k]) <= 0 { return false }
        }
        return true
    }

    /// For convex shapes centred on `centre`: every face points away from it.
    static func facesOutward(_ m: Mesh, centre: SIMD3<Float> = .zero) -> Bool {
        for t in stride(from: 0, to: m.indices.count, by: 3) {
            let a = m.positions[Int(m.indices[t])], b = m.positions[Int(m.indices[t + 1])], c = m.positions[Int(m.indices[t + 2])]
            let g = simd_cross(b - a, c - a)
            if simd_length(g) < 1e-10 { continue }
            if simd_dot(g, (a + b + c) / 3 - centre) < -1e-6 { return false }
        }
        return true
    }

    @Test func chamferedBoxHas44TrianglesAndExactBounds() {
        let m = MeshMath.box(size: [1, 0.5, 0.2], bevel: 0.03)
        #expect(m.triangleCount == 44)
        let b = m.bounds!
        #expect(simd_distance(b.size, [1, 0.5, 0.2]) < 1e-5)
        #expect(simd_length(b.center) < 1e-5)
        #expect(Self.windingAgrees(m))
        #expect(Self.facesOutward(m))
    }

    @Test func zeroBevelBoxIsPlain() {
        let m = MeshMath.box(size: [1, 1, 1], bevel: 0)
        #expect(m.triangleCount == 12)
        #expect(Self.facesOutward(m))
    }

    @Test func bevelIsClampedOnThinBoxes() {
        let m = MeshMath.box(size: [1, 0.01, 1], bevel: 0.05)
        #expect(simd_distance(m.bounds!.size, [1, 0.01, 1]) < 1e-5)
        #expect(Self.windingAgrees(m))
    }

    @Test func latheCountsAndOutwardFaces() {
        let profile: [SIMD2<Float>] = [[0, 0], [0.3, 0], [0.2, 1], [0, 1.2]]
        let m = MeshMath.lathe(profile: profile, segments: 12)
        // Two apex bands of triangles plus one band of quads.
        #expect(m.triangleCount == 12 + 12 * 2 + 12)
        #expect(Self.windingAgrees(m))
        #expect(Self.facesOutward(m, centre: [0, 0.5, 0]))
        // Reversed profile gives the same outward faces.
        let r = MeshMath.lathe(profile: profile.reversed(), segments: 12)
        #expect(Self.facesOutward(r, centre: [0, 0.5, 0]))
    }

    @Test func smoothSphereIsClosedAndOutward() {
        let m = MeshMath.sphere(radius: 0.5, segments: 16, rings: 10)
        #expect(Self.windingAgrees(m))
        #expect(Self.facesOutward(m))
        #expect(m.triangleCount == 16 * 10 * 2 - 2 * 16)
        for p in m.positions { #expect(abs(simd_length(p) - 0.5) < 1e-4) }
    }

    @Test func partialSweepOfClosedProfileGetsCaps() {
        let ring: [SIMD2<Float>] = [[1, 0], [1.2, 0], [1.2, 0.3], [1, 0.3], [1, 0]]
        let open = MeshMath.lathe(profile: ring, segments: 8, sweep: .pi, capEnds: false)
        let capped = MeshMath.lathe(profile: ring, segments: 8, sweep: .pi, capEnds: true)
        #expect(capped.triangleCount == open.triangleCount + 2 * 2)
        #expect(Self.windingAgrees(capped))
        // The sweep starts at +Z and turns towards +X.
        #expect(open.positions.contains { $0.z > 1.19 && abs($0.x) < 1e-4 })
        #expect(open.positions.contains { $0.x > 1.19 })
        #expect(!open.positions.contains { $0.x < -1e-3 })
    }

    @Test func earClippingHandlesConcaveOutline() {
        let l: [SIMD2<Float>] = [[0, 0], [2, 0], [2, 1], [1, 1], [1, 2], [0, 2]]
        let tris = MeshMath.triangulate(l)
        #expect(tris.count == 3 * 4)
        var area: Float = 0
        for t in stride(from: 0, to: tris.count, by: 3) {
            let a = l[Int(tris[t])], b = l[Int(tris[t + 1])], c = l[Int(tris[t + 2])]
            let cr = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
            #expect(cr > 0)
            area += cr / 2
        }
        #expect(abs(area - 3) < 1e-5)
        // Clockwise input gives the same coverage.
        #expect(MeshMath.triangulate(l.reversed()).count == 12)
    }

    @Test func extrusionIsCentredAndOutward() {
        let square: [SIMD2<Float>] = [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]]
        let m = MeshMath.extrude(outline: square, depth: 0.2, chamfer: 0.02)
        #expect(Self.windingAgrees(m))
        #expect(Self.facesOutward(m))
        #expect(simd_distance(m.bounds!.size, [1, 1, 0.2]) < 1e-4)
        #expect(m.triangleCount == 2 * 2 + 4 * 2 + 4 * 4)
    }

    @Test func mergeOffsetsIndices() {
        let a = MeshMath.box(size: [1, 1, 1], bevel: 0)
        let b = a.translated([5, 0, 0])
        let m = MeshMath.merge([a, b])
        #expect(m.triangleCount == 24)
        #expect(m.indices.max()! == UInt32(m.positions.count - 1))
        #expect(m.bounds!.size.x > 5.9)
    }

    @Test func mirroredTransformKeepsOutwardFaces() {
        let m = MeshMath.box(size: [1, 2, 3], bevel: 0.1).transformed(by: MeshMath.transform(scale: [-1, 1, 1]))
        #expect(Self.windingAgrees(m))
        #expect(Self.facesOutward(m))
    }

    @Test func transformAppliesScaleRotationThenTranslation() {
        let t = MeshMath.transform(position: [1, 2, 3], rotation: simd_quatf(angle: .pi / 2, axis: [0, 1, 0]),
                                   scale: [2, 2, 2])
        let p = t * SIMD4<Float>(1, 0, 0, 1)
        #expect(simd_distance(SIMD3(p.x, p.y, p.z), [1, 2, 1]) < 1e-5)
    }

    @Test func lookPointsMinusZAlongDirection() {
        for d: SIMD3<Float> in [[0, -1, 0], [1, -1, -1], [0, 0, -1], [0.3, 0.2, 1]] {
            let q = MeshMath.look(along: d)
            #expect(simd_distance(q.act([0, 0, -1]), simd_normalize(d)) < 1e-4)
        }
    }

    @Test func estimatesUseMeasuredSystemCounts() {
        #expect(MeshMath.estimatedTriangles(.box(size: .one, cornerRadius: 0.02)) == 13_068)
        #expect(MeshMath.estimatedTriangles(.box(size: .one, cornerRadius: 0)) == 12)
        #expect(MeshMath.estimatedTriangles(.sphere(radius: 1)) == 8_064)
        #expect(MeshMath.estimatedTriangles(.text("DOME ROOM", height: 0.1, depth: 0.01)) == 3_464)
        let lathe = ShapeSpec.lathe(profile: [[0, 0], [1, 0], [1, 1], [0, 1]], segments: 12, sweepRadians: 2 * .pi,
                                    smooth: false)
        #expect(MeshMath.estimatedTriangles(lathe) == MeshMath.mesh(for: lathe)!.triangleCount)
    }

    @Test func raycastHitsTopFace() {
        let m = MeshMath.box(size: [1, 1, 1], bevel: 0)
        let d = MeshMath.raycast(origin: [0, 2, 0], direction: [0, -1, 0], mesh: m)
        #expect(d != nil && abs(d! - 1.5) < 1e-5)
        #expect(MeshMath.raycast(origin: [3, 2, 0], direction: [0, -1, 0], mesh: m) == nil)
    }

    @Test func letteringIsCheapAndCentred() {
        let m = Lettering.mesh("EAST STAIRS", capHeight: 0.1, depth: 0.01)
        #expect(m.triangleCount < 1_000)
        let b = m.bounds!
        #expect(abs(b.center.x) < 0.01 && abs(b.center.y) < 0.01)
        #expect(abs(b.size.y - 0.1 * 1.16) < 0.01)
        for c in "PINECRSTOBVAYDMHGFIK" { #expect(Lettering.glyphs[c] != nil) }
    }
}
