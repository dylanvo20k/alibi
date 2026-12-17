// Scene/Kit/SceneBuilder.swift
// Transitional. The hand-built observatory is gone: The Halley Lens is a `DioramaSpec`
// (`Scene/Dioramas/HalleyLens.swift`) built by `DioramaBuilder`. This forward remains only for tests owned by
// other workstreams; new code calls `DioramaCatalog.blueprint(for:)` (docs/specs/KIT.md, request 1).
import Foundation

enum SceneBuilder {
    static let halleyLensCaseID = HalleyLensDiorama.caseID

    static func halleyLens(caseFile: CaseFile) -> SceneBlueprint {
        guard let spec = DioramaCatalog.halleyLens(), let blueprint = DioramaBuilder.blueprint(for: spec, caseFile: caseFile)
        else { preconditionFailure("The Halley Lens spec must build") }
        return blueprint
    }
}
