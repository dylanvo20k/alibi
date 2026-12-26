// AlibiTests/Scene/PlayableDioramasUnchangedTests.swift
// The six playable dioramas as they were built before the diorama could place the pieces of torn evidence
// (docs/DECISIONS.md D38): the same tree, the same stats, and nothing of a piece in them. The stats below
// were recorded from the builder before that change and are what it builds after it; the fingerprints were
// recorded after it, once a bit-exact comparison of the trees before and after had come out equal. A diorama
// pass that means to change a case's scene records its new figures here in the same change.
import Foundation
import simd
import Testing
@testable import Alibi

enum BlueprintFingerprint {
    /// FNV-1a over every node of the tree in order: its name, placement, role, shape, material and light.
    /// Lengths are read to the millimetre and turns to a thousandth, because a container's tap box is sized
    /// from a union of boxes taken in dictionary order, and its last bit differs from one launch to the next
    /// (The Wren Chart's `frameBacking`). Nothing else in a blueprint depends on the launch.
    static func of(_ blueprint: SceneBlueprint) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ text: String) {
            for byte in text.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x0000_0100_0000_01B3
            }
            hash ^= 0xFF
            hash = hash &* 0x0000_0100_0000_01B3
        }
        func milli(_ v: Float) -> Int { Int((v * 1000).rounded()) }
        func milli(_ v: SIMD3<Float>) -> String { "\(milli(v.x)),\(milli(v.y)),\(milli(v.z))" }
        func role(_ role: NodeRole?) -> String {
            guard let role else { return "-" }
            guard case .interactable(let target, let collision) = role else { return String(describing: role) }
            let shape: String = if case .box(let size, _) = collision { milli(size) } else { String(describing: collision) }
            return "interactable(\(target), \(shape))"
        }
        func visit(_ node: NodeSpec) {
            mix(node.name)
            mix(milli(node.position))
            mix(milli(node.scale))
            mix(milli(node.rotation.imag) + ",\(milli(node.rotation.real))")
            mix(role(node.role))
            mix(node.shape.map { "\(MeshMath.estimatedTriangles($0))" } ?? "-")
            mix(node.material.map { "\($0.color.rawValue).\($0.finish.rawValue)" } ?? "-")
            mix(node.light.map { String(describing: $0) } ?? "-")
            mix("\(node.castsShadow) \(node.children.count)")
            for child in node.children { visit(child) }
        }
        visit(blueprint.root)
        return hash
    }
}

@Suite("Playable dioramas are unchanged")
struct PlayableDioramasUnchangedTests {
    struct Record: Equatable, CustomStringConvertible {
        /// nodes, drawn meshes, triangles, materials, lights, shadow lights.
        var stats: [Int]
        var fingerprint: UInt64
        var description: String { "Record(stats: \(stats), fingerprint: \(fingerprint))" }
    }

    static let recorded: [String: Record] = [
        "halley-lens": Record(stats: [180, 129, 38160, 16, 10, 2], fingerprint: 3725870894520094038),
        "kestrel-violin": Record(stats: [179, 124, 41026, 16, 9, 2], fingerprint: 4718869256830257198),
        "prompt-book": Record(stats: [212, 145, 40402, 17, 10, 2], fingerprint: 4388221719114052419),
        // Cases 4 and 5 were recorded again when wide shots of two wings changed (D37): each wing has a plinth
        // of its own, a proxy is only the near end of its wing, and the Orchid's link has a rail for its end.
        // (The glasshouse's proxy has no lit window: beside the narrow lodge there is no room to draw one.)
        "ghost-orchid": Record(stats: [287, 199, 63258, 19, 12, 2], fingerprint: 2465810562877477387),
        "wren-chart": Record(stats: [330, 227, 56898, 18, 14, 2], fingerprint: 8319980952970985141),
        // Case 6 was recorded again when three of its draws were merged away: the oilskin's pocket is one
        // material, the tower's façade panel has openings where it had glowing panes, and the range has no
        // glow of its own.
        "fairweather-cup": Record(stats: [222, 146, 47164, 17, 10, 2], fingerprint: 13602326139504282129),
    ]

    static func record(_ blueprint: SceneBlueprint) -> Record {
        let s = blueprint.stats
        return Record(stats: [s.nodes, s.drawnMeshes, s.triangles, s.materials, s.lights, s.shadowLights],
                      fingerprint: BlueprintFingerprint.of(blueprint))
    }

    @Test func theSixPlayableCasesAreTheOnesRecorded() {
        #expect(DioramaCatalog.caseIDs == ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart",
                                           "fairweather-cup"])
        #expect(Set(Self.recorded.keys) == Set(DioramaCatalog.caseIDs))
        #expect(!DioramaCatalog.hasDiorama("ludgate-negative"), "case 7 stays hidden until its diorama lands")
    }

    @Test(arguments: DioramaCatalog.caseIDs)
    func theBlueprintAndItsStatsAreWhatTheyWere(_ id: String) throws {
        let file = try CaseRepository().loadCase(id: id)
        let spec = try #require(DioramaCatalog.spec(for: id))
        // Built afresh from the spec, not read from the cache.
        let blueprint = try #require(DioramaBuilder.blueprint(for: spec, caseFile: file))
        let now = Self.record(blueprint)
        #expect(now == Self.recorded[id], "\(id) now builds as \(now)")
        #expect(BlueprintFingerprint.of(blueprint) == now.fingerprint, "the fingerprint is stable")
    }
}
