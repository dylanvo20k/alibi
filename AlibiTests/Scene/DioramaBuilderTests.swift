import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct DioramaBuilderTests {
    static func halley() throws -> SceneBlueprint {
        try #require(DioramaCatalog.blueprint(for: EngineFixtures.shippedHalley()))
    }

    /// Every bundled case that has a spec, with its blueprint.
    static func catalogBlueprints() throws -> [(String, SceneBlueprint)] {
        try DioramaCatalog.caseIDs.compactMap { id in
            guard DioramaCatalog.spec(for: id) != nil else { return nil }
            let file = try CaseRepository().loadCase(id: id)
            return (id, try #require(DioramaCatalog.blueprint(for: file), "\(id) builds"))
        }
    }

    static func walk(_ b: SceneBlueprint) -> [(node: NodeSpec, world: simd_float4x4)] {
        var out: [(node: NodeSpec, world: simd_float4x4)] = []
        MeshMath.walk(b.root) { out.append((node: $0, world: $1)) }
        return out
    }

    static func point(_ m: simd_float4x4, _ p: SIMD3<Float> = .zero) -> SIMD3<Float> {
        let v = m * SIMD4(p, 1)
        return SIMD3(v.x, v.y, v.z)
    }

    static func contains(_ outer: SceneLayout.Box, _ p: SIMD3<Float>, slack: Float = 0.01) -> Bool {
        all(simd_abs(p - outer.center) .<= outer.size / 2 + slack)
    }

    // MARK: Grid

    @Test func wingGridGivesInteriorsAndOrigins() {
        let wing = HalleyLensDiorama.wingShape
        #expect(wing.boundaries == [-6, -2.5, 3, 6])
        let left = wing.interior(column: 0), middle = wing.interior(column: 1), right = wing.interior(column: 2)
        #expect(abs(left.x0 - -5.85) < 1e-5 && abs(left.x1 - -2.575) < 1e-5)
        #expect(abs(middle.x0 - -2.425) < 1e-5 && abs(middle.x1 - 2.925) < 1e-5)
        #expect(abs(right.x1 - 5.85) < 1e-5)
        let both = wing.interior(column: 1, span: 2)
        #expect(abs(both.x0 - middle.x0) < 1e-5 && abs(both.x1 - right.x1) < 1e-5)
        #expect(wing.floor(storey: 1) == 3 && wing.width == 12 && wing.height == 6)
    }

    @Test func theLastColumnAlwaysHasARightWall() throws {
        var spec = try #require(DioramaCatalog.halleyLens())
        for i in spec.wings[0].rooms.indices { spec.wings[0].rooms[i].shell.rightWall = false }
        let b = try #require(DioramaBuilder.blueprint(for: spec, caseFile: EngineFixtures.shippedHalley()))
        let wall = try #require(Self.walk(b).first { $0.node.name == "room.keyNook.slate-matte" })
        let mesh = try #require(wall.node.shape.flatMap(MeshMath.mesh(for:))).transformed(by: wall.world)
        #expect(mesh.positions.contains { $0.x > 5.95 && $0.z > 1 }, "a side wall runs along the wing's right edge")
    }

    // MARK: Validation

    @Test func structuralProblemsStopTheBuild() throws {
        let good = try #require(DioramaCatalog.halleyLens())
        #expect(DioramaBuilder.problems(in: good).isEmpty)
        #expect(DioramaBuilder.problems(in: KitFixtures.spec()).isEmpty)
        let file = try EngineFixtures.shippedHalley()

        var noWings = good
        noWings.wings = []
        var crowded = good
        crowded.wings[0].rooms += [RoomSpec(id: RoomID("extra"), title: "Extra", column: 0, storey: 0)]
        var outside = good
        outside.wings[0].rooms[0].column = 3
        var lost = good
        lost.figures[0].room = RoomID("nowhere")
        var unboxed = good
        unboxed.prize.hiddenIn = "nothing"
        var hiddenNowhere = good
        hiddenNowhere.evidence[0].concealedIn = "nothing"
        var twice = good
        twice.wings[0].rooms[1].id = twice.wings[0].rooms[0].id
        for (name, spec) in [("no wings", noWings), ("shared cell", crowded), ("outside", outside), ("lost figure", lost),
                             ("no prize box", unboxed), ("no container", hiddenNowhere), ("duplicate", twice)] {
            #expect(!DioramaBuilder.problems(in: spec).isEmpty, "\(name)")
            #expect(DioramaBuilder.blueprint(for: spec, caseFile: file) == nil, "\(name)")
        }
        var many = KitFixtures.spec()
        many.wings[0].rooms += (0..<1).map { RoomSpec(id: RoomID("x\($0)"), title: "X", column: 0, storey: 0) }
        #expect(DioramaBuilder.problems(in: many).contains { $0.contains("at most 6") })
    }

    @Test func buildsAreDeterministic() throws {
        let file = try EngineFixtures.shippedHalley()
        let spec = try #require(DioramaCatalog.halleyLens())
        #expect(DioramaBuilder.blueprint(for: spec, caseFile: file) == DioramaBuilder.blueprint(for: spec, caseFile: file))
        #expect(try KitFixtures.blueprint() == KitFixtures.blueprint())
    }

    // MARK: The catalog

    @Test func everyBundledCaseWithASpecBuildsAndOnlyThoseHaveADiorama() throws {
        let built = try Self.catalogBlueprints()
        #expect(built.contains { $0.0 == "halley-lens" })
        for id in DioramaCatalog.caseIDs {
            let hasSpec = DioramaCatalog.spec(for: id) != nil
            #expect(DioramaCatalog.hasDiorama(id) == hasSpec, "\(id)")
            #expect(built.contains { $0.0 == id } == hasSpec, "\(id)")
        }
        #expect(!DioramaCatalog.hasDiorama("no-such-case"))
        for (id, blueprint) in built {
            #expect(blueprint.caseID == id)
            #expect(DioramaBuilder.problems(in: DioramaCatalog.spec(for: id)!).isEmpty)
        }
    }

    @Test func blueprintsAreCachedPerCase() throws {
        let file = try EngineFixtures.shippedHalley()
        let a = try #require(DioramaCatalog.blueprint(for: file))
        var trimmed = file
        trimmed.evidence = []
        let b = try #require(DioramaCatalog.blueprint(for: trimmed))
        #expect(a.layout.evidence.count == 5 && b.layout.evidence.isEmpty, "a trimmed case never reads the full one")
        #expect(DioramaCatalog.blueprint(for: file) == a)
    }

    /// PLAN-GAME 8.6: no system font, sphere or rounded box in any blueprint.
    @Test func noBlueprintUsesSystemShapes() throws {
        let all = try Self.catalogBlueprints().map(\.1) + [KitFixtures.blueprint()]
        for b in all {
            for (node, _) in Self.walk(b) {
                switch node.shape {
                case .text?: Issue.record("\(b.caseID): system text \(node.name)")
                case .sphere?: Issue.record("\(b.caseID): system sphere \(node.name)")
                case .box(_, let r)? where r > 0: Issue.record("\(b.caseID): rounded box \(node.name)")
                default: break
                }
            }
        }
    }

    // MARK: Openings, containers, the prize

    @Test func containersOpeningsAndConcealedEvidence() throws {
        let b = try KitFixtures.blueprint()
        let l = b.layout
        #expect(Set(l.containers.keys) == ["chest", "crate"])
        #expect(l.containerRoom == ["chest": RoomID("library"), "crate": RoomID("kitchen")])
        #expect(l.evidenceContainer == [KitFixtures.item(.photo): "chest", KitFixtures.item(.keyTag): "crate"])
        let nodes = Self.walk(b)
        for id in ["chest", "crate"] {
            #expect(nodes.filter { $0.node.role == .opening(id) }.count == 1, "\(id) opening")
            #expect(nodes.filter { $0.node.name == DioramaBuilder.openPoseName(id) }.count == 1, "\(id) open pose")
            let hits = nodes.filter { if case .interactable(.container(id), _)? = $0.node.role { true } else { false } }
            #expect(hits.count == 1, "\(id) can be tapped (it hides evidence)")
        }
        for (item, container) in l.evidenceContainer {
            let box = try #require(l.evidence[item])
            #expect(Self.contains(l.containers[container]!, box.center), "\(item.rawValue) sits in \(container)")
        }
        // Halley's chart box hides only the prize: it opens in the reveal and is never a tap target.
        let h = try Self.halley()
        #expect(!Self.walk(h).contains { if case .interactable(.container, _)? = $0.node.role { true } else { false } })
        #expect(Self.walk(h).filter { $0.node.role == .opening("starChartBox") }.count == 1)
    }

    @Test func thePrizeStartsInsideItsHidingPlace() throws {
        for b in [try Self.halley(), try KitFixtures.blueprint()] {
            let prize = try #require(Self.walk(b).first { $0.node.role == .prize })
            #expect(Self.contains(b.layout.hidingPlace, Self.point(prize.world)), "\(b.caseID)")
            #expect(b.layout.containers[b.layout.hidingContainer] == b.layout.hidingPlace)
            #expect(Self.contains(b.layout.rooms[b.layout.prizeRoom!]!, b.layout.prizeHome.center))
        }
    }

    // MARK: Wings

    @Test func twoWingsGetProxiesAndOneWingGetsNone() throws {
        let b = try KitFixtures.blueprint()
        let l = b.layout
        #expect(l.wings == [KitFixtures.front, KitFixtures.back])
        #expect(l.wingTitles[KitFixtures.back] == "Service Wing")
        #expect(l.roomWing[RoomID("loft")] == KitFixtures.back && l.roomWing[RoomID("hall")] == KitFixtures.front)
        for wing in l.wings {
            let rooms = l.roomOrder.filter { l.roomWing[$0] == wing }
            #expect(rooms.count <= DioramaBuilder.maxRoomsPerWing)
            for r in rooms { #expect(Self.contains(l.wingBounds[wing]!, l.rooms[r]!.center), "\(r.rawValue)") }
            let proxy = try #require(Self.walk(b).first { $0.node.role == .wingProxy(wing) })
            var meshes = 0, triangles = 0, taps = 0
            MeshMath.walk(proxy.node) { n, _ in
                if let s = n.shape { meshes += 1; triangles += MeshMath.estimatedTriangles(s) }
                if case .interactable(.wing(wing), _)? = n.role { taps += 1 }
            }
            #expect(meshes <= 3 && triangles <= 1_500, "\(wing.rawValue): \(meshes) meshes, \(triangles) triangles")
            #expect(taps == 1)
        }
        let h = try Self.halley()
        #expect(!Self.walk(h).contains { if case .wingProxy? = $0.node.role { true } else { false } })
        #expect(Self.walk(h).filter { $0.node.role == .wing(HalleyLensDiorama.wingID) }.count == 1)
    }

    // MARK: Guest spots

    @Test func guestSpotsAreClearFloorBesideEachFigure() throws {
        for b in [try Self.halley(), try KitFixtures.blueprint()] {
            let l = b.layout
            #expect(Set(l.guestSpot.keys) == Set(l.suspects.keys), "\(b.caseID)")
            for (id, spot) in l.guestSpot {
                let room = try #require(l.rooms[l.suspectRoom[id]!])
                let floor = room.center.y - room.size.y / 2
                #expect(abs(spot.y - floor) < 1e-3, "\(id.rawValue) stands on the floor")
                #expect(abs(spot.x - room.center.x) <= room.size.x / 2 - DioramaBuilder.guestWallMargin + 1e-3)
                #expect(abs(spot.z - room.center.z) <= room.size.z / 2 - DioramaBuilder.guestWallMargin + 1e-3)
                let host = l.suspects[id]!.center
                #expect(simd_distance(SIMD2(spot.x, spot.z), SIMD2(host.x, host.z)) < 1.2, "\(id.rawValue) beside the host")
                for (other, box) in l.suspects where other != id && abs(box.center.y - spot.y) < 2 {
                    #expect(simd_distance(SIMD2(spot.x, spot.z), SIMD2(box.center.x, box.center.z))
                            >= DioramaBuilder.guestClearance - 1e-3, "\(id.rawValue) clear of \(other.rawValue)")
                }
            }
        }
    }

    // MARK: Edge cases

    @Test func anEmptyCaseStillBuildsEveryRoom() throws {
        var file = try KitFixtures.caseFile()
        file.suspects = []
        file.evidence = []
        let b = try #require(DioramaBuilder.blueprint(for: KitFixtures.spec(), caseFile: file))
        #expect(b.layout.suspects.isEmpty && b.layout.evidence.isEmpty && b.layout.guestSpot.isEmpty)
        #expect(b.layout.rooms.count == 9)
        #expect(!Self.walk(b).contains { if case .interactable(.container, _)? = $0.node.role { true } else { false } },
                "nothing is hidden, so no container is tappable")
    }

    @Test func letteringCoversTitlesAndSkipsTheUnknown() {
        #expect(Lettering.canLetter("Kit House & Yard"))
        #expect(Lettering.canLetter("The Prompt Book, Act 2!"))
        #expect(Lettering.canLetter("Café"), "accents are dropped")
        #expect(!Lettering.canLetter("№"))
        #expect(Lettering.mesh("№", capHeight: 0.1, depth: 0.01).isEmpty)
        #expect(Lettering.width("AB", stroke: 0.16) > Lettering.width("A", stroke: 0.16))
    }
}
