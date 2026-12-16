// Scene/Stage/FlashlightRig.swift
import Foundation
import RealityKit
import UIKit
import simd

/// Flashlight search. While the player looks around rooms, the lamps go down and a spot beam follows
/// the finger. Undiscovered props keep their glint hidden until the beam has rested on them, then
/// sparkle once and glint as usual. VoiceOver users (and anyone using the evidence list) are never
/// blocked: with VoiceOver running the rig stands aside, and examining from the list reveals the prop.
@MainActor final class FlashlightRig {
    private let scene: RealizedScene
    private let layout: SceneLayout
    let beam = Entity()
    private let sparkle = Entity()

    private(set) var exposure = FlashlightExposure()
    /// True while the beam is on (search focus, feature on, investigation or briefing).
    private(set) var isActive = false
    /// True while the feature conceals glints at all (it may conceal without the beam, e.g. at a suspect).
    private(set) var isConcealing = false

    /// Where the beam points, in NDC. Eased towards `aimTarget` each frame.
    private var aim: SIMD2<Float> = .zero
    private var aimTarget: SIMD2<Float> = .zero
    private var touching = false
    private var touchedSinceFocus = false
    private var level: Float = 0
    private var lastFocus: CameraFocus?
    private var restNDC: SIMD2<Float> = .zero
    private var clock: Double = 0
    private var undiscovered: Set<EvidenceID> = []
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    static let baseIntensity: Float = 26000

    init(scene: RealizedScene, layout: SceneLayout) {
        self.scene = scene
        self.layout = layout
        beam.name = "stage.flashlight"
        beam.components.set(SpotLightComponent(color: StageMaterials.uiColor(.paper), intensity: 0,
                                               innerAngleInDegrees: FlashlightSearch.innerDegrees,
                                               outerAngleInDegrees: FlashlightSearch.outerDegrees,
                                               attenuationRadius: 8))
        beam.isEnabled = false
        scene.root.addChild(beam)

        var s = ParticleEmitterComponent()
        s.emitterShape = .sphere
        s.emitterShapeSize = [0.04, 0.04, 0.04]
        s.speed = 0.35
        s.isEmitting = false
        s.burstCount = 28
        s.mainEmitter.lifeSpan = 0.7
        s.mainEmitter.size = 0.009
        s.mainEmitter.color = .constant(.single(StageMaterials.uiColor(.paper)))
        sparkle.components.set(s)
        sparkle.name = "stage.flashlight.sparkle"
        scene.root.addChild(sparkle)
    }

    // MARK: State from the snapshot

    func apply(_ snapshot: SceneSnapshot, options: StageOptions, effects: Effects) {
        if snapshot.focus == .title { exposure.reset() }
        let enabled = options.flashlight && !UIAccessibility.isVoiceOverRunning
        undiscovered = Set(snapshot.evidence.compactMap { $0.value == .undiscovered ? $0.key : nil })
        // Found some other way (the list, an examine): stop hiding it.
        for (id, visual) in snapshot.evidence where visual != .undiscovered { exposure.markRevealed(id) }
        isConcealing = enabled
        effects.concealed = enabled ? undiscovered.subtracting(exposure.revealed) : []

        let wasActive = isActive
        isActive = enabled && FlashlightSearch.isSearchFocus(snapshot)
        restNDC = Self.rest(in: ShotPlanner.visibleRect(options.covered))
        if isActive && (!wasActive || snapshot.focus != lastFocus) {
            touchedSinceFocus = false
            aimTarget = restNDC
            if !wasActive { aim = restNDC }
        }
        lastFocus = snapshot.focus
        beam.isEnabled = isActive || level > 0.01
        if options.frozen, isActive { level = 1 }
    }

    /// The middle of the visible part of the view, a little low (where the floor and the props are).
    static func rest(in rect: (min: SIMD2<Float>, max: SIMD2<Float>)) -> SIMD2<Float> {
        let c = (rect.min + rect.max) / 2
        return [c.x, c.y - (rect.max.y - rect.min.y) * 0.12]
    }

    // MARK: Touch

    /// The finger is at `point` (view coordinates). Returns false when the beam is off.
    @discardableResult
    func point(at viewPoint: SIMD2<Float>, viewSize: SIMD2<Float>) -> Bool {
        guard isActive, viewSize.x > 1, viewSize.y > 1 else { return false }
        aimTarget = ShotPlanner.ndc(viewPoint: viewPoint, viewSize: viewSize)
        touching = true
        touchedSinceFocus = true
        return true
    }

    func release() { touching = false }

    // MARK: Per frame

    func tick(dt: Double, camera: CameraRig, viewSize: SIMD2<Float>, frozen: Bool, effects: Effects) {
        clock += dt
        let fdt = Float(frozen ? 0 : dt)
        #if DEBUG
        if isActive, !touchedSinceFocus, let demo = Self.demoAim(clock: clock, rest: restNDC) { aimTarget = demo }
        #endif
        let wanted: Float = isActive ? (touching ? 1 : 0.85) : 0
        level = frozen ? wanted : level + (wanted - level) * (1 - exp(-8 * fdt))
        beam.isEnabled = level > 0.01
        guard beam.isEnabled, viewSize.x > 1, viewSize.y > 1 else { return }

        let k = frozen ? 1 : 1 - exp(-16 * fdt)
        aim += (aimTarget - aim) * k
        let shot = camera.rendered ?? camera.live
        let ray = ShotPlanner.ray(throughNDC: aim, shot: shot, aspect: viewSize.x / viewSize.y)
        let b = FlashlightSearch.beam(rayOrigin: ray.origin, rayDirection: ray.direction, cameraDistance: shot.distance)
        beam.look(at: b.origin + b.direction, from: b.origin, relativeTo: nil, forward: .negativeZ)
        if var spot = beam.components[SpotLightComponent.self] {
            spot.intensity = Self.baseIntensity * level * (b.range / 6)
            spot.attenuationRadius = b.range
            beam.components.set(spot)
        }

        guard isActive, !frozen else { return }
        var light: [EvidenceID: Float] = [:]
        for id in undiscovered where !exposure.revealed.contains(id) {
            guard let prop = scene.evidenceProps[id] else { continue }
            let center = prop.visualBounds(relativeTo: nil).center
            light[id] = FlashlightSearch.illumination(of: center, by: b) * level
        }
        for id in exposure.step(dt: fdt, light: light) {
            reveal(id, effects: effects)
        }
    }

    private func reveal(_ id: EvidenceID, effects: Effects) {
        effects.concealed.remove(id)
        effects.popGlint(id)
        if let at = effects.glintPosition(id), var s = sparkle.components[ParticleEmitterComponent.self] {
            sparkle.setPosition(at, relativeTo: nil)
            s.burst()
            sparkle.components.set(s)
        }
        haptic.impactOccurred(intensity: 0.6)
        StageDebug.emit("ALIBI_FLASHLIGHT_REVEAL \(id.rawValue)")
    }

    #if DEBUG
    /// `-AlibiFlashlightAim x,y` holds the beam at an NDC point; `-AlibiFlashlightSweep YES` sweeps it slowly
    /// across the view. Both stop at the first touch. For screenshots without a finger.
    private static let demo: (aim: SIMD2<Float>?, sweep: Bool) = {
        let d = UserDefaults.standard
        let parts = (d.string(forKey: "AlibiFlashlightAim") ?? "").split(separator: ",").compactMap { Float($0) }
        return (parts.count == 2 ? SIMD2(parts[0], parts[1]) : nil, d.bool(forKey: "AlibiFlashlightSweep"))
    }()

    private static func demoAim(clock: Double, rest: SIMD2<Float>) -> SIMD2<Float>? {
        if let aim = demo.aim { return aim }
        guard demo.sweep else { return nil }
        let t = Float(clock)
        return rest + [0.7 * sin(t * 0.55), 0.35 * sin(t * 1.1)]
    }
    #endif
}
