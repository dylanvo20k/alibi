import Foundation
import simd
import Testing
@testable import Alibi

/// PLAN-GAME 4.7: the spec-built observatory against the hand-built one it replaced.
@Suite struct HalleyPortTests {
    let caseFile: CaseFile
    let blueprint: SceneBlueprint

    init() throws {
        caseFile = try EngineFixtures.shippedHalley()
        blueprint = try #require(DioramaCatalog.blueprint(for: caseFile))
    }

    static func close(_ a: SceneLayout.Box, _ b: SceneLayout.Box, within tolerance: Float = 0.01) -> Bool {
        simd_abs(a.center - b.center).max() <= tolerance && simd_abs(a.size - b.size).max() <= tolerance
    }

    @Test func layoutBoxesMatchTheHandBuiltWithinOneCentimetre() {
        let l = blueprint.layout
        #expect(Self.close(l.bounds, HalleyGolden.bounds), "bounds \(l.bounds)")
        #expect(Self.close(l.prizeHome, HalleyGolden.prizeHome), "prize home \(l.prizeHome)")
        #expect(Set(l.rooms.keys.map(\.rawValue)) == Set(HalleyGolden.rooms.keys))
        for (id, golden) in HalleyGolden.rooms {
            #expect(l.rooms[RoomID(id)].map { Self.close($0, golden) } == true, "room \(id)")
        }
        #expect(Set(l.suspects.keys.map(\.rawValue)) == Set(HalleyGolden.suspects.keys))
        for (id, golden) in HalleyGolden.suspects {
            #expect(l.suspects[SuspectID(rawValue: id)].map { Self.close($0, golden) } == true, "suspect \(id)")
        }
        #expect(Set(l.evidence.keys.map(\.rawValue)) == Set(HalleyGolden.evidence.keys))
        for (id, golden) in HalleyGolden.evidence {
            #expect(l.evidence[EvidenceID(rawValue: id)].map { Self.close($0, golden) } == true, "evidence \(id)")
        }
    }

    /// The hiding place was a typed box; it is now the computed bounds of the box and its lid above the floor,
    /// which adds the lid's raised panel on top. Same footprint and floor, within 1 cm; 3 cm taller.
    @Test func hidingPlaceIsTheComputedBoxOfTheChartBoxAndLid() {
        let h = blueprint.layout.hidingPlace, g = HalleyGolden.hidingPlace
        #expect(abs(h.center.x - g.center.x) <= 0.01 && abs(h.center.z - g.center.z) <= 0.01)
        #expect(abs(h.size.x - g.size.x) <= 0.01 && abs(h.size.z - g.size.z) <= 0.01)
        #expect(abs((h.center.y - h.size.y / 2) - (g.center.y - g.size.y / 2)) <= 0.01, "same floor")
        #expect(h.size.y >= g.size.y && h.size.y - g.size.y <= 0.05)
        #expect(blueprint.layout.hidingContainer == "starChartBox")
    }

    @Test func statsAreNoWorse() {
        let s = blueprint.stats, g = HalleyGolden.stats
        #expect(s.nodes <= g.nodes + 1, "one wing node is added; the title node is merged away")
        #expect(s.drawnMeshes <= g.drawnMeshes)
        #expect(s.triangles <= g.triangles - 5_000, "the stroke title saves thousands of triangles: \(s.triangles)")
        #expect(s.materials <= g.materials)
        #expect(s.lights == g.lights && s.shadowLights == g.shadowLights)
    }

    @Test func figuresKeepTheirHandBuiltRigs() throws {
        for placement in HalleyLensDiorama.figures() {
            let rig = FigureSpec(look: placement.look).rig
            let golden = try #require(HalleyGolden.rigs[placement.look.suspect.rawValue])
            #expect(HalleyGolden.same(rig, golden), "\(placement.look.suspect.rawValue)")
            #expect(FigureRig.rig(for: placement.look.suspect, caseID: HalleyLensDiorama.caseID) == rig,
                    "the builder registered the rig")
        }
    }

    @Test func roomsKeepTheirTitlesAndOrder() {
        let l = blueprint.layout
        #expect(l.roomOrder.map(\.rawValue) == HalleyGolden.roomOrder)
        #expect(Dictionary(uniqueKeysWithValues: l.roomTitles.map { ($0.key.rawValue, $0.value) }) == HalleyGolden.roomTitles)
        #expect(l.briefingRoom == .domeRoom && l.prizeRoom == .domeRoom && l.hidingRoom == .archive)
        #expect(l.wings == [HalleyLensDiorama.wingID] && l.roomWing.count == 6)
    }

    @Test func theCatalogServesTheSpecBuiltObservatory() {
        #expect(DioramaCatalog.hasDiorama(HalleyLensDiorama.caseID))
        #expect(DioramaBuilder.isAvailable)
        #expect(SceneBuilder.halleyLens(caseFile: caseFile) == blueprint, "the transitional forward builds the same")
        #expect(blueprint.caseID == "halley-lens" && blueprint.theme == .observatory)
    }

    @Test func theTitleIsStrokeLetteredBrassOnThePlinth() {
        var texts = 0
        var plinthBrass: Mesh?
        MeshMath.walk(blueprint.root) { node, _ in
            if case .text? = node.shape { texts += 1 }
            if node.name == "plinth.brass-metal", let shape = node.shape { plinthBrass = MeshMath.mesh(for: shape) }
        }
        #expect(texts == 0)
        let lettering = Lettering.mesh("Pinecrest Observatory", capHeight: DioramaBuilder.titleCapHeight, depth: 0.03,
                                       stroke: DioramaBuilder.titleStroke)
        #expect((plinthBrass?.triangleCount ?? 0) >= lettering.triangleCount)
        #expect(lettering.triangleCount < 2_000, "\(lettering.triangleCount) triangles, the system font cost 7,978")
    }
}
