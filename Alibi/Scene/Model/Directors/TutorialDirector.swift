// Scene/Model/Directors/TutorialDirector.swift
// The tutorial coach line's highlight in the scene (PLAN-GAME 1.6), and hint highlights.
// Owned by UI. Pure; `SceneDirector` calls it last. Stub: changes nothing.
import Foundation

struct TutorialSceneInput: Sendable, Hashable {
    /// What the current coach step or hint points at; drawn as a stronger glint.
    var highlight: SceneTarget?
}

enum TutorialDirector {
    static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot) {}
}
