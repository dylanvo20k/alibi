// Scene/Stage/Plugins/DarkRoomsPlugin.swift
// Dark rooms on the stage (decision D26). While a room is in `SceneSnapshot.dark` it stands in gloom: its
// shell and furniture are drawn with their own materials darkened to a fraction, so with its lamp out it
// reads as unlit beside its neighbours while its shapes stay visible. (Turning a lamp off is not enough: the
// stage's ambient fill lights every room alike.) A figure standing there keeps its colours and so stands
// out of the dark. The lamp's globe is cold and
// carries one faint pale glint, so the player sees what to tap; nothing else in the room glints, and its
// items and containers are no accessibility elements. When the room is lit the gloom lifts and the globe
// warms up with the lamp (`LightRig` fades the light itself), and the glint flares out. Taps are kept away
// from the room's items by `StageCoordinator.pick`; this plugin only draws.
import Foundation
import RealityKit
import UIKit
import simd

@MainActor final class DarkRoomsPlugin: StagePlugin {
    /// How long the pale glint takes to flare out once the lamp is lit.
    static let flare: Float = 0.35
    /// The period of the glint's slow breathing.
    static let breath: Float = 2.8
    /// How much of its colour a dark room's shell and furniture keep, before the moon's tint.
    static let gloom: Float = 0.24
    /// The room's paper keeps more: its name plate is lettered in it and has to stay readable.
    static let paperGloom: Float = 0.5
    /// So does its plywood: the cut edges of its floor and walls are the dollhouse's frame, and the house
    /// should keep its outline while the room inside goes dark.
    static let frameGloom: Float = 0.55

    private struct Globe {
        let entity: Entity
        let lit: [any RealityKit.Material]
    }

    private struct Part {
        let entity: Entity
        let lit: [any RealityKit.Material]
        /// How much of its colour the part keeps in the dark.
        let keep: Float
    }

    private struct Room {
        var lamp: Entity
        var globes: [Globe] = []
        /// The tap targets of the room's items and containers.
        var targets: [Entity] = []
        /// The sparkles over the room's items (made by `Effects`).
        var sparkles: [Entity] = []
        /// Every drawn part of the room that goes into the gloom, with the materials it was built with.
        var parts: [Part] = []
        /// 1 while the room stands in its gloom, 0 when its parts wear their own materials.
        var gloom: Float = 0
        /// The pale glint on the unlit lamp, made the first time the room is dark.
        var pilot: Entity?
        /// Seconds since the lamp was lit, while it warms up; nil at rest.
        var warming: Float?
    }

    private var rooms: [RoomID: Room] = [:]
    private var theme: PaletteTheme = .observatory
    private var dark: Set<RoomID> = []
    private var reduceMotion = false
    private var frozen = false
    private var clock: Float = 0
    private lazy var unlit: any RealityKit.Material =
        StageMaterials.make(MaterialSpec(color: .slateLight, finish: .matte), theme: theme)
    private lazy var pale: any RealityKit.Material =
        StageMaterials.make(MaterialSpec(color: .paper, finish: .unlit), theme: theme)

    func attach(to scene: RealizedScene, layout: SceneLayout) {
        theme = scene.theme
        // What never goes into the gloom: the figures, the lamps (their globes have their own cold state) and
        // the opening to the sky, whose glow the light rig drives.
        var skipped = Set(scene.figures.values.map(ObjectIdentifier.init))
        for (target, entity) in scene.interactables {
            if case .suspect = target { skipped.insert(ObjectIdentifier(entity)) }
        }
        for lamp in scene.lamps.values { skipped.insert(ObjectIdentifier(lamp)) }
        if let sky = scene.skyGlow { skipped.insert(ObjectIdentifier(sky)) }
        for (id, lamp) in scene.lamps {
            var room = Room(lamp: lamp)
            if let shell = scene.roomShells[id] {
                let frame = "room.\(id.rawValue).\(Palette.name(Palette.cut))"
                let paper = "room.\(id.rawValue).\(Palette.name(Palette.paper))"
                // What glows among the room's furniture is a flame of its own (a keeper's shuttered lantern
                // on the boards, a candle): it is not the room's lamp, and it keeps burning in the dark.
                let flames = "room.\(id.rawValue).\(Palette.name(Palette.glow))"
                room.parts = Self.parts(under: shell, skipping: skipped).compactMap { part in
                    switch part.entity.name {
                    case flames: nil
                    case frame: Part(entity: part.entity, lit: part.lit, keep: Self.frameGloom)
                    case paper: Part(entity: part.entity, lit: part.lit, keep: Self.paperGloom)
                    default: part
                    }
                }
            }
            for child in lamp.children where child.name.hasSuffix(".globe") {
                if let model = child.components[ModelComponent.self] {
                    room.globes.append(Globe(entity: child, lit: model.materials))
                }
            }
            for (evidence, at) in layout.evidenceRoom where at == id {
                if let target = scene.interactables[.evidence(evidence)] { room.targets.append(target) }
                let name = "stage.glint.\(evidence.rawValue)"
                if let sparkle = scene.evidenceProps[evidence]?.children.first(where: { $0.name == name }) {
                    room.sparkles.append(sparkle)
                }
            }
            // The pieces of torn items lying here keep to themselves in the dark, like the items (D38).
            for (piece, at) in layout.pieceRoom where at == id {
                if let target = scene.interactables[.piece(piece)] { room.targets.append(target) }
                let name = "stage.glint.\(piece.rawValue)"
                if let sparkle = scene.pieceProps[piece]?.children.first(where: { $0.name == name }) {
                    room.sparkles.append(sparkle)
                }
            }
            for (container, at) in layout.containerRoom where at == id {
                if let target = scene.interactables[.container(container)] { room.targets.append(target) }
            }
            rooms[id] = room
        }
    }

    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions) {
        reduceMotion = options.reduceMotion
        frozen = options.frozen
        let snap = old == nil || frozen || reduceMotion
        for id in rooms.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            guard var room = rooms[id] else { continue }
            let isDark = new.dark.contains(id)
            let wasDark = dark.contains(id)
            if isDark {
                // `Effects` has just switched the sparkles of untaken items on; in the dark they stay off.
                for sparkle in room.sparkles { sparkle.isEnabled = false }
            }
            if isDark != wasDark || old == nil {
                for target in room.targets { setAccessible(target, !isDark) }
                if isDark {
                    room.warming = nil
                    setGloom(&room, depth: 1)
                    setGlobes(room, warmth: 0)
                    let pilot = room.pilot ?? makePilot(on: room.lamp)
                    room.pilot = pilot
                    pilot.isEnabled = true
                    pose(pilot, breath: 1, flare: 0)
                } else if wasDark, !snap {
                    room.warming = 0
                } else {
                    room.warming = nil
                    setGloom(&room, depth: 0)
                    setGlobes(room, warmth: 1)
                    room.pilot?.isEnabled = false
                }
            } else if snap, room.warming != nil {
                room.warming = nil
                setGloom(&room, depth: 0)
                setGlobes(room, warmth: 1)
                room.pilot?.isEnabled = false
            }
            rooms[id] = room
        }
        dark = new.dark.intersection(rooms.keys)
    }

    func update(deltaTime: Float) {
        guard deltaTime > 0 else { return }
        clock += deltaTime
        for (id, var room) in rooms {
            if let age = room.warming {
                let now = age + deltaTime
                let total = Float(DarkRoomsDirector.warmUp)
                if now >= total {
                    room.warming = nil
                    setGloom(&room, depth: 0)
                    setGlobes(room, warmth: 1)
                    room.pilot?.isEnabled = false
                } else {
                    room.warming = now
                    setGloom(&room, depth: 1 - Self.easeOut(now / total))
                    setGlobes(room, warmth: Self.easeOut(now / total))
                    if let pilot = room.pilot, pilot.isEnabled {
                        let u = now / Self.flare
                        if u >= 1 { pilot.isEnabled = false } else { pose(pilot, breath: 1, flare: u) }
                    }
                }
                rooms[id] = room
            } else if dark.contains(id), let pilot = room.pilot, pilot.isEnabled, !reduceMotion {
                // Lamps do not breathe in step: each room starts its pulse from its own name.
                let offset = Float(id.rawValue.utf8.reduce(0) { ($0 + Int($1)) % 7 })
                let wave = 0.5 + 0.5 * sin(clock * 2 * .pi / Self.breath + offset)
                pose(pilot, breath: wave, flare: 0)
            }
        }
    }

    // MARK: The gloom

    /// Every entity that draws something under `entity`, with its materials, leaving out the skipped subtrees
    /// and whatever the stage itself added (sparkles, tags).
    private static func parts(under entity: Entity, skipping skipped: Set<ObjectIdentifier>) -> [Part] {
        guard !skipped.contains(ObjectIdentifier(entity)), !entity.name.hasPrefix("stage.") else { return [] }
        var out: [Part] = []
        if let model = entity.components[ModelComponent.self] {
            out.append(Part(entity: entity, lit: model.materials, keep: gloom))
        }
        for child in entity.children { out += parts(under: child, skipping: skipped) }
        return out
    }

    /// 1: the room's parts keep only a fraction of their colour, tinted by the moon. 0: they wear their own
    /// materials again, like every other room. Between: the colour coming back while the lamp warms.
    private func setGloom(_ room: inout Room, depth: Float) {
        let depth = min(max(depth, 0), 1)
        guard depth != room.gloom else { return }
        room.gloom = depth
        let moon = Self.moonTint(theme: theme)
        for part in room.parts {
            guard var model = part.entity.components[ModelComponent.self] else { continue }
            if depth <= 0 {
                model.materials = part.lit
            } else {
                // From the part's own colour (depth 0) to its share of it under the moon's tint (depth 1).
                let scale = simd_mix(SIMD3<Float>(repeating: 1), moon * part.keep, SIMD3<Float>(repeating: depth))
                model.materials = part.lit.map { Self.dimmed($0, by: scale) }
            }
            part.entity.components.set(model)
        }
    }

    /// The moon's colour with its strongest channel at 1: what is left of a colour in the dark leans to it.
    static func moonTint(theme: PaletteTheme) -> SIMD3<Float> {
        let moon = StageMaterials.rgb(.moon, theme: theme)
        return moon / max(moon.x, moon.y, moon.z, 0.001)
    }

    /// The material with its colour scaled per channel and its glow scaled with it. A material of a kind the
    /// stage does not make stays as it is.
    static func dimmed(_ material: any RealityKit.Material, by scale: SIMD3<Float>) -> any RealityKit.Material {
        if var pbr = material as? PhysicallyBasedMaterial {
            pbr.baseColor.tint = scaled(pbr.baseColor.tint, by: scale)
            pbr.emissiveIntensity *= (scale.x + scale.y + scale.z) / 3
            return pbr
        }
        if var unlit = material as? UnlitMaterial {
            unlit.color.tint = scaled(unlit.color.tint, by: scale)
            return unlit
        }
        return material
    }

    static func scaled(_ color: UIColor, by scale: SIMD3<Float>) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return color }
        return UIColor(red: r * CGFloat(scale.x), green: g * CGFloat(scale.y), blue: b * CGFloat(scale.z), alpha: a)
    }

    // MARK: The lamp

    /// 0: the globe is cold glass. 1: its own glowing material. Between: the glow coming up.
    private func setGlobes(_ room: Room, warmth: Float) {
        for globe in room.globes {
            guard var model = globe.entity.components[ModelComponent.self] else { continue }
            if warmth <= 0 {
                model.materials = model.materials.map { _ in unlit }
            } else if warmth >= 1 {
                model.materials = globe.lit
            } else {
                model.materials = globe.lit.map { material in
                    guard var pbr = material as? PhysicallyBasedMaterial else { return material }
                    pbr.emissiveIntensity *= warmth
                    return pbr
                }
            }
            globe.entity.components.set(model)
        }
    }

    /// A small pale four-point glint in front of the lamp: slower and fainter than the brass sparkle over
    /// evidence, and it does not turn.
    private func makePilot(on lamp: Entity) -> Entity {
        let pilot = Entity()
        pilot.name = "stage.lampGlint"
        let bar = MeshResource.generateBox(size: [0.16, 0.018, 0.004])
        for angle in [Float(0), .pi / 2] {
            let arm = Entity()
            arm.components.set(ModelComponent(mesh: bar, materials: [pale]))
            arm.orientation = simd_quatf(angle: angle, axis: [0, 0, 1])
            arm.components.set(DynamicLightShadowComponent(castsShadow: false))
            pilot.addChild(arm)
        }
        let reach = lamp.visualBounds(relativeTo: lamp).extents.z / 2
        pilot.position = [0, 0, max(reach, 0.08) + 0.05]
        pilot.components.set(OpacityComponent(opacity: 1))
        lamp.addChild(pilot)
        return pilot
    }

    /// `breath` 0...1 is the slow pulse while the room is dark; `flare` 0...1 is the glint leaving as the
    /// lamp comes up.
    private func pose(_ pilot: Entity, breath: Float, flare: Float) {
        let resting = 0.75 + 0.3 * breath
        pilot.transform.scale = SIMD3(repeating: resting * (1 + 1.4 * flare))
        pilot.components.set(OpacityComponent(opacity: (0.45 + 0.5 * breath) * (1 - flare)))
    }

    private func setAccessible(_ entity: Entity, _ on: Bool) {
        guard var component = entity.components[AccessibilityComponent.self],
              component.isAccessibilityElement != on else { return }
        component.isAccessibilityElement = on
        entity.components.set(component)
    }

    nonisolated static func easeOut(_ t: Float) -> Float {
        let u = 1 - min(max(t, 0), 1)
        return 1 - u * u
    }

    // MARK: For tests

    /// Whether the lamp of `room` shows its unlit globe and the pale glint.
    func showsUnlitLamp(_ room: RoomID) -> Bool {
        guard let state = rooms[room], let pilot = state.pilot else { return false }
        return pilot.isEnabled && state.warming == nil && dark.contains(room)
    }

    /// Whether the lamp of `room` was just lit and its globe is still coming up.
    func isWarming(_ room: RoomID) -> Bool { rooms[room]?.warming != nil }

    /// How deep `room` stands in its gloom: 1 dark, 0 lit.
    func gloom(of room: RoomID) -> Float { rooms[room]?.gloom ?? 0 }
}
