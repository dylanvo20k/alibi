// Scene/Kit/Parts.swift
// A bag of meshes keyed by material. Props are built as Parts in their own space, then either merged into a
// room's static batches (one draw call per material) or emitted as separate nodes (evidence, lids, figures).
import Foundation
import simd

struct Parts: Sendable {
    private(set) var meshes: [MaterialSpec: Mesh] = [:]

    var isEmpty: Bool { meshes.values.allSatisfy(\.isEmpty) }
    var materials: [MaterialSpec] { Palette.materials.filter { meshes[$0].map { !$0.isEmpty } ?? false } }
    var triangleCount: Int { meshes.values.reduce(0) { $0 + $1.triangleCount } }

    subscript(_ material: MaterialSpec) -> Mesh? { meshes[material] }

    mutating func add(_ mesh: Mesh, _ material: MaterialSpec, at position: SIMD3<Float> = .zero,
                      rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]), scale: SIMD3<Float> = .one) {
        let placed = (position == .zero && rotation.angle == 0 && scale == .one)
            ? mesh : mesh.transformed(by: MeshMath.transform(position: position, rotation: rotation, scale: scale))
        meshes[material, default: Mesh()].append(placed)
    }

    /// A chamfered box whose centre is at `center`.
    mutating func box(_ size: SIMD3<Float>, _ material: MaterialSpec, at center: SIMD3<Float>,
                      bevel: Float = MeshMath.defaultBevel, rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])) {
        // Slabs thinner than 3 cm (paper, slats, rails) are plain: a chamfer there is under 1.5 mm and invisible
        // at scene scale, and it would cost 32 extra triangles.
        let b = min(size.x, size.y, size.z) < 0.03 ? 0 : bevel
        add(MeshMath.box(size: size, bevel: b), material, at: center, rotation: rotation)
    }

    /// A chamfered box given by its minimum and maximum corners.
    mutating func block(from lo: SIMD3<Float>, to hi: SIMD3<Float>, _ material: MaterialSpec,
                        bevel: Float = MeshMath.defaultBevel) {
        box(simd_abs(hi - lo), material, at: (lo + hi) / 2, bevel: bevel)
    }

    /// A faceted cylinder standing on `base` (its bottom centre).
    mutating func post(radius: Float, height: Float, _ material: MaterialSpec, base: SIMD3<Float>,
                       segments: Int = 12, bevel: Float = 0.01) {
        add(MeshMath.cylinder(height: height, radius: radius, segments: segments, bevel: bevel), material,
            at: base + [0, height / 2, 0])
    }

    /// A faceted cylinder between two points.
    mutating func rod(from a: SIMD3<Float>, to b: SIMD3<Float>, radius: Float, _ material: MaterialSpec,
                      segments: Int = 8) {
        let d = b - a
        let len = simd_length(d)
        guard len > 1e-5 else { return }
        let dir = d / len
        let rot = dir.y < -0.9999 ? simd_quatf(angle: .pi, axis: [1, 0, 0]) : simd_quatf(from: [0, 1, 0], to: dir)
        add(MeshMath.cylinder(height: len, radius: radius, segments: segments), material, at: (a + b) / 2, rotation: rot)
    }

    mutating func append(_ other: Parts, at position: SIMD3<Float> = .zero,
                         rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]), scale: SIMD3<Float> = .one) {
        for m in other.materials {
            add(other.meshes[m]!, m, at: position, rotation: rotation, scale: scale)
        }
    }

    /// One node per material, in palette order (deterministic).
    func nodes(prefix: String, castsShadow: Bool = true) -> [NodeSpec] {
        materials.map { m in
            NodeSpec(name: "\(prefix).\(Palette.name(m))", shape: meshes[m]!.shape, material: m, castsShadow: castsShadow)
        }
    }

    /// A group node holding one child per material.
    func group(_ name: String, position: SIMD3<Float> = .zero,
               rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]), role: NodeRole? = nil) -> NodeSpec {
        let kids = nodes(prefix: name)
        if kids.count == 1 {
            var only = kids[0]
            only.name = name
            only.position = position
            only.rotation = rotation
            only.role = role
            return only
        }
        return NodeSpec(name: name, position: position, rotation: rotation, role: role, children: kids)
    }

    /// The box round every mesh. The meshes are taken in a fixed order (by material name), never in the
    /// dictionary's: a union of boxes rounds its last bit differently in a different order, and the
    /// dictionary's order changes from one launch to the next, so a box sized from this (a container's tap
    /// box) would differ between launches.
    var bounds: SceneLayout.Box? {
        meshes.sorted { Palette.name($0.key) < Palette.name($1.key) }
            .reduce(nil) { MeshMath.union($0, $1.value.bounds) }
    }
}
