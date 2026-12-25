// Scene/Stage/Plugins/BeaconPlugin.swift
// A lighthouse's optic turns and sweeps its beam round (docs/specs/DIO-fairweather.md section 7). The envelope
// names one node `BeaconPlugin.nodeName`; this plugin turns that entity about its own vertical axis. With Reduce
// Motion it stands still in the pose it was authored in; while the stage is frozen it stops where it is. A diorama without such a
// node costs nothing. Owned by DIO-fairweather.
import Foundation
import RealityKit
import simd

@MainActor final class BeaconPlugin: StagePlugin {
    /// The name of the node that turns.
    nonisolated static let nodeName = BeaconNode.name
    /// One turn takes this long (seconds).
    nonisolated static let period: Float = 14

    private var beacon: Entity?
    private var rest = simd_quatf(angle: 0, axis: [0, 1, 0])
    private var reduceMotion = false
    private(set) var angle: Float = 0

    func attach(to scene: RealizedScene, layout: SceneLayout) {
        beacon = scene.dioramaRoot.findEntity(named: Self.nodeName)
        rest = beacon?.orientation ?? rest
    }

    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions) {
        reduceMotion = options.reduceMotion
        if reduceMotion { stand() }
    }

    func update(deltaTime: Float) {
        guard let beacon, deltaTime > 0, !reduceMotion else { return }
        angle = Self.advanced(angle, by: deltaTime)
        beacon.orientation = rest * simd_quatf(angle: angle, axis: [0, 1, 0])
    }

    /// Back to the authored pose.
    private func stand() {
        angle = 0
        beacon?.orientation = rest
    }

    /// Pure: the angle after `deltaTime` seconds, kept within one turn.
    nonisolated static func advanced(_ angle: Float, by deltaTime: Float) -> Float {
        let next = angle + 2 * .pi * max(deltaTime, 0) / period
        return next.truncatingRemainder(dividingBy: 2 * .pi)
    }
}
