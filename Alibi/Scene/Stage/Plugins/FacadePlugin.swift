// Scene/Stage/Plugins/FacadePlugin.swift
// SF6: the façade panels swing with `SceneSnapshot.opening` (cosmetic only; layout never depends on the hinge).
// Owned by DEV. Stub: does nothing.
import Foundation
import RealityKit

@MainActor final class FacadePlugin: StagePlugin {
    func attach(to scene: RealizedScene, layout: SceneLayout) {}
    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions) {}
    func update(deltaTime: Float) {}
}
