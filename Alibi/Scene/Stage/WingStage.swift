// Scene/Stage/WingStage.swift
// One wing is active (PLAN-GAME 4.5): its full subtree, lamps and hit targets are enabled; every other wing
// shows its proxy instead. A switch happens at the midpoint of the camera's move, so the wing never pops in
// while it is on screen. A diorama with one wing has no proxy and nothing to cull. Owned by KIT.
//
// Wide shots of two wings (decision D37). On the title and on case select the first wing stands alone: no
// proxy is drawn. Inside a case the other wing's proxy is a short stand-in beside the active wing, and its far
// end fades into the night behind a veil instead of being cut by the screen's edge. Each wing stands on a
// plinth of its own (the envelope gives one per wing), so no plinth runs on under a wing that is not drawn.
import Foundation
import RealityKit
import UIKit
import simd

@MainActor final class WingStage {
    private let scene: RealizedScene
    private let layout: SceneLayout
    /// The wing shown in full; nil with a single wing.
    private(set) var active: WingID?
    /// True while the active wing stands alone: the title and case select.
    private(set) var alone = false
    /// A switch waiting for the camera's midpoint, and the time left until then.
    private(set) var pending: (wing: WingID, alone: Bool, wait: Double)?

    /// The plinth under both wings, hidden whenever each wing has one of its own.
    private var sharedPlinth: [Entity] = []
    private var wingPlinths: [WingID: Entity] = [:]
    /// What an envelope draws only while a wing stands alone (the end of the piece that joined the wings).
    private var aloneDressing: [Entity] = []
    /// The veil over each proxy's far end, by the wing the proxy stands for.
    private(set) var veils: [WingID: Entity] = [:]

    init(scene: RealizedScene, layout: SceneLayout) {
        self.scene = scene
        self.layout = layout
        for proxy in scene.wingProxies.values { proxy.isEnabled = false }
        guard scene.wings.count > 1 else { return }
        for child in scene.dioramaRoot.children {
            if let wing = layout.wings.first(where: { ShotPlanner.wingPlinthName($0) == child.name }) {
                wingPlinths[wing] = child
            } else if child.name.hasPrefix(ShotPlanner.aloneNamePrefix) {
                aloneDressing.append(child)
            } else if child.name.hasPrefix("plinth.") {
                sharedPlinth.append(child)
            }
        }
        if wingPlinths.count == layout.wings.count { for plinth in sharedPlinth { plinth.isEnabled = false } }
        for wing in layout.wings { fitStandIn(of: wing) }
        show(layout.wings.first, alone: false)
    }

    /// `delay` is how long until the switch should land (half the camera move); 0 switches at once.
    func apply(_ snapshot: SceneSnapshot, delay: Double = 0) {
        guard scene.wings.count > 1, let wing = ShotPlanner.activeWing(for: snapshot, layout: layout) else { return }
        let alone = ShotPlanner.showsOneWingAlone(snapshot.focus, layout: layout)
        if wing == active, alone == self.alone { pending = nil; return }
        if delay <= 0 {
            show(wing, alone: alone)
        } else if pending?.wing != wing || pending?.alone != alone {
            pending = (wing, alone, delay)
        }
    }

    func tick(dt: Double) {
        guard let p = pending else { return }
        let left = p.wait - dt
        if left <= 0 { show(p.wing, alone: p.alone) } else { pending = (p.wing, p.alone, left) }
    }

    func show(_ wing: WingID?, alone: Bool = false) {
        pending = nil
        guard scene.wings.count > 1, let wing, wing != active || alone != self.alone else { return }
        active = wing
        self.alone = alone
        for (id, entity) in scene.wings { entity.isEnabled = id == wing }
        for (id, proxy) in scene.wingProxies { proxy.isEnabled = id != wing && !alone }
        for (id, plinth) in wingPlinths { plinth.isEnabled = id == wing }
        for entity in aloneDressing { entity.isEnabled = alone }
    }

    // MARK: The stand-in (decision D37)

    /// How many layers the veil has. Each lets through `1 - veilLayerOpacity` of what is behind it, so behind
    /// all of them a hundred-thousandth is left: enough to put out a lit window, which is many times brighter
    /// than white, and not only a wall.
    nonisolated static let veilLayers = 40
    nonisolated static let veilLayerOpacity: Float = 0.25

    /// Where along the fade (0 at its start, 1 at its end) layer `index` begins. Spaced so that what is left
    /// behind the layers falls evenly along the fade, not all at its start: after `n` layers
    /// `(1 - veilLayerOpacity)^n` is left, so layer `n` begins where one less than that much has been taken.
    nonisolated static func veilStart(_ index: Int) -> Float {
        1 - powf(1 - veilLayerOpacity, Float(index) + 0.5)
    }

    /// The stand-in for `wing` (drawn while the other wing is active): its tap box shrinks to the part that is
    /// drawn and the gap beside it, and a veil goes over its far end.
    private func fitStandIn(of wing: WingID) {
        guard let proxy = scene.wingProxies[wing],
              let other = layout.wings.first(where: { $0 != wing }),
              let standIn = ShotPlanner.standIn(beside: other, layout: layout), standIn.wing == wing else { return }
        // The tap box: what is drawn, not the whole wing; nothing unseen is a target.
        if let hit = scene.interactables[.wing(wing)] {
            hit.setPosition(standIn.tapBox.center, relativeTo: scene.dioramaRoot)
            hit.components.set(CollisionComponent(shapes: [.generateBox(size: standIn.tapBox.size)]))
        }
        // An envelope's proxy is only the stand-in, and the veil covers its fade. A proxy that runs on past
        // the stand-in (a generated one is the whole wing; an envelope's is longer than the little that fits
        // beside a narrow wing) is veiled to its far end, plinth and all.
        let drawn = proxy.visualBounds(relativeTo: scene.dioramaRoot)
        let reach = standIn.isTrailing ? drawn.max.x - standIn.fadeTo : standIn.fadeTo - drawn.min.x
        let runsOn = !drawn.isEmpty && reach > 0.3
        // The layers hug what is drawn, not the whole wing's box: the camera looks down and across at the
        // stand-in, so a layer that stood well above or in front of it would be crossed too near the camera
        // and leave the first part of the fade showing.
        var around = standIn.box
        if !drawn.isEmpty {
            around.center = [around.center.x, drawn.center.y, drawn.center.z]
            around.size = [around.size.x, drawn.extents.y, drawn.extents.z]
        }
        // With no plinth of its own under each wing, the plinth under both is veiled with the proxy.
        if runsOn, wingPlinths.count != layout.wings.count {
            let top = around.center.y + around.size.y / 2
            let bottom = layout.bounds.center.y - layout.bounds.size.y / 2
            around.center = [around.center.x, (top + bottom) / 2, layout.bounds.center.z]
            around.size = [around.size.x, top - bottom, layout.bounds.size.z]
        }
        let end: Float? = runsOn ? (standIn.isTrailing ? drawn.max.x : drawn.min.x) : nil
        let shape = Self.veilMesh(for: standIn, around: around, to: end).shape
        guard let mesh = try? MeshFactory().mesh(shape, node: "stage.veil") else { return }
        // The night exactly as the view behind the stage paints it: not tone mapped, and it writes no depth,
        // so every layer is blended whatever order they are drawn in.
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: StageMaterials.uiColor(.night))
        material.blending = .transparent(opacity: .init(scale: Self.veilLayerOpacity))
        material.writesDepth = false
        let veil = Entity()
        veil.name = "stage.veil.\(wing.rawValue)"
        veil.components.set(ModelComponent(mesh: mesh, materials: [material]))
        veil.components.set(DynamicLightShadowComponent(castsShadow: false))
        // Under the proxy: it shows and hides with it, and turns with the model.
        proxy.addChild(veil)
        veil.setTransformMatrix(matrix_identity_float4x4, relativeTo: scene.dioramaRoot)
        veils[wing] = veil
    }

    /// The veil: `veilLayers` open boxes of night, one inside the next, round the stand-in's far end. Each
    /// starts farther along the fade (`veilStart`) and all run past the end, so from in front, above or the side a
    /// line of sight to the stand-in passes through more layers the farther along it lands: the stand-in
    /// fades into the night. `around` is the box the layers enclose (the stand-in's own by default) and `end`
    /// where they stop (a little past the stand-in's end by default). Pure: the same mesh for the same input.
    nonisolated static func veilMesh(for standIn: ShotPlanner.StandIn, around: SceneLayout.Box? = nil,
                                     to end: Float? = nil) -> Mesh {
        var mesh = Mesh()
        let box = around ?? standIn.box
        let direction: Float = standIn.isTrailing ? 1 : -1
        let fade = abs(standIn.fadeTo - standIn.fadeFrom)
        // Just clear of what is drawn (see `fitStandIn`): a lit window stands two centimetres proud of its wall.
        let grow: Float = 0.06
        let end = (end ?? standIn.fadeTo) + direction * 0.25
        for layer in 0..<veilLayers {
            // The outermost layer starts first; each one inside it starts later and is a little smaller.
            let start = standIn.fadeFrom + direction * fade * veilStart(layer)
            let inset = Float(layer) * 0.002
            let lo = SIMD3<Float>(min(start, end), box.center.y - box.size.y / 2 - grow + inset, box.center.z - box.size.z / 2 - grow + inset)
            let hi = SIMD3<Float>(max(start, end), box.center.y + box.size.y / 2 + grow - inset, box.center.z + box.size.z / 2 + grow - inset)
            let capX = standIn.isTrailing ? hi.x : lo.x
            // Front, back, top, bottom, and the cap over the far end; open towards the active wing.
            mesh.addQuad([lo.x, lo.y, hi.z], [hi.x, lo.y, hi.z], [hi.x, hi.y, hi.z], [lo.x, hi.y, hi.z], normal: [0, 0, 1])
            mesh.addQuad([lo.x, lo.y, lo.z], [lo.x, hi.y, lo.z], [hi.x, hi.y, lo.z], [hi.x, lo.y, lo.z], normal: [0, 0, -1])
            mesh.addQuad([lo.x, hi.y, lo.z], [lo.x, hi.y, hi.z], [hi.x, hi.y, hi.z], [hi.x, hi.y, lo.z], normal: [0, 1, 0])
            mesh.addQuad([lo.x, lo.y, lo.z], [hi.x, lo.y, lo.z], [hi.x, lo.y, hi.z], [lo.x, lo.y, hi.z], normal: [0, -1, 0])
            mesh.addQuad([capX, lo.y, lo.z], [capX, hi.y, lo.z], [capX, hi.y, hi.z], [capX, lo.y, hi.z], normal: [direction, 0, 0])
        }
        return mesh
    }
}
