// Scene/Stage/MeshFactory.swift
import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

enum RealizeError: Error, Equatable {
    case emptyText(node: String)
    case badLathe(node: String)
    case badTriangles(node: String)
    case badExtrusion(node: String)
}

/// Pure geometry for shapes the system generators do not cover.
enum StageGeometry {
    struct Mesh: Equatable {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
    }

    /// Revolves a profile of (radius, y) points around +Y. A full sweep closes the seam.
    /// Not smooth: every quad gets its own vertices and a flat face normal.
    static func lathe(profile: [SIMD2<Float>], segments: Int, sweep: Float, smooth: Bool) -> Mesh {
        let segments = max(segments, 3)
        let full = abs(sweep) >= 2 * .pi - 0.0001
        let columns = full ? segments : segments + 1
        func point(_ p: SIMD2<Float>, _ column: Int) -> SIMD3<Float> {
            let a = sweep * Float(column % (full ? segments : columns)) / Float(segments)
            return [p.x * sin(a), p.y, p.x * cos(a)]
        }
        var mesh = Mesh()
        if smooth {
            // Shared vertices; normals from the profile tangent.
            for column in 0..<columns {
                let a = sweep * Float(column) / Float(segments)
                for (i, p) in profile.enumerated() {
                    let prev = profile[max(i - 1, 0)], next = profile[min(i + 1, profile.count - 1)]
                    let tangent = next - prev
                    var n2 = SIMD2<Float>(tangent.y, -tangent.x)     // outward for a bottom-to-top profile
                    if simd_length(n2) < 1e-6 { n2 = [1, 0] }
                    n2 = simd_normalize(n2)
                    mesh.positions.append([p.x * sin(a), p.y, p.x * cos(a)])
                    mesh.normals.append(simd_normalize([n2.x * sin(a), n2.y, n2.x * cos(a)]))
                }
            }
            let rows = profile.count
            for column in 0..<segments {
                let c0 = column, c1 = full ? (column + 1) % segments : column + 1
                for i in 0..<(rows - 1) {
                    let a = UInt32(c0 * rows + i), b = UInt32(c1 * rows + i)
                    let c = UInt32(c1 * rows + i + 1), d = UInt32(c0 * rows + i + 1)
                    mesh.indices += [a, b, c, a, c, d]
                }
            }
        } else {
            for column in 0..<segments {
                for i in 0..<(profile.count - 1) {
                    let quad = [point(profile[i], column), point(profile[i], column + 1),
                                point(profile[i + 1], column + 1), point(profile[i + 1], column)]
                    appendFlat(&mesh, quad)
                }
            }
        }
        return mesh
    }

    /// Adds a quad (or degenerate quad at the axis) with a flat normal, as two triangles.
    static func appendFlat(_ mesh: inout Mesh, _ quad: [SIMD3<Float>]) {
        var n = simd_cross(quad[1] - quad[0], quad[2] - quad[0])
        if simd_length(n) < 1e-9 { n = simd_cross(quad[2] - quad[0], quad[3] - quad[0]) }
        if simd_length(n) < 1e-9 { return }
        n = simd_normalize(n)
        let base = UInt32(mesh.positions.count)
        mesh.positions += quad
        mesh.normals += Array(repeating: n, count: 4)
        mesh.indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    /// Axis-aligned bounds of a shape in its local space (estimates for text).
    static func bounds(_ shape: ShapeSpec) -> SceneLayout.Box {
        switch shape {
        case .box(let size, _): return .init(center: .zero, size: size)
        case .sphere(let r): return .init(center: .zero, size: .init(repeating: 2 * r))
        case .cylinder(let h, let r), .cone(let h, let r): return .init(center: .zero, size: [2 * r, h, 2 * r])
        case .plane(let w, let d, _): return .init(center: .zero, size: [w, 0.01, d])
        case .lathe(let profile, _, _, _):
            let r = profile.map(\.x).max() ?? 0.1
            let ys = profile.map(\.y)
            let lo = ys.min() ?? 0, hi = ys.max() ?? 0.1
            return .init(center: [0, (lo + hi) / 2, 0], size: [2 * r, max(hi - lo, 0.01), 2 * r])
        case .extrusion(let outline, let depth, _):
            let xs = outline.map(\.x), ys = outline.map(\.y)
            let lo = SIMD2<Float>(xs.min() ?? 0, ys.min() ?? 0), hi = SIMD2<Float>(xs.max() ?? 0, ys.max() ?? 0)
            let c = (lo + hi) / 2
            return .init(center: [c.x, c.y, 0], size: [hi.x - lo.x, hi.y - lo.y, depth])
        case .text(let s, let height, let depth):
            return .init(center: .zero, size: [Float(s.count) * height * 0.75, height, depth])
        case .triangles(let positions, _, _):
            guard let first = positions.first else { return .init(center: .zero, size: .zero) }
            var lo = first, hi = first
            for p in positions { lo = simd_min(lo, p); hi = simd_max(hi, p) }
            return .init(center: (lo + hi) / 2, size: hi - lo)
        }
    }
}

/// ShapeSpec -> MeshResource, cached by spec.
@MainActor final class MeshFactory {
    private var cache: [ShapeSpec: MeshResource] = [:]

    func mesh(_ shape: ShapeSpec, node: String) throws -> MeshResource {
        if let cached = cache[shape] { return cached }
        let made = try Self.make(shape, node: node)
        cache[shape] = made
        return made
    }

    static func make(_ shape: ShapeSpec, node: String) throws -> MeshResource {
        switch shape {
        case .box(let size, let cornerRadius):
            let r = min(max(cornerRadius, 0), size.min() / 2 * 0.999)
            return MeshResource.generateBox(size: size, cornerRadius: r)
        case .sphere(let radius):
            return MeshResource.generateSphere(radius: radius)
        case .cylinder(let height, let radius):
            return MeshResource.generateCylinder(height: height, radius: radius)
        case .cone(let height, let radius):
            return MeshResource.generateCone(height: height, radius: radius)
        case .plane(let width, let depth, let cornerRadius):
            let r = min(max(cornerRadius, 0), min(width, depth) / 2 * 0.999)
            return MeshResource.generatePlane(width: width, depth: depth, cornerRadius: r)
        case .lathe(let profile, let segments, let sweep, let smooth):
            guard profile.count >= 2 else { throw RealizeError.badLathe(node: node) }
            let mesh = StageGeometry.lathe(profile: profile, segments: segments, sweep: sweep, smooth: smooth)
            guard !mesh.indices.isEmpty else { throw RealizeError.badLathe(node: node) }
            return try descriptorMesh(mesh, name: node)
        case .triangles(let positions, let normals, let indices):
            guard !indices.isEmpty, indices.count % 3 == 0,
                  indices.allSatisfy({ Int($0) < positions.count }),
                  normals.isEmpty || normals.count == positions.count
            else { throw RealizeError.badTriangles(node: node) }
            return try descriptorMesh(.init(positions: positions, normals: normals, indices: indices), name: node)
        case .extrusion(let outline, let depth, let chamfer):
            guard outline.count >= 3 else { throw RealizeError.badExtrusion(node: node) }
            var path = Path()
            path.move(to: CGPoint(x: CGFloat(outline[0].x), y: CGFloat(outline[0].y)))
            for p in outline.dropFirst() { path.addLine(to: CGPoint(x: CGFloat(p.x), y: CGFloat(p.y))) }
            path.closeSubpath()
            var options = MeshResource.ShapeExtrusionOptions()
            options.extrusionMethod = .linear(depth: depth)
            options.chamferRadius = max(0, min(chamfer, depth / 2 * 0.999))
            options.chamferMode = .both
            return try MeshResource(extruding: path, extrusionOptions: options)
        case .text(let string, let height, let depth):
            guard !string.trimmingCharacters(in: .whitespaces).isEmpty else { throw RealizeError.emptyText(node: node) }
            // System font, heavy. Cap height is about 0.7 of the point size.
            let font = UIFont.systemFont(ofSize: CGFloat(height / 0.7), weight: .heavy)
            return MeshResource.generateText(string, extrusionDepth: depth, font: font)
        }
    }

    static func descriptorMesh(_ mesh: StageGeometry.Mesh, name: String) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffers.Positions(mesh.positions)
        if !mesh.normals.isEmpty { descriptor.normals = MeshBuffers.Normals(mesh.normals) }
        descriptor.primitives = .triangles(mesh.indices)
        descriptor.materials = .allFaces(0)
        return try MeshResource.generate(from: [descriptor])
    }

    /// Triangle count of a generated resource, read through `MeshResource.contents`.
    static func triangleCount(_ resource: MeshResource) -> Int {
        var total = 0
        for model in resource.contents.models {
            for part in model.parts {
                total += (part.triangleIndices?.count ?? 0) / 3
            }
        }
        return total
    }
}
