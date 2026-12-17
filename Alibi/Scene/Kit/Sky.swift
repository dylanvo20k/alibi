// Scene/Kit/Sky.swift
// The night every diorama stands in: about 300 star quads on a 30 m shell behind and above the model, the moon
// disc, and the moonlight. Fixed seed, so every case shares the same sky; the theme tints it.
import Foundation
import simd

enum Sky {
    static let moonIntensity: Float = 1_400
    /// The moonlight comes from the upper right front.
    static let moonDirection = SIMD3<Float>(-0.5, -0.7, -0.55)

    /// The sky node: stars and moon. It lives outside the diorama root so the turntable never spins it.
    static func node(centre: SIMD3<Float> = [0, 2, 0], radius: Float = 30) -> NodeSpec {
        var stars = Mesh()
        var rng = SeededRandom(seed: 1_985)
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
            NodeSpec(name: "sky.stars", shape: stars.shape, material: Palette.glow, castsShadow: false),
            NodeSpec(name: "sky.moon", shape: moon.shape, material: Palette.paper, castsShadow: false),
        ])
    }

    /// The shadowed moonlight, aimed along `moonDirection`.
    static func moonLight() -> NodeSpec {
        NodeSpec(name: "light.moon", position: -simd_normalize(moonDirection) * 16,
                 rotation: MeshMath.look(along: moonDirection),
                 light: LightSpec(kind: .directional, role: .moon, color: .moon, intensity: moonIntensity, castsShadow: true))
    }
}
