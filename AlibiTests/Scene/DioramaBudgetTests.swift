import Foundation
import simd
import Testing
@testable import Alibi

/// PLAN-GAME 4.5: both budget rows, six rooms a wing, the wing envelope, proxies and build time, for every
/// buildable diorama and the two-wing fixture.
@Suite struct DioramaBudgetTests {
    static func everything() throws -> [SceneBlueprint] {
        try DioramaBuilderTests.catalogBlueprints().map(\.1) + [KitFixtures.blueprint()]
    }

    @Test func wholeBlueprintsStayWithinBudget() throws {
        for b in try Self.everything() {
            let s = b.stats
            #expect(s.nodes <= 700, "\(b.caseID): nodes \(s.nodes)")
            #expect(s.triangles <= 120_000, "\(b.caseID): triangles \(s.triangles)")
            #expect(s.materials <= 20, "\(b.caseID): materials \(s.materials)")
            #expect(s.lights <= 18, "\(b.caseID): lights \(s.lights)")
        }
    }

    @Test func whatIsVisibleWithAnyWingActiveStaysWithinBudget() throws {
        for b in try Self.everything() {
            for wing in b.layout.wings {
                let s = b.stats(activeWing: wing)
                let label = "\(b.caseID)/\(wing.rawValue)"
                #expect(s.nodes <= 350, "\(label): nodes \(s.nodes)")
                #expect(s.drawnMeshes <= 150, "\(label): draws \(s.drawnMeshes)")
                #expect(s.triangles <= 60_000, "\(label): triangles \(s.triangles)")
                #expect(s.materials <= 20, "\(label): materials \(s.materials)")
                #expect(s.lights <= 10, "\(label): lights \(s.lights)")
                #expect(s.shadowLights <= 2, "\(label): shadow lights \(s.shadowLights)")
            }
        }
    }

    @Test func wingsHoldSixRoomsAndFitTheEnvelope() throws {
        let specs = DioramaCatalog.all + [KitFixtures.spec()]
        for spec in specs {
            #expect((1...DioramaBuilder.maxWings).contains(spec.wings.count), "\(spec.caseID)")
            for wing in spec.wings {
                #expect(wing.rooms.count <= DioramaBuilder.maxRoomsPerWing, "\(spec.caseID)/\(wing.id.rawValue)")
                #expect(wing.width <= DioramaBuilder.wingEnvelope.x, "\(spec.caseID)/\(wing.id.rawValue) width")
                #expect(wing.height <= DioramaBuilder.wingEnvelope.y, "\(spec.caseID)/\(wing.id.rawValue) height")
            }
        }
        for b in try Self.everything() {
            for (wing, box) in b.layout.wingBounds {
                #expect(box.size.x <= DioramaBuilder.wingEnvelope.x + 0.5 && box.size.y <= DioramaBuilder.wingEnvelope.y + 0.5
                        && box.size.z <= DioramaBuilder.wingEnvelope.z, "\(b.caseID)/\(wing.rawValue): \(box.size)")
            }
        }
    }

    @MainActor @Test func onlyTheActiveWingsLampsAreLit() throws {
        let b = try KitFixtures.blueprint()
        for wing in b.layout.wings {
            var s = SceneSnapshot()
            s.focus = .overview
            s.lighting = .gala
            s.wing = wing
            let levels = LightRig.levels(for: s, layout: b.layout)
            let lit = Set(levels.lamps.keys)
            #expect(lit == Set(b.layout.roomOrder.filter { b.layout.roomWing[$0] == wing }), "\(wing.rawValue)")
            #expect(lit.count + 3 <= 10, "lamps, hero, selection and rim stay within ten lights")
        }
    }

    @Test func buildsFast() throws {
        let file = try EngineFixtures.shippedHalley()
        let spec = try #require(DioramaCatalog.halleyLens())
        var best = Double.infinity
        for _ in 0..<3 {
            let start = Date()
            _ = DioramaBuilder.blueprint(for: spec, caseFile: file)
            best = min(best, Date().timeIntervalSince(start))
        }
        #expect(best < 0.3, "build took \(best) s")
    }
}
