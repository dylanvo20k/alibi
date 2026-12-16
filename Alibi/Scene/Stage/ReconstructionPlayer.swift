// Scene/Stage/ReconstructionPlayer.swift
import Foundation
import RealityKit
import SwiftUI
import simd

/// Plays a `ReconstructionScript` on the realized diorama: figures walk their legs, the lens is carried and
/// hidden, lamps follow the action and the camera frames each beat. Everything it changes is saved on start
/// and put back on stop, so the stage returns exactly to the snapshot it was showing.
@MainActor final class ReconstructionPlayer {
    private let scene: RealizedScene
    private let layout: SceneLayout

    private(set) var playback: ReconstructionPlayback?
    private var saved: Saved?
    private var offsets: [SuspectID: SIMD3<Float>] = [:]
    private var headings: [SuspectID: Float] = [:]
    private var lastBeat: Int?? = .none
    private var lastLightKey: ReconstructionScript.Lighting?
    private var lidRest: Transform?
    private var lensRest: Transform?

    private struct Saved {
        var figureTransforms: [SuspectID: Transform]
        var restOrientation: [SuspectID: simd_quatf]
        var moods: [SuspectID: (Mood, Activity, Bool)]
        var lensTransform: Transform?
        var lensEnabled: Bool
        var lidTransform: Transform?
        var dustEmitting: Bool
    }

    var isPlaying: Bool { playback != nil }

    init(scene: RealizedScene, layout: SceneLayout) {
        self.scene = scene
        self.layout = layout
        lidRest = scene.lensBoxLid?.transform
        lensRest = scene.lens?.transform
    }

    // MARK: Start and stop

    /// Called from every `apply`: starts, restarts or stops playback when the handle changes, and re-frames
    /// the current beat when the view's size or covered edges change.
    func update(_ new: ReconstructionPlayback?, coordinator: StageCoordinator, reframe: Bool) {
        if new != playback {
            if playback != nil { stop(coordinator: coordinator) }
            if let new { start(new, coordinator: coordinator) }
        } else if reframe, isPlaying {
            frameCurrentBeat(coordinator: coordinator, cut: coordinator.options.frozen || coordinator.options.reduceMotion)
        }
    }

    private func start(_ new: ReconstructionPlayback, coordinator: StageCoordinator) {
        var transforms: [SuspectID: Transform] = [:]
        var orientations: [SuspectID: simd_quatf] = [:]
        var moods: [SuspectID: (Mood, Activity, Bool)] = [:]
        offsets = [:]
        headings = [:]
        for (id, entity) in figureEntities {
            transforms[id] = entity.transform
            orientations[id] = entity.orientation(relativeTo: scene.root)
            if let feet = new.script.rest[id] {
                offsets[id] = entity.position(relativeTo: scene.root) - feet
            }
            if let figure = scene.figures[id]?.components[FigureComponent.self] {
                moods[id] = (figure.mood, figure.activity, figure.subdued)
            }
        }
        let dust = coordinator.effects.dust.components[ParticleEmitterComponent.self]?.isEmitting ?? false
        saved = Saved(figureTransforms: transforms, restOrientation: orientations, moods: moods,
                      lensTransform: scene.lens?.transform, lensEnabled: scene.lens?.isEnabled ?? false,
                      lidTransform: scene.lensBoxLid?.transform, dustEmitting: dust)
        playback = new
        lastBeat = .none
        lastLightKey = nil
        setDust(true, coordinator: coordinator)
        StageDebug.emit("ALIBI_RECONSTRUCTION_START beats=\(new.script.beats.count) duration=\(Int(new.script.duration))")
        tick(coordinator: coordinator, dt: 0)
    }

    private func stop(coordinator: StageCoordinator) {
        guard let saved else { playback = nil; return }
        for (id, entity) in figureEntities {
            if let t = saved.figureTransforms[id] { entity.transform = t }
            if let figureEntity = scene.figures[id], var figure = figureEntity.components[FigureComponent.self],
               let mood = saved.moods[id] {
                (figure.mood, figure.activity, figure.subdued) = mood
                figureEntity.components.set(figure)
            }
        }
        if let lens = scene.lens {
            if let t = saved.lensTransform { lens.transform = t }
            lens.isEnabled = saved.lensEnabled
        }
        if let lid = scene.lensBoxLid, let t = saved.lidTransform { lid.transform = t }
        if var d = coordinator.effects.dust.components[ParticleEmitterComponent.self] {
            d.isEmitting = saved.dustEmitting
            coordinator.effects.dust.components.set(d)
        }
        self.saved = nil
        playback = nil
        StageDebug.emit("ALIBI_RECONSTRUCTION_STOP")
        coordinator.lights.invalidate()
        if let snapshot = coordinator.snapshot {
            coordinator.lights.apply(snapshot, animated: !coordinator.options.frozen)
            coordinator.camera.go(to: coordinator.shot(for: snapshot), cut: coordinator.options.frozen)
        }
    }

    // MARK: Per frame

    func tick(coordinator: StageCoordinator, dt: Double) {
        guard let playback else { return }
        let script = playback.script
        let t = playback.time(at: Date())
        let frozen = coordinator.options.frozen || playback.fixedTime != nil
        // Reduce Motion: no hop or waddle, headings and the lid snap, the camera cuts between beats and the
        // lamps switch rather than fade. Figures still cross the rooms: where they go is the story.
        let calm = frozen || coordinator.options.reduceMotion
        coordinator.camera.drift = 0

        // Figures: position, heading and walk, with acting held at calm.
        let k = calm ? 1 : Float(1 - exp(-dt / 0.1))
        for (id, entity) in figureEntities {
            guard let pose = script.pose(of: id, at: t) else { continue }
            let offset = offsets[id] ?? .zero
            entity.setPosition(pose.feet + offset + [0, calm ? 0 : pose.hop, 0], relativeTo: scene.root)
            let rotation: simd_quatf
            if pose.atRest, !pose.isWalking, let rest = saved?.restOrientation[id] {
                rotation = rest
                headings[id] = nil
            } else {
                let target = pose.heading ?? 0
                var current = headings[id] ?? target
                var delta = target - current
                while delta > .pi { delta -= 2 * .pi }
                while delta < -.pi { delta += 2 * .pi }
                current += delta * k
                headings[id] = current
                rotation = simd_quatf(angle: current, axis: [0, 1, 0]) * simd_quatf(angle: calm ? 0 : pose.waddle, axis: [0, 0, 1])
            }
            entity.setOrientation(rotation, relativeTo: scene.root)
            if let figureEntity = scene.figures[id], var figure = figureEntity.components[FigureComponent.self] {
                let activity: Activity = pose.isWalking ? .listening : .idle
                if figure.mood != .calm || figure.activity != activity || figure.subdued {
                    figure.mood = .calm
                    figure.activity = activity
                    figure.subdued = false
                    figureEntity.components.set(figure)
                }
            }
        }

        applyLens(script, at: t)
        if let lid = scene.lensBoxLid, let rest = lidRest {
            var target = rest
            if script.lidOpen(at: t) {
                target.translation.y += 0.18
                target.rotation = rest.rotation * simd_quatf(angle: -0.9, axis: [1, 0, 0])
            }
            lid.transform = Transform(scale: target.scale,
                                      rotation: simd_slerp(lid.transform.rotation, target.rotation, calm ? 1 : Float(min(dt * 8, 1))),
                                      translation: simd_mix(lid.transform.translation, target.translation,
                                                            .init(repeating: calm ? 1 : Float(min(dt * 8, 1)))))
        }

        let beat = script.beatIndex(at: t)
        if lastBeat != .some(beat) {
            lastBeat = .some(beat)
            frameCurrentBeat(coordinator: coordinator, cut: calm)
            if let beat { StageDebug.emit("ALIBI_RECONSTRUCTION_BEAT \(beat) \(script.beats[beat].fact.rawValue)") }
        }
        applyLights(script.lighting(at: t), frozen: calm)
        followSpot(script.lighting(at: t).spotlight)
    }

    private var figureEntities: [(SuspectID, Entity)] {
        scene.interactables.compactMap { target, entity in
            if case .suspect(let id) = target { return (id, entity) }
            return nil
        }
    }

    // MARK: Lens

    private func applyLens(_ script: ReconstructionScript, at t: Double) {
        guard let lens = scene.lens else { return }
        switch script.lens(at: t) {
        case .onDisplay:
            lens.isEnabled = true
            lens.setPosition(layout.displayCase.center + [0, layout.displayCase.size.y * 0.1, 0], relativeTo: scene.root)
        case .carried(let suspect):
            guard let entity = scene.interactables[.suspect(suspect)] else { lens.isEnabled = false; return }
            lens.isEnabled = true
            // Held out in front at chest height, on the figure's right.
            let world = entity.convert(position: [0.22, 0.05, 0.28], to: scene.root)
            lens.setPosition(world, relativeTo: scene.root)
        case .hidden:
            if let rest = lensRest { lens.transform = rest }
            lens.isEnabled = false
        }
    }

    // MARK: Lights

    private func applyLights(_ cue: ReconstructionScript.Lighting, frozen: Bool) {
        guard cue != lastLightKey else { return }
        lastLightKey = cue
        let body = { [self] in
            for (room, lamp) in scene.lamps {
                lamp.isEnabled = true
                let level: Float = cue.focus == nil ? 0.6 : (room == cue.focus ? 1.1 : 0.18)
                let color: PaletteColor = cue.alarm && room == cue.focus ? .alarm : .lampWarm
                setIntensity(lamp, factor: level, color: color)
                for glow in scene.glows[room] ?? [] {
                    glow.components.set(OpacityComponent(opacity: 0.25 + 0.75 * min(level, 1)))
                }
            }
            for moon in scene.lights[.moon] ?? [] { setIntensity(moon, factor: 0.55) }
            for hero in scene.lights[.hero] ?? [] {
                hero.isEnabled = cue.heroOn
                setIntensity(hero, factor: cue.heroOn ? 1 : 0)
            }
            if let rim = scene.lights[.rim]?.first { rim.isEnabled = false }
            if let selection = scene.lights[.selection]?.first {
                selection.isEnabled = cue.spotlight != nil
                setIntensity(selection, factor: 0.75, color: .paper)
                if var spot = selection.components[SpotLightComponent.self] {
                    spot.innerAngleInDegrees = 12
                    spot.outerAngleInDegrees = 22
                    selection.components.set(spot)
                }
            }
        }
        if frozen { body() } else { Entity.animate(.easeInOut(duration: 0.6), body: body) }
    }

    /// The follow spot tracks the lead actor as they walk.
    private func followSpot(_ suspect: SuspectID?) {
        guard let suspect, let selection = scene.lights[.selection]?.first, selection.isEnabled,
              let entity = scene.interactables[.suspect(suspect)] else { return }
        let target = entity.position(relativeTo: scene.root) + [0, 0.2, 0]
        selection.look(at: target, from: target + [0.4, 3.0, 2.2], relativeTo: scene.root, forward: .negativeZ)
    }

    private func setIntensity(_ light: Entity, factor: Float, color: PaletteColor? = nil) {
        guard let base = scene.lightSpecs[ObjectIdentifier(light)]?.intensity else { return }
        let value = base * max(factor, 0)
        if var c = light.components[PointLightComponent.self] {
            c.intensity = value
            if let color { c.color = StageMaterials.uiColor(color) }
            light.components.set(c)
        }
        if var c = light.components[SpotLightComponent.self] {
            c.intensity = value
            if let color { c.color = StageMaterials.uiColor(color) }
            light.components.set(c)
        }
        if var c = light.components[DirectionalLightComponent.self] {
            c.intensity = value
            light.components.set(c)
        }
    }

    private func setDust(_ on: Bool, coordinator: StageCoordinator) {
        guard var d = coordinator.effects.dust.components[ParticleEmitterComponent.self] else { return }
        d.isEmitting = on && !coordinator.options.frozen && !coordinator.options.reduceMotion
        coordinator.effects.dust.components.set(d)
    }

    // MARK: Camera

    private func frameCurrentBeat(coordinator: StageCoordinator, cut: Bool) {
        guard let playback else { return }
        let t = playback.time(at: Date())
        let size = coordinator.viewSize
        let aspect = size.x / max(size.y, 1)
        let shot: CameraShot
        if let beat = playback.script.beat(at: t), !beat.framedRooms.isEmpty {
            let boxes = beat.framedRooms.compactMap { layout.rooms[$0] }
            let wide = beat.framedRooms.count > 1
            shot = ShotPlanner.frame(boxes, yaw: 0, pitch: ShotPlanner.radians(wide ? 12 : 9), fov: 34,
                                     aspect: aspect, covered: coordinator.options.covered)
        } else {
            shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: coordinator.options.covered)
        }
        coordinator.camera.go(to: shot, cut: cut)
    }
}
