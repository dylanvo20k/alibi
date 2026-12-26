// Scene/Model/Directors/TutorialDirector.swift
// The tutorial coach line's highlight in the scene (PLAN-GAME 1.6), and hint highlights.
// Owned by UI. Pure; `SceneDirector` calls it last.
import Foundation

struct TutorialSceneInput: Sendable, Hashable {
    /// What the current coach step or hint points at; drawn as a stronger glint.
    var highlight: SceneTarget?
}

enum TutorialDirector {
    /// Copies the highlight into the snapshot while the player is free to explore: in the investigation, with
    /// no lineup up, no close-up open and no notebook card held over a figure (the drop target has the
    /// highlight then). A target the staged diorama does not have is dropped.
    static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot) {
        guard input.phase == .investigation, !input.accusationOpen, !input.isJudging,
              input.features.device.dropTarget == nil,
              let target = input.features.tutorial.highlight, exists(target, in: layout)
        else { return }
        if case .evidence(let id) = target, input.examining == id { return }
        if case .suspect(let id) = target, input.selectedSuspect == id { return }
        snapshot.highlight = target
    }

    static func exists(_ target: SceneTarget, in layout: SceneLayout?) -> Bool {
        guard let layout else { return true }
        switch target {
        case .evidence(let id): return layout.evidence[id] != nil
        case .piece(let id): return layout.pieces[id] != nil
        case .suspect(let id): return layout.suspects[id] != nil
        case .room(let id): return layout.rooms[id] != nil
        case .container(let id): return layout.containers[id] != nil
        case .wing(let id): return layout.wings.contains(id)
        case .background, .caseModel, .coldCaseDrawer: return false
        }
    }
}
