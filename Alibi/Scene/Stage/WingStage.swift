// Scene/Stage/WingStage.swift
// One wing is active (PLAN-GAME 4.5): its full subtree, lamps and hit targets are enabled; every other wing
// shows its proxy instead. A switch happens at the midpoint of the camera's move, so the wing never pops in
// while it is on screen. A diorama with one wing has no proxy and nothing to cull. Owned by KIT.
import Foundation
import RealityKit

@MainActor final class WingStage {
    private let scene: RealizedScene
    private let layout: SceneLayout
    /// The wing shown in full; nil with a single wing.
    private(set) var active: WingID?
    /// A switch waiting for the camera's midpoint, and the time left until then.
    private(set) var pending: (wing: WingID, wait: Double)?

    init(scene: RealizedScene, layout: SceneLayout) {
        self.scene = scene
        self.layout = layout
        for proxy in scene.wingProxies.values { proxy.isEnabled = false }
        if scene.wings.count > 1 { show(layout.wings.first) }
    }

    /// `delay` is how long until the switch should land (half the camera move); 0 switches at once.
    func apply(_ snapshot: SceneSnapshot, delay: Double = 0) {
        guard scene.wings.count > 1, let wing = ShotPlanner.activeWing(for: snapshot, layout: layout) else { return }
        if wing == active { pending = nil; return }
        if delay <= 0 { show(wing) } else if pending?.wing != wing { pending = (wing, delay) }
    }

    func tick(dt: Double) {
        guard let p = pending else { return }
        let left = p.wait - dt
        if left <= 0 { show(p.wing) } else { pending = (p.wing, left) }
    }

    func show(_ wing: WingID?) {
        pending = nil
        guard scene.wings.count > 1, let wing, wing != active else { return }
        active = wing
        for (id, entity) in scene.wings { entity.isEnabled = id == wing }
        for (id, proxy) in scene.wingProxies { proxy.isEnabled = id != wing }
    }
}
