// Scene/Kit/Sky.swift
// The night every diorama stands in: about 300 star quads on a 30 m shell behind and above the model, the moon
// disc, and the moonlight. Fixed seed, so every case shares the same sky; the theme tints it. The moon hangs
// at a fixed place in the sky, except on the title, where it keeps a place on screen clear of the wordmark.
// A theme chooses its sky (decision D36): under a storm the stage draws neither the stars nor the disc, and
// low bands of cloud instead; the moonlight stays, as storm light. However it is placed, the disc is drawn
// whole or not at all.
import Foundation
import simd

enum Sky {
    static let moonIntensity: Float = 1_400
    /// The moonlight comes from the upper right front.
    static let moonDirection = SIMD3<Float>(-0.5, -0.7, -0.55)

    static let centre = SIMD3<Float>(0, 2, 0)
    static let shellRadius: Float = 30

    // MARK: The moon disc

    static let skyName = "sky"
    static let starsName = "sky.stars"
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
        return NodeSpec(name: skyName, castsShadow: false, children: [
            NodeSpec(name: starsName, shape: stars.shape, material: Palette.glow, castsShadow: false),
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

    /// At most this share of the title's disc may stand behind the model; with more hidden it is not drawn.
    static let titleMoonMostHidden: Float = 0.4

    /// The title's moon: in the upper left of the sky that is left uncovered, right under the wordmark.
    /// `covered.top` already holds the wordmark and tagline block (`StageHost` reports it), so the disc is
    /// below the whole block whatever the device, the text size or the menu under it. With the model's
    /// `skyline` it also stays in open sky: it slides along that height to the free place nearest its usual
    /// one, and where the model fills the whole width up there, to the place that hides least of it.
    ///
    /// The disc is whole or it is not drawn (decision D36): nil where no place holds all of it on screen,
    /// clear of the wordmark and of what covers the other edges, with at most `titleMoonMostHidden` of it
    /// behind the model.
    static func titleMoonSpot(viewSize: SIMD2<Float>, covered: ShotPlanner.Covered, skyline: Skyline? = nil) -> MoonSpot? {
        let leading = max(covered.leading, 0) * viewSize.x
        let trailing = max(covered.trailing, 0) * viewSize.x
        let width = max(viewSize.x - leading - trailing, 1)
        let radius = min(max(width * 0.062, 18), 30)
        let top = max(covered.top, 0) * viewSize.y
        let y = top + titleMoonClearance + titleMoonSlack + radius
        let low = leading + radius + titleMoonClearance
        let high = viewSize.x - trailing - radius - titleMoonClearance
        // Room for the whole disc: between what covers the sides, and above what covers the bottom.
        let floor = viewSize.y - max(covered.bottom, 0) * viewSize.y
        guard high >= low, y + radius + titleMoonClearance <= floor else { return nil }
        let usual = max(leading + width * 0.2, low)
        let start = min(usual, high)
        guard let skyline else { return MoonSpot(centre: [start, y], radius: radius) }

        // Open sky at `x`: the outline stays a gap away from the disc on every side.
        func isOpen(_ x: Float) -> Bool {
            skyline.top(from: x - radius - titleMoonSkyGap, to: x + radius + titleMoonSkyGap) >= y + radius + titleMoonSkyGap
        }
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
        if let open { return MoonSpot(centre: [open, y], radius: radius) }
        // No open sky at that height: the place that hides least, if it hides little enough.
        guard least.hidden <= titleMoonMostHidden else { return nil }
        return MoonSpot(centre: [least.x, y], radius: radius)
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

    // MARK: Whole or not drawn (decision D36)

    /// True when the screen's edge cuts the disc as it hangs at rest in `shot`: some of its rim is on screen and
    /// some is off. A disc wholly on screen, or wholly off it, is not cut.
    static func restingMoonIsCut(shot: CameraShot, viewSize: SIMD2<Float>) -> Bool {
        guard viewSize.x > 1, viewSize.y > 1 else { return false }
        let aspect = viewSize.x / viewSize.y
        var inside = 0, outside = 0
        // The rim, and the centre with it: a disc larger than the view is cut too.
        var points: [SIMD3<Float>] = [moonRestPosition]
        for k in 0..<24 {
            let a = Float(k) / 24 * 2 * .pi
            points.append(moonRestPosition + moonRestRotation.act([cos(a) * moonRadius, 0, sin(a) * moonRadius]))
        }
        for point in points {
            // Half a point of slack: a rim that only touches the edge is not cut.
            if let p = ShotPlanner.project(point, shot: shot, aspect: aspect),
               abs(p.x) <= 1 - 1 / viewSize.x, abs(p.y) <= 1 - 1 / viewSize.y {
                inside += 1
            } else {
                outside += 1
            }
        }
        return inside > 0 && outside > 0
    }

    /// Whether the disc is drawn in a settled shot: never under a storm; on the title only where a whole disc
    /// has a place (`spot`); in every other shot wherever the screen's edge does not cut it at rest.
    static func drawsMoon(_ kind: SkyKind, onTitle: Bool, spot: MoonSpot?, shot: CameraShot, viewSize: SIMD2<Float>) -> Bool {
        guard kind == .clear else { return false }
        return onTitle ? spot != nil : !restingMoonIsCut(shot: shot, viewSize: viewSize)
    }

    // MARK: Storm cloud (decision D36)

    static let cloudName = "sky.cloud"

    /// One band of cloud: where it hangs and how far round the sky it runs.
    struct CloudBand: Hashable, Sendable {
        /// Height of the band's middle above the sky's centre, and how thick it is (metres).
        var height: Float
        var thickness: Float
        /// The runs of the band, in degrees round the sky; 0 is straight behind the model, positive to the right.
        var runs: [ClosedRange<Float>]
    }

    /// A few low bands, lowest first. Each is one mesh, and so one draw.
    static let cloudBands: [CloudBand] = [
        CloudBand(height: 1.6, thickness: 2.6, runs: [-86 ... -24, -9 ... 72]),
        CloudBand(height: 6.4, thickness: 2.1, runs: [-62 ... 14, 33 ... 84]),
        CloudBand(height: 11.4, thickness: 1.7, runs: [-80 ... -31, -12 ... 52]),
    ]

    /// How far inside the stars the lowest band hangs; each band above it hangs a little farther out, so
    /// where two overlap on screen the lower one is in front.
    static let cloudInset: Float = 2.5

    /// The storm's cloud, one mesh per band: rows of flat puffs that face the middle of the scene, joined by a
    /// thin core so a band never breaks into beads. Fixed seed. The stage draws them unlit, in
    /// `Palette.cloud(band:theme:)`.
    static func cloudMeshes() -> [Mesh] {
        var rng = SeededRandom(seed: 3_607)
        return cloudBands.enumerated().map { index, band in
            var mesh = Mesh()
            let radius = shellRadius - cloudInset + Float(index) * 0.5
            let y = centre.y + band.height
            /// The point of the band's wall at `angle` (radians) and `lift` above its middle.
            func point(_ angle: Float, _ lift: Float) -> SIMD3<Float> {
                [centre.x + sin(angle) * radius, y + lift, centre.z - cos(angle) * radius]
            }
            for run in band.runs {
                let a0 = run.lowerBound * .pi / 180, a1 = run.upperBound * .pi / 180
                // The core: a strip a quarter of the band's thickness, tapering to nothing at both ends.
                let steps = max(Int(((a1 - a0) * radius / 1.5).rounded(.up)), 2)
                for k in 0..<steps {
                    let u0 = Float(k) / Float(steps), u1 = Float(k + 1) / Float(steps)
                    let h0 = band.thickness * 0.25 * sin(u0 * .pi), h1 = band.thickness * 0.25 * sin(u1 * .pi)
                    let b0 = a0 + (a1 - a0) * u0, b1 = a0 + (a1 - a0) * u1
                    let inward = SIMD3<Float>(-sin((b0 + b1) / 2), 0, cos((b0 + b1) / 2))
                    mesh.addQuad(point(b0, -h0), point(b1, -h1), point(b1, h1), point(b0, h0), normal: inward)
                }
                // The puffs: flat ellipses along the run, widest in its middle.
                var angle = a0
                while angle < a1 {
                    let u = (angle - a0) / (a1 - a0)
                    let swell = 0.45 + 0.55 * sin(u * .pi)
                    let rx = (1.5 + rng.next() * 1.9) * swell
                    let ry = band.thickness * (0.32 + rng.next() * 0.26) * swell
                    let lift = (rng.next() - 0.5) * band.thickness * 0.4 * swell
                    let middle = point(angle, lift)
                    let right = SIMD3<Float>(cos(angle), 0, sin(angle))
                    let inward = SIMD3<Float>(-sin(angle), 0, cos(angle))
                    // A hair in front of the core and of each other, so no two faces share a depth.
                    let towards = inward * (0.02 + rng.next() * 0.06)
                    let sides = 10
                    for k in 0..<sides {
                        let t0 = Float(k) / Float(sides) * 2 * .pi, t1 = Float(k + 1) / Float(sides) * 2 * .pi
                        mesh.addTriangle(middle + towards,
                                         middle + towards + right * (rx * cos(t0)) + [0, ry * sin(t0), 0],
                                         middle + towards + right * (rx * cos(t1)) + [0, ry * sin(t1), 0], normal: inward)
                    }
                    angle += rx * (0.75 + rng.next() * 0.5) / radius
                }
            }
            return mesh
        }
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
    static func outline(of root: NodeSpec, rooms: [SceneLayout.Box] = [],
                        skipping isLeftOut: (NodeSpec) -> Bool = { _ in false }) -> Outline {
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
            guard node.name != skyName, !isLeftOut(node) else { return }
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

    /// A blueprint's outline as the title draws it, without what its rooms hide (`withInteriors` keeps that
    /// too). A two-wing diorama stands there as its first wing alone (decision D37): the other wing, both
    /// proxies, the hidden prize and every plinth but the first wing's own are left out.
    static func outline(of blueprint: SceneBlueprint, withInteriors: Bool = false) -> Outline {
        let layout = blueprint.layout
        let rooms = withInteriors ? [] : Array(layout.rooms.values)
        guard layout.wings.count > 1, let first = layout.wings.first else { return outline(of: blueprint.root, rooms: rooms) }
        let own = ShotPlanner.wingPlinthName(first)
        let hasOwnPlinth = blueprint.root.children.contains { $0.children.contains { $0.name == own } }
        return outline(of: blueprint.root, rooms: rooms) { node in
            switch node.role {
            case .wing(let id)?: return id != first
            case .wingProxy?: return true
            // The prize is in its hiding place, which may be in the wing that is not drawn; the title never shows it.
            case .prize?: return true
            default: break
            }
            // The plinth under both wings and the other wing's own; the first wing's own plinth stays.
            return hasOwnPlinth && node.name.hasPrefix("plinth.") && !node.name.hasPrefix(own)
        }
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
