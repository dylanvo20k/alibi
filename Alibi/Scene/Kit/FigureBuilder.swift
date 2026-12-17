// Scene/Kit/FigureBuilder.swift
// Peg-doll figures (PLAN-3D 3.4) built from a `FigureLook` (PLAN-GAME 4.3): lathed coat, big head, floating
// hands. Joints nest as root > body > { head > { brows, eyes }, hands, prop }, so a lean carries the head and the
// hands. Every option is sized from the rig, so any build wears any hair, accessory and prop.
import Foundation
import simd

/// A figure's geometry and rig, worked out from its look.
struct FigureSpec: Hashable, Sendable {
    var look: FigureLook
    /// Unscaled body-space rig. `scale` is applied to the whole rig node.
    var rig: FigureRig
    /// Coat outline as (radius, height) in body space, counter-clockwise from the axis at the feet.
    var profile: [SIMD2<Float>]
    var coat: MaterialSpec
    var skin: MaterialSpec
    /// The look's height scale, clamped to 0.92...1.08.
    var scale: Float

    var suspect: SuspectID { look.suspect }
    var hair: FigureLook.Hair { look.hair }
    var accessory: FigureLook.Accessory { look.accessory }
    var prop: FigureLook.HandProp { look.handProp }

    static let heightScaleRange: ClosedRange<Float> = 0.92...1.08

    init(look: FigureLook) {
        self.look = look
        let base = Self.base(for: look.build)
        profile = base.profile
        let carry = Carry(look.handProp)
        let hand = base.handRest
        let propHand: FigureJoint
        let propRest: SIMD3<Float>
        switch carry {
        case .underArm:
            propHand = .handL
            propRest = hand + [-0.02, 0.15, -0.01]
        case .inHand, .empty:
            propHand = .handR
            propRest = [-hand.x, hand.y, hand.z]
        case .raised:
            propHand = .handR
            propRest = [-(hand.x - 0.03), hand.y + 0.14, hand.z + 0.08]
        }
        rig = FigureRig(height: base.height, headRadius: base.headRadius, neck: base.neck, bodyRadius: base.bodyRadius,
                        handRadius: base.handRadius, handRest: hand, propHand: propHand, propRest: propRest,
                        habit: FigureRig.Habit(rawValue: look.habit.rawValue) ?? .glasses)
        coat = Palette.coatSlots.contains(look.coat) ? Palette.coat(look.coat) : Palette.coat(.coat1)
        skin = Palette.skins.first { $0.color == look.skin } ?? Palette.skinMid
        scale = min(max(look.heightScale.isFinite ? look.heightScale : 1, Self.heightScaleRange.lowerBound),
                    Self.heightScaleRange.upperBound)
    }

    /// How a hand prop is carried; fixes the prop hand and the prop joint's rest position.
    enum Carry {
        case underArm, inHand, raised, empty

        init(_ prop: FigureLook.HandProp) {
            switch prop {
            case .rolledChart, .clipboard: self = .underArm
            case .torch, .lantern, .wateringCan, .gavel, .brush: self = .inHand
            case .flute, .tray: self = .raised
            case .none: self = .empty
            }
        }
    }

    /// Height of the figure in the scene (rig height times scale).
    var height: Float { rig.height * scale }

    /// Coat radius at a body-space height (linear between profile points).
    func radius(at y: Float) -> Float {
        for i in 0..<(profile.count - 1) {
            let a = profile[i], b = profile[i + 1]
            if y >= min(a.y, b.y) && y <= max(a.y, b.y) {
                let t = abs(b.y - a.y) < 1e-6 ? 0 : (y - a.y) / (b.y - a.y)
                return a.x + (b.x - a.x) * t
            }
        }
        return 0
    }

    /// The coat radius sampled at `count` evenly spaced fractions of the coat's height, times the scale: the
    /// silhouette used by the distinctness tests.
    func silhouette(samples count: Int = 8) -> [Float] {
        let top = profile.map(\.y).max() ?? 1
        return (0..<count).map { k in radius(at: top * (Float(k) + 0.5) / Float(count)) * scale }
    }

    struct Base {
        var profile: [SIMD2<Float>]
        var height: Float
        var headRadius: Float
        var neck: Float
        var bodyRadius: Float
        var handRadius: Float
        var handRest: SIMD3<Float>
    }

    /// Proportions per build. `tall`, `short` and `broad` are The Halley Lens's Vance, Park and Bell.
    static func base(for build: FigureLook.Build) -> Base {
        switch build {
        case .tall:
            // Tall, narrow, a long coat.
            return Base(profile: [[0, 0], [0.31, 0], [0.315, 0.05], [0.26, 0.32], [0.19, 0.76], [0.185, 0.95],
                                  [0.205, 1.12], [0.17, 1.26], [0.09, 1.35], [0, 1.37]],
                        height: 1.80, headRadius: 0.255, neck: 1.33, bodyRadius: 0.31, handRadius: 0.072,
                        handRest: [0.27, 0.80, 0.07])
        case .short:
            // Short and round.
            return Base(profile: [[0, 0], [0.25, 0], [0.27, 0.06], [0.33, 0.33], [0.345, 0.55], [0.315, 0.78],
                                  [0.24, 0.96], [0.12, 1.07], [0, 1.1]],
                        height: 1.52, headRadius: 0.225, neck: 1.09, bodyRadius: 0.34, handRadius: 0.075,
                        handRest: [0.40, 0.62, 0.06])
        case .broad:
            // Broad shoulders tapering down.
            return Base(profile: [[0, 0], [0.2, 0], [0.215, 0.05], [0.2, 0.42], [0.245, 0.8], [0.315, 1.04],
                                  [0.3, 1.14], [0.2, 1.2], [0.08, 1.24], [0, 1.25]],
                        height: 1.66, headRadius: 0.24, neck: 1.22, bodyRadius: 0.32, handRadius: 0.074,
                        handRest: [0.36, 0.72, 0.08])
        case .slight:
            // Slim and straight, a narrow hem.
            return Base(profile: [[0, 0], [0.2, 0], [0.21, 0.05], [0.19, 0.45], [0.165, 0.85], [0.17, 1.06],
                                  [0.18, 1.2], [0.14, 1.29], [0.07, 1.33], [0, 1.34]],
                        height: 1.74, headRadius: 0.235, neck: 1.30, bodyRadius: 0.24, handRadius: 0.068,
                        handRest: [0.25, 0.78, 0.07])
        case .stout:
            // A barrel, widest at the middle.
            return Base(profile: [[0, 0], [0.28, 0], [0.3, 0.05], [0.37, 0.32], [0.39, 0.58], [0.37, 0.82],
                                  [0.3, 0.99], [0.19, 1.09], [0.09, 1.14], [0, 1.15]],
                        height: 1.58, headRadius: 0.235, neck: 1.13, bodyRadius: 0.39, handRadius: 0.078,
                        handRest: [0.45, 0.66, 0.07])
        }
    }
}

enum FigureBuilder {
    typealias P = Palette

    /// Padding added around the figure for its tap capsule.
    static let collisionPadding: Float = 0.14

    /// The figure's interactable node, standing with its feet at `feet` (parent space), turned by `yaw` degrees.
    static func node(_ spec: FigureSpec, feet: SIMD3<Float>, yaw: Float = 0) -> NodeSpec {
        let rig = spec.rig
        let s = spec.scale
        let id = spec.suspect.rawValue
        let capsuleHeight = rig.height * s + 0.12
        let capsuleRadius = rig.bodyRadius * s + collisionPadding

        // Head joint.
        var head = NodeSpec(name: "\(id).head", position: rig.restPosition(.head), role: .joint(.head))
        let r = rig.headRadius
        var headMesh = MeshMath.sphere(radius: r, segments: 16, rings: 10).translated([0, rig.headCenter, 0])
        headMesh.append(MeshMath.sphere(radius: 0.17 * r, segments: 10, rings: 6)
            .transformed(by: MeshMath.transform(position: [0, rig.headCenter - 0.06 * r, 0.96 * r], scale: [1, 0.9, 0.8])))
        head.shape = headMesh.shape
        head.material = spec.skin
        head.children.append(contentsOf: hair(spec).nodes(prefix: "\(id).hair"))
        if spec.accessory == .collarAndGlasses { head.children.append(contentsOf: glasses(rig).nodes(prefix: "\(id).glasses")) }
        for joint in [FigureJoint.eyeL, .eyeR] {
            let eye = MeshMath.sphere(radius: 0.105 * r, segments: 8, rings: 5)
                .transformed(by: MeshMath.transform(scale: [0.9, 1.15, 0.5]))
            head.children.append(NodeSpec(name: "\(id).\(joint.rawValue)", position: rig.restPosition(joint),
                                          shape: eye.shape, material: P.wood, role: .joint(joint), castsShadow: false))
        }
        for joint in [FigureJoint.browL, .browR] {
            let brow = MeshMath.box(size: [0.3 * r, 0.065 * r, 0.08 * r], bevel: 0.006)
            head.children.append(NodeSpec(name: "\(id).\(joint.rawValue)", position: rig.restPosition(joint),
                                          shape: brow.shape, material: browMaterial(spec), role: .joint(joint),
                                          castsShadow: false))
        }

        // Hands.
        var hands: [NodeSpec] = []
        for joint in [FigureJoint.handL, .handR] {
            let hand = MeshMath.sphere(radius: rig.handRadius, segments: 10, rings: 7)
                .transformed(by: MeshMath.transform(scale: [0.95, 1.1, 0.8]))
            hands.append(NodeSpec(name: "\(id).\(joint.rawValue)", position: rig.restPosition(joint),
                                  shape: hand.shape, material: spec.skin, role: .joint(joint)))
        }

        // Prop joint.
        var prop = NodeSpec(name: "\(id).prop", position: rig.restPosition(.prop), role: .joint(.prop))
        prop.children = propParts(spec).nodes(prefix: "\(id).prop")

        // Body joint: the coat, with the hem, accessories, head, hands and prop.
        let coat = MeshMath.lathe(profile: spec.profile, segments: 14)
        var body = NodeSpec(name: "\(id).body", shape: coat.shape, material: spec.coat, role: .joint(.body))
        body.children.append(contentsOf: bodyParts(spec).nodes(prefix: "\(id).dress"))
        body.children.append(head)
        body.children.append(contentsOf: hands)
        body.children.append(prop)

        let root = NodeSpec(name: "\(id).root", role: .joint(.root), children: [body])
        var rigNode = NodeSpec(name: "figure.\(id).rig", position: [0, -capsuleHeight / 2, 0], role: .figure(spec.suspect),
                               children: [root])
        rigNode.scale = SIMD3(repeating: s)
        return NodeSpec(name: "figure.\(id)", position: feet + [0, capsuleHeight / 2, 0],
                        rotation: MeshMath.rotation(yaw: yaw),
                        role: .interactable(.suspect(spec.suspect),
                                            collision: .cylinder(height: capsuleHeight, radius: capsuleRadius)),
                        castsShadow: true, children: [rigNode])
    }

    static func browMaterial(_ spec: FigureSpec) -> MaterialSpec {
        switch spec.hair {
        case .bun, .bald: P.trim
        case .curls: P.cut
        default: P.wood
        }
    }

    // MARK: Head space

    /// A cap of hair: a lathed shell from the crown down to `toDegrees` from the top.
    private static func cap(_ radius: Float, toDegrees: Float) -> Mesh {
        let steps = 7
        let prof = (0...steps).map { i -> SIMD2<Float> in
            let a = toDegrees * .pi / 180 * Float(i) / Float(steps)
            return [radius * sin(a), radius * cos(a)]
        }
        return MeshMath.lathe(profile: prof, segments: 16)
    }

    static func hair(_ spec: FigureSpec) -> Parts {
        let rig = spec.rig, r = rig.headRadius, c = rig.headCenter
        var p = Parts()
        switch spec.hair {
        case .bun:
            p.add(cap(1.07 * r, toDegrees: 100), P.paper, at: [0, c + 0.02 * r, -0.06 * r],
                  rotation: MeshMath.rotation(pitch: -38))
            p.add(MeshMath.sphere(radius: 0.42 * r, segments: 12, rings: 8, smooth: false), P.paper,
                  at: [0, c + 0.62 * r, -0.78 * r])
            p.add(MeshMath.torus(radius: 0.3 * r, tube: 0.06 * r, segments: 12, sides: 4), P.paper,
                  at: [0, c + 0.5 * r, -0.66 * r], rotation: MeshMath.rotation(pitch: -50))
        case .flatCap:
            p.add(MeshMath.lathe(profile: [[0, 1.0 * r], [0.85 * r, 0.9 * r], [1.08 * r, 0.55 * r], [1.09 * r, 0.3 * r],
                                           [1.0 * r, 0.3 * r], [0, 0.3 * r]], segments: 16),
                  P.trim, at: [0, c, -0.02 * r], rotation: MeshMath.rotation(pitch: 8))
            p.add(MeshMath.extrude(outline: peak(r), depth: 0.035, chamfer: 0.008), P.trim, at: [0, c + 0.36 * r, 0.9 * r],
                  rotation: MeshMath.rotation(pitch: 78))
            p.add(MeshMath.sphere(radius: 0.12 * r, segments: 8, rings: 5, smooth: false), P.trim, at: [0, c + 1.08 * r, 0])
        case .slick:
            p.add(cap(1.05 * r, toDegrees: 98), P.wood, at: [0, c + 0.03 * r, -0.04 * r],
                  rotation: MeshMath.rotation(pitch: -26, roll: 6))
            p.add(MeshMath.box(size: [0.9 * r, 0.22 * r, 0.5 * r], bevel: 0.02), P.wood,
                  at: [0.15 * r, c + 0.88 * r, 0.32 * r], rotation: MeshMath.rotation(pitch: 22, roll: -10))
        case .bob:
            // A rounded helmet to the jaw with a straight fringe and side curtains.
            p.add(cap(1.08 * r, toDegrees: 104), P.wood, at: [0, c + 0.04 * r, -0.05 * r],
                  rotation: MeshMath.rotation(pitch: -30))
            p.add(MeshMath.box(size: [1.25 * r, 0.24 * r, 0.32 * r], bevel: 0.015), P.wood,
                  at: [0, c + 0.66 * r, 0.72 * r], rotation: MeshMath.rotation(pitch: 32))
            for sx: Float in [-1, 1] {
                p.add(MeshMath.box(size: [0.2 * r, 0.95 * r, 0.9 * r], bevel: 0.015), P.wood,
                      at: [sx * 0.97 * r, c - 0.02 * r, -0.1 * r], rotation: MeshMath.rotation(roll: sx * -6))
            }
        case .curls:
            // A low cap ringed by faceted curls.
            p.add(cap(1.04 * r, toDegrees: 96), P.cut, at: [0, c + 0.03 * r, -0.04 * r],
                  rotation: MeshMath.rotation(pitch: -30))
            for k in 0..<9 {
                let a = Float.pi * (0.25 + 1.5 * Float(k) / 8)          // around the back, front left open
                let y = c + (k % 2 == 0 ? 0.62 : 0.3) * r
                let ring = 0.95 * r * sqrt(max(0, 1 - pow((y - c) / (1.05 * r), 2)))
                p.add(MeshMath.sphere(radius: 0.26 * r, segments: 6, rings: 4, smooth: false), P.cut,
                      at: [ring * sin(a), y, ring * cos(a) - 0.05 * r])
            }
            p.add(MeshMath.sphere(radius: 0.3 * r, segments: 6, rings: 4, smooth: false), P.cut, at: [0, c + 1.02 * r, 0])
        case .bald:
            // A grey fringe around the back and sides; the crown is bare.
            let fringe = (0...6).map { i -> SIMD2<Float> in
                let a = 2 * Float.pi * Float(i) / 6
                return [0.98 * r + 0.1 * r * cos(a), 0.16 * r * sin(a)]
            }
            p.add(MeshMath.lathe(profile: fringe, segments: 10, sweep: 1.15 * .pi, startAngle: 0.425 * .pi, capEnds: true),
                  P.paper, at: [0, c - 0.05 * r, -0.04 * r], rotation: MeshMath.rotation(pitch: -12))
        case .peakedCap:
            // A uniform cap: band, flat crown, black peak and a paper badge.
            p.add(MeshMath.lathe(profile: [[0, 0.98 * r], [1.14 * r, 0.92 * r], [1.16 * r, 0.82 * r], [1.0 * r, 0.62 * r],
                                           [1.0 * r, 0.3 * r], [0, 0.3 * r]], segments: 16),
                  P.trim, at: [0, c, -0.02 * r], rotation: MeshMath.rotation(pitch: 4))
            p.add(MeshMath.extrude(outline: peak(r), depth: 0.03, chamfer: 0.006), P.wood, at: [0, c + 0.33 * r, 0.92 * r],
                  rotation: MeshMath.rotation(pitch: 72))
            p.box([0.26 * r, 0.2 * r, 0.04 * r], P.paper, at: [0, c + 0.58 * r, 1.02 * r], bevel: 0.004,
                  rotation: MeshMath.rotation(pitch: -10))
        case .headscarf:
            // A scarf over the hair, knotted under the chin.
            p.add(cap(1.1 * r, toDegrees: 108), P.velvet, at: [0, c + 0.02 * r, -0.08 * r],
                  rotation: MeshMath.rotation(pitch: -36))
            p.add(MeshMath.sphere(radius: 0.2 * r, segments: 6, rings: 4, smooth: false), P.velvet,
                  at: [0, c - 0.92 * r, 0.52 * r])
            for sx: Float in [-1, 1] {
                p.box([0.16 * r, 0.42 * r, 0.06 * r], P.velvet, at: [sx * 0.16 * r, c - 1.18 * r, 0.5 * r], bevel: 0.006,
                      rotation: MeshMath.rotation(roll: sx * 18))
            }
        }
        return p
    }

    /// The half-ellipse of a cap's peak, in the cap's head space.
    private static func peak(_ r: Float) -> [SIMD2<Float>] {
        (0...8).map { i -> SIMD2<Float> in
            let a = Float.pi * Float(i) / 8
            return [0.95 * r * cos(a), 0.55 * r * sin(a)]
        }
    }

    static func glasses(_ rig: FigureRig) -> Parts {
        let r = rig.headRadius
        var p = Parts()
        for sx: Float in [-1, 1] {
            let eye = rig.restPosition(sx > 0 ? .eyeL : .eyeR)
            p.add(MeshMath.torus(radius: 0.2 * r, tube: 0.03 * r, segments: 14, sides: 4), P.wood,
                  at: eye + [0, 0, 0.1 * r], rotation: MeshMath.rotation(pitch: 90))
            p.rod(from: eye + [sx * 0.2 * r, 0.02 * r, 0.08 * r], to: [sx * 0.97 * r, eye.y + 0.04 * r, 0.1 * r],
                  radius: 0.022 * r, P.wood, segments: 5)
        }
        p.box([0.3 * r, 0.05 * r, 0.05 * r], P.wood, at: [0, rig.restPosition(.eyeL).y + 0.04 * r, 1.02 * r], bevel: 0.003)
        return p
    }

    // MARK: Body space

    /// A strip of cloth that follows the coat from `y0` to `y1`, `offset` proud of it, over `sweep` degrees
    /// centred on `centreDegrees` (0 is the front).
    private static func drape(_ spec: FigureSpec, from y0: Float, to y1: Float, sweep: Float,
                              centreDegrees: Float = 0, offset: Float = 0.012, steps: Int = 6) -> Mesh {
        let profile = (0...steps).map { i -> SIMD2<Float> in
            let y = y0 + (y1 - y0) * Float(i) / Float(steps)
            return [spec.radius(at: y) + offset, y]
        }
        let segments = max(3, Int((sweep / 360 * 14).rounded(.up)))
        let a = sweep * .pi / 180
        return MeshMath.lathe(profile: profile, segments: segments, sweep: a,
                              startAngle: centreDegrees * .pi / 180 - a / 2)
    }

    /// A button proud of the coat at height `y`, `x` off the centre line.
    private static func button(_ spec: FigureSpec, x: Float, y: Float, radius: Float = 0.022) -> (Mesh, SIMD3<Float>) {
        let rad = spec.radius(at: y)
        let z = sqrt(max(rad * rad - x * x, 0)) + 0.005
        return (MeshMath.sphere(radius: radius, segments: 8, rings: 5, smooth: false), [x, y, z])
    }

    static func bodyParts(_ spec: FigureSpec) -> Parts {
        let rig = spec.rig
        var p = Parts()
        // Hem: a dark walnut base ring, so the figure sits on the floor like a game piece.
        let rb = spec.profile[1].x + 0.012
        p.add(MeshMath.lathe(profile: [[0, 0], [rb, 0], [rb, 0.045], [rb - 0.02, 0.06], [0, 0.06]], segments: 14), P.wood)
        switch spec.accessory {
        case .collarAndGlasses:
            let y = rig.neck - 0.08
            p.add(MeshMath.lathe(profile: [[0.1, y - 0.04], [0.16, y - 0.02], [0.15, y + 0.09], [0.12, y + 0.09],
                                           [0.1, y - 0.04]], segments: 14), P.paper)
            for k in 0..<3 {
                let by: Float = rig.neck - 0.31 - Float(k) * 0.22
                p.add(MeshMath.sphere(radius: 0.022, segments: 8, rings: 5, smooth: false), P.paper,
                      at: [0, by, spec.radius(at: by) + 0.005])
            }
        case .beltAndKeys:
            let y: Float = 0.5
            let br = spec.radius(at: y) + 0.008
            p.add(MeshMath.lathe(profile: [[br - 0.02, y - 0.045], [br, y - 0.045], [br, y + 0.045], [br - 0.02, y + 0.045],
                                           [br - 0.02, y - 0.045]], segments: 14), P.wood)
            p.box([0.09, 0.08, 0.03], P.trim, at: [0, y, br + 0.01], bevel: 0.01)
            // Key ring at the left hip.
            let hip = SIMD3<Float>(br * 0.72, y - 0.06, br * 0.68)
            p.add(MeshMath.torus(radius: 0.045, tube: 0.009, segments: 10, sides: 4), P.trim, at: hip,
                  rotation: MeshMath.rotation(yaw: 45, pitch: 90))
            for k in 0..<3 {
                p.box([0.018, 0.075, 0.008], P.trim, at: hip + [Float(k - 1) * 0.022, -0.07, 0.01], bevel: 0.003,
                      rotation: MeshMath.rotation(yaw: 45, roll: Float(k - 1) * 14))
            }
            // Chest pocket.
            p.box([0.12, 0.1, 0.02], P.wood, at: [-0.12, 0.8, spec.radius(at: 0.8) - 0.01], bevel: 0.008,
                  rotation: MeshMath.rotation(yaw: -22))
        case .shirtAndBowTie:
            let top = rig.neck + 0.02, bottom: Float = 0.82
            let zTop = spec.radius(at: top - 0.06) - 0.02, zBottom = spec.radius(at: bottom) - 0.012
            let shirt = MeshMath.extrude(outline: [[-0.11, 0], [0.11, 0], [0, -(top - bottom)]], depth: 0.04, chamfer: 0.008)
            let lean = atan2(zTop - zBottom, top - bottom) * 180 / .pi
            p.add(shirt, P.paper, at: [0, top, zTop], rotation: MeshMath.rotation(pitch: lean))
            let bow = MeshMath.extrude(outline: [[-0.09, -0.04], [-0.02, -0.01], [0.02, -0.01], [0.09, -0.04],
                                                 [0.09, 0.04], [0.02, 0.01], [-0.02, 0.01], [-0.09, 0.04]],
                                       depth: 0.035, chamfer: 0.008)
            p.add(bow, P.wood, at: [0, rig.neck - 0.04, spec.radius(at: rig.neck - 0.04) + 0.035])
            p.add(MeshMath.sphere(radius: 0.022, segments: 8, rings: 5, smooth: false), P.wood,
                  at: [0, rig.neck - 0.04, spec.radius(at: rig.neck - 0.04) + 0.05])
            // Camera on its strap at the left hip.
            let cam = SIMD3<Float>(spec.radius(at: 0.62) * 0.8, 0.6, spec.radius(at: 0.62) * 0.65)
            p.box([0.16, 0.1, 0.07], P.wood, at: cam, bevel: 0.015, rotation: MeshMath.rotation(yaw: 40))
            p.add(MeshMath.cylinder(height: 0.06, radius: 0.034, segments: 10, bevel: 0.008), P.trim,
                  at: cam + MeshMath.rotation(yaw: 40).act([0, 0, 0.055]),
                  rotation: MeshMath.rotation(yaw: 40, pitch: 90))
            p.rod(from: cam + [-0.06, 0.05, -0.02], to: [-0.16, rig.neck - 0.08, 0.08], radius: 0.01, P.wood, segments: 5)
        case .apron:
            // A paper bib apron, chest to knee, tied at the waist.
            let waist = rig.neck * 0.5
            p.add(drape(spec, from: 0.28, to: waist, sweep: 110), P.paper)
            p.add(drape(spec, from: waist, to: rig.neck - 0.2, sweep: 56), P.paper)
            let wr = spec.radius(at: waist) + 0.016
            p.add(MeshMath.lathe(profile: [[wr - 0.012, waist - 0.02], [wr, waist - 0.02], [wr, waist + 0.02],
                                           [wr - 0.012, waist + 0.02], [wr - 0.012, waist - 0.02]], segments: 14), P.paper)
            p.rod(from: [-0.08, rig.neck - 0.2, spec.radius(at: rig.neck - 0.2) + 0.01],
                  to: [-0.05, rig.neck + 0.02, 0.09], radius: 0.01, P.paper, segments: 5)
            p.rod(from: [0.08, rig.neck - 0.2, spec.radius(at: rig.neck - 0.2) + 0.01],
                  to: [0.05, rig.neck + 0.02, 0.09], radius: 0.01, P.paper, segments: 5)
        case .scarf:
            // A thick velvet wrap at the neck with one tail down the front.
            let y = rig.neck - 0.05
            let nr = max(spec.radius(at: y), 0.08) + 0.03
            p.add(MeshMath.torus(radius: nr, tube: 0.045, segments: 14, sides: 6), P.velvet, at: [0, y, 0])
            p.add(drape(spec, from: y - 0.46, to: y - 0.04, sweep: 26, centreDegrees: 16, offset: 0.02, steps: 4), P.velvet)
        case .waistcoat:
            // A walnut waistcoat front with paper buttons and a paper shirt at the neck.
            let lo = rig.neck * 0.48, hi = rig.neck - 0.1
            p.add(drape(spec, from: lo, to: hi, sweep: 120), P.wood)
            p.add(drape(spec, from: hi, to: rig.neck + 0.01, sweep: 40, offset: 0.008, steps: 2), P.paper)
            for k in 0..<4 {
                let (m, at) = button(spec, x: 0, y: hi - 0.06 - Float(k) * (hi - lo - 0.1) / 3, radius: 0.018)
                p.add(m, P.paper, at: at + [0, 0, 0.012])
            }
        case .uniformButtons:
            // Two rows of paper buttons, a trim collar band and shoulder boards.
            let y = rig.neck - 0.06
            let cr = max(spec.radius(at: y), 0.1)
            p.add(MeshMath.lathe(profile: [[cr - 0.02, y - 0.04], [cr + 0.02, y - 0.03], [cr + 0.02, y + 0.06],
                                           [cr - 0.01, y + 0.06], [cr - 0.02, y - 0.04]], segments: 14), P.trim)
            for k in 0..<4 {
                for x: Float in [-0.065, 0.065] {
                    let (m, at) = button(spec, x: x, y: rig.neck - 0.24 - Float(k) * 0.15, radius: 0.02)
                    p.add(m, P.paper, at: at)
                }
            }
            let sy = rig.neck - 0.1
            let sr = spec.radius(at: sy)
            for sx: Float in [-1, 1] {
                p.box([0.16, 0.035, 0.11], P.trim, at: [sx * sr * 0.78, sy + 0.035, 0], bevel: 0.01,
                      rotation: MeshMath.rotation(roll: sx * -14))
            }
        case .shawl:
            // A velvet shawl over the shoulders, open at the front, longer at the back.
            p.add(drape(spec, from: rig.neck - 0.42, to: rig.neck - 0.01, sweep: 290, centreDegrees: 180, offset: 0.022),
                  P.velvet)
            p.add(drape(spec, from: rig.neck - 0.62, to: rig.neck - 0.42, sweep: 120, centreDegrees: 180, offset: 0.022,
                        steps: 3), P.velvet)
        }
        return p
    }

    /// Prop parts in prop-joint space.
    static func propParts(_ spec: FigureSpec) -> Parts {
        var p = Parts()
        switch spec.prop {
        case .rolledChart:
            let rot = MeshMath.rotation(yaw: -12, pitch: 72)
            p.add(MeshMath.cylinder(height: 0.62, radius: 0.055, segments: 10, bevel: 0.012), P.paper, rotation: rot)
            for t: Float in [-0.14, 0.14] {
                p.add(MeshMath.torus(radius: 0.058, tube: 0.012, segments: 10, sides: 4), P.velvet,
                      at: rot.act([0, t, 0]), rotation: rot)
            }
        case .torch:
            let rot = MeshMath.rotation(pitch: 70)
            p.add(MeshMath.cylinder(height: 0.24, radius: 0.03, segments: 10, bevel: 0.008), P.wood, rotation: rot)
            p.add(MeshMath.lathe(profile: [[0, 0], [0.032, 0], [0.05, 0.07], [0.05, 0.09], [0, 0.09]], segments: 10),
                  P.trim, at: rot.act([0, 0.1, 0]), rotation: rot)
            p.add(MeshMath.cylinder(height: 0.012, radius: 0.042, segments: 10), P.glow, at: rot.act([0, 0.195, 0]),
                  rotation: rot)
        case .flute:
            p.append(PropBuilder.flute(scale: 1.1), at: [0, -0.06, 0])
        case .tray:
            // A round tray held flat at shoulder height, a napkin and a flute on it.
            p.add(MeshMath.cylinder(height: 0.022, radius: 0.17, segments: 14, bevel: 0.006), P.trim, at: [0, 0.02, 0.05])
            p.box([0.12, 0.008, 0.12], P.paper, at: [0.05, 0.035, 0.07], rotation: MeshMath.rotation(yaw: 20))
            p.append(PropBuilder.flute(scale: 0.8), at: [-0.06, 0.031, 0.03])
        case .clipboard:
            // Pressed flat against the side under the arm.
            let rot = MeshMath.rotation(yaw: 90, pitch: 8)
            p.box([0.25, 0.33, 0.016], P.wood, at: .zero, bevel: 0, rotation: rot)
            p.box([0.21, 0.26, 0.006], P.paper, at: rot.act([0, -0.02, 0.012]), bevel: 0, rotation: rot)
            p.box([0.08, 0.035, 0.03], P.trim, at: rot.act([0, 0.16, 0.01]), bevel: 0.006, rotation: rot)
        case .wateringCan:
            // Hangs from the hand by its top handle.
            p.add(MeshMath.lathe(profile: [[0, 0], [0.085, 0], [0.095, 0.15], [0.07, 0.19], [0, 0.19]], segments: 12),
                  P.trim, at: [0, -0.27, 0.0])
            p.add(MeshMath.torus(radius: 0.055, tube: 0.011, segments: 10, sides: 4), P.trim, at: [0, -0.07, 0],
                  rotation: MeshMath.rotation(yaw: 90, pitch: 90))
            p.rod(from: [0, -0.17, 0.07], to: [0, -0.05, 0.25], radius: 0.014, P.trim, segments: 6)
            p.add(MeshMath.cylinder(height: 0.03, radius: 0.03, segments: 8), P.paper, at: [0, -0.04, 0.265],
                  rotation: MeshMath.rotation(pitch: 55))
        case .gavel:
            // Held upright, the head across the top.
            p.rod(from: [0, -0.06, 0], to: [0, 0.2, 0.05], radius: 0.014, P.wood, segments: 6)
            p.add(MeshMath.cylinder(height: 0.16, radius: 0.04, segments: 10, bevel: 0.008), P.wood, at: [0, 0.22, 0.054],
                  rotation: MeshMath.rotation(roll: 90))
            for sx: Float in [-1, 1] {
                p.add(MeshMath.cylinder(height: 0.012, radius: 0.042, segments: 10), P.paper, at: [sx * 0.07, 0.22, 0.054],
                      rotation: MeshMath.rotation(roll: 90))
            }
        case .brush:
            // A conservator's brush held up: handle, ferrule, bristles.
            let rot = MeshMath.rotation(pitch: 25)
            p.add(MeshMath.cylinder(height: 0.2, radius: 0.012, segments: 6), P.wood, at: rot.act([0, 0.04, 0]), rotation: rot)
            p.add(MeshMath.cylinder(height: 0.035, radius: 0.017, segments: 8), P.trim, at: rot.act([0, 0.155, 0]),
                  rotation: rot)
            p.box([0.05, 0.07, 0.026], P.paper, at: rot.act([0, 0.205, 0]), bevel: 0.006, rotation: rot)
        case .lantern:
            // Hangs below the hand: bail, cap, glass with a glowing core, base.
            p.add(MeshMath.lathe(profile: (0...6).map { i -> SIMD2<Float> in
                let a = 2 * Float.pi * Float(i) / 6
                return [0.045 + 0.008 * cos(a), 0.008 * sin(a)]
            }, segments: 10, sweep: .pi, startAngle: -.pi / 2, capEnds: true), P.trim, at: [0, -0.02, 0],
                  rotation: MeshMath.rotation(roll: 90))
            p.add(MeshMath.lathe(profile: [[0, 0.05], [0.075, 0], [0.075, -0.012], [0, -0.012]], segments: 8), P.trim,
                  at: [0, -0.07, 0])
            p.box([0.1, 0.13, 0.1], P.glass, at: [0, -0.15, 0], bevel: 0.006)
            p.add(MeshMath.sphere(radius: 0.03, segments: 6, rings: 4, smooth: false), P.glow, at: [0, -0.15, 0])
            p.box([0.13, 0.025, 0.13], P.trim, at: [0, -0.225, 0], bevel: 0.006)
        case .none:
            break
        }
        return p
    }
}
