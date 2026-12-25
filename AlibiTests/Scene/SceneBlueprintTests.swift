import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct SceneBlueprintTests {
    let caseFile: CaseFile
    let blueprint: SceneBlueprint

    init() throws {
        caseFile = try EngineFixtures.shippedHalley()
        blueprint = try #require(DioramaCatalog.blueprint(for: caseFile))
    }

    // MARK: Helpers

    struct Visit {
        var node: NodeSpec
        var world: simd_float4x4
        var ancestors: [NodeSpec]
    }

    func visits() -> [Visit] {
        var out: [Visit] = []
        func go(_ n: NodeSpec, _ parent: simd_float4x4, _ path: [NodeSpec]) {
            let w = parent * MeshMath.transform(of: n)
            out.append(Visit(node: n, world: w, ancestors: path))
            for c in n.children { go(c, w, path + [n]) }
        }
        go(blueprint.root, matrix_identity_float4x4, [])
        return out
    }

    static func point(_ m: simd_float4x4, _ p: SIMD3<Float>) -> SIMD3<Float> {
        let v = m * SIMD4(p, 1)
        return SIMD3(v.x, v.y, v.z)
    }

    func interactables() -> [(target: SceneTarget, box: SceneLayout.Box)] {
        visits().compactMap { v in
            guard case let .interactable(target, collision)? = v.node.role else { return nil }
            let size: SIMD3<Float>
            switch collision {
            case let .box(s, _): size = s
            case let .cylinder(h, r): size = [2 * r, max(h, 2 * r), 2 * r]
            default: size = MeshMath.localBounds(of: collision)?.size ?? .zero
            }
            let corners = MeshMath.corners(of: SceneLayout.Box(center: .zero, size: size)).map { Self.point(v.world, $0) }
            return (target, MeshMath.box(around: corners)!)
        }
    }

    static func overlaps(_ a: SceneLayout.Box, _ b: SceneLayout.Box) -> Bool {
        let d = simd_abs(a.center - b.center), s = (a.size + b.size) / 2
        return d.x < s.x - 1e-4 && d.y < s.y - 1e-4 && d.z < s.z - 1e-4
    }

    static func contains(_ outer: SceneLayout.Box, _ inner: SceneLayout.Box, slack: Float = 0.01) -> Bool {
        let lo = outer.center - outer.size / 2 - slack, hi = outer.center + outer.size / 2 + slack
        let ilo = inner.center - inner.size / 2, ihi = inner.center + inner.size / 2
        return all(ilo .>= lo) && all(ihi .<= hi)
    }

    /// World-space static geometry: everything that is not part of an interactable, a lamp, the lens or the lid.
    func supportMeshes() -> [Mesh] {
        visits().compactMap { v in
            guard let shape = v.node.shape, let mesh = MeshMath.mesh(for: shape) else { return nil }
            let moving = (v.ancestors + [v.node]).contains { n in
                switch n.role {
                case .interactable?, .prize?, .hidingLid?, .opening?, .figure?: return true
                default: return n.light != nil
                }
            }
            return moving ? nil : mesh.transformed(by: v.world)
        }
    }

    func dropDistance(below box: SceneLayout.Box, meshes: [Mesh]) -> Float? {
        let origin = SIMD3<Float>(box.center.x, box.center.y - box.size.y / 2 + 0.005, box.center.z)
        return meshes.compactMap { MeshMath.raycast(origin: origin, direction: [0, -1, 0], mesh: $0) }.min()
    }

    // MARK: Coverage of the case

    @Test func oneInteractablePerSuspectEvidenceAndRoom() {
        let targets = interactables().map(\.target)
        for s in caseFile.suspects { #expect(targets.filter { $0 == .suspect(s.id) }.count == 1, "\(s.id.rawValue)") }
        for e in caseFile.evidence { #expect(targets.filter { $0 == .evidence(e.id) }.count == 1, "\(e.id.rawValue)") }
        for r in RoomID.halleyLens { #expect(targets.filter { $0 == .room(r) }.count == 1, "\(r)") }
        #expect(targets.count == caseFile.suspects.count + caseFile.evidence.count + RoomID.halleyLens.count)
    }

    @Test func sceneEvidenceIsTheDiscoverableSetAndTheCaseValidates() {
        let inScene = Set(blueprint.layout.evidence.keys)
        #expect(inScene == Set(caseFile.evidence.map(\.id)))
        #expect(CaseValidator().validate(caseFile, discoverable: inScene) == [])
    }

    @Test func layoutPlacesEveryoneWhereThePlanSays() {
        let l = blueprint.layout
        let s = { SuspectID(rawValue: $0) }, e = { EvidenceID(rawValue: $0) }
        #expect(l.suspectRoom == [s("vance"): .domeRoom, s("park"): .keyNook, s("bell"): .reception])
        #expect(l.evidenceRoom == [e("display-case"): .domeRoom, e("till-log"): .giftShop, e("key-log"): .keyNook,
                                   e("coat-ticket"): .reception, e("sale-memo"): .archive])
        #expect(Set(l.rooms.keys) == Set(RoomID.halleyLens))
        #expect(Self.contains(l.rooms[.archive]!, l.hidingPlace))
        #expect(Self.contains(l.rooms[.domeRoom]!, l.prizeHome))
        #expect(Self.contains(l.evidence[e("display-case")]!, l.prizeHome))
    }

    @Test func layoutBoxesSitInsideTheirRoomsAndTheBounds() {
        let l = blueprint.layout
        for (id, box) in l.suspects {
            #expect(Self.contains(l.rooms[l.suspectRoom[id]!]!, box), "\(id.rawValue)")
            #expect(abs((box.center.y - box.size.y / 2) - l.rooms[l.suspectRoom[id]!]!.center.y
                        + l.rooms[l.suspectRoom[id]!]!.size.y / 2) < 0.01, "\(id.rawValue) stands on its floor")
        }
        for (id, box) in l.evidence { #expect(Self.contains(l.rooms[l.evidenceRoom[id]!]!, box), "\(id.rawValue)") }
        for box in l.rooms.values { #expect(Self.contains(l.bounds, box)) }
        // Rooms do not overlap one another.
        let rooms = Array(l.rooms.values)
        for i in rooms.indices { for j in rooms.indices where i < j { #expect(!Self.overlaps(rooms[i], rooms[j])) } }
    }

    // MARK: Budgets (PLAN-3D 3.6)

    @Test func staysWithinBudget() {
        let s = blueprint.stats
        #expect(s.nodes <= 350, "nodes \(s.nodes)")
        #expect(s.drawnMeshes <= 150, "draws \(s.drawnMeshes)")
        #expect(s.triangles <= 60_000, "triangles \(s.triangles)")
        #expect(s.materials <= 20, "materials \(s.materials)")
        #expect(s.lights <= 10, "lights \(s.lights)")
        #expect(s.shadowLights <= 2, "shadow lights \(s.shadowLights)")
    }

    @Test func statsCountWhatTheTreeHolds() {
        let all = visits()
        let s = blueprint.stats
        #expect(s.nodes == all.count)
        #expect(s.drawnMeshes == all.filter { $0.node.shape != nil && $0.node.material != nil }.count)
        #expect(s.lights == all.filter { $0.node.light != nil }.count)
    }

    @Test func buildsQuicklyAndDeterministically() throws {
        let spec = try #require(DioramaCatalog.halleyLens())
        // Decision D29: the thread's processor time, never the wall clock.
        let start = BuildClock.threadSeconds()
        let again = DioramaBuilder.blueprint(for: spec, caseFile: caseFile)
        let elapsed = BuildClock.threadSeconds() - start
        #expect(again == blueprint)
        #expect(elapsed < 1.0, "build took \(elapsed) s of processor time")
    }

    // MARK: Structure

    @Test func everyFigureHasTheTenJointsNestedProperly() {
        for s in caseFile.suspects {
            let figure = visits().first { $0.node.role == .figure(s.id) }
            #expect(figure != nil)
            guard let figure else { continue }
            var joints: [FigureJoint: [String]] = [:]
            func go(_ n: NodeSpec, _ path: [String]) {
                if case let .joint(j)? = n.role { joints[j, default: []].append(path.joined(separator: "/")) }
                for c in n.children {
                    var p = path
                    if case let .joint(j)? = n.role { p.append(j.rawValue) }
                    go(c, p)
                }
            }
            go(figure.node, [])
            #expect(Set(joints.keys) == Set(FigureJoint.allCases), "\(s.id.rawValue)")
            #expect(joints.values.allSatisfy { $0.count == 1 })
            #expect(joints[.body] == ["root"])
            #expect(joints[.head] == ["root/body"])
            for j in [FigureJoint.eyeL, .eyeR, .browL, .browR] { #expect(joints[j] == ["root/body/head"]) }
            for j in [FigureJoint.handL, .handR, .prop] { #expect(joints[j] == ["root/body"]) }
            // The interactable wrapping the figure uses a capsule (cylinder) collision.
            let wrapper = figure.ancestors.last
            if case let .interactable(.suspect(id), .cylinder)? = wrapper?.role { #expect(id == s.id) } else {
                Issue.record("figure \(s.id.rawValue) is not wrapped by its interactable")
            }
        }
    }

    @Test func figuresHaveDistinctSilhouettes() {
        let l = blueprint.layout
        let heights = caseFile.suspects.map { l.suspects[$0.id]!.size.y }
        #expect(Set(heights.map { Int($0 * 20) }).count == heights.count)
        let v = l.suspects[SuspectID(rawValue: "vance")]!.size.y, p = l.suspects[SuspectID(rawValue: "park")]!.size.y
        #expect(v > p + 0.2, "Vance is the tallest, Park the shortest")
        for build in FigureLook.Build.allCases {
            let base = FigureSpec.base(for: build)
            #expect(abs(base.headRadius * 2 * 3.5 - base.height) < 0.25, "\(build): head about 1/3.5 of height")
        }
    }

    @Test func dioramaHasItsSetPieces() {
        let all = visits()
        #expect(all.filter { $0.node.role == .dioramaRoot }.count == 1)
        #expect(all.filter { $0.node.role == .prize }.count == 1)
        #expect(all.filter { $0.node.role == .opening(blueprint.layout.hidingContainer) }.count == 1)
        #expect(all.filter { $0.node.role == .skyGlow }.count == 1)
        for r in RoomID.halleyLens {
            #expect(all.filter { $0.node.role == .roomShell(r) }.count == 1)
            #expect(all.filter { $0.node.role == .lampGlow(r) }.count == 1)
        }
        #expect(all.contains { $0.node.name == "plinth.brass-metal" }, "the stroke-lettered title on the plinth")
        // The sky does not turn with the diorama.
        let sky = all.first { $0.node.name == "sky" }
        #expect(sky != nil && !(sky!.ancestors.contains { $0.role == .dioramaRoot }))
        // The lens starts hidden inside its box.
        let lens = all.first { $0.node.role == .prize }!
        let lensCentre = Self.point(lens.world, .zero)
        #expect(Self.contains(blueprint.layout.hidingPlace, SceneLayout.Box(center: lensCentre, size: SIMD3(repeating: 0.2))))
    }

    @Test func lightRigMatchesThePlan() {
        let lights = visits().compactMap { v -> (LightSpec, simd_float4x4)? in v.node.light.map { ($0, v.world) } }
        let roles = lights.map(\.0.role)
        #expect(roles.filter { $0 == .moon }.count == 1)
        #expect(roles.filter { $0 == .hero }.count == 1)
        #expect(roles.filter { $0 == .selection }.count == 1)
        #expect(roles.filter { $0 == .rim }.count == 1)
        for r in RoomID.halleyLens { #expect(roles.filter { $0 == .roomLamp(r) }.count == 1) }
        #expect(Set(lights.filter(\.0.castsShadow).map(\.0.role)) == [.moon, .hero])
        for (l, _) in lights where l.role != .moon && l.role != .hero && l.role != .selection {
            if case let .point(radius) = l.kind { #expect(radius <= 3.5) } else { Issue.record("\(l.role) is not a point light") }
        }
        // The hero spot aims at the display case.
        let (_, heroWorld) = lights.first { $0.0.role == .hero }!
        let from = Self.point(heroWorld, .zero), ahead = Self.point(heroWorld, [0, 0, -1])
        let toCase = simd_normalize(blueprint.layout.prizeHome.center - from)
        #expect(simd_dot(simd_normalize(ahead - from), toCase) > 0.995)
        // The moon comes from the upper right front.
        let (_, moonWorld) = lights.first { $0.0.role == .moon }!
        let dir = Self.point(moonWorld, [0, 0, -1]) - Self.point(moonWorld, .zero)
        #expect(dir.x < 0 && dir.y < 0 && dir.z < 0)
    }

    @Test func everyMaterialComesFromThePalette() {
        let table = Set(Palette.materials)
        for v in visits() where v.node.shape != nil {
            #expect(v.node.material != nil, "\(v.node.name) has a shape but no material")
            if let m = v.node.material { #expect(table.contains(m), "\(v.node.name): \(m)") }
        }
    }

    @Test func brassMeansTapMe() {
        for v in visits() where v.node.material?.color == .brass {
            let allowed = (v.ancestors + [v.node]).contains { n in
                switch n.role {
                case .evidenceProp?,  .prize?: return true
                default: return n.name.hasPrefix("building.") || n.name.hasPrefix("plinth.")
                }
            }
            #expect(allowed, "\(v.node.name) is brass but not evidence, lens or title")
        }
        for e in caseFile.evidence {
            let prop = visits().first { $0.node.role == .evidenceProp(e.id) }!
            var materials = Set<MaterialSpec>()
            var parts = 0
            MeshMath.walk(prop.node) { n, _ in if let m = n.material { materials.insert(m); parts += 1 } }
            #expect(materials.contains(Palette.brass), "\(e.id.rawValue) shows brass")
            #expect(materials.count >= 2 && parts >= 2, "\(e.id.rawValue) has a second material")
        }
    }

    @Test func geometryIsWellFormed() {
        for v in visits() {
            guard case let .triangles(positions, normals, indices)? = v.node.shape else { continue }
            #expect(!indices.isEmpty && indices.count % 3 == 0, "\(v.node.name)")
            #expect(normals.count == positions.count, "\(v.node.name)")
            #expect(indices.allSatisfy { Int($0) < positions.count }, "\(v.node.name)")
            #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(v.node.name)")
            #expect(MeshMathTests.windingAgrees(Mesh(positions: positions, normals: normals, indices: indices)),
                    "\(v.node.name) winding")
        }
    }

    // MARK: Physical sanity

    @Test func nothingFloatsOrSinks() {
        let supports = supportMeshes()
        for (id, box) in blueprint.layout.evidence {
            let d = dropDistance(below: box, meshes: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
        for (id, box) in blueprint.layout.suspects {
            let d = dropDistance(below: box, meshes: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
    }

    @Test func interactablesDoNotOverlap() {
        let items = interactables()
        let actors = items.filter { if case .room = $0.target { false } else { true } }
        for i in actors.indices { for j in actors.indices where i < j {
            #expect(!Self.overlaps(actors[i].box, actors[j].box), "\(actors[i].target) overlaps \(actors[j].target)")
        } }
        let rooms = items.filter { if case .room = $0.target { true } else { false } }
        for i in rooms.indices { for j in rooms.indices where i < j { #expect(!Self.overlaps(rooms[i].box, rooms[j].box)) } }
        // Every actor's tap volume covers its art.
        for (id, box) in blueprint.layout.evidence {
            let hit = items.first { $0.target == .evidence(id) }!.box
            #expect(Self.contains(hit, box))
        }
    }

    @Test func emptyCaseStillBuilds() throws {
        var c = caseFile
        c.evidence = []
        c.suspects = []
        let spec = try #require(DioramaCatalog.halleyLens())
        let b = try #require(DioramaBuilder.blueprint(for: spec, caseFile: c))
        #expect(b.layout.evidence.isEmpty && b.layout.suspects.isEmpty)
        #expect(b.layout.rooms.count == RoomID.halleyLens.count)
    }
}
