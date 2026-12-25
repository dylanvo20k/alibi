// UI/Store/FeatureHub.swift
// `store.features`: the models of the features that are not yet part of the store (PLAN-GAME 8.2, seams).
// Integrator-created; owned by CORE. Each model's file belongs to its feature. The features merged from the
// tournament (pressure, overheard, rewind, reconstruction, monologue, morning paper) keep their current homes;
// CORE moves their per-game state behind `GameFeature` so it is saved and resumed (see PLAN-GAME-DELTA).
import Foundation
import Observation

@MainActor @Observable final class FeatureHub {
    let faceToFace = FaceToFaceModel()       // INT
    let confession = ConfessionModel()       // SGT
    let coldCases: ColdCaseModel             // GEN
    let device = DeviceModel()               // DEV: hinge opening, drag in flight
    let voice = VoiceModel()                 // DEV
    let meta = MetaModel()                   // UI: tutorial step, seals, commendations
    let darkRooms = DarkRoomsModel()         // dark rooms (D26): the lamps lit in this game

    /// The cold cases are kept where the store's saves say: beside file saves, or in a scratch directory
    /// when the saves are in memory, so tests and `-AlibiSaves memory` runs leave nothing behind (D23).
    init(saves: any SaveStoring) {
        coldCases = ColdCaseModel(saves: saves)
    }

    /// Every feature in the fixed order events are delivered and scene input is contributed. The store adds
    /// the merged features and registered ones after these (`GameStore.participants`).
    var all: [any GameFeature] { [faceToFace, confession, coldCases, device, voice, meta, darkRooms] }

    func handle(_ event: GameEvent, store: GameStore) {
        for feature in all { feature.handle(event, store: store) }
    }

    func contribute(to input: inout SceneInput, store: GameStore) {
        for feature in all { feature.contribute(to: &input, store: store) }
    }
}
