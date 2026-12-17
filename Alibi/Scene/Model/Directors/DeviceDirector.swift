// Scene/Model/Directors/DeviceDirector.swift
// SF6: the façade's opening (cosmetic, from the hinge or a timed animation) and the drop target of a
// dragged notebook card. Owned by DEV. Pure; `SceneDirector` calls it after its own work.
import Foundation

struct DeviceSceneInput: Sendable, Hashable {
    /// 0 closed ... 1 fully open. Nil leaves the façade open.
    var opening: Float?
    /// The scene target under a dragged card, highlighted while the drag is in flight.
    var dropTarget: SceneTarget?
}

enum DeviceDirector {
    static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot) {
        let device = input.features.device
        // The façade only ever closes on the title and the cabinet; every other phase plays in the open
        // house, whatever the hinge says.
        switch input.phase {
        case .title, .cabinet:
            snapshot.opening = min(max(device.opening ?? 1, 0), 1)
        case .briefing, .investigation, .verdict:
            snapshot.opening = 1
        }
        // A card hovering over a figure marks that figure as the one it will be shown to.
        if input.phase == .investigation, case .suspect(let id)? = device.dropTarget,
           input.caseFile?.suspects.contains(where: { $0.id == id }) ?? false {
            snapshot.highlight = .suspect(id)
        }
    }
}
