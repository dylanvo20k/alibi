import Foundation

/// Debug launch arguments that change what the stage is given. All inert in Release builds.
///
/// - `-AlibiScene <state>`: the stage shows the stage's named debug state instead of the game's snapshot.
/// - `-AlibiSceneFreeze YES`: oscillators and particles hold still, camera cuts (repeatable screenshots).
/// - `-AlibiStageStub YES`: the text stand-in instead of the 3D stage.
/// - `-AlibiCase <id>`: stage that case's diorama outside a case, and read `-AlibiScene` states from its layout.
/// - `-AlibiListStates YES`: print `ALIBI_STATES <id> a,b,c` once the diorama is built (`scripts/shots.sh --case`).
@MainActor
enum StageLaunch {
    static var usesStub: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "AlibiStageStub")
        #else
        false
        #endif
    }

    static var frozen: Bool {
        #if DEBUG
        StageDebug.Launch.current.freeze
        #else
        false
        #endif
    }

    /// The case `-AlibiCase` asks to stage, or nil.
    static var caseID: String? {
        #if DEBUG
        StageDebug.Launch.current.caseID
        #else
        nil
        #endif
    }

    static func snapshot(_ game: SceneSnapshot, layout: SceneLayout? = nil) -> SceneSnapshot {
        #if DEBUG
        if let state = StageDebug.Launch.current.scene {
            if caseID != nil, let layout {
                if let forced = StageDebug.snapshot(for: state, layout: layout) { return forced }
            } else if let forced = StageDebug.snapshot(for: state) {
                return forced
            }
        }
        #endif
        return game
    }

    /// Prints the built diorama's named states once, for `scripts/shots.sh --case` without `--states`.
    static func listStates(of blueprint: SceneBlueprint) {
        #if DEBUG
        guard StageDebug.Launch.current.listStates, blueprint.caseID == caseID else { return }
        let states = StageDebug.allStates(layout: blueprint.layout).joined(separator: ",")
        StageDebug.emit("ALIBI_STATES \(blueprint.caseID) \(states)")
        #endif
    }
}
