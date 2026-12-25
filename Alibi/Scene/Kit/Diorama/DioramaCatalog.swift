// Scene/Kit/Diorama/DioramaCatalog.swift
// Which diorama stages which case. Owned by KIT. Each case's spec function lives in its own file under
// `Scene/Dioramas/`, owned by that case's diorama author, so no two authors edit this file.
import Foundation

enum DioramaCatalog {
    /// Campaign cases that have, or will have, an authored diorama.
    static let caseIDs = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup"]

    static func spec(for caseID: String) -> DioramaSpec? {
        switch caseID {
        case "halley-lens": halleyLens()
        case "kestrel-violin": kestrelViolin()
        case "prompt-book": promptBook()
        case "ghost-orchid": ghostOrchid()
        case "wren-chart": wrenChart()
        case "fairweather-cup": fairweatherCup()
        default: nil
        }
    }

    static var all: [DioramaSpec] { caseIDs.compactMap(spec(for:)) }

    /// True when the case can be staged: it has a spec and the spec builds. A case without a diorama must
    /// never be opened: it would play in another case's scene.
    static func hasDiorama(_ caseID: String) -> Bool {
        guard DioramaBuilder.isAvailable, let spec = spec(for: caseID) else { return false }
        return DioramaBuilder.problems(in: spec).isEmpty
    }

    /// The case's blueprint, built from its spec and cached for the life of the process (per case ID and
    /// revision, and per set of suspects and evidence, so a trimmed test case never reads a full one).
    static func blueprint(for caseFile: CaseFile) -> SceneBlueprint? {
        // A cold case is staged from its generated diorama (GEN), not from a spec in this catalog.
        if ColdCaseID.isColdCase(caseFile.id) { return ColdCaseStaging.blueprint(for: caseFile) }
        let key = BlueprintCache.Key(caseFile)
        if let cached = BlueprintCache.shared[key] { return cached }
        guard DioramaBuilder.isAvailable, let spec = spec(for: caseFile.id),
              let built = DioramaBuilder.blueprint(for: spec, caseFile: caseFile) else { return nil }
        BlueprintCache.shared[key] = built
        return built
    }
}

/// Built blueprints, by case. Lock-protected; a blueprint is a value, so readers never share mutable state.
final class BlueprintCache: @unchecked Sendable {
    static let shared = BlueprintCache()

    struct Key: Hashable {
        var caseID: String
        var revision: Int
        var suspects: [SuspectID]
        var evidence: [EvidenceID]

        init(_ caseFile: CaseFile) {
            caseID = caseFile.id
            revision = caseFile.meta.revision
            suspects = caseFile.suspects.map(\.id)
            evidence = caseFile.evidence.map(\.id)
        }
    }

    private let lock = NSLock()
    private var built: [Key: SceneBlueprint] = [:]

    subscript(key: Key) -> SceneBlueprint? {
        get { lock.lock(); defer { lock.unlock() }; return built[key] }
        set { lock.lock(); defer { lock.unlock() }; built[key] = newValue }
    }

    func removeAll() {
        lock.lock(); defer { lock.unlock() }
        built.removeAll()
    }
}
