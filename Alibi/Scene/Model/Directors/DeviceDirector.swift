// Scene/Model/Directors/DeviceDirector.swift
// SF6: the façade's opening (cosmetic, from the hinge or a timed animation) and the drop target of a
// dragged notebook card. Owned by DEV. Pure; `SceneDirector` calls it after its own work. Stub: changes nothing.
import Foundation

struct DeviceSceneInput: Sendable, Hashable {
    /// 0 closed ... 1 fully open. Nil leaves the façade open.
    var opening: Float?
    /// The scene target under a dragged card, highlighted while the drag is in flight.
    var dropTarget: SceneTarget?
}

enum DeviceDirector {
    static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot) {}
}
