// Scene/Kit/TrophyShelf.swift
// A walnut shelf on the plinth's front ledge, right of the title, with a pedestal per trophy and the brass
// trophies themselves, all drawn in code. The shelf and pedestals are always there; the stage shows a trophy
// only once it has been earned (each one is its own node, named `trophy.<key>`).
import Foundation
import simd

enum TrophyShelf {
    typealias P = Palette

    enum Style: String, CaseIterable, Sendable {
        case cup, tablet, obelisk, question, hourglass, star
    }

    struct Slot: Hashable, Sendable {
        var key: String
        var style: Style
    }

    static let nodePrefix = "trophy."
    static func nodeName(_ key: String) -> String { nodePrefix + key }

    // MARK: Placement (diorama space)

    /// The plinth's lower tier top, where the shelf sits.
    static let ledgeTop: Float = -0.6
    static let shelfThickness: Float = 0.04
    static let pedestalHeight: Float = 0.08
    static let firstX: Float = 2.85
    static let spacing: Float = 0.6
    static let depthZ: Float = 3.02
    static var trophyBaseY: Float { ledgeTop + shelfThickness + pedestalHeight }
    static let trophyHeight: Float = 0.44

    static func position(ofSlot index: Int) -> SIMD3<Float> {
        [firstX + Float(index) * spacing, trophyBaseY, depthZ]
    }

    /// The region a trophy-room close-up frames.
    static func bounds(slotCount: Int) -> SceneLayout.Box {
        let x0 = firstX - 0.35, x1 = firstX + Float(max(slotCount - 1, 0)) * spacing + 0.35
        let y0 = ledgeTop - 0.05, y1 = trophyBaseY + trophyHeight + 0.04
        return SceneLayout.Box(center: [(x0 + x1) / 2, (y0 + y1) / 2, depthZ], size: [x1 - x0, y1 - y0, 0.5])
    }

    // MARK: Nodes

    /// The shelf (static) plus one node per trophy. Append to the diorama root's children.
    static func nodes(slots: [Slot]) -> [NodeSpec] {
        var shelf = Parts()
        let x0 = firstX - 0.33, x1 = firstX + Float(max(slots.count - 1, 0)) * spacing + 0.33
        let top = ledgeTop + shelfThickness
        shelf.block(from: [x0, ledgeTop, 2.8], to: [x1, top, depthZ + 0.2], P.wood, bevel: 0.012)
        shelf.box([x1 - x0, 0.022, 0.022], P.brass, at: [(x0 + x1) / 2, top - 0.008, depthZ + 0.21], bevel: 0.004)
        for (i, _) in slots.enumerated() {
            let at = position(ofSlot: i)
            shelf.box([0.27, pedestalHeight, 0.27], P.wood, at: [at.x, top + pedestalHeight / 2, at.z], bevel: 0.015)
            // Brass name plate on the pedestal's face.
            shelf.box([0.15, 0.036, 0.008], P.brass, at: [at.x, top + pedestalHeight / 2, at.z + 0.138], bevel: 0)
        }
        var result = [shelf.group("trophyShelf")]
        for (i, slot) in slots.enumerated() {
            result.append(trophy(slot.style).group(nodeName(slot.key), position: position(ofSlot: i)))
        }
        return result
    }

    /// Adds the shelf to a built diorama. The layout is left as it was, so every existing shot is unchanged.
    static func installed(in blueprint: SceneBlueprint, slots: [Slot]) -> SceneBlueprint {
        var copy = blueprint
        guard install(into: &copy.root, slots: slots) else { return blueprint }
        return copy
    }

    private static func install(into node: inout NodeSpec, slots: [Slot]) -> Bool {
        if node.role == .dioramaRoot {
            node.children += nodes(slots: slots)
            return true
        }
        for i in node.children.indices where install(into: &node.children[i], slots: slots) { return true }
        return false
    }

    // MARK: Trophies (local space: base centre at the origin, about 0.44 m tall)

    static func trophy(_ style: Style) -> Parts {
        switch style {
        case .cup: cup()
        case .tablet: tablet()
        case .obelisk: obelisk()
        case .question: question()
        case .hourglass: hourglass()
        case .star: star()
        }
    }

    /// A stepped brass foot shared by most trophies.
    private static func foot(_ p: inout Parts, radius: Float = 0.1) {
        let profile: [SIMD2<Float>] = [[radius, 0], [radius, 0.02], [radius * 0.8, 0.035], [radius * 0.55, 0.05]]
        p.add(MeshMath.lathe(profile: profile, segments: 16), P.brass)
    }

    /// A short turned column from the foot to `height`.
    private static func column(_ p: inout Parts, height: Float, radius: Float = 0.028) {
        let profile: [SIMD2<Float>] = [[radius * 1.6, 0.05], [radius, 0.07], [radius, height - 0.02],
                                       [radius * 1.7, height - 0.005], [radius * 1.7, height]]
        p.add(MeshMath.lathe(profile: profile, segments: 12), P.brass)
    }

    static func cup() -> Parts {
        var p = Parts()
        foot(&p, radius: 0.1)
        let body: [SIMD2<Float>] = [[0.055, 0.05], [0.024, 0.08], [0.02, 0.16], [0.04, 0.19], [0.085, 0.23],
                                    [0.115, 0.3], [0.125, 0.38], [0.13, 0.4], [0.11, 0.4], [0.1, 0.33]]
        p.add(MeshMath.lathe(profile: body, segments: 18, smooth: true), P.brass)
        for sx: Float in [-1, 1] {
            p.add(MeshMath.torus(radius: 0.042, tube: 0.01, segments: 12, sides: 5), P.brass,
                  at: [sx * 0.125, 0.31, 0], rotation: MeshMath.rotation(pitch: 90))
        }
        // A walnut band around the stem.
        p.add(MeshMath.cylinder(height: 0.03, radius: 0.032, segments: 12), P.wood, at: [0, 0.12, 0])
        return p
    }

    /// A brass tablet cracked down the middle, the halves leaning apart: every lie broken.
    static func tablet() -> Parts {
        var p = Parts()
        foot(&p, radius: 0.11)
        p.add(MeshMath.cylinder(height: 0.03, radius: 0.075, segments: 12), P.wood, at: [0, 0.065, 0])
        let w: Float = 0.11, h: Float = 0.3, y0: Float = 0
        let crack: [SIMD2<Float>] = [[0.0, y0 + h], [-0.02, y0 + 0.23], [0.025, y0 + 0.16], [-0.015, y0 + 0.08], [0.0, y0]]
        var left: [SIMD2<Float>] = [[-w, y0], [-w, y0 + h - 0.05], [-w + 0.05, y0 + h]]
        left += crack
        var right: [SIMD2<Float>] = crack.reversed()
        right += [[w - 0.05, y0 + h], [w, y0 + h - 0.05], [w, y0]]
        // Outlines go counter-clockwise; extrude fixes winding either way.
        p.add(MeshMath.extrude(outline: left, depth: 0.045, chamfer: 0.008), P.brass,
              at: [-0.012, 0.08, 0], rotation: MeshMath.rotation(roll: 5))
        p.add(MeshMath.extrude(outline: right, depth: 0.045, chamfer: 0.008), P.brass,
              at: [0.012, 0.08, 0], rotation: MeshMath.rotation(roll: -5))
        return p
    }

    /// A slender four-sided obelisk with a lamp-glass sphere: seen clearly, unaided.
    static func obelisk() -> Parts {
        var p = Parts()
        foot(&p, radius: 0.1)
        let shaft: [SIMD2<Float>] = [[0.07, 0.05], [0.07, 0.075], [0.05, 0.08], [0.032, 0.32], [0.0, 0.36]]
        p.add(MeshMath.lathe(profile: shaft, segments: 4, startAngle: .pi / 4), P.brass)
        p.add(MeshMath.sphere(radius: 0.045, segments: 12, rings: 8), P.glass, at: [0, 0.395, 0])
        p.add(MeshMath.torus(radius: 0.045, tube: 0.008, segments: 12, sides: 4), P.brass, at: [0, 0.395, 0])
        return p
    }

    /// A turned column topped by a brass question mark: few questions asked.
    static func question() -> Parts {
        var p = Parts()
        foot(&p, radius: 0.095)
        column(&p, height: 0.15)
        // The mark: a hook of short rods and a dot.
        var hook: [SIMD3<Float>] = []
        for i in 0...9 {
            let a = Float.pi * (1.1 - 1.45 * Float(i) / 9)
            hook.append([0.06 * cos(a), 0.34 + 0.06 * sin(a), 0])
        }
        hook += [[0.0, 0.245, 0], [0.0, 0.215, 0]]
        for (a, b) in zip(hook, hook.dropFirst()) { p.rod(from: a, to: b, radius: 0.017, P.brass, segments: 6) }
        p.add(MeshMath.sphere(radius: 0.022, segments: 8, rings: 6), P.brass, at: [0, 0.18, 0])
        return p
    }

    /// An hourglass in a brass frame with lamp-warm sand: found everything in a minute.
    static func hourglass() -> Parts {
        var p = Parts()
        for y: Float in [0.015, 0.405] {
            p.add(MeshMath.cylinder(height: 0.03, radius: 0.095, segments: 16, bevel: 0.006), P.brass, at: [0, y, 0])
        }
        for k in 0..<3 {
            let a = Float(k) * 2 * .pi / 3 + .pi / 6
            p.rod(from: [0.075 * cos(a), 0.03, 0.075 * sin(a)], to: [0.075 * cos(a), 0.39, 0.075 * sin(a)],
                  radius: 0.009, P.brass, segments: 6)
        }
        let bulb: [SIMD2<Float>] = [[0.04, 0.03], [0.06, 0.06], [0.062, 0.13], [0.012, 0.21], [0.062, 0.29],
                                    [0.06, 0.36], [0.04, 0.39]]
        p.add(MeshMath.lathe(profile: bulb, segments: 14, smooth: true), P.glass)
        p.add(MeshMath.lathe(profile: [[0.05, 0.035], [0.05, 0.07], [0.0, 0.11]], segments: 10), P.glow)
        return p
    }

    /// A five-pointed star on a column: motive, means and opportunity.
    static func star() -> Parts {
        var p = Parts()
        foot(&p, radius: 0.1)
        column(&p, height: 0.18)
        var outline: [SIMD2<Float>] = []
        for i in 0..<10 {
            let a = Float.pi / 2 + Float(i) * .pi / 5
            let r: Float = i % 2 == 0 ? 0.13 : 0.055
            outline.append([r * cos(a), r * sin(a)])
        }
        p.add(MeshMath.extrude(outline: outline, depth: 0.04, chamfer: 0.01), P.brass, at: [0, 0.3, 0])
        return p
    }
}
