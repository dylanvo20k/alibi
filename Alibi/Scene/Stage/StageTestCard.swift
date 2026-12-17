// Scene/Stage/StageTestCard.swift
import Foundation
import simd

/// A small hand-made blueprint (about 50 nodes) for stage tests and for development before the art kit lands:
/// a floor and back wall, two rooms, two figures with every joint, one evidence prop, the lens and its box,
/// the dome slit, and one light of each role.
enum StageTestCard {
    static let vance = SuspectID(rawValue: "vance")
    static let park = SuspectID(rawValue: "park")
    static let tillLog = EvidenceID(rawValue: "till-log")
    static let west = RoomID("west")
    static let east = RoomID("east")
    static let lensBox = "lensBox"

    static let floorTop: Float = 0.2

    static func blueprint() -> SceneBlueprint {
        let matte = { (c: PaletteColor) in MaterialSpec(color: c, finish: .matte) }
        var root = NodeSpec(name: "testcard")
        var diorama = NodeSpec(name: "diorama", role: .dioramaRoot)

        diorama.children.append(NodeSpec(name: "plinth", position: [0, -0.15, 0],
                                         shape: .box(size: [6.6, 0.3, 5.4], cornerRadius: 0),
                                         material: matte(.walnut)))
        diorama.children.append(NodeSpec(name: "floor", position: [0, 0.1, 0],
                                         shape: .box(size: [6.2, 0.2, 5], cornerRadius: 0),
                                         material: matte(.slateDeep)))
        diorama.children.append(NodeSpec(name: "backWall", position: [0, 1.7, -2.42],
                                         shape: .box(size: [6.2, 3, 0.15], cornerRadius: 0),
                                         material: matte(.slate)))
        diorama.children.append(NodeSpec(name: "divider", position: [0, 1.7, -0.9],
                                         shape: .box(size: [0.15, 3, 3.0], cornerRadius: 0),
                                         material: matte(.slate)))
        for (room, x) in [(west, Float(-1.55)), (east, 1.55)] {
            diorama.children.append(NodeSpec(name: "room.\(room.rawValue)", position: [x, 1.7, 0],
                                             role: .interactable(.room(room), collision: .box(size: [3.0, 3.0, 5.0], cornerRadius: 0)),
                                             castsShadow: false))
            diorama.children.append(NodeSpec(name: "lamp.\(room.rawValue)", position: [x, 2.8, 0.2],
                                             light: LightSpec(kind: .point(radius: 3.5), role: .roomLamp(room),
                                                              color: .lampWarm, intensity: 60000, castsShadow: false),
                                             children: [NodeSpec(name: "globe.\(room.rawValue)",
                                                                 shape: ball(0.09),
                                                                 material: MaterialSpec(color: .lampWarm, finish: .emissive),
                                                                 role: .lampGlow(room), castsShadow: false)]))
        }
        diorama.children.append(figure(vance, at: [-2.0, floorTop, 0.3], coat: .coat1, height: 1.75))
        diorama.children.append(figure(park, at: [1.4, floorTop, 0.6], coat: .coat2, height: 1.5))

        // Evidence: a till log on a pedestal.
        diorama.children.append(NodeSpec(name: "pedestal", position: [-0.8, floorTop + 0.45, 0.9],
                                         shape: .box(size: [0.5, 0.9, 0.5], cornerRadius: 0),
                                         material: matte(.walnut)))
        diorama.children.append(NodeSpec(
            name: "evidence.till-log", position: [-0.8, floorTop + 0.9, 0.9],
            role: .interactable(.evidence(tillLog), collision: .box(size: [0.45, 0.3, 0.45], cornerRadius: 0)),
            children: [NodeSpec(name: "till-log.prop", role: .evidenceProp(tillLog), children: [
                NodeSpec(name: "till-log.book", position: [0, 0.03, 0],
                         shape: .box(size: [0.26, 0.05, 0.2], cornerRadius: 0),
                         material: MaterialSpec(color: .brass, finish: .metal)),
                NodeSpec(name: "till-log.page", position: [0, 0.062, 0],
                         shape: .box(size: [0.22, 0.012, 0.17], cornerRadius: 0), material: matte(.paper)),
            ])]))

        // Display case, lens box and lid, lens.
        diorama.children.append(NodeSpec(name: "displayCase", position: [-1.0, floorTop + 0.5, -1.6],
                                         shape: .box(size: [0.6, 1.0, 0.6], cornerRadius: 0),
                                         material: MaterialSpec(color: .velvet, finish: .velvet)))
        diorama.children.append(NodeSpec(name: "displayGlass", position: [-1.0, floorTop + 1.25, -1.6],
                                         shape: .box(size: [0.56, 0.5, 0.56], cornerRadius: 0),
                                         material: MaterialSpec(color: .paper, finish: .glass), castsShadow: false))
        diorama.children.append(NodeSpec(name: "lensBox", position: [2.2, floorTop + 0.15, -1.5],
                                         shape: .box(size: [0.6, 0.3, 0.4], cornerRadius: 0), material: matte(.walnut)))
        diorama.children.append(NodeSpec(name: "hidingLid", position: [2.2, floorTop + 0.32, -1.5],
                                         shape: .box(size: [0.62, 0.04, 0.42], cornerRadius: 0),
                                         material: matte(.walnut), role: .opening(lensBox)))
        diorama.children.append(NodeSpec(name: "lens", position: [2.2, floorTop + 0.2, -1.5],
                                         shape: .lathe(profile: [[0, -0.03], [0.09, -0.01], [0.1, 0.0], [0.09, 0.01], [0, 0.03]],
                                                       segments: 16, sweepRadians: 2 * .pi, smooth: false),
                                         material: MaterialSpec(color: .brass, finish: .metal), role: .prize))
        diorama.children.append(NodeSpec(name: "skyGlow", position: [0, 3.35, -2.3],
                                         shape: .box(size: [0.5, 0.1, 0.1], cornerRadius: 0),
                                         material: MaterialSpec(color: .moon, finish: .emissive), role: .skyGlow))
        diorama.children.append(NodeSpec(name: "title", position: [0, -0.15, 2.71],
                                         shape: .text("TEST CARD", height: 0.14, depth: 0.02),
                                         material: MaterialSpec(color: .brass, finish: .metal)))

        root.children.append(diorama)
        // Light rig outside the turning diorama.
        root.children.append(NodeSpec(name: "moon", position: [6, 9, 8],
                                      rotation: simd_quatf(from: [0, 0, -1], to: simd_normalize(SIMD3<Float>(-6, -9, -8))),
                                      light: LightSpec(kind: .directional, role: .moon, color: .moon, intensity: 1800,
                                                       castsShadow: true)))
        root.children.append(NodeSpec(name: "hero", position: [-1.0, 3.3, -0.6],
                                      rotation: simd_quatf(from: [0, 0, -1], to: simd_normalize(SIMD3<Float>(0, -2.6, -1.0))),
                                      light: LightSpec(kind: .spot(innerDegrees: 14, outerDegrees: 24, radius: 6),
                                                       role: .hero, color: .paper, intensity: 400000, castsShadow: true)))
        root.children.append(NodeSpec(name: "selection", position: [0, 3.5, 2],
                                      light: LightSpec(kind: .spot(innerDegrees: 14, outerDegrees: 26, radius: 8),
                                                       role: .selection, color: .lampWarm, intensity: 300000, castsShadow: false)))
        root.children.append(NodeSpec(name: "rim", position: [0, 2, -1],
                                      light: LightSpec(kind: .point(radius: 2.5), role: .rim, color: .lampWarm,
                                                       intensity: 40000, castsShadow: false)))
        return SceneBlueprint(root: root, layout: layout())
    }

    static func figure(_ id: SuspectID, at position: SIMD3<Float>, coat: PaletteColor, height h: Float) -> NodeSpec {
        let matte = { (c: PaletteColor) in MaterialSpec(color: c, finish: .matte) }
        let headR = h / 7
        let bodyH = h - 2 * headR
        let eye = { (name: String, joint: FigureJoint, x: Float) in
            NodeSpec(name: name, position: [x, headR * 0.15, headR * 0.88], shape: ball(headR * 0.14),
                     material: matte(.night), role: .joint(joint))
        }
        let brow = { (name: String, joint: FigureJoint, x: Float) in
            NodeSpec(name: name, position: [x, headR * 0.45, headR * 0.86],
                     shape: .box(size: [headR * 0.42, headR * 0.09, headR * 0.08], cornerRadius: 0),
                     material: matte(.night), role: .joint(joint))
        }
        let hand = { (name: String, joint: FigureJoint, x: Float) in
            NodeSpec(name: name, position: [x, bodyH * 0.45, 0.12], shape: ball(h * 0.045),
                     material: matte(.skinMid), role: .joint(joint))
        }
        let body = NodeSpec(name: "\(id.rawValue).body", role: .joint(.body), children: [
            NodeSpec(name: "\(id.rawValue).coat",
                     shape: .lathe(profile: [[0.0, 0], [h * 0.2, 0], [h * 0.17, bodyH * 0.55], [h * 0.12, bodyH],
                                             [0.0, bodyH]],
                                   segments: 14, sweepRadians: 2 * .pi, smooth: false),
                     material: matte(coat)),
        ])
        let head = NodeSpec(name: "\(id.rawValue).head", position: [0, bodyH + headR * 0.9, 0], role: .joint(.head),
                            children: [
                                NodeSpec(name: "\(id.rawValue).skull", shape: ball(headR), material: matte(.skinLight)),
                                eye("\(id.rawValue).eyeL", .eyeL, -headR * 0.35),
                                eye("\(id.rawValue).eyeR", .eyeR, headR * 0.35),
                                brow("\(id.rawValue).browL", .browL, -headR * 0.38),
                                brow("\(id.rawValue).browR", .browR, headR * 0.38),
                            ])
        let rootJoint = NodeSpec(name: "\(id.rawValue).root", role: .joint(.root), children: [
            body, head,
            hand("\(id.rawValue).handL", .handL, -h * 0.24),
            hand("\(id.rawValue).handR", .handR, h * 0.24),
            NodeSpec(name: "\(id.rawValue).prop", position: [h * 0.26, bodyH * 0.4, 0.15],
                     shape: .cylinder(height: 0.2, radius: 0.025), material: matte(.paper), role: .joint(.prop)),
        ])
        return NodeSpec(name: "figure.\(id.rawValue)", position: position, children: [
            NodeSpec(name: "\(id.rawValue).visual", role: .figure(id), children: [rootJoint]),
            NodeSpec(name: "\(id.rawValue).hit", position: [0, h / 2, 0],
                     role: .interactable(.suspect(id), collision: .cylinder(height: h, radius: 0.36)),
                     castsShadow: false),
        ])
    }

    /// A faceted lathed sphere (a system sphere costs about 8,000 triangles).
    static func ball(_ r: Float) -> ShapeSpec {
        let rings = 6
        let profile = (0...rings).map { i -> SIMD2<Float> in
            let a = -Float.pi / 2 + Float.pi * Float(i) / Float(rings)
            return [r * cos(a), r * sin(a)]
        }
        return .lathe(profile: profile, segments: 10, sweepRadians: 2 * .pi, smooth: false)
    }

    static func layout() -> SceneLayout {
        typealias Box = SceneLayout.Box
        return SceneLayout(
            bounds: Box(center: [0, 1.6, 0], size: [6.6, 3.5, 5.4]),
            rooms: [west: Box(center: [-1.55, 1.7, 0], size: [3.0, 3.0, 5.0]),
                    east: Box(center: [1.55, 1.7, 0], size: [3.0, 3.0, 5.0])],
            suspects: [vance: Box(center: [-2.0, floorTop + 0.875, 0.3], size: [0.72, 1.75, 0.72]),
                       park: Box(center: [1.4, floorTop + 0.75, 0.6], size: [0.72, 1.5, 0.72])],
            suspectRoom: [vance: west, park: east],
            evidence: [tillLog: Box(center: [-0.8, floorTop + 0.95, 0.9], size: [0.3, 0.1, 0.25])],
            evidenceRoom: [tillLog: west],
            hidingPlace: Box(center: [2.2, floorTop + 0.17, -1.5], size: [0.62, 0.34, 0.42]),
            prizeHome: Box(center: [-1.0, floorTop + 0.75, -1.6], size: [0.6, 1.5, 0.6]),
            roomOrder: [west, east], roomTitles: [west: "West", east: "East"],
            containers: [lensBox: Box(center: [2.2, floorTop + 0.17, -1.5], size: [0.62, 0.34, 0.42])],
            containerRoom: [lensBox: east], hidingContainer: lensBox, prizeRoom: west, hidingRoom: east,
            briefingRoom: west)
    }
}
