// Scene/Stage/Effects.swift
import Foundation
import RealityKit
import UIKit
import simd

/// Evidence glints and tags, the examine lift, the presented prop, the prize reveal and particles; and the
/// storm's sky (decision D36): cloud in place of the stars and the moon.
/// At most three particle emitters exist: burst (caught beat and prize), sweat, dust. Lids, drawers and doors,
/// the hiding place's included, belong to `OpeningsPlugin`.
@MainActor final class Effects {
    private let scene: RealizedScene
    private let layout: SceneLayout
    private let materials: StageMaterials

    private var propRest: [EvidenceID: Transform] = [:]
    private var glints: [EvidenceID: Entity] = [:]
    private var tags: [EvidenceID: Entity] = [:]
    /// The same pair for each piece of a torn item (D33): it glints until taken, then carries a tag.
    private var pieceGlints: [PieceID: Entity] = [:]
    private var pieceTags: [PieceID: Entity] = [:]
    private var examining: EvidenceID?
    private var examineAngle: Float = 0
    private var presentedEntity: Entity?
    private var presentedToken: UUID?
    private var presentedAge: Double = 0
    private var presentedRest: SIMD3<Float> = .zero
    private var prizeRest: Transform?
    private var prizeLocation: PrizeLocation = .hidden
    private var clock: Double = 0

    let burst = Entity()
    let sweat = Entity()
    let dust = Entity()
    private var sweatTarget: SuspectID?

    init(scene: RealizedScene, layout: SceneLayout, materials: StageMaterials) {
        self.scene = scene
        self.layout = layout
        self.materials = materials
        for (id, prop) in scene.evidenceProps { propRest[id] = prop.transform }
        prizeRest = scene.prize?.transform
        scene.prize?.isEnabled = false
        buildGlints()
        buildParticles()
        buildSky()
    }

    // MARK: Evidence

    private func buildGlints() {
        let sparkleMaterial = materials.material(MaterialSpec(color: .brass, finish: .unlit))
        let tagMaterial = materials.material(MaterialSpec(color: .paper, finish: .matte))
        let bar = MeshResource.generateBox(size: [0.11, 0.018, 0.004])
        let tagMesh = MeshResource.generateBox(size: [0.07, 0.045, 0.006])
        /// A sparkle and a paper tag on one prop. `name` is the item's or the piece's ID.
        func mark(_ prop: Entity, _ name: String, index: Int) -> (glint: Entity, tag: Entity) {
            let top = prop.visualBounds(relativeTo: prop).max.y
            let glint = Entity()
            glint.name = "stage.glint.\(name)"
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

            let tag = Entity()
            tag.name = "stage.tag.\(name)"
            tag.components.set(ModelComponent(mesh: tagMesh, materials: [tagMaterial]))
            tag.position = [0.08, top + 0.03, 0.05]
            tag.orientation = simd_quatf(angle: -0.3, axis: [0, 0, 1])
            tag.isEnabled = false
            prop.addChild(tag)
            return (glint, tag)
        }
        for (index, (id, prop)) in scene.evidenceProps.sorted(by: { $0.key.rawValue < $1.key.rawValue }).enumerated() {
            let made = mark(prop, id.rawValue, index: index)
            glints[id] = made.glint
            tags[id] = made.tag
        }
        // The pieces of torn items glint like items, after them in phase.
        for (index, (id, prop)) in scene.pieceProps.sorted(by: { $0.key.rawValue < $1.key.rawValue }).enumerated() {
            let made = mark(prop, id.rawValue, index: scene.evidenceProps.count + index)
            pieceGlints[id] = made.glint
            pieceTags[id] = made.tag
        }
    }

    /// A piece of a torn item glints until it is taken, then carries a tag, like an item (D33).
    func apply(pieces: [PieceID: EvidenceVisual]) {
        for id in scene.pieceProps.keys {
            let taken = pieces[id] == .collected
            pieceGlints[id]?.isEnabled = !taken
            pieceTags[id]?.isEnabled = taken
        }
    }

    func apply(evidence: [EvidenceID: EvidenceVisual], frozen: Bool) {
        var nowExamining: EvidenceID?
        for (id, prop) in scene.evidenceProps {
            let state = evidence[id] ?? .undiscovered
            glints[id]?.isEnabled = state != .collected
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

    // MARK: Prize

    func apply(prize: PrizeLocation, frozen: Bool) {
        guard prize != prizeLocation else { return }
        let previous = prizeLocation
        prizeLocation = prize
        guard let entity = scene.prize, let rest = prizeRest else { return }
        switch prize {
        case .hidden:
            entity.isEnabled = false
            entity.transform = rest
        case .risingFromHide:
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
            let world = layout.prizeHome.center + [0, layout.prizeHome.size.y * 0.1, 0]
            entity.setPosition(world, relativeTo: scene.root)
            if previous == .hidden, !frozen { fireBurst(at: world, color: .lampWarm) }
        }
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
        b.mainEmitter.color = .constant(.single(StageMaterials.uiColor(.brass, theme: scene.theme)))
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
        s.mainEmitter.color = .constant(.single(StageMaterials.uiColor(.moon, theme: scene.theme)))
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
        d.mainEmitter.color = .constant(.single(StageMaterials.uiColor(.lampWarm, theme: scene.theme, alpha: 0.6)))
        dust.components.set(d)
        dust.name = "stage.dust"
        dust.position = layout.prizeHome.center + [0, 0.8, 0]
        scene.root.addChild(dust)
    }

    func fireBurst(at world: SIMD3<Float>, color: PaletteColor) {
        guard var b = burst.components[ParticleEmitterComponent.self] else { return }
        burst.setPosition(world, relativeTo: nil)
        b.mainEmitter.color = .constant(.single(StageMaterials.uiColor(color, theme: scene.theme)))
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

    // MARK: Sky (decision D36)

    /// The storm's cloud: every band in one mesh, so the whole sky is one draw. Nil under a clear sky.
    private(set) var cloud: Entity?

    /// A theme chooses its sky. Clear: the stars and the moon the blueprint carries, untouched. Storm: neither
    /// is drawn, and low bands of cloud hang in their place, unlit, in the theme's night colours. The cloud
    /// lives under the sky node, outside the diorama, so the turntable never spins it. It takes the place of
    /// two draws (the stars, the disc) with one.
    private func buildSky() {
        guard scene.theme.sky == .storm, let sky = scene.root.findEntity(named: Sky.skyName) else { return }
        sky.findEntity(named: Sky.starsName)?.isEnabled = false
        sky.findEntity(named: Sky.moonName)?.isEnabled = false
        // One mesh for all the bands; each band's vertices point at its own colour in a strip of swatches.
        let bands = Sky.cloudMeshes()
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], swatches: [SIMD2<Float>] = []
        var indices: [UInt32] = []
        for (index, band) in bands.enumerated() {
            let base = UInt32(positions.count)
            positions += band.positions
            normals += band.normals
            swatches += [SIMD2<Float>](repeating: [(Float(index) + 0.5) / Float(bands.count), 0.5], count: band.positions.count)
            indices += band.indices.map { $0 + base }
        }
        var descriptor = MeshDescriptor(name: Sky.cloudName)
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(swatches)
        descriptor.primitives = .triangles(indices)
        guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return }
        // Not tone mapped: the cloud is drawn in exactly the palette's colours, like the night behind it.
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        let tones = bands.indices.map { Palette.cloud(band: $0, theme: scene.theme) }
        if let image = Self.swatches(tones),
           let texture = try? TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .none)) {
            material.color = .init(tint: .white, texture: .init(texture))
        } else {
            // No texture: every band in the middle one's colour.
            let tone = tones[tones.count / 2]
            material.color = .init(tint: UIColor(red: CGFloat(tone.x), green: CGFloat(tone.y), blue: CGFloat(tone.z), alpha: 1))
        }
        let cloud = Entity()
        cloud.name = Sky.cloudName
        cloud.components.set(ModelComponent(mesh: mesh, materials: [material]))
        cloud.components.set(DynamicLightShadowComponent(castsShadow: false))
        sky.addChild(cloud)
        self.cloud = cloud
    }

    /// A strip of flat sRGB swatches, one per colour, left to right (drawn at launch, no image file).
    static func swatches(_ colours: [SIMD3<Float>], side: Int = 8) -> CGImage? {
        guard !colours.isEmpty else { return nil }
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: side * colours.count, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for (index, c) in colours.enumerated() {
            let components = [CGFloat(c.x), CGFloat(c.y), CGFloat(c.z), 1]
            guard let colour = CGColor(colorSpace: space, components: components) else { return nil }
            context.setFillColor(colour)
            context.fill(CGRect(x: index * side, y: 0, width: side, height: side))
        }
        return context.makeImage()
    }

    // MARK: Per frame

    func tick(dt: Double, frozen: Bool) {
        clock += dt
        for glint in Array(glints.values) + Array(pieceGlints.values) where glint.isEnabled {
            let phase = glint.components[GlintComponent.self]?.phase ?? 0
            if frozen {
                glint.transform.scale = .one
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
