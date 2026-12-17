// Scene/Kit/Diorama/DioramaCatalog.swift
// Which diorama stages which case. Owned by KIT. Each case's spec function lives in its own file under
// `Scene/Dioramas/`, owned by that case's diorama author, so no two authors edit this file.
import Foundation

enum DioramaCatalog {
    /// Campaign cases that have, or will have, an authored diorama.
    static let caseIDs = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart"]

    static func spec(for caseID: String) -> DioramaSpec? {
        switch caseID {
        case "halley-lens": halleyLens()
        case "kestrel-violin": kestrelViolin()
        case "prompt-book": promptBook()
        case "ghost-orchid": ghostOrchid()
        case "wren-chart": wrenChart()
        default: nil
        }
    }

    static var all: [DioramaSpec] { caseIDs.compactMap(spec(for:)) }

    /// True when the case can be staged. A case without a diorama must never be opened: it would play in
    /// another case's scene.
    static func hasDiorama(_ caseID: String) -> Bool {
        if caseID == SceneBuilder.halleyLensCaseID { return true }
        return DioramaBuilder.isAvailable && spec(for: caseID) != nil
    }

    /// The case's blueprint: from its spec when the builder is available, else the hand-built Halley scene.
    static func blueprint(for caseFile: CaseFile) -> SceneBlueprint? {
        if DioramaBuilder.isAvailable, let spec = spec(for: caseFile.id),
           let blueprint = DioramaBuilder.blueprint(for: spec, caseFile: caseFile) {
            return blueprint
        }
        if caseFile.id == SceneBuilder.halleyLensCaseID { return SceneBuilder.halleyLens(caseFile: caseFile) }
        return nil
    }
}
