// Scene/Stage/LightRig.swift
import Foundation
import RealityKit
import SwiftUI
import UIKit
import simd

/// Applies `SceneLighting`, focus and moods to the blueprint's lights.
/// Levels change with `Entity.animate` (implicitly animatable light components); frozen sets them directly.
@MainActor final class LightRig {
    private let scene: RealizedScene
    private let layout: SceneLayout
    /// Stage-owned extra beams, enabled only in the lineup (lamps are disabled then, so at most 10 lights are active).
    private var lineupBeams: [Entity] = []
    private var slitMaterials: [any RealityKit.Material]?

    // Live state for per-frame effects.
    private var selected: SuspectID?
    private var selectedMood: Mood = .calm
    private var caughtAt: Double?
    private var clock: Double = 0
    private var selectionBase: Float = 0
    private var rimBase: Float = 0
    private(set) var lastKey: String = ""
    /// The rooms that were dark in the last snapshot applied.
    private var dark: Set<RoomID> = []

    init(scene: RealizedScene, layout: SceneLayout) {
        self.scene = scene
        self.layout = layout
        let selectionSpec = scene.lights[.selection]?.first.flatMap(Self.spec(of:))
        for i in 0..<2 {
            let beam = Entity()
            beam.name = "stage.lineupBeam\(i)"
            let spec = LightSpec(kind: .spot(innerDegrees: 10, outerDegrees: 18, radius: 9), role: .selection,
                                 color: .paper, intensity: selectionSpec?.intensity ?? 9000, castsShadow: false)
            Self.install(spec, on: beam, theme: scene.theme)
            beam.components.remove(LightRoleComponent.self)
            beam.isEnabled = false
            scene.root.addChild(beam)
            lineupBeams.append(beam)
        }
    }

    // MARK: Installation (used by the Realizer)

    static func install(_ spec: LightSpec, on entity: Entity, theme: PaletteTheme = .observatory) {
        let color = StageMaterials.uiColor(spec.color, theme: theme)
        switch spec.kind {
        case .directional:
            entity.components.set(DirectionalLightComponent(color: color, intensity: spec.intensity))
            if spec.castsShadow {
                var shadow = DirectionalLightComponent.Shadow(maximumDistance: 30, depthBias: 2)
                shadow.shadowProjection = .automatic(maximumDistance: 30)
                entity.components.set(shadow)
            }
        case .point(let radius):
            entity.components.set(PointLightComponent(color: color, intensity: spec.intensity, attenuationRadius: radius))
        case .spot(let inner, let outer, let radius):
            entity.components.set(SpotLightComponent(color: color, intensity: spec.intensity,
                                                     innerAngleInDegrees: inner, outerAngleInDegrees: outer,
                                                     attenuationRadius: radius))
            if spec.castsShadow { entity.components.set(SpotLightComponent.Shadow()) }
        }
        entity.components.set(LightRoleComponent(spec: spec))
    }

    static func spec(of entity: Entity) -> LightSpec? {
        entity.components[LightRoleComponent.self]?.spec
    }

    // MARK: Applying state

    struct Levels: Equatable {
        var lamps: [RoomID: Float] = [:]
        var lampsEnabled = true
        var hero: Float = 0
        var moon: Float = 1
        var selection: (target: SuspectID, level: Float, color: PaletteColor, hard: Bool)?
        var rim: (target: SuspectID, level: Float, color: PaletteColor)?
        var lineup: [(target: SuspectID, level: Float, hard: Bool)] = []
        var slitGlow = false
        var prizeLight: Float = 0
        var warm = true

        static func == (a: Levels, b: Levels) -> Bool { String(describing: a) == String(describing: b) }
    }

    /// Pure: the light levels for a snapshot. Only the active wing's lamps are lit (PLAN-GAME 4.5); the others
    /// get no level and are switched off.
    static func levels(for snapshot: SceneSnapshot, layout: SceneLayout) -> Levels {
        var levels = Levels()
        let wing = ShotPlanner.activeWing(for: snapshot, layout: layout)
        let litRooms = layout.wings.count > 1
            ? layout.orderedRooms.filter { layout.roomWing[$0] == wing }
            : layout.orderedRooms
        let focusRoom: RoomID? = {
            switch snapshot.focus {
            case .room(let r): return r
            case .suspect(let s): return layout.suspectRoom[s]
            case .evidence(let e): return layout.evidenceRoom[e]
            default: return nil
            }
        }()
        func lamps(_ inFocus: Float, others: Float) {
            for room in litRooms {
                levels.lamps[room] = (focusRoom == nil || focusRoom == room) ? inFocus : others
            }
        }
        let selectedSuspect = snapshot.suspects.first(where: { $0.value.isSelected })?.key
        func beam(on s: SuspectID) {
            let mood = snapshot.suspects[s]?.mood ?? .calm
            switch mood {
            case .calm:
                levels.selection = (s, 1, .lampWarm, false)
                levels.rim = (s, 0.6, .lampWarm)
            case .evasive:
                levels.selection = (s, 0.7, .moon, false)
                levels.rim = (s, 0.4, .moon)
            case .nervous:
                levels.selection = (s, 0.9, .paper, false)
                levels.rim = (s, 1, .lampWarm)
            case .caught:
                levels.selection = (s, 1.3, .alarm, true)
                levels.rim = (s, 0.8, .alarm)
            }
        }
        switch snapshot.lighting {
        case .title:
            lamps(0.7, others: 0.7)
        case .gala:
            lamps(1, others: 0.4)
            levels.hero = 1
            if let s = selectedSuspect { beam(on: s) }
        case .interrogation(let s):
            lamps(1, others: 0.4)
            levels.hero = 1
            beam(on: s)
        case .lineup:
            lamps(0.12, others: 0.12)
            levels.lampsEnabled = false
            levels.moon = 0.35
            let ids = layout.suspects.keys.sorted { $0.rawValue < $1.rawValue }
            levels.lineup = ids.map { ($0, $0 == snapshot.accused ? 2 : 0.8, $0 == snapshot.accused) }
        case .judging:
            lamps(0.1, others: 0.1)
            levels.moon = 0.5
            levels.slitGlow = true
        case .reveal(let outcome):
            levels.warm = outcome == .solved
            lamps(0.25, others: 0.25)
            levels.moon = 0.6
            let beamColor: PaletteColor = levels.warm ? .lampWarm : .moon
            switch snapshot.focus {
            case .reveal(.accused):
                if let a = snapshot.accused {
                    levels.selection = (a, 1.6, .paper, true)
                    if outcome == .wrongCulprit { levels.selection?.level = 0.15 }
                }
            case .reveal(.hidingPlace):
                if let room = layout.hidingRoom { levels.lamps[room] = 1 }
            case .reveal(.prizeFound):
                if let room = layout.hidingRoom { levels.lamps[room] = 1 }
                levels.prizeLight = levels.warm ? 1.2 : 0.7
            case .reveal(.restored):
                if let room = layout.prizeRoom { levels.lamps[room] = levels.warm ? 0.8 : 0.4 }
                levels.hero = 1
                if let c = snapshot.culprit {
                    levels.selection = (c, 1.4, beamColor, true)
                    levels.rim = (c, 0.8, beamColor)
                }
            default:
                break
            }
        }
        // A dark room's lamp gives no light until the player lights it (D26).
        levels.lamps = DarkRoomsDirector.lampLevels(levels.lamps, dark: snapshot.dark)
        return levels
    }

    /// Forgets the last applied levels so the next `apply` sets every light again (after a reconstruction).
    func invalidate() { lastKey = "" }

    func apply(_ snapshot: SceneSnapshot, animated: Bool) {
        let levels = Self.levels(for: snapshot, layout: layout)
        let key = String(describing: levels)
        // Track the caught flash per selected figure (once per change into .caught).
        if let sel = levels.selection?.target {
            let mood = snapshot.suspects[sel]?.mood ?? .calm
            if mood == .caught, !(selected == sel && selectedMood == .caught) { caughtAt = clock }
            selected = sel
            selectedMood = mood
        } else {
            selected = nil
        }
        // A lamp just lit warms up a little longer than an ordinary change of light.
        let kindled = !dark.subtracting(snapshot.dark).isEmpty
        dark = snapshot.dark
        guard key != lastKey else { return }
        lastKey = key
        let body = { self.set(levels) }
        if animated {
            let warming = kindled && !StageClock.reduceMotion
            Entity.animate(warming ? .easeOut(duration: DarkRoomsDirector.warmUp)
                                   : .easeInOut(duration: DarkRoomsDirector.crossFade), body: body)
        } else {
            body()
        }
    }

    private func set(_ levels: Levels) {
        for (room, lamp) in scene.lamps {
            // A lamp without a level stands in an inactive wing: dark, and culled with its wing anyway.
            let lit = levels.lampsEnabled && levels.lamps[room] != nil
            let f = levels.lamps[room] ?? 0
            lamp.isEnabled = lit
            setIntensity(lamp, factor: f)
            for glow in scene.glows[room] ?? [] {
                glow.components.set(OpacityComponent(opacity: lit ? 0.25 + 0.75 * f : 0.15))
            }
        }
        for moon in scene.lights[.moon] ?? [] { setIntensity(moon, factor: levels.moon) }
        for hero in scene.lights[.hero] ?? [] {
            hero.isEnabled = levels.hero > 0
            setIntensity(hero, factor: levels.hero)
        }
        if let selection = scene.lights[.selection]?.first {
            if let s = levels.selection, let box = layout.suspects[s.target] {
                selection.isEnabled = true
                aimSpot(selection, at: box, from: [0.4, 3.0, 2.2], hard: s.hard)
                selectionBase = s.level
                setIntensity(selection, factor: s.level, color: s.color)
            } else {
                selection.isEnabled = false
            }
        }
        if let rim = scene.lights[.rim]?.first {
            if let r = levels.rim, let box = layout.suspects[r.target] {
                rim.isEnabled = true
                rim.setPosition(box.center + [0, box.size.y * 0.25, -max(box.size.z, 0.4) * 0.9], relativeTo: scene.root)
                rimBase = r.level
                setIntensity(rim, factor: r.level, color: r.color)
            } else if levels.prizeLight > 0, let rim = scene.lights[.rim]?.first {
                rim.isEnabled = true
                rim.setPosition(layout.hidingPlace.center + [0, 0.8, 0.5], relativeTo: scene.root)
                rimBase = levels.prizeLight
                setIntensity(rim, factor: levels.prizeLight, color: levels.warm ? .lampWarm : .moon)
            } else {
                rim.isEnabled = false
            }
        }
        for (i, beam) in lineupBeams.enumerated() {
            // Selection light takes the first suspect; the stage beams take the rest.
            let index = i + 1
            if index < levels.lineup.count, let box = layout.suspects[levels.lineup[index].target] {
                beam.isEnabled = true
                aimSpot(beam, at: box, from: [0, 3.2, 1.8], hard: levels.lineup[index].hard)
                setIntensity(beam, factor: levels.lineup[index].level, color: .paper)
            } else {
                beam.isEnabled = false
            }
        }
        if let first = levels.lineup.first, let selection = scene.lights[.selection]?.first,
           let box = layout.suspects[first.target] {
            selection.isEnabled = true
            aimSpot(selection, at: box, from: [0, 3.2, 1.8], hard: first.hard)
            selectionBase = first.level
            setIntensity(selection, factor: first.level, color: .paper)
        }
        setSlitGlow(levels.slitGlow)
    }

    private func aimSpot(_ light: Entity, at box: SceneLayout.Box, from offset: SIMD3<Float>, hard: Bool) {
        let target = box.center + [0, box.size.y * 0.1, 0]
        light.look(at: target, from: target + offset, relativeTo: scene.root, forward: .negativeZ)
        if var spot = light.components[SpotLightComponent.self] {
            spot.innerAngleInDegrees = hard ? 9 : 14
            spot.outerAngleInDegrees = hard ? 13 : 26
            light.components.set(spot)
        }
    }

    private func setIntensity(_ light: Entity, factor: Float, color: PaletteColor? = nil) {
        let base = scene.lightSpecs[ObjectIdentifier(light)]?.intensity
            ?? lineupBaseIntensity(light)
        let value = base * max(factor, 0)
        if var c = light.components[PointLightComponent.self] {
            c.intensity = value
            if let color { c.color = StageMaterials.uiColor(color, theme: scene.theme) }
            light.components.set(c)
        }
        if var c = light.components[SpotLightComponent.self] {
            c.intensity = value
            if let color { c.color = StageMaterials.uiColor(color, theme: scene.theme) }
            light.components.set(c)
        }
        if var c = light.components[DirectionalLightComponent.self] {
            c.intensity = value
            if let color { c.color = StageMaterials.uiColor(color, theme: scene.theme) }
            light.components.set(c)
        }
    }

    private func lineupBaseIntensity(_ light: Entity) -> Float {
        scene.lights[.selection]?.first.flatMap { scene.lightSpecs[ObjectIdentifier($0)]?.intensity } ?? 9000
    }

    private func setSlitGlow(_ on: Bool) {
        guard let slit = scene.skyGlow else { return }
        let models = [slit] + slit.children.filter { $0.components[ModelComponent.self] != nil }
        for e in models {
            guard var model = e.components[ModelComponent.self] else { continue }
            if slitMaterials == nil { slitMaterials = model.materials }
            if on {
                model.materials = model.materials.map { material in
                    guard var pbr = material as? PhysicallyBasedMaterial else { return material }
                    pbr.emissiveIntensity = max(pbr.emissiveIntensity, 1) * 4
                    return pbr
                }
            } else if let original = slitMaterials {
                model.materials = original
            }
            e.components.set(model)
        }
    }

    // MARK: Per frame

    /// Flicker for nervous, the caught flash and its drain to cool white.
    func tick(dt: Double, frozen: Bool) {
        clock += dt
        guard selected != nil, let selection = scene.lights[.selection]?.first, selection.isEnabled else { return }
        switch selectedMood {
        case .nervous where !frozen:
            if let rim = scene.lights[.rim]?.first, rim.isEnabled {
                let flicker = 1 + 0.1 * Float(sin(clock * 2 * .pi * 7) * sin(clock * 2 * .pi * 2.3))
                setIntensity(rim, factor: rimBase * flicker)
            }
        case .caught:
            let t = frozen ? 10 : clock - (caughtAt ?? -10)
            guard t < 1.5 || frozen else { return }
            let color: UIColor
            if t < 0.5 {
                color = StageMaterials.uiColor(.alarm, theme: scene.theme)
            } else {
                color = StageMaterials.mix(.alarm, .paper, Float(min((t - 0.5) / 0.8, 1)), theme: scene.theme)
            }
            if var spot = selection.components[SpotLightComponent.self] {
                spot.color = color
                selection.components.set(spot)
            }
        default:
            break
        }
    }
}
