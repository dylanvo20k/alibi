// Scene/Model/FeatureSceneInput.swift
// The feature half of `SceneInput`: one plain field group per feature that drives the diorama. Each group's
// type is declared in that feature's director file and filled by that feature's `GameFeature.contribute`, so
// owners never edit each other's files. Integrator-owned; add a group only through a contract change.
import Foundation

struct FeatureSceneInput: Sendable {
    var faceToFace = FaceToFaceSceneInput()      // INT
    var device = DeviceSceneInput()              // DEV
    var tutorial = TutorialSceneInput()          // UI
    var darkRooms = DarkRoomsSceneInput()        // dark rooms (D26)
}
