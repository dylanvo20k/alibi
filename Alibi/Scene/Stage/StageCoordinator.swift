// Scene/Stage/StageCoordinator.swift
import Foundation
import RealityKit
import os
import simd

/// Holds the realized scene for one stage and applies snapshot differences to it.
/// Built once per `SceneStageView` identity; phase and layout changes only change its inputs.
@MainActor final class StageCoordinator {
    let blueprint: SceneBlueprint
    let realized: RealizedScene
    let camera: CameraRig
    let lights: LightRig
    let effects: Effects
    let rewind: RewindStage
    /// The post-verdict replay of the evening; idle unless `StageOptions.reconstruction` is set.
    let reconstruction: ReconstructionPlayer
    /// Feature plugins, called in a fixed order after the coordinator's own work.
    let plugins: [any StagePlugin]
    /// The active wing in full, the others as proxies.
    let wings: WingStage
    private let materials: StageMaterials

    private(set) var snapshot: SceneSnapshot?
    private(set) var options = StageOptions()
    private(set) var viewSize: SIMD2<Float> = .zero
    private var turn: Float = 0
    private var framesSinceStart = 0
    private var readyLogged = false
    /// True once `ALIBI_STAGE_READY` has been emitted.
    var isReady: Bool { readyLogged }
    private var fpsFrames = 0
    private var fpsElapsed: Double = 0
    private(set) var lastFPS: Double = 0
    var sceneLabel: String?
    /// Reduce Motion cross-fade: called with the duration; the view fades and the rig cuts at the midpoint.
    var onCrossFade: (@MainActor (Double) -> Void)?
    private var pendingCut: (shot: CameraShot, at: Double)?
    private var clock: Double = 0

    static let log = Logger(subsystem: "com.dylanvo20k.alibi", category: "stage")

    /// `camera`: the rig of the stage this one replaces, so a blueprint swap keeps the host's camera entity.
    init(blueprint: SceneBlueprint, camera reused: CameraRig? = nil) throws {
        self.blueprint = blueprint
        realized = try Realizer.realize(blueprint)
        materials = StageMaterials(theme: blueprint.theme)
        let title = ShotPlanner.shot(for: .title, layout: blueprint.layout, aspect: 0.5, covered: .init())
        if let reused {
            camera = reused
            reused.go(to: title, cut: true)
        } else {
            camera = CameraRig(initial: title)
        }
        wings = WingStage(scene: realized, layout: blueprint.layout)
        lights = LightRig(scene: realized, layout: blueprint.layout)
        effects = Effects(scene: realized, layout: blueprint.layout, materials: materials)
        rewind = RewindStage(realized: realized, layout: blueprint.layout)
        reconstruction = ReconstructionPlayer(scene: realized, layout: blueprint.layout)
        plugins = StagePlugins.make()
        for plugin in plugins { plugin.attach(to: realized, layout: blueprint.layout) }
        StageDebug.counters.stageBuilds += 1
        StageDebug.counters.rootIdentity = ObjectIdentifier(realized.root)
        StageDebug.emit("ALIBI_STAGE_BUILD \(StageDebug.counters.stageBuilds)")
        if StageDebug.Launch.current.listStates {
            StageDebug.emit("ALIBI_STATES \(blueprint.caseID) " + StageDebug.allStates(layout: blueprint.layout).joined(separator: ","))
        }
    }

    var layout: SceneLayout { blueprint.layout }

    // MARK: Applying snapshots

    func apply(_ new: SceneSnapshot, options newOptions: StageOptions, viewSize newSize: SIMD2<Float>) {
        guard newSize.x > 1, newSize.y > 1 else { return }
        // SwiftUI calls update often; only differences do work.
        guard new != snapshot || newOptions != options || newSize != viewSize else { return }
        let old = snapshot
        let oldOptions = options
        let sizeChanged = newSize != viewSize
        snapshot = new
        options = newOptions
        viewSize = newSize
        StageClock.frozen = newOptions.frozen
        StageClock.reduceMotion = newOptions.reduceMotion
        let frozen = newOptions.frozen
        let firstApply = old == nil

        // Wing: switched at the midpoint of the camera's move (at once when cutting).
        let cutting = firstApply || frozen || newOptions.reduceMotion || old?.focus == new.focus
        wings.apply(new, delay: cutting ? 0 : CameraRig.moveDuration / 2)

        // Camera.
        if firstApply || old?.focus != new.focus || old?.accused != new.accused || old?.culprit != new.culprit
            || oldOptions.covered != newOptions.covered || sizeChanged {
            let shot = shot(for: new)
            let focusChanged = old?.focus != new.focus
            if firstApply || frozen || !focusChanged {
                // Re-framing for a new size or panel: follow quickly without a fade.
                camera.go(to: shot, cut: firstApply || frozen)
            } else if newOptions.reduceMotion {
                pendingCut = (shot, clock + 0.1)
                onCrossFade?(0.2)
            } else {
                camera.go(to: shot, cut: false)
            }
            if case .overview = new.focus {} else if case .room = new.focus {} else { resetTurn(animated: !frozen) }
        }

        // Slow drift: a gentle turntable feel on the title, unease while judging.
        let calmCamera = frozen || newOptions.reduceMotion
        camera.drift = calmCamera ? 0 : (new.focus == .title ? 2 : (new.lighting == .judging ? 1 : 0))

        // Figures.
        for (id, entity) in realized.figures {
            guard var figure = entity.components[FigureComponent.self] else { continue }
            let visual = new.suspects[id] ?? SuspectVisual()
            let previous = old?.suspects[id]
            figure.mood = visual.mood
            figure.activity = visual.activity
            figure.subdued = visual.isSubdued
            if let previous, visual.talkPulse > previous.talkPulse {
                figure.lastPulse = figure.clock
            }
            let enteredCaught = visual.mood == .caught && previous?.mood != .caught && !firstApply
            if enteredCaught && !frozen {
                figure.caughtStartedAt = figure.clock
                effects.caughtBurst(on: id)
                camera.punch(shake: !newOptions.reduceMotion)
                StageDebug.counters.caughtBeats += 1
            }
            entity.components.set(figure)
            if frozen {
                // Settle immediately so a screenshot never catches a blend.
                FigureAnimationSystem.step(&figure, dt: 0, frozen: true, reduceMotion: newOptions.reduceMotion)
                entity.components.set(figure)
            }
        }

        lights.apply(new, animated: !frozen && !firstApply)
        effects.apply(evidence: new.evidence, frozen: frozen)
        effects.apply(pieces: new.pieces)
        effects.apply(presented: new.presented, frozen: frozen)
        effects.apply(prize: new.prize, frozen: frozen)
        effects.apply(snapshot: new, frozen: frozen)
        rewind.apply(newOptions.rewind, frozen: frozen)
        reconstruction.update(newOptions.reconstruction, coordinator: self,
                              reframe: sizeChanged || oldOptions.covered != newOptions.covered || old?.focus != new.focus)
        for plugin in plugins { plugin.apply(old: old, new: new, options: newOptions) }
        if DEBUG_STAGE {
            for id in new.suspects.keys where realized.figures[id] == nil { StageDebug.warnOnce("no figure for \(id.rawValue)") }
            for id in new.evidence.keys where realized.evidenceProps[id] == nil { StageDebug.warnOnce("no prop for \(id.rawValue)") }
            for id in new.pieces.keys where realized.pieceProps[id] == nil { StageDebug.warnOnce("no prop for piece \(id.rawValue)") }
        }
    }

    /// The shot for a snapshot, with the two reveal beats the planner cannot see refined here.
    func shot(for snapshot: SceneSnapshot) -> CameraShot {
        let aspect = viewSize.x / max(viewSize.y, 1)
        let covered = options.covered
        let wing = ShotPlanner.activeWing(for: snapshot, layout: layout)
        switch snapshot.focus {
        case .reveal(.accused):
            if let a = snapshot.accused, layout.suspects[a] != nil {
                return ShotPlanner.shot(for: .suspect(a), layout: layout, aspect: aspect, covered: covered, wing: wing)
            }
        case .reveal(.restored):
            if let c = snapshot.culprit, let box = layout.suspects[c] {
                let caseBox = ShotPlanner.grown(layout.prizeHome, toAtLeast: [2.4, 2.4, 2.4], keepFloor: true)
                return ShotPlanner.frame([caseBox, box], yaw: 0, pitch: ShotPlanner.radians(10), fov: 32,
                                         aspect: aspect, covered: covered)
            }
        default:
            break
        }
        return ShotPlanner.shot(for: snapshot.focus, layout: layout, aspect: aspect, covered: covered, wing: wing)
    }

    // MARK: Accessibility

    private var accessibility: [SceneTarget: StageAccessibility] = [:]

    /// Names the interactable entities for VoiceOver.
    func label(_ new: [SceneTarget: StageAccessibility]) {
        guard new != accessibility else { return }
        accessibility = new
        for (target, entity) in realized.interactables {
            guard var component = entity.components[AccessibilityComponent.self] else { continue }
            let text = new[target]
            component.label = LocalizedStringResource(stringLiteral: text?.label ?? Realizer.Builder.label(for: target))
            if let value = text?.value, !value.isEmpty {
                component.value = LocalizedStringResource(stringLiteral: value)
            } else {
                component.value = nil
            }
            entity.components.set(component)
        }
    }

    // MARK: Turntable

    var turntableAllowed: Bool {
        switch snapshot?.focus {
        case .overview?, .room?: return true
        default: return false
        }
    }

    func setTurn(degrees: Float) {
        guard turntableAllowed else { return }
        turn = min(max(degrees, -25), 25)
        realized.dioramaRoot.orientation = simd_quatf(angle: turn * .pi / 180, axis: [0, 1, 0])
            * dioramaRestRotation
    }

    private lazy var dioramaRestRotation: simd_quatf = realized.dioramaRoot.orientation

    func resetTurn(animated: Bool) {
        guard turn != 0 else { return }
        turn = 0
        var t = realized.dioramaRoot.transform
        t.rotation = dioramaRestRotation
        if animated && !options.reduceMotion {
            realized.dioramaRoot.move(to: t, relativeTo: realized.dioramaRoot.parent, duration: 0.45,
                                      timingFunction: .easeOut)
        } else {
            realized.dioramaRoot.transform = t
        }
    }

    // MARK: Frames

    func tick(dt: Double) {
        clock += dt
        if let cut = pendingCut, clock >= cut.at {
            camera.go(to: cut.shot, cut: true)
            pendingCut = nil
        }
        let frozen = options.frozen
        reconstruction.tick(coordinator: self, dt: frozen ? 0 : dt)
        wings.tick(dt: frozen ? 0 : dt)
        camera.tick(dt: frozen ? 0 : dt)
        placeMoon(dt: dt)
        lights.tick(dt: dt, frozen: frozen)
        effects.tick(dt: dt, frozen: frozen)
        rewind.tick(dt: frozen ? 0 : dt)
        for plugin in plugins { plugin.update(deltaTime: frozen ? 0 : Float(dt)) }
        framesSinceStart += 1
        if !readyLogged, snapshot != nil, framesSinceStart >= 3, camera.isSettled || !frozen {
            readyLogged = true
            StageDebug.emit("ALIBI_STAGE_READY" + (sceneLabel.map { " \($0)" } ?? ""))
        }
        if DEBUG_STAGE {
            fpsFrames += 1
            fpsElapsed += dt
            if fpsElapsed >= 1 {
                lastFPS = Double(fpsFrames) / fpsElapsed
                StageDebug.emit(String(format: "ALIBI_FPS %.1f", lastFPS))
                fpsFrames = 0
                fpsElapsed = 0
            }
        }
    }

    // MARK: Moon

    /// The disc, under a clear sky. A storm has none (decision D36): `Effects` takes it out with the stars.
    private lazy var moon: Entity? = blueprint.theme.sky == .clear ? realized.root.findEntity(named: Sky.moonName) : nil
    /// 1 while the title holds the moon beside the wordmark, 0 while it hangs at rest; eased between.
    private var moonOnTitle: Float?
    /// The moon's place on the title, worked out once per framing (it reads the model's outline); `spot` is nil
    /// where the title has no place for a whole disc.
    private var moonSpot: (shot: CameraShot, size: SIMD2<Float>, covered: ShotPlanner.Covered, spot: Sky.MoonSpot?)?
    /// The model's geometry for that, kept only while the title shows.
    private var moonOutline: Sky.Outline?
    /// 1 while the disc is drawn, 0 while it is not; eased between, so it never pops.
    private var moonShown: Float?
    /// Whether the settled framing draws the disc, worked out once per framing.
    private var moonDrawn: (shot: CameraShot, size: SIMD2<Float>, onTitle: Bool, spot: Sky.MoonSpot?, drawn: Bool)?

    /// On the title the moon keeps its place on screen, clear of the wordmark and in open sky, whatever the
    /// framing and the camera's drift (decision D21). Every other shot sees it at rest in the sky. Wherever it
    /// is, it is drawn whole or not at all (decision D36): not on a title with no place for the whole disc, and
    /// not in a shot whose edge would cut it.
    private func placeMoon(dt: Double) {
        guard let moon, let snapshot, let shot = camera.rendered, viewSize.x > 1, viewSize.y > 1 else { return }
        let onTitle = snapshot.focus == .title
        let sudden = options.frozen || options.reduceMotion
        // The spot follows the title's settled framing, not the drift, and is kept while the title leaves.
        let settled = camera.destination
        if onTitle, moonSpot?.shot != settled || moonSpot?.size != viewSize || moonSpot?.covered != options.covered {
            let outline = moonOutline ?? Sky.outline(of: blueprint)
            moonOutline = outline
            let skyline = Sky.skyline(of: outline, shot: settled, viewSize: viewSize)
            moonSpot = (settled, viewSize, options.covered,
                        Sky.titleMoonSpot(viewSize: viewSize, covered: options.covered, skyline: skyline))
        }
        let spot = onTitle ? moonSpot?.spot : nil

        // Drawn or not, by the settled framing.
        if moonDrawn?.shot != settled || moonDrawn?.size != viewSize || moonDrawn?.onTitle != onTitle || moonDrawn?.spot != spot {
            moonDrawn = (settled, viewSize, onTitle, spot,
                         Sky.drawsMoon(blueprint.theme.sky, onTitle: onTitle, spot: spot, shot: settled, viewSize: viewSize))
        }
        let visible: Float = moonDrawn?.drawn == true ? 1 : 0
        var shown = moonShown ?? visible
        if sudden {
            shown = visible
        } else {
            shown += (visible - shown) * Float(min(dt / 0.12, 1))
            if abs(shown - visible) < 0.01 { shown = visible }
        }
        if shown != moonShown || moon.isEnabled != (shown > 0) {
            moonShown = shown
            moon.isEnabled = shown > 0
            if shown > 0, shown < 1 {
                moon.components.set(OpacityComponent(opacity: shown))
            } else {
                moon.components.remove(OpacityComponent.self)
            }
        }

        // A title with no place for the disc leaves it at rest, out of sight.
        let target: Float = onTitle && spot != nil ? 1 : 0
        var weight = moonOnTitle ?? target
        if weight == target, target == 0, moonOnTitle != nil {
            if !onTitle { moonOutline = nil }
            return
        }
        if sudden {
            weight = target
        } else {
            weight += (target - weight) * Float(min(dt / 0.18, 1))
            if abs(weight - target) < 0.002 { weight = target }
        }
        moonOnTitle = weight
        // Leaving the title, the disc eases home from the place it held there.
        let place = spot ?? moonSpot?.spot
        let pose = place.map { Sky.moonPose(title: weight, spot: $0, shot: shot, viewSize: viewSize) } ?? .rest
        moon.transform = Transform(scale: SIMD3(repeating: pose.scale), rotation: pose.rotation, translation: pose.position)
    }

    // MARK: Picking

    /// Targets along the last tap's ray, nearest first (diagnostics).
    private(set) var lastHits: [SceneTarget] = []

    /// Snap radius around small targets, in points (gives at least a 44 pt target).
    nonisolated static let snapRadius: Float = 26

    /// Resolves a tap at a point in view coordinates. Nil when the point is under a covered edge.
    func pick(_ point: SIMD2<Float>, in scene: RealityKit.Scene?) -> SceneTarget? {
        guard viewSize.x > 1, viewSize.y > 1 else { return nil }
        let ndc = ShotPlanner.ndc(viewPoint: point, viewSize: viewSize)
        let rect = ShotPlanner.visibleRect(options.covered)
        guard ndc.x >= rect.min.x, ndc.x <= rect.max.x, ndc.y >= rect.min.y, ndc.y <= rect.max.y else { return nil }
        let ray = camera.ray(through: point, viewSize: viewSize)
        var hits: [SceneTarget] = []
        if let scene {
            let raw = scene.raycast(origin: ray.origin, direction: ray.direction, length: 200,
                                    query: .all, mask: .all, relativeTo: nil)
            for hit in raw.sorted(by: { $0.distance < $1.distance }) {
                if let target = Self.interactable(above: hit.entity) { hits.append(target) }
            }
            lastHits = hits
        } else {
            hits = pureHits(origin: ray.origin, direction: ray.direction)
        }
        // An item or a container in a dark room is out of reach (D26): the tap falls through to its room.
        return Self.resolve(hits: hits.filter { !isInTheDark($0) }, snap: snapCandidate(near: point))
    }

    private func isInTheDark(_ target: SceneTarget) -> Bool {
        guard let dark = snapshot?.dark, !dark.isEmpty else { return false }
        return DarkRoomsDirector.darkRoom(of: target, dark: dark, layout: layout) != nil
    }

    /// Hit order: nearest suspect, evidence or piece of a torn item; else the snap candidate; else the nearest
    /// container, the other wing's proxy, or room, in that order; else background.
    static func resolve(hits: [SceneTarget], snap: SceneTarget?) -> SceneTarget {
        if let small = hits.first(where: { target in
            switch target {
            case .suspect, .evidence, .piece: true
            default: false
            }
        }) {
            return small
        }
        if let snap { return snap }
        if let container = hits.first(where: { if case .container = $0 { return true }; return false }) { return container }
        if let wing = hits.first(where: { if case .wing = $0 { return true }; return false }) { return wing }
        if let room = hits.first(where: { if case .room = $0 { return true }; return false }) { return room }
        return .background
    }

    static func interactable(above entity: Entity) -> SceneTarget? {
        var e: Entity? = entity
        while let current = e {
            if let c = current.components[InteractableComponent.self] { return c.target }
            e = current.parent
        }
        return nil
    }

    /// The suspect, evidence or container whose projected collision centre is nearest the point, within the
    /// snap radius.
    func snapCandidate(near point: SIMD2<Float>) -> SceneTarget? {
        var best: (SceneTarget, Float)?
        for (target, entity) in realized.interactables {
            switch target {
            case .suspect, .evidence, .piece, .container: break
            default: continue
            }
            guard entity.isEnabledInHierarchy, !isInTheDark(target),
                  let p = camera.project(entity.position(relativeTo: nil), viewSize: viewSize) else { continue }
            let d = simd_distance(p, point)
            if d <= Self.snapRadius, d < (best?.1 ?? .infinity) { best = (target, d) }
        }
        return best?.0
    }

    /// Ray against collision shapes approximated by spheres around each interactable (used without a scene).
    private func pureHits(origin: SIMD3<Float>, direction: SIMD3<Float>) -> [SceneTarget] {
        var found: [(SceneTarget, Float)] = []
        for (target, entity) in realized.interactables where entity.isEnabledInHierarchy {
            let bounds = entity.visualBounds(relativeTo: nil)
            let center = entity.position(relativeTo: nil)
            let radius = max(simd_length(bounds.extents) / 2, 0.15)
            let along = simd_dot(center - origin, direction)
            let closest = origin + direction * along
            if along > 0, simd_distance(closest, center) <= radius { found.append((target, along)) }
        }
        return found.sorted { $0.1 < $1.1 }.map(\.0)
    }
}

#if DEBUG
let DEBUG_STAGE = true
#else
let DEBUG_STAGE = false
#endif
