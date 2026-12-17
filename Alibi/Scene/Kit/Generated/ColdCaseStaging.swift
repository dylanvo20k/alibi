// Scene/Kit/Generated/ColdCaseStaging.swift
// Which generated cases can be staged, and their blueprint. With the diorama builder (KIT) every location gets
// a diorama assembled from room modules. Until then a location whose template names a hand-built scene
// (`stagedOn`: the observatory reuses The Halley Lens, whose figures and props are found by ID) plays in that
// scene, and the other locations are not offered, so the drawer never opens a case without a stage.
import Foundation

enum ColdCaseStaging {
    static func isStageable(_ template: LocationTemplate) -> Bool {
        if DioramaBuilder.isAvailable { return true }
        guard let host = template.stagedOn else { return false }
        return DioramaCatalog.hasDiorama(host)
    }

    /// The generated diorama's spec, from the archetype modules and any harvested from authored dioramas.
    static func spec(for generated: GeneratedCase) -> DioramaSpec {
        DioramaGenerator.spec(for: generated, seed: generated.seed,
                              modules: RoomModuleLibrary.modules(harvestedFrom: DioramaCatalog.all))
    }

    /// The scene for a generated case, or nil when it cannot be staged.
    static func blueprint(for generated: GeneratedCase) -> SceneBlueprint? {
        if DioramaBuilder.isAvailable, let built = DioramaBuilder.blueprint(for: spec(for: generated), caseFile: generated.caseFile) {
            return built
        }
        guard let host = generated.stagedOn, DioramaCatalog.hasDiorama(host) else { return nil }
        var hosted = generated.caseFile
        hosted.id = host
        return DioramaCatalog.blueprint(for: hosted)
    }
}
