// Scene/Kit/Diorama/DioramaBuilder.swift
// Turns a `DioramaSpec` into a `SceneBlueprint` (PLAN-GAME 4.2). Owned by KIT.
// Stub: returns nil until KIT lands the builder and the Halley port (PLAN-GAME 4.7). While `isAvailable` is
// false, only cases with a hand-built blueprint (The Halley Lens) can be played.
import Foundation

enum DioramaBuilder {
    /// True once `blueprint(for:caseFile:)` builds real dioramas.
    static let isAvailable = false

    static func blueprint(for spec: DioramaSpec, caseFile: CaseFile) -> SceneBlueprint? {
        nil
    }
}
