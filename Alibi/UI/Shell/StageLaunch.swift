import Foundation

/// Debug launch arguments that change what the stage is given. All inert in Release builds.
///
/// - `-AlibiScene <state>`: the stage shows the stage's named debug state instead of the game's snapshot.
/// - `-AlibiSceneFreeze YES`: oscillators and particles hold still, camera cuts (repeatable screenshots).
/// - `-AlibiStageStub YES`: the text stand-in instead of the 3D stage.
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

    static func snapshot(_ game: SceneSnapshot) -> SceneSnapshot {
        #if DEBUG
        if let state = StageDebug.Launch.current.scene, let forced = StageDebug.snapshot(for: state) {
            return forced
        }
        #endif
        return game
    }
}
