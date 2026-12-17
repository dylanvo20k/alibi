// Scene/Model/MeshMath.swift
// Pure geometry for the procedural art: chamfered boxes, lathes, extrusions, merging, counting.
// Winding rule everywhere: cross(b - a, c - a) points along the face normal (the RealityKit convention).
import Foundation
import simd

/// A triangle list with per-vertex normals.
struct Mesh: Hashable, Sendable {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var indices: [UInt32] = []

    var triangleCount: Int { indices.count / 3 }
    var isEmpty: Bool { indices.isEmpty }
    var shape: ShapeSpec { .triangles(positions: positions, normals: normals, indices: indices) }

    init() {}
    init(positions: [SIMD3<Float>], normals: [SIMD3<Float>], indices: [UInt32]) {
        self.positions = positions
        self.normals = normals
        self.indices = indices
    }

    /// One flat triangle. The winding is fixed so the face points along `normal`.
    mutating func addTriangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, normal: SIMD3<Float>) {
        let n = simd_length(normal) > 0 ? simd_normalize(normal) : normal
        let base = UInt32(positions.count)
        positions += [a, b, c]
        normals += [n, n, n]
        if simd_dot(simd_cross(b - a, c - a), n) >= 0 {
            indices += [base, base + 1, base + 2]
        } else {
            indices += [base, base + 2, base + 1]
        }
    }

    /// One flat quad given in cyclic order.
    mutating func addQuad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>,
                          normal: SIMD3<Float>) {
        addTriangle(a, b, c, normal: normal)
        addTriangle(a, c, d, normal: normal)
    }

    /// A triangle over existing vertices; winding fixed against the average vertex normal.
    mutating func addIndexedTriangle(_ i: UInt32, _ j: UInt32, _ k: UInt32) {
        let a = positions[Int(i)], b = positions[Int(j)], c = positions[Int(k)]
        let n = normals[Int(i)] + normals[Int(j)] + normals[Int(k)]
        if simd_dot(simd_cross(b - a, c - a), n) >= 0 { indices += [i, j, k] } else { indices += [i, k, j] }
    }

    mutating func append(_ other: Mesh) {
        let base = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        indices += other.indices.map { $0 + base }
    }

    static func + (lhs: Mesh, rhs: Mesh) -> Mesh {
        var m = lhs
        m.append(rhs)
        return m
    }

    func transformed(by m: simd_float4x4) -> Mesh {
        let linear = simd_float3x3(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                                   SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                                   SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        let det = simd_determinant(linear)
        let normalMatrix = det != 0 ? simd_transpose(simd_inverse(linear)) : linear
        var out = Mesh()
        out.positions = positions.map { p in
            let v = m * SIMD4(p, 1)
            return SIMD3(v.x, v.y, v.z)
        }
        out.normals = normals.map { n in
            let v = normalMatrix * n
            let l = simd_length(v)
            return l > 0 ? v / l : v
        }
        if det < 0 {
            out.indices.reserveCapacity(indices.count)
            for t in stride(from: 0, to: indices.count, by: 3) {
                out.indices += [indices[t], indices[t + 2], indices[t + 1]]
            }
        } else {
            out.indices = indices
        }
        return out
    }

    func translated(_ offset: SIMD3<Float>) -> Mesh {
        transformed(by: MeshMath.transform(position: offset))
    }

    var bounds: SceneLayout.Box? { MeshMath.box(around: positions) }
}

enum MeshMath {
    static let defaultBevel: Float = 0.025

    // MARK: Transforms

    static func transform(position: SIMD3<Float> = .zero,
                          rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]),
                          scale: SIMD3<Float> = .one) -> simd_float4x4 {
        var t = matrix_identity_float4x4
        t.columns.3 = SIMD4(position, 1)
        let r = simd_float4x4(rotation)
        var s = matrix_identity_float4x4
        s.columns.0.x = scale.x
        s.columns.1.y = scale.y
        s.columns.2.z = scale.z
        return t * r * s
    }

    static func transform(of node: NodeSpec) -> simd_float4x4 {
        transform(position: node.position, rotation: node.rotation, scale: node.scale)
    }

    /// Rotation from Euler angles in degrees, applied Y then X then Z (same order the stage uses for poses).
    static func rotation(yaw: Float = 0, pitch: Float = 0, roll: Float = 0) -> simd_quatf {
        let d: Float = .pi / 180
        return simd_quatf(angle: yaw * d, axis: [0, 1, 0]) * simd_quatf(angle: pitch * d, axis: [1, 0, 0])
            * simd_quatf(angle: roll * d, axis: [0, 0, 1])
    }

    /// A rotation whose local -Z points along `direction` (how lights and cameras aim).
    static func look(along direction: SIMD3<Float>, up: SIMD3<Float> = [0, 1, 0]) -> simd_quatf {
        let f = simd_normalize(direction)
        var upv = up
        if abs(simd_dot(f, simd_normalize(up))) > 0.999 { upv = [0, 0, -1] }
        let right = simd_normalize(simd_cross(f, upv))
        let trueUp = simd_cross(right, f)
        let m = simd_float3x3(right, trueUp, -f)
        return simd_quatf(m)
    }

    // MARK: Bounds

    static func box(around points: [SIMD3<Float>]) -> SceneLayout.Box? {
        guard var lo = points.first else { return nil }
        var hi = lo
        for p in points {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        return SceneLayout.Box(center: (lo + hi) / 2, size: hi - lo)
    }

    static func union(_ a: SceneLayout.Box?, _ b: SceneLayout.Box?) -> SceneLayout.Box? {
        guard let a else { return b }
        guard let b else { return a }
        let lo = simd_min(a.center - a.size / 2, b.center - b.size / 2)
        let hi = simd_max(a.center + a.size / 2, b.center + b.size / 2)
        return SceneLayout.Box(center: (lo + hi) / 2, size: hi - lo)
    }

    static func corners(of box: SceneLayout.Box) -> [SIMD3<Float>] {
        let h = box.size / 2
        var out: [SIMD3<Float>] = []
        for sx: Float in [-1, 1] { for sy: Float in [-1, 1] { for sz: Float in [-1, 1] {
            out.append(box.center + h * SIMD3(sx, sy, sz))
        } } }
        return out
    }

    // MARK: Generators

    /// A box with every edge chamfered at 45 degrees: 6 faces, 12 edge strips, 8 corner triangles (44 triangles).
    /// Centred on the origin. The bevel is clamped to 45% of the smallest side; a zero bevel gives a plain box.
    static func box(size: SIMD3<Float>, bevel: Float = defaultBevel) -> Mesh {
        let h = size / 2
        let c = max(0, min(bevel, 0.45 * min(size.x, size.y, size.z)))
        var m = Mesh()
        let axes: [SIMD3<Float>] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
        // Vertex on the face of `axis` for the corner with signs `s`.
        func v(_ axis: Int, _ s: SIMD3<Float>) -> SIMD3<Float> {
            var p = (h - SIMD3(repeating: c)) * s
            p[axis] = h[axis] * s[axis]
            return p
        }
        if c == 0 {
            for a in 0..<3 {
                let b = (a + 1) % 3, d = (a + 2) % 3
                for sa: Float in [-1, 1] {
                    func s(_ sb: Float, _ sd: Float) -> SIMD3<Float> {
                        var r = SIMD3<Float>(repeating: 0); r[a] = sa; r[b] = sb; r[d] = sd; return r
                    }
                    m.addQuad(v(a, s(1, 1)), v(a, s(1, -1)), v(a, s(-1, -1)), v(a, s(-1, 1)), normal: axes[a] * sa)
                }
            }
            return m
        }
        // Faces.
        for a in 0..<3 {
            let b = (a + 1) % 3, d = (a + 2) % 3
            for sa: Float in [-1, 1] {
                func s(_ sb: Float, _ sd: Float) -> SIMD3<Float> {
                    var r = SIMD3<Float>(repeating: 0); r[a] = sa; r[b] = sb; r[d] = sd; return r
                }
                m.addQuad(v(a, s(1, 1)), v(a, s(1, -1)), v(a, s(-1, -1)), v(a, s(-1, 1)), normal: axes[a] * sa)
            }
        }
        // Edge strips between face a and face b, running along d.
        for a in 0..<3 {
            let b = (a + 1) % 3, d = (a + 2) % 3
            for sa: Float in [-1, 1] { for sb: Float in [-1, 1] {
                func s(_ sd: Float) -> SIMD3<Float> {
                    var r = SIMD3<Float>(repeating: 0); r[a] = sa; r[b] = sb; r[d] = sd; return r
                }
                m.addQuad(v(a, s(1)), v(a, s(-1)), v(b, s(-1)), v(b, s(1)), normal: axes[a] * sa + axes[b] * sb)
            } }
        }
        // Corners.
        for sx: Float in [-1, 1] { for sy: Float in [-1, 1] { for sz: Float in [-1, 1] {
            let s = SIMD3(sx, sy, sz)
            m.addTriangle(v(0, s), v(1, s), v(2, s), normal: s)
        } } }
        return m
    }

    /// Signed area of a 2D polygon (positive when counter-clockwise).
    static func signedArea(_ poly: [SIMD2<Float>]) -> Float {
        guard poly.count >= 3 else { return 0 }
        var a: Float = 0
        for i in poly.indices {
            let p = poly[i], q = poly[(i + 1) % poly.count]
            a += p.x * q.y - q.x * p.y
        }
        return a / 2
    }

    /// Revolve a profile of (radius, height) points around +Y. Angles are measured from +Z towards +X.
    /// The profile should run counter-clockwise in the (r, y) plane (up the outside); either way normals point
    /// out of the solid. `capEnds` closes a partial sweep of a closed profile (first point == last point).
    static func lathe(profile: [SIMD2<Float>], segments: Int, sweep: Float = 2 * .pi, startAngle: Float = 0,
                      smooth: Bool = false, capEnds: Bool = false) -> Mesh {
        guard profile.count >= 2, segments >= 3 else { return Mesh() }
        let full = sweep >= 2 * .pi - 1e-4
        let n = segments
        let closedProfile = simd_distance(profile.first!, profile.last!) < 1e-5
        // Orientation: profile plus the axis closing segment.
        var closing = profile
        if !closedProfile { closing.append(SIMD2(0, profile.last!.y)); closing.append(SIMD2(0, profile.first!.y)) }
        let orientation: Float = signedArea(closing) >= 0 ? 1 : -1

        func point(_ p: SIMD2<Float>, _ theta: Float) -> SIMD3<Float> { [p.x * sin(theta), p.y, p.x * cos(theta)] }
        func normal2(_ i: Int) -> SIMD2<Float> {
            let d = profile[i + 1] - profile[i]
            let nn = SIMD2(d.y, -d.x) * orientation
            let l = simd_length(nn)
            return l > 0 ? nn / l : nn
        }
        func rotate(_ n2: SIMD2<Float>, _ theta: Float) -> SIMD3<Float> { [n2.x * sin(theta), n2.y, n2.x * cos(theta)] }
        let angle = { (k: Int) -> Float in startAngle + sweep * Float(k) / Float(n) }

        var m = Mesh()
        if smooth {
            // Shared vertex grid with averaged profile normals.
            let cols = full ? n : n + 1
            var vnorm: [SIMD2<Float>] = []
            for i in profile.indices {
                var acc = SIMD2<Float>(0, 0)
                if i > 0 { acc += normal2(i - 1) }
                if i < profile.count - 1 { acc += normal2(i) }
                let l = simd_length(acc)
                vnorm.append(l > 0 ? acc / l : acc)
            }
            for i in profile.indices {
                for k in 0..<cols {
                    m.positions.append(point(profile[i], angle(k)))
                    m.normals.append(rotate(vnorm[i], angle(k)))
                }
            }
            func idx(_ i: Int, _ k: Int) -> UInt32 { UInt32(i * cols + (full ? k % n : k)) }
            for i in 0..<(profile.count - 1) {
                for k in 0..<n {
                    let a = idx(i, k), b = idx(i, k + 1), c = idx(i + 1, k + 1), d = idx(i + 1, k)
                    if profile[i].x > 1e-6 { m.addIndexedTriangle(a, b, c) }
                    if profile[i + 1].x > 1e-6 { m.addIndexedTriangle(a, c, d) }
                }
            }
        } else {
            for i in 0..<(profile.count - 1) {
                let p0 = profile[i], p1 = profile[i + 1]
                if p0.x <= 1e-6 && p1.x <= 1e-6 { continue }
                for k in 0..<n {
                    let t0 = angle(k), t1 = angle(k + 1)
                    let intended = rotate(normal2(i), (t0 + t1) / 2)
                    let a = point(p0, t0), b = point(p0, t1), c = point(p1, t1), d = point(p1, t0)
                    if p0.x <= 1e-6 {
                        let g = simd_cross(c - a, d - a)
                        m.addTriangle(a, c, d, normal: simd_dot(g, intended) >= 0 ? g : -g)
                    } else if p1.x <= 1e-6 {
                        let g = simd_cross(b - a, c - a)
                        m.addTriangle(a, b, c, normal: simd_dot(g, intended) >= 0 ? g : -g)
                    } else {
                        var g = simd_cross(c - a, d - b)
                        if simd_length(g) < 1e-12 { g = intended }
                        m.addQuad(a, b, c, d, normal: simd_dot(g, intended) >= 0 ? g : -g)
                    }
                }
            }
        }
        if capEnds && !full && closedProfile {
            m.append(latheCaps(profile: profile, sweep: sweep, startAngle: startAngle))
        }
        return m
    }

    /// The two flat end faces of a partial sweep of a closed profile.
    static func latheCaps(profile: [SIMD2<Float>], sweep: Float, startAngle: Float = 0) -> Mesh {
        var poly = profile
        if poly.count > 1, simd_distance(poly.first!, poly.last!) < 1e-5 { poly.removeLast() }
        guard poly.count >= 3 else { return Mesh() }
        let tris = triangulate(poly)
        var m = Mesh()
        for (theta, sign) in [(startAngle, Float(-1)), (startAngle + sweep, Float(1))] {
            let tangent = SIMD3<Float>(cos(theta), 0, -sin(theta)) * sign
            func p(_ q: SIMD2<Float>) -> SIMD3<Float> { [q.x * sin(theta), q.y, q.x * cos(theta)] }
            for t in stride(from: 0, to: tris.count, by: 3) {
                m.addTriangle(p(poly[Int(tris[t])]), p(poly[Int(tris[t + 1])]), p(poly[Int(tris[t + 2])]), normal: tangent)
            }
        }
        return m
    }

    /// A lathed sphere centred on the origin.
    static func sphere(radius: Float, segments: Int = 16, rings: Int = 10, smooth: Bool = true) -> Mesh {
        let profile = (0...rings).map { i -> SIMD2<Float> in
            let phi = Float.pi * Float(i) / Float(rings)
            return [radius * sin(phi), -radius * cos(phi)]
        }
        return lathe(profile: profile, segments: segments, smooth: smooth)
    }

    /// A faceted cylinder centred on the origin, with an optional chamfer on both rims.
    static func cylinder(height: Float, radius: Float, segments: Int = 16, bevel: Float = 0) -> Mesh {
        let h = height / 2
        let b = max(0, min(bevel, radius * 0.45, height * 0.45))
        let profile: [SIMD2<Float>] = b > 0
            ? [[0, -h], [radius - b, -h], [radius, -h + b], [radius, h - b], [radius - b, h], [0, h]]
            : [[0, -h], [radius, -h], [radius, h], [0, h]]
        return lathe(profile: profile, segments: segments)
    }

    /// A ring around +Y: major radius `radius`, tube radius `tube`.
    static func torus(radius: Float, tube: Float, segments: Int = 16, sides: Int = 6, smooth: Bool = false) -> Mesh {
        let profile = (0...sides).map { i -> SIMD2<Float> in
            let a = 2 * Float.pi * Float(i) / Float(sides)
            return [radius + tube * cos(a), tube * sin(a)]
        }
        return lathe(profile: profile, segments: segments, smooth: smooth)
    }

    /// Ear-clipping triangulation of a simple polygon. Returns indices into `polygon`, counter-clockwise.
    static func triangulate(_ polygon: [SIMD2<Float>]) -> [UInt32] {
        var idx = Array(polygon.indices)
        if signedArea(polygon) < 0 { idx.reverse() }
        var out: [UInt32] = []
        func cross2(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }
        func inside(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Bool {
            cross2(a, b, p) >= -1e-7 && cross2(b, c, p) >= -1e-7 && cross2(c, a, p) >= -1e-7
        }
        var guardCount = 0
        while idx.count > 3 && guardCount < 10_000 {
            guardCount += 1
            var clipped = false
            for i in idx.indices {
                let ia = idx[(i + idx.count - 1) % idx.count], ib = idx[i], ic = idx[(i + 1) % idx.count]
                let a = polygon[ia], b = polygon[ib], c = polygon[ic]
                if cross2(a, b, c) <= 1e-9 { continue }
                var ear = true
                for j in idx where j != ia && j != ib && j != ic {
                    if inside(polygon[j], a, b, c) { ear = false; break }
                }
                if ear {
                    out += [UInt32(ia), UInt32(ib), UInt32(ic)]
                    idx.remove(at: i)
                    clipped = true
                    break
                }
            }
            if !clipped {
                // Degenerate remainder: fan it so nothing is lost.
                for i in 1..<(idx.count - 1) { out += [UInt32(idx[0]), UInt32(idx[i]), UInt32(idx[i + 1])] }
                return out
            }
        }
        if idx.count == 3 { out += idx.map { UInt32($0) } }
        return out
    }

    /// Extrude an outline in the XY plane along Z, centred on z = 0, with a chamfer on both outline edges.
    static func extrude(outline: [SIMD2<Float>], depth: Float, chamfer: Float = 0) -> Mesh {
        var poly = outline
        if poly.count > 1, simd_distance(poly.first!, poly.last!) < 1e-6 { poly.removeLast() }
        guard poly.count >= 3 else { return Mesh() }
        if signedArea(poly) < 0 { poly.reverse() }
        let n = poly.count
        let h = depth / 2
        let c = max(0, min(chamfer, depth * 0.45))
        func outward(_ i: Int) -> SIMD2<Float> {
            let d = simd_normalize(poly[(i + 1) % n] - poly[i])
            return [d.y, -d.x]
        }
        var inset = poly
        if c > 0 {
            for i in 0..<n {
                let n1 = outward((i + n - 1) % n), n2 = outward(i)
                let denom = max(1 + simd_dot(n1, n2), 0.2)
                var miter = (n1 + n2) / denom * c
                if simd_length(miter) > 3 * c { miter = simd_normalize(miter) * 3 * c }
                inset[i] = poly[i] - miter
            }
        }
        var m = Mesh()
        let tris = triangulate(inset)
        for t in stride(from: 0, to: tris.count, by: 3) {
            let a = inset[Int(tris[t])], b = inset[Int(tris[t + 1])], cc = inset[Int(tris[t + 2])]
            m.addTriangle([a.x, a.y, h], [b.x, b.y, h], [cc.x, cc.y, h], normal: [0, 0, 1])
            m.addTriangle([a.x, a.y, -h], [b.x, b.y, -h], [cc.x, cc.y, -h], normal: [0, 0, -1])
        }
        let hs = h - c
        for i in 0..<n {
            let j = (i + 1) % n
            let o = outward(i)
            let p0 = poly[i], p1 = poly[j]
            m.addQuad([p0.x, p0.y, -hs], [p1.x, p1.y, -hs], [p1.x, p1.y, hs], [p0.x, p0.y, hs], normal: [o.x, o.y, 0])
            if c > 0 {
                let q0 = inset[i], q1 = inset[j]
                m.addQuad([p0.x, p0.y, hs], [p1.x, p1.y, hs], [q1.x, q1.y, h], [q0.x, q0.y, h], normal: [o.x, o.y, 1])
                m.addQuad([p0.x, p0.y, -hs], [p1.x, p1.y, -hs], [q1.x, q1.y, -h], [q0.x, q0.y, -h], normal: [o.x, o.y, -1])
            }
        }
        return m
    }

    static func merge(_ meshes: [Mesh]) -> Mesh {
        var out = Mesh()
        for m in meshes { out.append(m) }
        return out
    }

    // MARK: Shapes

    /// Geometry for a shape, generated the same way the kit generates it. Nil for text.
    static func mesh(for shape: ShapeSpec) -> Mesh? {
        switch shape {
        case let .box(size, cornerRadius): return box(size: size, bevel: cornerRadius)
        case let .sphere(radius): return sphere(radius: radius)
        case let .cylinder(height, radius): return cylinder(height: height, radius: radius)
        case let .cone(height, radius):
            return lathe(profile: [[0, -height / 2], [radius, -height / 2], [0, height / 2]], segments: 16)
        case let .plane(width, depth, _):
            var m = Mesh()
            m.addQuad([-width / 2, 0, -depth / 2], [-width / 2, 0, depth / 2], [width / 2, 0, depth / 2],
                      [width / 2, 0, -depth / 2], normal: [0, 1, 0])
            return m
        case let .lathe(profile, segments, sweepRadians, smooth):
            return lathe(profile: profile, segments: segments, sweep: sweepRadians, smooth: smooth)
        case let .extrusion(outline, depth, chamfer): return extrude(outline: outline, depth: depth, chamfer: chamfer)
        case .text: return nil
        case let .triangles(positions, normals, indices):
            return Mesh(positions: positions, normals: normals, indices: indices)
        }
    }

    /// Approximate glyph width relative to cap height for the heavy system font.
    static let textAdvance: Float = 0.78

    /// Local bounds of a shape (text: estimated, centred on the origin).
    static func localBounds(of shape: ShapeSpec) -> SceneLayout.Box? {
        switch shape {
        case let .box(size, _): return SceneLayout.Box(center: .zero, size: size)
        case let .sphere(r): return SceneLayout.Box(center: .zero, size: SIMD3(repeating: 2 * r))
        case let .cylinder(h, r), let .cone(h, r): return SceneLayout.Box(center: .zero, size: [2 * r, h, 2 * r])
        case let .plane(w, d, _): return SceneLayout.Box(center: .zero, size: [w, 0, d])
        case let .text(s, height, depth):
            return SceneLayout.Box(center: .zero, size: [Float(s.count) * height * textAdvance, height * 1.25, depth])
        default: return mesh(for: shape)?.bounds
        }
    }

    /// Triangles the shape will cost on screen. Exact for generated geometry; system generators use counts
    /// measured once through `MeshResource.contents` (docs/specs/K-kit.md section 1).
    static func estimatedTriangles(_ shape: ShapeSpec) -> Int {
        switch shape {
        case let .box(_, r): return r > 0 ? 13_068 : 12
        case .sphere: return 8_064
        case .cylinder: return 256
        case .cone: return 128
        case let .plane(_, _, r): return r > 0 ? 74 : 2
        case let .text(s, _, _): return s.uppercased().reduce(0) { $0 + glyphTriangles($1) }
        case let .triangles(_, _, indices): return indices.count / 3
        case .lathe, .extrusion: return mesh(for: shape)?.triangleCount ?? 0
        }
    }

    /// Triangles per capital in `generateText` with the heavy system font, measured once on the 27.3 SDK.
    /// The count does not depend on the font size; other characters are estimated at 450.
    static let glyphTable: [Character: Int] = [
        "A": 246, "B": 740, "C": 638, "D": 368, "E": 220, "F": 180, "G": 716, "H": 220, "I": 60, "J": 360,
        "K": 246, "L": 100, "M": 374, "N": 296, "O": 560, "P": 400, "Q": 622, "R": 448, "S": 936, "T": 140,
        "U": 356, "V": 142, "W": 306, "X": 450, "Y": 180, "Z": 220,
    ]

    static func glyphTriangles(_ c: Character) -> Int {
        c.isWhitespace ? 0 : glyphTable[c] ?? 450
    }

    // MARK: Tree walks

    /// Calls `body` for every node with its world transform (parent transforms applied).
    static func walk(_ node: NodeSpec, parent: simd_float4x4 = matrix_identity_float4x4,
                     _ body: (NodeSpec, simd_float4x4) -> Void) {
        let world = parent * transform(of: node)
        body(node, world)
        for child in node.children { walk(child, parent: world, body) }
    }

    /// World-space bounds of every shape in a subtree.
    static func worldBounds(of node: NodeSpec, parent: simd_float4x4 = matrix_identity_float4x4) -> SceneLayout.Box? {
        var result: SceneLayout.Box?
        walk(node, parent: parent) { n, world in
            guard let shape = n.shape else { return }
            let pts: [SIMD3<Float>]
            if case .text = shape, let b = localBounds(of: shape) {
                pts = corners(of: b)
            } else if let m = mesh(for: shape) {
                pts = m.positions
            } else { return }
            let worldPts = pts.map { p -> SIMD3<Float> in
                let v = world * SIMD4(p, 1)
                return SIMD3(v.x, v.y, v.z)
            }
            result = union(result, box(around: worldPts))
        }
        return result
    }

    /// Distance along a ray to the nearest triangle of `mesh`, or nil (Moller-Trumbore, both faces).
    static func raycast(origin: SIMD3<Float>, direction: SIMD3<Float>, mesh: Mesh) -> Float? {
        var best: Float?
        for t in stride(from: 0, to: mesh.indices.count, by: 3) {
            let a = mesh.positions[Int(mesh.indices[t])]
            let b = mesh.positions[Int(mesh.indices[t + 1])]
            let c = mesh.positions[Int(mesh.indices[t + 2])]
            let e1 = b - a, e2 = c - a
            let p = simd_cross(direction, e2)
            let det = simd_dot(e1, p)
            if abs(det) < 1e-9 { continue }
            let inv = 1 / det
            let s = origin - a
            let u = simd_dot(s, p) * inv
            if u < 0 || u > 1 { continue }
            let q = simd_cross(s, e1)
            let v = simd_dot(direction, q) * inv
            if v < 0 || u + v > 1 { continue }
            let d = simd_dot(e2, q) * inv
            if d >= 0, d < (best ?? .infinity) { best = d }
        }
        return best
    }
}

// MARK: - Blueprint statistics (PLAN-3D 3.6)

extension SceneBlueprint {
    var stats: Stats {
        var s = Stats(nodes: 0, drawnMeshes: 0, triangles: 0, materials: 0, lights: 0, shadowLights: 0)
        var materials = Set<MaterialSpec>()
        MeshMath.walk(root) { node, _ in
            s.nodes += 1
            if let shape = node.shape, let material = node.material {
                s.drawnMeshes += 1
                s.triangles += MeshMath.estimatedTriangles(shape)
                materials.insert(material)
            }
            if let light = node.light {
                s.lights += 1
                if light.castsShadow { s.shadowLights += 1 }
            }
        }
        s.materials = materials.count
        return s
    }
}

// MARK: - What is visible with one wing active (PLAN-GAME 4.5)

extension SceneBlueprint {
    /// Stats of what is drawn with `activeWing` shown in full: every other wing gives way to its proxy and the
    /// active wing's proxy is hidden. With a single wing (or nil) this is `stats`.
    func stats(activeWing: WingID?) -> Stats {
        var s = Stats(nodes: 0, drawnMeshes: 0, triangles: 0, materials: 0, lights: 0, shadowLights: 0)
        var materials = Set<MaterialSpec>()
        let culling = layout.wings.count > 1
        let active = activeWing ?? layout.wings.first
        func visit(_ node: NodeSpec) {
            if culling {
                switch node.role {
                case .wing(let id)? where id != active: return
                case .wingProxy(let id)? where id == active: return
                default: break
                }
            }
            s.nodes += 1
            if let shape = node.shape, let material = node.material {
                s.drawnMeshes += 1
                s.triangles += MeshMath.estimatedTriangles(shape)
                materials.insert(material)
            }
            if let light = node.light {
                s.lights += 1
                if light.castsShadow { s.shadowLights += 1 }
            }
            for child in node.children { visit(child) }
        }
        visit(root)
        s.materials = materials.count
        return s
    }
}
