// Scene/Stage/Plugins/StagePlugin.swift
// A feature that drives part of the realized diorama (openings, figure travel, the façade). The coordinator
// owns the list in `StagePlugins.make` and calls every plugin in that fixed order after its own work, so
// features never edit `StageCoordinator`. Owned by KIT; each plugin file belongs to its feature.
import Foundation
import RealityKit

@MainActor protocol StagePlugin: AnyObject {
    /// Once, after the blueprint is realized.
    func attach(to scene: RealizedScene, layout: SceneLayout)
    /// On every snapshot or option change (`old` is nil on the first apply).
    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions)
    /// Every frame; `deltaTime` is 0 while the stage is frozen.
    func update(deltaTime: Float)
}

@MainActor enum StagePlugins {
    /// The fixed order: openings (KIT), figure travel (INT), façade (DEV), the beacon (DIO-fairweather), dark
    /// rooms.
    static func make() -> [any StagePlugin] {
        [OpeningsPlugin(), FigureTravelPlugin(), FacadePlugin(), BeaconPlugin(), DarkRoomsPlugin()]
    }
}
