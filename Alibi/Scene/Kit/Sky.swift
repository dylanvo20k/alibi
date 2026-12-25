// Scene/Kit/Sky.swift
// The night every diorama stands in: about 300 star quads on a 30 m shell behind and above the model, the moon
// disc, and the moonlight. Fixed seed, so every case shares the same sky; the theme tints it. The moon hangs
// at a fixed place in the sky, except on the title, where it keeps a place on screen clear of the wordmark.
import Foundation
import simd

enum Sky {
    static let moonIntensity: Float = 1_400
    /// The moonlight comes from the upper right front.
    static let moonDirection = SIMD3<Float>(-0.5, -0.7, -0.55)

    static let centre = SIMD3<Float>(0, 2, 0)
    static let shellRadius: Float = 30

    // MARK: The moon disc

    static let moonName = "sky.moon"
    /// The disc's radius in metres at its resting place.
    static let moonRadius: Float = 1.5
    /// Where the moon hangs when no shot places it: upper left, behind the model, just inside the stars.
    static let moonRestPosition = centre + simd_normalize(SIMD3<Float>(-0.55, 0.42, -0.72)) * (shellRadius - 1)
    /// At rest the disc faces the middle of the scene.
    static let moonRestRotation = simd_quatf(from: [0, 1, 0], to: simd_normalize(centre - moonRestPosition))

    /// The sky node: stars and moon. It lives outside the diorama root so the turntable never spins it.
    static func node() -> NodeSpec {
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
            let c = centre + dir * shellRadius
            let right = simd_normalize(simd_cross(dir, [0, 1, 0]) + [0, 0, 0.0001])
            let up = simd_cross(right, dir)
            let spin = Float.pi / 4 + (rng.next() - 0.5) * 0.3
            let r = right * cos(spin) + up * sin(spin), v = -right * sin(spin) + up * cos(spin)
            stars.addQuad(c - r * size - v * size, c + r * size - v * size, c + r * size + v * size, c - r * size + v * size,
                          normal: -dir)
        }
        // The disc is its own node (not baked into place) so the stage can move it for the title.
        let moon = MeshMath.cylinder(height: 0.15, radius: moonRadius, segments: 24, bevel: 0.05)
        return NodeSpec(name: "sky", castsShadow: false, children: [
            NodeSpec(name: "sky.stars", shape: stars.shape, material: Palette.glow, castsShadow: false),
            NodeSpec(name: moonName, position: moonRestPosition, rotation: moonRestRotation, shape: moon.shape,
                     material: Palette.paper, castsShadow: false),
        ])
    }

    /// The shadowed moonlight, aimed along `moonDirection`.
    static func moonLight() -> NodeSpec {
        NodeSpec(name: "light.moon", position: -simd_normalize(moonDirection) * 16,
                 rotation: MeshMath.look(along: moonDirection),
                 light: LightSpec(kind: .directional, role: .moon, color: .moon, intensity: moonIntensity, castsShadow: true))
    }

    // MARK: The moon on the title (decision D21)

    /// The moon's place on screen, in view points (origin top left).
    struct MoonSpot: Hashable, Sendable {
        var centre: SIMD2<Float>
        var radius: Float
    }

    /// Where the moon disc goes, and how large it is drawn.
    struct MoonPose: Hashable, Sendable {
        var position: SIMD3<Float>
        var rotation: simd_quatf
        var scale: Float

        static let rest = MoonPose(position: moonRestPosition, rotation: moonRestRotation, scale: 1)
    }

    /// The disc's edge stays at least this far (points) under whatever covers the top of the title: the
    /// wordmark and its tagline in compact width, the status bar otherwise.
    static let titleMoonClearance: Float = 12
    /// A little more than the rule asks, so the camera's slow drift can never eat into it.
    static let titleMoonSlack: Float = 6

    /// The disc keeps this far (points) from the model's outline where the sky allows, so it reads as a moon
    /// in the sky and not as something resting on the roof.
    static let titleMoonSkyGap: Float = 8

    /// The title's moon: in the upper left of the sky that is left uncovered, right under the wordmark.
    /// `covered.top` already holds the wordmark and tagline block (`StageHost` reports it), so the disc is
    /// below the whole block whatever the device, the text size or the menu under it. With the model's
    /// `skyline` it also stays in open sky: it slides along that height to the free place nearest its usual
    /// one, and where the model fills the whole width up there, to the place that hides least of it.
    static func titleMoonSpot(viewSize: SIMD2<Float>, covered: ShotPlanner.Covered, skyline: Skyline? = nil) -> MoonSpot {
        let leading = max(covered.leading, 0) * viewSize.x
        let trailing = max(covered.trailing, 0) * viewSize.x
        let width = max(viewSize.x - leading - trailing, 1)
        let radius = min(max(width * 0.062, 18), 30)
        let top = max(covered.top, 0) * viewSize.y
        let y = top + titleMoonClearance + titleMoonSlack + radius
        let low = leading + radius + titleMoonClearance
        let high = viewSize.x - trailing - radius - titleMoonClearance
        let usual = max(leading + width * 0.2, low)
        guard let skyline, high > low else { return MoonSpot(centre: [usual, y], radius: radius) }

        // Open sky at `x`: the outline stays a gap away from the disc on every side.
        func isOpen(_ x: Float) -> Bool {
            skyline.top(from: x - radius - titleMoonSkyGap, to: x + radius + titleMoonSkyGap) >= y + radius + titleMoonSkyGap
        }
        let start = min(usual, high)
        if isOpen(start) { return MoonSpot(centre: [start, y], radius: radius) }
        var open: Float?
        var least = (x: start, hidden: skyline.hidden(of: MoonSpot(centre: [start, y], radius: radius)))
        var x = low
        while x <= high {
            if isOpen(x) {
                if open == nil || abs(x - usual) < abs(open! - usual) { open = x }
            } else if open == nil {
                let hidden = skyline.hidden(of: MoonSpot(centre: [x, y], radius: radius))
                if hidden < least.hidden - 0.001 || (abs(hidden - least.hidden) <= 0.001 && abs(x - usual) < abs(least.x - usual)) {
                    least = (x, hidden)
                }
            }
            x += skyline.columnWidth
        }
        return MoonSpot(centre: [open ?? least.x, y], radius: radius)
    }

    /// The pose that draws the disc as a circle of the spot's radius at the spot, for the camera as it is
    /// this frame: on the far side of the sky shell (so it stays behind the model and in front of the
    /// stars), parallel to the picture plane.
    static func titleMoonPose(spot: MoonSpot, shot: CameraShot, viewSize: SIMD2<Float>) -> MoonPose {
        guard viewSize.x > 1, viewSize.y > 1 else { return .rest }
        let aspect = viewSize.x / viewSize.y
        let ray = ShotPlanner.ray(throughNDC: ShotPlanner.ndc(viewPoint: spot.centre, viewSize: viewSize),
                                  shot: shot, aspect: aspect)
        let forward = ShotPlanner.forward(shot)
        let along = farCrossing(origin: ray.origin, direction: ray.direction, radius: shellRadius - 1)
            ?? simd_distance(ray.origin, centre) + shellRadius * 0.6
        let position = ray.origin + ray.direction * along
        let depth = max(simd_dot(position - ray.origin, forward), 0.1)
        let tanV = tan(shot.fieldOfViewDegrees * .pi / 360)
        let worldRadius = spot.radius / (viewSize.y / 2) * tanV * depth
        return MoonPose(position: position, rotation: simd_quatf(from: [0, 1, 0], to: -forward),
                        scale: worldRadius / moonRadius)
    }

    /// The moon between its resting place (`title` 0) and its place on the title (`title` 1); the stage
    /// eases `title` when the title comes and goes.
    static func moonPose(title: Float, spot: MoonSpot, shot: CameraShot, viewSize: SIMD2<Float>) -> MoonPose {
        let t = min(max(title, 0), 1)
        guard t > 0 else { return .rest }
        let placed = titleMoonPose(spot: spot, shot: shot, viewSize: viewSize)
        guard t < 1 else { return placed }
        return MoonPose(position: simd_mix(moonRestPosition, placed.position, SIMD3(repeating: t)),
                        rotation: simd_slerp(moonRestRotation, placed.rotation, t),
                        scale: 1 + (placed.scale - 1) * t)
    }

    // MARK: The model's outline against the sky

    /// For each column of the view, the highest point of the model in one shot (view points, y down;
    /// `.infinity` where a column shows only sky).
    struct Skyline: Hashable, Sendable {
        var columnWidth: Float
        var tops: [Float]

        /// The highest point of the outline between two x positions.
        func top(from x0: Float, to x1: Float) -> Float {
            guard !tops.isEmpty, columnWidth > 0, x1 >= 0, x0 <= Float(tops.count) * columnWidth else { return .infinity }
            let first = min(max(Int((x0 / columnWidth).rounded(.down)), 0), tops.count - 1)
            let last = min(max(Int((x1 / columnWidth).rounded(.down)), first), tops.count - 1)
            return tops[first...last].min() ?? .infinity
        }

        /// The share of a disc that lies under the outline (0 in open sky, 1 wholly behind the model).
        func hidden(of spot: MoonSpot) -> Float {
            guard !tops.isEmpty, columnWidth > 0, spot.radius > 0 else { return 0 }
            var covered: Float = 0, whole: Float = 0
            let first = Int(((spot.centre.x - spot.radius) / columnWidth).rounded(.down))
            let last = Int(((spot.centre.x + spot.radius) / columnWidth).rounded(.down))
            guard first <= last else { return 0 }
            for column in first...last {
                let dx = (Float(column) + 0.5) * columnWidth - spot.centre.x
                let reach = spot.radius * spot.radius - dx * dx
                guard reach > 0 else { continue }
                let chord = 2 * reach.squareRoot()
                whole += chord
                guard column >= 0, column < tops.count else { continue }
                covered += min(max(spot.centre.y + chord / 2 - tops[column], 0), chord)
            }
            return whole > 0 ? covered / whole : 0
        }
    }

    /// The model's geometry in world space, gathered once per blueprint so each skyline is one pass over it:
    /// everything under the root but the sky itself. Lettering has no mesh here; its box stands in.
    struct Outline: Hashable, Sendable {
        var points: [SIMD3<Float>] = []
        /// Three indices into `points` per triangle.
        var triangles: [UInt32] = []
    }

    /// `rooms` are the layout's room boxes. What stands wholly inside a room (figures, furniture, evidence) is
    /// left out: from in front, the room's own shell always rises higher on screen, so it never shapes the
    /// outline, and it is most of the model's triangles. Things that reach a room's top are kept.
    static func outline(of root: NodeSpec, rooms: [SceneLayout.Box] = []) -> Outline {
        var outline = Outline()
        let interiors = rooms.map { box -> (lo: SIMD3<Float>, hi: SIMD3<Float>) in
            let half = box.size / 2
            return (box.center - half + [0.05, 0.05, 0.05], box.center + half - [0.05, 0.3, 0.05])
        }
        func isIndoors(_ p: SIMD3<Float>) -> Bool {
            interiors.contains { p.x > $0.lo.x && p.y > $0.lo.y && p.z > $0.lo.z && p.x < $0.hi.x && p.y < $0.hi.y && p.z < $0.hi.z }
        }
        func add(_ mesh: Mesh, _ world: simd_float4x4) {
            let points = mesh.positions.map { p -> SIMD3<Float> in
                let v = world * SIMD4(p, 1)
                return [v.x, v.y, v.z]
            }
            let indoors = interiors.isEmpty ? [] : points.map(isIndoors)
            var remap = [UInt32?](repeating: nil, count: points.count)
            var index = 0
            while index + 2 < mesh.indices.count {
                let corners = [Int(mesh.indices[index]), Int(mesh.indices[index + 1]), Int(mesh.indices[index + 2])]
                index += 3
                if !indoors.isEmpty, indoors[corners[0]], indoors[corners[1]], indoors[corners[2]] { continue }
                for corner in corners {
                    if remap[corner] == nil {
                        remap[corner] = UInt32(outline.points.count)
                        outline.points.append(points[corner])
                    }
                    outline.triangles.append(remap[corner]!)
                }
            }
        }
        func visit(_ node: NodeSpec, _ parent: simd_float4x4) {
            guard node.name != "sky" else { return }
            let world = parent * MeshMath.transform(of: node)
            if let shape = node.shape {
                if case .text = shape {
                    if let box = MeshMath.localBounds(of: shape) { add(MeshMath.box(size: box.size, bevel: 0), world) }
                } else if let mesh = MeshMath.mesh(for: shape) {
                    add(mesh, world)
                }
            }
            for child in node.children { visit(child, world) }
        }
        visit(root, matrix_identity_float4x4)
        return outline
    }

    /// A blueprint's outline, without what its rooms hide.
    static func outline(of blueprint: SceneBlueprint) -> Outline {
        outline(of: blueprint.root, rooms: Array(blueprint.layout.rooms.values))
    }

    /// The outline as `shot` sees it in a view of `viewSize`. Every triangle's edges are walked across the
    /// columns they span, so long roof lines count along their whole length.
    static func skyline(of outline: Outline, shot: CameraShot, viewSize: SIMD2<Float>, columnWidth: Float = 4) -> Skyline {
        guard viewSize.x > 1, viewSize.y > 1, columnWidth > 0 else { return Skyline(columnWidth: columnWidth, tops: []) }
        let count = Int((viewSize.x / columnWidth).rounded(.up))
        var tops = [Float](repeating: .infinity, count: count)
        let rotation = simd_float3x3(ShotPlanner.orientation(yaw: shot.yaw, pitch: shot.pitch).inverse)
        let camera = ShotPlanner.cameraPosition(shot)
        let scale = viewSize.y / 2 / tan(shot.fieldOfViewDegrees * .pi / 360)
        let half = viewSize / 2

        // View points; x is NaN for a point behind the camera.
        var xs = [Float](repeating: .nan, count: outline.points.count)
        var ys = [Float](repeating: 0, count: outline.points.count)
        for (index, point) in outline.points.enumerated() {
            let v = rotation * (point - camera)
            guard v.z < -0.05 else { continue }
            xs[index] = half.x + v.x / -v.z * scale
            ys[index] = half.y - v.y / -v.z * scale
        }
        func edge(_ ax: Float, _ ay: Float, _ bx: Float, _ by: Float) {
            let (lx, ly, rx, ry) = ax <= bx ? (ax, ay, bx, by) : (bx, by, ax, ay)
            guard rx >= 0, lx < viewSize.x else { return }
            let c0 = Int((lx / columnWidth).rounded(.down)), c1 = Int((rx / columnWidth).rounded(.down))
            if c0 == c1 {
                if c0 >= 0, c0 < count { tops[c0] = min(tops[c0], ly, ry) }
                return
            }
            let first = max(c0, 0), last = min(c1, count - 1)
            guard first <= last else { return }
            let slope = (ry - ly) / (rx - lx)
            for column in first...last {
                let x0 = max(lx, Float(column) * columnWidth), x1 = min(rx, Float(column + 1) * columnWidth)
                tops[column] = min(tops[column], ly + (x0 - lx) * slope, ly + (x1 - lx) * slope)
            }
        }
        var index = 0
        while index + 2 < outline.triangles.count {
            let a = Int(outline.triangles[index]), b = Int(outline.triangles[index + 1]), c = Int(outline.triangles[index + 2])
            index += 3
            let ax = xs[a], bx = xs[b], cx = xs[c]
            guard !ax.isNaN, !bx.isNaN, !cx.isNaN else { continue }
            edge(ax, ys[a], bx, ys[b])
            edge(bx, ys[b], cx, ys[c])
            edge(cx, ys[c], ax, ys[a])
        }
        return Skyline(columnWidth: columnWidth, tops: tops)
    }

    /// The skyline of a tree in one go (tests, and anything that asks once).
    static func skyline(of root: NodeSpec, shot: CameraShot, viewSize: SIMD2<Float>, columnWidth: Float = 4) -> Skyline {
        skyline(of: outline(of: root), shot: shot, viewSize: viewSize, columnWidth: columnWidth)
    }

    /// Distance along a ray to where it leaves the sphere of `radius` about the sky's centre; nil when the
    /// ray misses it.
    static func farCrossing(origin: SIMD3<Float>, direction: SIMD3<Float>, radius: Float) -> Float? {
        let offset = origin - centre
        let b = simd_dot(offset, direction)
        let disc = b * b - (simd_length_squared(offset) - radius * radius)
        guard disc >= 0 else { return nil }
        let t = -b + sqrt(disc)
        return t > 0 ? t : nil
    }
}
