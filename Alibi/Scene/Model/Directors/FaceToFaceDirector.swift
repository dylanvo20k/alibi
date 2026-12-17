// Scene/Model/Directors/FaceToFaceDirector.swift
// SF2 Face to Face staging: the visitor stands at the host's guest spot and the camera frames both.
// Owned by INT. Pure; `SceneDirector` calls it after its own work. Stub: changes nothing.
import Foundation

struct FaceToFaceSceneInput: Sendable, Hashable {
    /// The suspect being challenged and the suspect whose words are used, while a confrontation plays.
    var host: SuspectID?
    var visitor: SuspectID?
}

enum FaceToFaceDirector {
    static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot) {}
}
