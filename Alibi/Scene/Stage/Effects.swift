// Scene/Stage/Effects.swift
import Foundation
import RealityKit
import UIKit
import simd

/// Evidence glints and tags, the examine lift, the presented prop, the lens reveal and particles.
/// At most three particle emitters exist: burst (caught beat and lens), sweat, dust.
@MainActor final class Effects {
    private let scene: RealizedScene
    private let layout: SceneLayout
    private let materials: StageMaterials

    private var propRest: [EvidenceID: Transform] = [:]
    private var glints: [EvidenceID: Entity] = [:]
    private var tags: [EvidenceID: Entity] = [:]
    private var examining: EvidenceID?
    private var examineAngle: Float = 0
    private var presentedEntity: Entity?
    private var presentedToken: UUID?
    private var presentedAge: Double = 0
    private var presentedRest: SIMD3<Float> = .zero
    private var lidRest: Transform?
    private var lensRest: Transform?
    private var lensLocation: LensLocation = .hidden
    private var lensAge: Double = 10
    private var clock: Double = 0
    private var lastEvidence: [EvidenceID: EvidenceVisual] = [:]
    /// Flashlight search: undiscovered props whose glint stays hidden until the beam finds them.
    var concealed: Set<EvidenceID> = [] {
        didSet { if concealed != oldValue { refreshGlints() } }
    }

    let burst = Entity()
    let sweat = Entity()
    let dust = Entity()
    private var sweatTarget: SuspectID?

    init(scene: RealizedScene, layout: SceneLayout, materials: StageMaterials) {
        self.scene = scene
        self.layout = layout
        self.materials = materials
        for (id, prop) in scene.evidenceProps { propRest[id] = prop.transform }
        lidRest = scene.lensBoxLid?.transform
        lensRest = scene.lens?.transform
        scene.lens?.isEnabled = false
        buildGlints()
        buildParticles()
    }

    // MARK: Evidence

    private func buildGlints() {
        let sparkleMaterial = materials.material(MaterialSpec(color: .brass, finish: .unlit))
        let tagMaterial = materials.material(MaterialSpec(color: .paper, finish: .matte))
        let bar = MeshResource.generateBox(size: [0.11, 0.018, 0.004])
        let tagMesh = MeshResource.generateBox(size: [0.07, 0.045, 0.006])
        for (index, (id, prop)) in scene.evidenceProps.sorted(by: { $0.key.rawValue < $1.key.rawValue }).enumerated() {
            let top = prop.visualBounds(relativeTo: prop).max.y
            let glint = Entity()
            glint.name = "stage.glint.\(id.rawValue)"
            for angle in [Float.pi / 4, -Float.pi / 4] {
                let arm = Entity()
                arm.components.set(ModelComponent(mesh: bar, materials: [sparkleMaterial]))
                arm.orientation = simd_quatf(angle: angle, axis: [0, 0, 1])
                arm.components.set(DynamicLightShadowComponent(castsShadow: false))
                glint.addChild(arm)
            }
            glint.position = [0, top + 0.12, 0]
            glint.components.set(GlintComponent(phase: Double(index) * 0.9))
            glint.components.set(OpacityComponent(opacity: 1))
            prop.addChild(glint)
            glints[id] = glint

            let tag = Entity()
            tag.name = "stage.tag.\(id.rawValue)"
            tag.components.set(ModelComponent(mesh: tagMesh, materials: [tagMaterial]))
            tag.position = [0.08, top + 0.03, 0.05]
            tag.orientation = simd_quatf(angle: -0.3, axis: [0, 0, 1])
            tag.isEnabled = false
            prop.addChild(tag)
            tags[id] = tag
        }
    }

    func apply(evidence: [EvidenceID: EvidenceVisual], frozen: Bool) {
        var nowExamining: EvidenceID?
        lastEvidence = evidence
        for (id, prop) in scene.evidenceProps {
            let state = evidence[id] ?? .undiscovered
            glints[id]?.isEnabled = state != .collected && !concealed.contains(id)
            tags[id]?.isEnabled = state == .collected
            if state == .examining { nowExamining = id }
            if state != .examining, let rest = propRest[id], examining == id {
                if frozen { prop.transform = rest } else { prop.move(to: rest, relativeTo: prop.parent, duration: 0.4) }
            }
        }
        if let id = nowExamining, id != examining, let prop = scene.evidenceProps[id], let rest = propRest[id] {
            examineAngle = 0
            var lifted = rest
            lifted.translation.y += 0.1
            if frozen { prop.transform = lifted } else { prop.move(to: lifted, relativeTo: prop.parent, duration: 0.6) }
        }
        examining = nowExamining
    }

    private func refreshGlints() {
        for id in scene.evidenceProps.keys {
            let state = lastEvidence[id] ?? .undiscovered
            glints[id]?.isEnabled = state != .collected && !concealed.contains(id)
        }
    }

    private var poppedAt: [ObjectIdentifier: Double] = [:]

    /// The glint bursts open (flashlight found it) before settling into its slow shimmer.
    func popGlint(_ id: EvidenceID) {
        guard let glint = glints[id] else { return }
        poppedAt[ObjectIdentifier(glint)] = clock
    }

    /// Where a prop's glint sits, in world space (the flashlight sparkles there when it finds the prop).
    func glintPosition(_ id: EvidenceID) -> SIMD3<Float>? {
        glints[id]?.position(relativeTo: nil)
    }

    // MARK: Presented prop

    func apply(presented: PresentedProp?, frozen: Bool) {
        guard presented?.token != presentedToken else { return }
        presentedEntity?.removeFromParent()
        presentedEntity = nil
        presentedToken = presented?.token
        guard let presented, let box = layout.suspects[presented.to] else { return }
        let copy: Entity
        if let id = presented.evidence, let prop = scene.evidenceProps[id] {
            copy = prop.clone(recursive: true)
            copy.children.filter { $0.name.hasPrefix("stage.") }.forEach { $0.removeFromParent() }
            copy.components.remove(InteractableComponent.self)
            copy.components.remove(CollisionComponent.self)
            copy.components.remove(InputTargetComponent.self)
        } else {
            copy = Entity()
            let card = MeshResource.generateBox(size: [0.22, 0.16, 0.01])
            copy.components.set(ModelComponent(mesh: card,
                                               materials: [materials.material(MaterialSpec(color: .paper, finish: .matte))]))
        }
        copy.name = "stage.presented"
        let base = SIMD3<Float>(box.center.x, box.center.y - box.size.y / 2 + box.size.y * 0.62,
                                box.center.z + box.size.z / 2 + 0.45)
        presentedRest = base
        copy.position = base
        copy.transform.scale = frozen ? .one : .init(repeating: 0.01)
        scene.root.addChild(copy)
        presentedEntity = copy
        presentedAge = frozen ? 10 : 0
    }

    // MARK: Lens

    func apply(lens: LensLocation, focus: CameraFocus, frozen: Bool) {
        let lidOpen: Bool = {
            if lens != .hidden { return true }
            if case .reveal(let beat) = focus { return beat.rawValue >= RevealBeat.archive.rawValue }
            return false
        }()
        if let lid = scene.lensBoxLid, let rest = lidRest {
            var target = rest
            if lidOpen {
                target.translation.y += 0.18
                target.rotation = rest.rotation * simd_quatf(angle: -0.9, axis: [1, 0, 0])
            }
            if lid.transform != target {
                if frozen { lid.transform = target } else { lid.move(to: target, relativeTo: lid.parent, duration: 0.7) }
            }
        }
        guard lens != lensLocation else { return }
        let previous = lensLocation
        lensLocation = lens
        guard let entity = scene.lens, let rest = lensRest else { return }
        switch lens {
        case .hidden:
            entity.isEnabled = false
            entity.transform = rest
        case .risingFromBox:
            entity.isEnabled = true
            var risen = rest
            risen.translation.y += 0.45
            if frozen {
                entity.transform = risen
            } else {
                entity.transform = rest
                entity.move(to: risen, relativeTo: entity.parent, duration: 1.2, timingFunction: .easeOut)
                fireBurst(at: entity.position(relativeTo: nil) + [0, 0.3, 0], color: .brass)
            }
        case .onDisplay:
            entity.isEnabled = true
            let world = layout.displayCase.center + [0, layout.displayCase.size.y * 0.1, 0]
            entity.setPosition(world, relativeTo: scene.root)
            if previous == .hidden, !frozen { fireBurst(at: world, color: .lampWarm) }
        }
        lensAge = 0
    }

    // MARK: Particles

    private func buildParticles() {
        var b = ParticleEmitterComponent()
        b.emitterShape = .sphere
        b.emitterShapeSize = [0.08, 0.08, 0.08]
        b.speed = 0.9
        b.isEmitting = false
        b.burstCount = 90
        b.mainEmitter.lifeSpan = 0.8
        b.mainEmitter.size = 0.018
        b.mainEmitter.color = .constant(.single(StageMaterials.uiColor(.brass)))
        burst.components.set(b)
        burst.name = "stage.burst"
        scene.root.addChild(burst)

        var s = ParticleEmitterComponent()
        s.emitterShape = .point
        s.speed = 0.05
        s.isEmitting = false
        s.mainEmitter.birthRate = 1.2
        s.mainEmitter.lifeSpan = 0.9
        s.mainEmitter.size = 0.012
        s.mainEmitter.acceleration = [0, -1.2, 0]
        s.mainEmitter.color = .constant(.single(StageMaterials.uiColor(.moon)))
        sweat.components.set(s)
        sweat.name = "stage.sweat"
        scene.root.addChild(sweat)

        var d = ParticleEmitterComponent()
        d.emitterShape = .box
        d.emitterShapeSize = [0.6, 1.6, 0.6]
        d.speed = 0.02
        d.isEmitting = false
        d.mainEmitter.birthRate = 12
        d.mainEmitter.lifeSpan = 4
        d.mainEmitter.size = 0.004
        d.mainEmitter.color = .constant(.single(StageMaterials.uiColor(.lampWarm, alpha: 0.6)))
        dust.components.set(d)
        dust.name = "stage.dust"
        dust.position = layout.displayCase.center + [0, 0.8, 0]
        scene.root.addChild(dust)
    }

    func fireBurst(at world: SIMD3<Float>, color: PaletteColor) {
        guard var b = burst.components[ParticleEmitterComponent.self] else { return }
        burst.setPosition(world, relativeTo: nil)
        b.mainEmitter.color = .constant(.single(StageMaterials.uiColor(color)))
        b.burst()
        burst.components.set(b)
    }

    func caughtBurst(on suspect: SuspectID) {
        guard let box = layout.suspects[suspect] else { return }
        fireBurst(at: box.center + [0, box.size.y * 0.35, 0.1], color: .brass)
    }

    func apply(snapshot: SceneSnapshot, frozen: Bool) {
        // Sweat on the selected nervous figure.
        let nervous = snapshot.suspects.first { $0.value.isSelected && $0.value.mood == .nervous }?.key
        if var s = sweat.components[ParticleEmitterComponent.self] {
            s.isEmitting = nervous != nil && !frozen
            sweat.components.set(s)
        }
        if let nervous, let box = layout.suspects[nervous] {
            sweat.position = box.center + [0.12, box.size.y * 0.42, 0.1]
        }
        sweatTarget = nervous
        if var d = dust.components[ParticleEmitterComponent.self] {
            let on: Bool = {
                switch snapshot.lighting {
                case .gala, .interrogation: return true
                default: return false
                }
            }()
            d.isEmitting = on && !frozen
            dust.components.set(d)
        }
    }

    // MARK: Per frame

    func tick(dt: Double, frozen: Bool) {
        clock += dt
        for glint in glints.values where glint.isEnabled {
            let phase = glint.components[GlintComponent.self]?.phase ?? 0
            if frozen {
                glint.transform.scale = .one
                glint.components.set(OpacityComponent(opacity: 1))
            } else if let at = poppedAt[ObjectIdentifier(glint)], clock - at < 0.9 {
                let u = Float((clock - at) / 0.9)
                let size = 1.7 * sin(min(u * 2.2, 1) * .pi / 2) * (1 - 0.45 * u)
                glint.transform.scale = .init(repeating: max(size, 0.01))
                glint.orientation = simd_quatf(angle: Float(clock * 3 + phase), axis: [0, 0, 1])
                glint.components.set(OpacityComponent(opacity: 1))
            } else {
                let w = Float(0.5 + 0.5 * sin((clock + phase) * 2 * .pi / 2.2))
                let pulse = w * w * w
                glint.transform.scale = .init(repeating: 0.35 + 0.75 * pulse)
                glint.orientation = simd_quatf(angle: Float(clock * 0.8 + phase), axis: [0, 0, 1])
                glint.components.set(OpacityComponent(opacity: 0.25 + 0.75 * pulse))
            }
        }
        if let id = examining, let prop = scene.evidenceProps[id], !frozen, let rest = propRest[id] {
            examineAngle += Float(dt) * 20 * .pi / 180
            prop.orientation = rest.rotation * simd_quatf(angle: examineAngle, axis: [0, 1, 0])
        }
        if let copy = presentedEntity, presentedAge < 0.5 {
            presentedAge += dt
            let u = Float(min(presentedAge / 0.3, 1))
            let overshoot = 1 + 0.15 * sin(u * .pi) * (1 - u * 0.5)
            copy.transform.scale = .init(repeating: max(u * overshoot, 0.01))
            copy.position = presentedRest + [0, 0.05 * Float(sin(Double(u) * .pi)), 0]
        }
    }
}
