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

    /// The cases whose wings were built for the wide envelope before a wing could be tall (decision D25).
    static let wideCases: Set<String> = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart",
                                         KitFixtures.caseID]

    /// A wing fits the wide envelope (13 x 7 x 5.5 m) or, with at most three columns and a storey of 2.6 m or
    /// more, the tall one (11 x 12.5 x 5.5 m). The rule is the builder's, so a wing that fits neither never builds.
    @Test func wingsHoldSixRoomsAndFitTheirEnvelope() throws {
        let specs = DioramaCatalog.all + [KitFixtures.spec()]
        var envelopes: [String: SIMD3<Float>] = [:]
        for spec in specs {
            #expect((1...DioramaBuilder.maxWings).contains(spec.wings.count), "\(spec.caseID)")
            for wing in spec.wings {
                let label = "\(spec.caseID)/\(wing.id.rawValue)"
                #expect(wing.rooms.count <= DioramaBuilder.maxRoomsPerWing, "\(label)")
                let envelope = try #require(DioramaBuilder.envelope(for: wing), "\(label) fits an envelope")
                envelopes["\(spec.caseID)/\(wing.id.rawValue)"] = envelope
                #expect(wing.width <= envelope.x + 1e-4, "\(label) width")
                #expect(wing.height <= envelope.y + 1e-4, "\(label) height")
                if Self.wideCases.contains(spec.caseID) {
                    #expect(envelope == DioramaBuilder.wingEnvelope, "\(label) keeps the wide envelope")
                }
                if DioramaBuilder.isTall(wing) {
                    #expect(wing.columnWidths.count <= DioramaBuilder.tallWingColumns, "\(label) columns")
                    #expect(wing.storeyHeight >= DioramaBuilder.tallWingStorey, "\(label) storey")
                }
            }
        }
        for b in try Self.everything() {
            for (wing, box) in b.layout.wingBounds {
                let label = "\(b.caseID)/\(wing.rawValue)"
                let envelope = try #require(envelopes[label], "\(label)")
                #expect(box.size.x <= envelope.x + 0.5 && box.size.y <= envelope.y + 0.5 && box.size.z <= envelope.z,
                        "\(label): \(box.size)")
            }
        }
    }

    /// The rule itself, on bare grids: what is wide, what is tall, and what is neither.
    @Test func theEnvelopeRuleKnowsWideFromTall() throws {
        func wing(_ columns: [Float], storeys: Int, storey: Float = 3) -> WingSpec {
            WingSpec(id: WingID("w"), title: "W", origin: .zero, columnWidths: columns, storeys: storeys,
                     storeyHeight: storey, rooms: [])
        }
        let wide = DioramaBuilder.wingEnvelope, tall = DioramaBuilder.tallWingEnvelope
        #expect(wide == SIMD3<Float>(13, 7, 5.5) && tall == SIMD3<Float>(11, 12.5, 5.5))
        #expect(DioramaBuilder.envelope(for: wing([4.5, 4, 4.5], storeys: 2)) == wide)
        #expect(DioramaBuilder.envelope(for: wing([3.25, 3.25, 3.25, 3.25], storeys: 2)) == wide, "four columns, wide")
        // Tall: four storeys of 3 m, or of 2.6 m; at most three columns and 11 m.
        #expect(DioramaBuilder.envelope(for: wing([3.6, 3.2, 3.4], storeys: 4)) == tall)
        #expect(DioramaBuilder.envelope(for: wing([3.5, 3.5, 3.5], storeys: 4, storey: 2.6)) == tall)
        #expect(DioramaBuilder.isTall(wing([3.4], storeys: 3)) && !DioramaBuilder.isTall(wing([3.4], storeys: 2)))
        // Neither: too tall for anything, tall and too wide, tall with four columns, tall on a squat storey.
        #expect(DioramaBuilder.envelope(for: wing([3.4], storeys: 5)) == nil)
        #expect(DioramaBuilder.envelope(for: wing([4, 4, 4], storeys: 3)) == nil)
        #expect(DioramaBuilder.envelope(for: wing([2.5, 2.5, 2.5, 2.5], storeys: 3)) == nil)
        #expect(DioramaBuilder.envelope(for: wing([3.4, 3.4, 3.4], storeys: 4, storey: 2.5)) == nil)
        // A wing that fits neither stops the build.
        var spec = try #require(DioramaCatalog.halleyLens())
        spec.wings[0].storeys = 3
        #expect(DioramaBuilder.problems(in: spec).contains { $0.contains("envelope") })
        #expect(DioramaBuilder.blueprint(for: spec, caseFile: try EngineFixtures.shippedHalley()) == nil)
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

    /// Decision D29: the limit is on the thread's processor time, best of three.
    @Test func buildsFast() throws {
        let file = try EngineFixtures.shippedHalley()
        let spec = try #require(DioramaCatalog.halleyLens())
        let best = BuildClock.best { _ = DioramaBuilder.blueprint(for: spec, caseFile: file) }
        #expect(best < 0.3, "build took \(best) s of processor time")
    }
}
