// Scene/Kit/FigureBuilder.swift
// Peg-doll figures (PLAN-3D 3.4): lathed coat, big head, floating hands. Joints nest as
// root > body > { head > { brows, eyes }, hands, prop }, so a lean carries the head and the hands.
import Foundation
import simd

struct FigureSpec: Hashable, Sendable {
    enum Hair: Hashable, Sendable { case silverBun, flatCap, slick }
    enum Accessory: Hashable, Sendable { case collarAndGlasses, beltAndKeys, shirtAndBowTie }
    enum Prop: Hashable, Sendable { case starChart, torch, flute }

    var suspect: SuspectID
    var rig: FigureRig
    /// Coat outline as (radius, height) in body space, counter-clockwise from the axis at the feet.
    var profile: [SIMD2<Float>]
    var coat: MaterialSpec
    var skin: MaterialSpec
    var hair: Hair
    var accessory: Accessory
    var prop: Prop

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

    static func vance() -> FigureSpec {
        FigureSpec(suspect: SuspectID(rawValue: "vance"), rig: .rig(for: SuspectID(rawValue: "vance")),
                   profile: [[0, 0], [0.31, 0], [0.315, 0.05], [0.26, 0.32], [0.19, 0.76], [0.185, 0.95],
                             [0.205, 1.12], [0.17, 1.26], [0.09, 1.35], [0, 1.37]],
                   coat: Palette.vanceCoat, skin: Palette.skinLight, hair: .silverBun,
                   accessory: .collarAndGlasses, prop: .starChart)
    }

    static func park() -> FigureSpec {
        FigureSpec(suspect: SuspectID(rawValue: "park"), rig: .rig(for: SuspectID(rawValue: "park")),
                   profile: [[0, 0], [0.25, 0], [0.27, 0.06], [0.33, 0.33], [0.345, 0.55], [0.315, 0.78],
                             [0.24, 0.96], [0.12, 1.07], [0, 1.1]],
                   coat: Palette.parkCoat, skin: Palette.skinMid, hair: .flatCap,
                   accessory: .beltAndKeys, prop: .torch)
    }

    static func bell() -> FigureSpec {
        FigureSpec(suspect: SuspectID(rawValue: "bell"), rig: .rig(for: SuspectID(rawValue: "bell")),
                   profile: [[0, 0], [0.2, 0], [0.215, 0.05], [0.2, 0.42], [0.245, 0.8], [0.315, 1.04],
                             [0.3, 1.14], [0.2, 1.2], [0.08, 1.24], [0, 1.25]],
                   coat: Palette.bellCoat, skin: Palette.skinDeep, hair: .slick,
                   accessory: .shirtAndBowTie, prop: .flute)
    }

    static func spec(for suspect: SuspectID) -> FigureSpec? {
        switch suspect.rawValue {
        case "vance": vance()
        case "park": park()
        case "bell": bell()
        default: nil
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
        let id = spec.suspect.rawValue
        let capsuleHeight = rig.height + 0.12
        let capsuleRadius = rig.bodyRadius + collisionPadding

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
        let rigNode = NodeSpec(name: "figure.\(id).rig", position: [0, -capsuleHeight / 2, 0], role: .figure(spec.suspect),
                               children: [root])
        return NodeSpec(name: "figure.\(id)", position: feet + [0, capsuleHeight / 2, 0],
                        rotation: MeshMath.rotation(yaw: yaw),
                        role: .interactable(.suspect(spec.suspect),
                                            collision: .cylinder(height: capsuleHeight, radius: capsuleRadius)),
                        castsShadow: true, children: [rigNode])
    }

    static func browMaterial(_ spec: FigureSpec) -> MaterialSpec {
        spec.hair == .silverBun ? P.trim : P.wood
    }

    // MARK: Head space

    static func hair(_ spec: FigureSpec) -> Parts {
        let rig = spec.rig, r = rig.headRadius, c = rig.headCenter
        var p = Parts()
        func cap(_ radius: Float, toDegrees: Float) -> Mesh {
            let steps = 7
            let prof = (0...steps).map { i -> SIMD2<Float> in
                let a = toDegrees * .pi / 180 * Float(i) / Float(steps)
                return [radius * sin(a), radius * cos(a)]
            }
            return MeshMath.lathe(profile: prof, segments: 16)
        }
        switch spec.hair {
        case .silverBun:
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
            p.add(MeshMath.extrude(outline: (0...8).map { i -> SIMD2<Float> in
                let a = Float.pi * Float(i) / 8
                return [0.95 * r * cos(a), 0.55 * r * sin(a)]
            }, depth: 0.035, chamfer: 0.008), P.trim, at: [0, c + 0.36 * r, 0.9 * r],
                  rotation: MeshMath.rotation(pitch: 78))
            p.add(MeshMath.sphere(radius: 0.12 * r, segments: 8, rings: 5, smooth: false), P.trim, at: [0, c + 1.08 * r, 0])
        case .slick:
            p.add(cap(1.05 * r, toDegrees: 98), P.wood, at: [0, c + 0.03 * r, -0.04 * r],
                  rotation: MeshMath.rotation(pitch: -26, roll: 6))
            p.add(MeshMath.box(size: [0.9 * r, 0.22 * r, 0.5 * r], bevel: 0.02), P.wood,
                  at: [0.15 * r, c + 0.88 * r, 0.32 * r], rotation: MeshMath.rotation(pitch: 22, roll: -10))
        }
        return p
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
                let by: Float = 1.02 - Float(k) * 0.22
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
        }
        return p
    }

    /// Prop parts in prop-joint space.
    static func propParts(_ spec: FigureSpec) -> Parts {
        var p = Parts()
        switch spec.prop {
        case .starChart:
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
        }
        return p
    }
}
