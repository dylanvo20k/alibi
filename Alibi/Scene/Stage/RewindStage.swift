// Scene/Stage/RewindStage.swift
// Draws a `RewindFrame`: each solid figure walks to where the suspect is known to have been, and a
// pale stand-in shows where they say they were (red once that story is contradicted). With no frame,
// every figure goes back to its own spot and the stand-ins hide.
import Foundation
import RealityKit
import UIKit
import simd

@MainActor final class RewindStage {
    /// Opacity of a stand-in at full strength.
    static let ghostOpacity: Float = 0.36
    /// Time constants of the glide and the fades, in seconds.
    static let moveTau: Double = 0.16
    static let fadeTau: Double = 0.1

    private struct Track {
        let entity: Entity
        var position: SIMD3<Float>
        var target: SIMD3<Float>
        var opacity: Float
        var targetOpacity: Float
    }

    private struct Cast {
        let actor: Entity                // the interactable figure node
        let rest: Transform              // its own transform, relative to its room
        let lift: Float                  // figure origin above its feet
        var solid: Track
        var claim: Track                 // pale stand-in for a claim
        var lie: Track                   // red stand-in for a contradicted claim
    }

    private let realized: RealizedScene
    private let layout: SceneLayout
    private var cast: [SuspectID: Cast] = [:]
    private(set) var frame: RewindFrame?

    init(realized: RealizedScene, layout: SceneLayout) {
        self.realized = realized
        self.layout = layout
    }

    var isActive: Bool { frame != nil }

    // MARK: Applying

    func apply(_ new: RewindFrame?, frozen: Bool) {
        guard new != frame else { return }
        let wasActive = frame != nil
        frame = new
        guard let new else {
            if wasActive { restore() }
            return
        }
        prepareIfNeeded()
        for (id, figure) in new.figures {
            guard var c = cast[id] else { continue }
            if let room = figure.solidRoom, let floor = RewindSpots.floor(in: room, slot: figure.slot, layout: layout) {
                c.solid.target = floor + [0, c.lift, 0]
                c.solid.targetOpacity = 1
            } else {
                c.solid.targetOpacity = 0
            }
            let ghostRoom = figure.ghostRoom
            let ghostAt = ghostRoom.flatMap { RewindSpots.floor(in: $0, slot: figure.slot, layout: layout) }
                .map { $0 + [0, c.lift, 0] }
            let contradicted = figure.status == .contradicted
            for keyPath in [\Cast.claim, \Cast.lie] {
                let wanted = (keyPath == \Cast.lie) == contradicted
                if let ghostAt, wanted {
                    c[keyPath: keyPath].target = ghostAt
                    c[keyPath: keyPath].targetOpacity = Self.ghostOpacity
                } else {
                    c[keyPath: keyPath].targetOpacity = 0
                }
            }
            if !wasActive {
                // Entering the rewind: start each figure from where it stands now.
                c.solid.position = c.actor.position(relativeTo: realized.dioramaRoot)
                c.solid.opacity = 1
            }
            cast[id] = c
        }
        if frozen { settle() }
        writeAll()
    }

    func tick(dt: Double) {
        guard frame != nil, dt > 0 else { return }
        let move = Float(1 - exp(-dt / Self.moveTau))
        let fade = Float(1 - exp(-dt / Self.fadeTau))
        for (id, var c) in cast {
            for keyPath in [\Cast.solid, \Cast.claim, \Cast.lie] {
                var t = c[keyPath: keyPath]
                // Something faded out jumps straight to its next spot instead of gliding there.
                if t.opacity < 0.02 { t.position = t.target } else { t.position += (t.target - t.position) * move }
                t.opacity += (t.targetOpacity - t.opacity) * fade
                c[keyPath: keyPath] = t
            }
            cast[id] = c
        }
        writeAll()
    }

    // MARK: Private

    private func settle() {
        for (id, var c) in cast {
            for keyPath in [\Cast.solid, \Cast.claim, \Cast.lie] {
                c[keyPath: keyPath].position = c[keyPath: keyPath].target
                c[keyPath: keyPath].opacity = c[keyPath: keyPath].targetOpacity
            }
            cast[id] = c
        }
    }

    private func writeAll() {
        let root = realized.dioramaRoot
        let facing = simd_quatf(angle: 0, axis: [0, 1, 0])
        for c in cast.values {
            c.actor.setPosition(c.solid.position, relativeTo: root)
            c.actor.setOrientation(facing, relativeTo: root)
            c.actor.components.set(OpacityComponent(opacity: max(0, min(1, c.solid.opacity))))
            c.actor.isEnabled = c.solid.opacity > 0.01 || c.solid.targetOpacity > 0
            for ghost in [c.claim, c.lie] {
                ghost.entity.position = ghost.position
                ghost.entity.components.set(OpacityComponent(opacity: max(0, min(1, ghost.opacity))))
                ghost.entity.isEnabled = ghost.opacity > 0.01 || ghost.targetOpacity > 0
            }
        }
    }

    private func restore() {
        for c in cast.values {
            c.actor.transform = c.rest
            c.actor.components.remove(OpacityComponent.self)
            c.actor.isEnabled = true
            c.claim.entity.isEnabled = false
            c.lie.entity.isEnabled = false
        }
        for id in cast.keys {
            cast[id]?.claim.opacity = 0
            cast[id]?.lie.opacity = 0
        }
    }

    private func prepareIfNeeded() {
        guard cast.isEmpty else { return }
        let root = realized.dioramaRoot
        for (id, rig) in realized.figures {
            guard let actor = rig.parent else { continue }
            let rest = actor.transform
            let here = actor.position(relativeTo: root)
            let lift = rest.translation.y
            let claim = Self.ghost(of: actor, color: .paper, name: "rewind.\(id.rawValue).claim")
            let lie = Self.ghost(of: actor, color: .alarm, name: "rewind.\(id.rawValue).lie")
            root.addChild(claim)
            root.addChild(lie)
            func track(_ e: Entity, _ opacity: Float) -> Track {
                Track(entity: e, position: here, target: here, opacity: opacity, targetOpacity: opacity)
            }
            cast[id] = Cast(actor: actor, rest: rest, lift: lift, solid: track(actor, 1),
                            claim: track(claim, 0), lie: track(lie, 0))
        }
    }

    /// A still copy of a figure in one flat colour, with nothing that animates or takes taps.
    private static func ghost(of actor: Entity, color: PaletteColor, name: String) -> Entity {
        let copy = actor.clone(recursive: true)
        copy.name = name
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: StageMaterials.uiColor(color))
        material.emissiveColor = .init(color: StageMaterials.uiColor(color))
        material.emissiveIntensity = 0.45
        material.roughness = 0.9
        func strip(_ e: Entity) {
            e.components.remove(FigureComponent.self)
            e.components.remove(InteractableComponent.self)
            e.components.remove(InputTargetComponent.self)
            e.components.remove(CollisionComponent.self)
            e.components.remove(AccessibilityComponent.self)
            if var model = e.components[ModelComponent.self] {
                model.materials = model.materials.map { _ in material }
                e.components.set(model)
            }
            e.components.set(DynamicLightShadowComponent(castsShadow: false))
            for child in e.children { strip(child) }
        }
        strip(copy)
        copy.transform.rotation = simd_quatf(angle: 0, axis: [0, 1, 0])
        copy.isEnabled = false
        return copy
    }
}
