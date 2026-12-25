import Foundation
import simd
import Testing
@testable import Alibi

/// The Prompt Book's diorama (docs/specs/DIO-prompt.md section 10): the spec against the content, the built
/// layout, the kit's invariants, the room modules, budgets, the theme, the shots and the façade.
@Suite struct PromptBookTests {
    typealias D = PromptBookDiorama
    typealias Box = SceneLayout.Box

    let file: CaseFile
    let spec: DioramaSpec
    let blueprint: SceneBlueprint
    var layout: SceneLayout { blueprint.layout }

    init() throws {
        file = try CaseRepository().loadCase(id: D.caseID)
        spec = try #require(DioramaCatalog.promptBook())
        blueprint = try #require(DioramaBuilder.blueprint(for: spec, caseFile: file))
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

    static func point(_ m: simd_float4x4, _ p: SIMD3<Float> = .zero) -> SIMD3<Float> {
        let v = m * SIMD4(p, 1)
        return SIMD3(v.x, v.y, v.z)
    }

    static func contains(_ outer: Box, _ p: SIMD3<Float>, slack: Float = 0.01) -> Bool {
        all(simd_abs(p - outer.center) .<= outer.size / 2 + slack)
    }

    static func contains(_ outer: Box, _ inner: Box, slack: Float = 0.01) -> Bool {
        let lo = outer.center - outer.size / 2 - slack, hi = outer.center + outer.size / 2 + slack
        return all(inner.center - inner.size / 2 .>= lo) && all(inner.center + inner.size / 2 .<= hi)
    }

    static func overlaps(_ a: Box, _ b: Box) -> Bool {
        let d = simd_abs(a.center - b.center), s = (a.size + b.size) / 2
        return d.x < s.x - 1e-4 && d.y < s.y - 1e-4 && d.z < s.z - 1e-4
    }

    /// Tap volumes in world space.
    func interactables() -> [(target: SceneTarget, box: Box)] {
        visits().compactMap { v in
            guard case let .interactable(target, collision)? = v.node.role else { return nil }
            let size: SIMD3<Float>
            switch collision {
            case let .box(s, _): size = s
            case let .cylinder(h, r): size = [2 * r, max(h, 2 * r), 2 * r]
            default: size = MeshMath.localBounds(of: collision)?.size ?? .zero
            }
            let corners = MeshMath.corners(of: Box(center: .zero, size: size)).map { Self.point(v.world, $0) }
            return (target, MeshMath.box(around: corners)!)
        }
    }

    /// Whether a node, or one of its ancestors, moves or is an actor (not static support).
    static func isActor(_ v: Visit) -> Bool {
        (v.ancestors + [v.node]).contains { n in
            switch n.role {
            case .interactable?, .prize?, .hidingLid?, .opening?, .figure?, .facade?: return true
            default: return n.light != nil
            }
        }
    }

    /// World-space static geometry, optionally only that of one room.
    func supportMeshes(in room: RoomID? = nil, withEvidence: Bool = false) -> [Mesh] {
        visits().compactMap { v in
            guard let shape = v.node.shape, let mesh = MeshMath.mesh(for: shape) else { return nil }
            let isEvidence = (v.ancestors + [v.node]).contains { if case .evidenceProp? = $0.role { true } else { false } }
            guard !Self.isActor(v) || (withEvidence && isEvidence) else { return nil }
            if let room, !(v.ancestors + [v.node]).contains(where: { $0.role == .roomShell(room) }) { return nil }
            return mesh.transformed(by: v.world)
        }
    }

    static func drop(from origin: SIMD3<Float>, meshes: [Mesh]) -> Float? {
        meshes.compactMap { MeshMath.raycast(origin: origin, direction: [0, -1, 0], mesh: $0) }.min()
    }

    /// The case's walkthrough staging, read straight from the bundled JSON.
    struct Walk: Decodable {
        struct Prize: Decodable { var name: String; var home: String; var hidden: String; var container: String }
        struct Staging: Decodable {
            var evidenceRooms: [String: String]
            var concealed: [String: String]
            var prize: Prize
        }
        struct Move: Decodable { var move: String; var evidence: String? }
        var staging: Staging
        var moves: [Move]
    }

    static func walkthrough() throws -> Walk {
        let name = "\(D.caseID)-walkthrough"
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Walkthroughs")
            ?? Bundle.main.url(forResource: name, withExtension: "json"))
        return try JSONDecoder().decode(Walk.self, from: Data(contentsOf: url))
    }

    var rooms: [RoomSpec] { spec.wings.flatMap(\.rooms) }
    var openings: [String: OpeningSpec] {
        Dictionary(uniqueKeysWithValues: rooms.flatMap(\.props).compactMap(\.opening).map { ($0.id, $0) })
    }

    // MARK: 1. The spec

    @Test func specBuildsAndTheCaseIsListed() {
        #expect(DioramaBuilder.problems(in: spec).isEmpty, "\(DioramaBuilder.problems(in: spec))")
        #expect(DioramaCatalog.hasDiorama(D.caseID))
        #expect(DioramaCatalog.blueprint(for: file) != nil)
        #expect(blueprint.caseID == D.caseID && blueprint.theme == .theatre)
        #expect(Lettering.canLetter(spec.plinthTitle) && spec.plinthTitle.count <= 24)
    }

    @Test func roomsAreTheContentsRooms() throws {
        let ids = Set(rooms.map(\.id.rawValue))
        #expect(ids == Set(file.meta.audio.rooms.keys))
        let walk = try Self.walkthrough()
        #expect(Set(walk.staging.evidenceRooms.values).isSubset(of: ids))
        #expect(ids.contains(walk.staging.prize.home) && ids.contains(walk.staging.prize.hidden))
        #expect(rooms.count == 6 && spec.wings.count == 1)
        #expect(layout.roomOrder.count == 6 && Set(layout.roomOrder) == Set(layout.rooms.keys))
        for room in rooms {
            #expect(room.lamp != nil, "\(room.id.rawValue) has a lamp")
            #expect(layout.roomTitles[room.id] == room.title && !room.title.isEmpty)
            #expect(Lettering.canLetter(room.title), "\(room.title) can be lettered")
        }
        let wing = spec.wings[0]
        #expect(wing.width <= DioramaBuilder.wingEnvelope.x && wing.height <= DioramaBuilder.wingEnvelope.y)
        #expect(layout.briefingRoom == D.stage)
    }

    /// The case text's vertical relations survive the two-storey grid.
    @Test func gridKeepsTheTheatresGeography() {
        let byID = Dictionary(uniqueKeysWithValues: rooms.map { ($0.id, $0) })
        let stage = byID[D.stage]!, trap = byID[D.trapRoom]!
        #expect(trap.column == stage.column && trap.storey == stage.storey - 1, "the trap room is under the stage")
        #expect(byID[D.producersOffice]!.storey == 1 && byID[D.flyGallery]!.storey == 1, "office and gallery upstairs")
        #expect(byID[D.propStore]!.storey == 0 && byID[D.dressingRooms]!.storey == 0)
        let adjacent = RoomAdjacency.adjacentRooms(in: layout)
        for pair: Set<RoomID> in [[D.producersOffice, D.stage], [D.stage, D.flyGallery], [D.stage, D.trapRoom],
                                  [D.trapRoom, D.propStore], [D.trapRoom, D.dressingRooms]] {
            #expect(adjacent.contains(pair), "\(pair.map(\.rawValue)) touch")
        }
    }

    // MARK: 2. Content

    @Test func everySuspectHasOneFigureInItsRoom() {
        let suspects = file.suspects.map(\.id)
        #expect(spec.figures.count == suspects.count)
        for s in suspects { #expect(spec.figures.filter { $0.look.suspect == s }.count == 1, "\(s.rawValue)") }
        let expected: [SuspectID: RoomID] = [D.who("marchetti"): D.producersOffice, D.who("okafor"): D.propStore,
                                             D.who("vale"): D.dressingRooms, D.who("lark"): D.stage]
        #expect(layout.suspectRoom == expected)
        for f in spec.figures {
            #expect((0.92...1.08).contains(f.look.heightScale), "\(f.look.suspect.rawValue) height")
        }
    }

    @Test func everyItemIsPlacedOnceInItsStagingRoom() throws {
        let walk = try Self.walkthrough()
        #expect(spec.evidence.count == file.evidence.count)
        for e in file.evidence {
            let placed = spec.evidence.filter { $0.id == e.id }
            #expect(placed.count == 1, "\(e.id.rawValue) placed once")
            #expect(placed.first?.room.rawValue == walk.staging.evidenceRooms[e.id.rawValue], "\(e.id.rawValue) room")
            #expect(layout.evidenceRoom[e.id]?.rawValue == walk.staging.evidenceRooms[e.id.rawValue])
        }
    }

    @Test func concealedItemsSitInTheirContainers() throws {
        let walk = try Self.walkthrough()
        let concealed = spec.evidence.filter { $0.concealedIn != nil }
        #expect(Set(concealed.map(\.id.rawValue)) == Set(walk.staging.concealed.keys))
        #expect(layout.evidenceContainer == [D.ev("cover-letter"): D.deskDrawer, D.ev("key-tag"): D.overcoat])
        let nodes = visits()
        for item in concealed {
            let container = try #require(item.concealedIn)
            let opening = try #require(openings[container], "\(container) is an opening")
            // The container's name says what the content's prose says.
            let prose = walk.staging.concealed[item.id.rawValue]!.lowercased()
            let words = opening.title.lowercased().split(separator: " ").filter { $0.count >= 5 }
            #expect(words.contains { prose.contains($0) }, "\(opening.title) vs \(prose)")
            #expect(layout.containerRoom[container] == item.room)
            let box = try #require(layout.evidence[item.id])
            #expect(Self.contains(layout.containers[container]!, box.center), "\(item.id.rawValue) inside \(container)")
            #expect(nodes.filter { $0.node.role == .opening(container) }.count == 1)
            #expect(nodes.filter { $0.node.name == DioramaBuilder.openPoseName(container) }.count == 1)
            let taps = nodes.filter { if case .interactable(.container(container), _)? = $0.node.role { true } else { false } }
            #expect(taps.count == 1, "\(container) can be tapped")
        }
        // The harp case hides only the prize: it opens in the reveal and is no tap target.
        #expect(!nodes.contains { if case .interactable(.container(D.harpCase), _)? = $0.node.role { true } else { false } })
    }

    /// Once open, a concealed item is in plain view: no part of its container still covers it from the front.
    @Test func openContainersShowWhatTheyHide() throws {
        let nodes = visits()
        for (item, container) in layout.evidenceContainer {
            let box = try #require(layout.evidence[item])
            let moving = try #require(nodes.first { $0.node.role == .opening(container) })
            let pose = try #require(nodes.first { $0.node.name == DioramaBuilder.openPoseName(container) })
            // Re-place the moving part at its open pose and cast from in front of the item at the overview's angle.
            var meshes: [Mesh] = []
            MeshMath.walk(moving.node) { n, local in
                guard let shape = n.shape, let mesh = MeshMath.mesh(for: shape) else { return }
                let parent = moving.ancestors.reduce(matrix_identity_float4x4) { $0 * MeshMath.transform(of: $1) }
                let toOpen = parent * MeshMath.transform(of: pose.node) * simd_inverse(MeshMath.transform(of: moving.node))
                meshes.append(mesh.transformed(by: toOpen * local))
            }
            let top = box.center + [0, box.size.y / 2 - 0.005, 0]
            let eye = simd_normalize(SIMD3<Float>(0, 0.45, 1))
            let hit = meshes.compactMap { MeshMath.raycast(origin: top + eye * 3, direction: -eye, mesh: $0) }.min()
            #expect(hit == nil || hit! > 3 - 0.01, "\(item.rawValue) is visible once \(container) is open")
        }
    }

    @Test func prizeMatchesStaging() throws {
        let walk = try Self.walkthrough()
        #expect(walk.staging.prize.home == D.stage.rawValue && layout.prizeRoom == D.stage)
        #expect(walk.staging.prize.hidden == D.trapRoom.rawValue && layout.hidingRoom == D.trapRoom)
        #expect(openings[spec.prize.hiddenIn]?.title == walk.staging.prize.container)
        #expect(layout.hidingContainer == D.harpCase && layout.containerRoom[D.harpCase] == D.trapRoom)
        #expect(layout.containers[D.harpCase] == layout.hidingPlace)
        #expect(spec.prize.name.lowercased() == walk.staging.prize.name.lowercased())
    }

    @Test func thePrizeHidesInTheHarpCaseAndRisesClearOfIt() throws {
        let prize = try #require(visits().first { $0.node.role == .prize })
        let centre = Self.point(prize.world)
        let half = PromptBookProps.promptBookSize / 2
        #expect(Self.contains(layout.hidingPlace, Box(center: centre, size: half * 2)), "the book fits in the case")
        // The reveal lifts it 0.45 m (Effects.apply(prize:)); it must clear the closed case's lid.
        let caseTop = layout.hidingPlace.center.y + layout.hidingPlace.size.y / 2
        #expect(centre.y + 0.45 - half.y > caseTop - 0.02, "the book rises out of the open case")
        // Restored, it lies on the prompt desk.
        let shown = layout.prizeHome.center + [0, layout.prizeHome.size.y * 0.1, 0]
        let desk = try #require(layout.evidence[D.ev("prompt-desk")])
        #expect(Self.contains(layout.rooms[D.stage]!, layout.prizeHome.center))
        let floor = layout.rooms[D.stage]!.center.y - layout.rooms[D.stage]!.size.y / 2
        #expect(abs(shown.y - half.y - (floor + PromptBookProps.promptDeskTop)) < 0.01, "on the desk's top")
        #expect(abs(shown.x - desk.center.x) < 0.1 && Self.contains(desk, shown))
    }

    @Test func everyItemIsDiscoverableAndTheCaseValidates() throws {
        let inScene = Set(layout.evidence.keys)
        #expect(inScene == Set(file.evidence.map(\.id)))
        #expect(CaseValidator().validate(file, discoverable: inScene) == [])
        let walk = try Self.walkthrough()
        for move in walk.moves where move.move == "take" {
            #expect(inScene.contains(D.ev(move.evidence ?? "")), "the walkthrough takes \(move.evidence ?? "?")")
        }
        let targets = interactables().map(\.target)
        for e in file.evidence { #expect(targets.filter { $0 == .evidence(e.id) }.count == 1, "\(e.id.rawValue)") }
        for s in file.suspects { #expect(targets.filter { $0 == .suspect(s.id) }.count == 1, "\(s.id.rawValue)") }
        for r in rooms { #expect(targets.filter { $0 == .room(r.id) }.count == 1, "\(r.id.rawValue)") }
    }

    // MARK: 3. Layout

    @Test func layoutBoxesSitInsideTheirRooms() {
        for (id, box) in layout.suspects {
            let room = layout.rooms[layout.suspectRoom[id]!]!
            #expect(Self.contains(room, box), "\(id.rawValue)")
            #expect(abs((box.center.y - box.size.y / 2) - (room.center.y - room.size.y / 2)) < 0.01, "\(id.rawValue) stands")
        }
        for (id, box) in layout.evidence { #expect(Self.contains(layout.rooms[layout.evidenceRoom[id]!]!, box), "\(id.rawValue)") }
        for (id, box) in layout.containers { #expect(Self.contains(layout.rooms[layout.containerRoom[id]!]!, box), "\(id)") }
        let boxes = Array(layout.rooms.values)
        for i in boxes.indices { for j in boxes.indices where i < j { #expect(!Self.overlaps(boxes[i], boxes[j])) } }
        for box in boxes { #expect(Self.contains(layout.bounds, box)) }
    }

    @Test func guestSpotsAreClearFloorBesideEachFigure() {
        #expect(Set(layout.guestSpot.keys) == Set(layout.suspects.keys))
        for (id, spot) in layout.guestSpot {
            let room = layout.rooms[layout.suspectRoom[id]!]!
            #expect(abs(spot.y - (room.center.y - room.size.y / 2)) < 1e-3, "\(id.rawValue) on the floor")
            let margin = DioramaBuilder.guestWallMargin - 1e-3
            #expect(abs(spot.x - room.center.x) <= room.size.x / 2 - margin
                    && abs(spot.z - room.center.z) <= room.size.z / 2 - margin, "\(id.rawValue) inside the walls")
            let host = layout.suspects[id]!.center
            #expect(simd_distance(SIMD2(spot.x, spot.z), SIMD2(host.x, host.z)) < 1.2, "\(id.rawValue) beside the host")
        }
    }

    // MARK: 4. Invariants

    @Test func brassMeansTapMe() {
        let all = visits()
        for v in all where v.node.material?.color == .brass {
            let allowed = (v.ancestors + [v.node]).contains { n in
                switch n.role {
                case .evidenceProp?, .prize?: return true
                default: return n.name.hasPrefix("plinth.")
                }
            }
            #expect(allowed, "\(v.node.name) is brass but not evidence, prize or title")
        }
        for e in file.evidence {
            let prop = all.first { $0.node.role == .evidenceProp(e.id) }!
            var materials = Set<MaterialSpec>()
            var draws = 0
            MeshMath.walk(prop.node) { n, _ in if let m = n.material { materials.insert(m); draws += 1 } }
            #expect(materials.contains(Palette.brass), "\(e.id.rawValue) shows brass")
            #expect(materials.count >= 2, "\(e.id.rawValue) has a second material")
            #expect(draws <= 3, "\(e.id.rawValue): \(draws) draws")
        }
    }

    @Test func nothingFloatsOrSinks() {
        let supports = supportMeshes()
        for (id, box) in layout.evidence {
            let d = Self.drop(from: [box.center.x, box.center.y - box.size.y / 2 + 0.005, box.center.z], meshes: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
        for (id, box) in layout.suspects {
            let d = Self.drop(from: [box.center.x, box.center.y - box.size.y / 2 + 0.005, box.center.z], meshes: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
    }

    /// Tap volumes cover their art and stay apart. A concealed item may sit inside its own container's volume,
    /// and a container may hold evidence on it (picking takes evidence first).
    @Test func tapVolumesCoverTheirArtAndStayApart() {
        let items = interactables()
        for (id, box) in layout.evidence {
            let hit = items.first { $0.target == .evidence(id) }!.box
            #expect(Self.contains(hit, box), "\(id.rawValue)")
        }
        let actors = items.filter { if case .room = $0.target { false } else { true } }
        for i in actors.indices { for j in actors.indices where i < j {
            let a = actors[i], b = actors[j]
            switch (a.target, b.target) {
            case (.container, .evidence), (.evidence, .container): continue
            default: #expect(!Self.overlaps(a.box, b.box), "\(a.target) overlaps \(b.target)")
            }
        } }
        // Concealed items sit inside their container's tap volume; other items are clear of it.
        for (item, container) in layout.evidenceContainer {
            let hit = items.first { $0.target == .container(container) }!.box
            #expect(Self.contains(hit, layout.evidence[item]!.center))
        }
    }

    @Test func geometryIsWellFormedAndFromThePalette() {
        let table = Set(Palette.materials)
        for v in visits() {
            switch v.node.shape {
            case .text?: Issue.record("system text \(v.node.name)")
            case .sphere?: Issue.record("system sphere \(v.node.name)")
            case .box(_, let r)? where r > 0: Issue.record("rounded box \(v.node.name)")
            default: break
            }
            if v.node.shape != nil {
                #expect(v.node.material.map(table.contains) == true, "\(v.node.name) material")
            }
            guard case let .triangles(positions, normals, indices)? = v.node.shape else { continue }
            #expect(!indices.isEmpty && indices.count % 3 == 0, "\(v.node.name)")
            #expect(normals.count == positions.count && indices.allSatisfy { Int($0) < positions.count }, "\(v.node.name)")
            #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(v.node.name)")
            #expect(MeshMathTests.windingAgrees(Mesh(positions: positions, normals: normals, indices: indices)),
                    "\(v.node.name) winding")
        }
    }

    @Test func lightsFitTheRigAndTheHeroReachesTheDesk() {
        let lights = visits().compactMap { v -> (LightSpec, simd_float4x4)? in v.node.light.map { ($0, v.world) } }
        let roles = lights.map(\.0.role)
        for r in rooms { #expect(roles.filter { $0 == .roomLamp(r.id) }.count == 1, "\(r.id.rawValue) lamp") }
        #expect(lights.count <= 10 && lights.filter(\.0.castsShadow).count <= 2)
        let hero = lights.first { $0.0.role == .hero }!.1
        let from = Self.point(hero), to = layout.prizeHome.center
        let blockers = visits().compactMap { v -> Mesh? in
            guard v.node.name.hasPrefix("building."), let s = v.node.shape, let m = MeshMath.mesh(for: s) else { return nil }
            return m.transformed(by: v.world)
        }
        let length = simd_distance(from, to)
        let hit = blockers.compactMap { MeshMath.raycast(origin: from, direction: simd_normalize(to - from), mesh: $0) }.min()
        #expect(hit == nil || hit! > length, "nothing in the fly tower shades the prompt desk")
    }

    /// The theatre's silhouette: a fly tower with its sign rising well above the side roofs.
    @Test func theFlyTowerMakesTheSilhouette() {
        var stageTop: Float = -.infinity, sideTop: Float = -.infinity
        for v in visits() where v.node.name.hasPrefix("building.") {
            guard let s = v.node.shape, let m = MeshMath.mesh(for: s) else { continue }
            for p in m.transformed(by: v.world).positions {
                if abs(p.x) < 2.6 { stageTop = max(stageTop, p.y) } else if abs(p.x) > 3.2 { sideTop = max(sideTop, p.y) }
            }
        }
        #expect(stageTop > sideTop + 3, "tower \(stageTop) over roofs \(sideTop)")
    }

    // MARK: 6. Room modules (SF5)

    @Test func everyRoomIsAModule() throws {
        for room in rooms {
            let box = try #require(layout.rooms[room.id])
            let origin = box.center - [0, box.size.y / 2, (RoomBuilder.front + RoomBuilder.backFace) / 2]
            #expect(room.anchors["figure"] != nil, "\(room.id.rawValue) exports a figure anchor")
            let statics = supportMeshes(in: room.id, withEvidence: true)
            for (name, anchor) in room.anchors.sorted(by: { $0.key < $1.key }) {
                let world = origin + anchor
                #expect(Self.contains(box, world), "\(room.id.rawValue).\(name) inside")
                let d = Self.drop(from: world + [0, 0.005, 0], meshes: statics)
                #expect(d != nil && d! <= 0.02, "\(room.id.rawValue).\(name) rests on something (\(String(describing: d)))")
            }
            if let feet = room.anchors["figure"] {
                let world = origin + feet
                let margin: Float = 0.3
                #expect(abs(feet.x) <= box.size.x / 2 - margin && feet.z >= RoomBuilder.backFace + margin
                        && feet.z <= RoomBuilder.front - margin, "\(room.id.rawValue) figure anchor clear of the walls")
                for offset: SIMD3<Float> in [.zero, [0.22, 0, 0], [-0.22, 0, 0], [0, 0, 0.22], [0, 0, -0.22]] {
                    let top = world + offset + [0, 1.9, 0]
                    let d = Self.drop(from: top, meshes: statics)
                    #expect(d != nil && abs(d! - 1.9) < 0.02, "\(room.id.rawValue) figure anchor is clear floor")
                }
            }
        }
    }

    // MARK: 7. Budgets

    @Test func staysWithinTheVisibleBudget() {
        for s in [blueprint.stats, blueprint.stats(activeWing: D.wingID)] {
            #expect(s.nodes <= 350, "nodes \(s.nodes)")
            #expect(s.drawnMeshes <= 150, "draws \(s.drawnMeshes)")
            #expect(s.triangles <= 60_000, "triangles \(s.triangles)")
            #expect(s.materials <= 20, "materials \(s.materials)")
            #expect(s.lights <= 10, "lights \(s.lights)")
            #expect(s.shadowLights <= 2, "shadow lights \(s.shadowLights)")
        }
    }

    /// Decision D29: the limit is on the thread's processor time, best of three.
    @Test func buildsFastAndDeterministically() {
        var best = Double.infinity
        for _ in 0..<3 {
            let start = BuildClock.threadSeconds()
            let again = DioramaBuilder.blueprint(for: spec, caseFile: file)
            best = min(best, BuildClock.threadSeconds() - start)
            #expect(again == blueprint)
        }
        #expect(best < 0.3, "build took \(best) s of processor time")
    }

    // MARK: 8. Theme

    static func luminance(_ c: PaletteColor) -> Float {
        func lin(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4) }
        let rgb = Palette.rgb(c, theme: .theatre)
        return dot(SIMD3(lin(rgb.x), lin(rgb.y), lin(rgb.z)), SIMD3(0.2126, 0.7152, 0.0722))
    }

    static func contrast(_ a: PaletteColor, _ b: PaletteColor) -> Float {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    @Test func theTheatreThemeKeepsItsRoles() {
        #expect(Set(Palette.theatreRow.keys).isSubset(of: Palette.themedSlots))
        #expect(Palette.row(for: .theatre) == Palette.theatreRow)
        #expect(Self.luminance(.slateDeep) < Self.luminance(.slate) && Self.luminance(.slate) < Self.luminance(.slateLight))
        #expect(Self.contrast(.slateDeep, .slate) > 1.15 && Self.contrast(.slate, .slateLight) > 1.3)
        #expect(Self.contrast(.plywood, .slate) > 4)
        for slot in Palette.themedSlots { #expect(Self.luminance(slot) > 0.002, "\(slot) is not pure black") }
        for f in spec.figures {
            #expect(Self.contrast(f.look.coat, .slate) >= 3, "\(f.look.suspect.rawValue)'s coat against the plum wall")
            let d = abs(Palette.hue(f.look.coat) - Palette.hue(.brass))
            #expect(min(d, 360 - d) >= 25, "\(f.look.suspect.rawValue)'s coat never reads as brass")
        }
        // Distinct from the observatory, so the five cases read apart.
        #expect(Palette.hex(.slate, theme: .theatre) != Palette.hex(.slate, theme: .observatory))
    }

    // MARK: 9. Shots

    @Test func closeUpsSeeTheirTargetUnderTheCeiling() {
        var focuses: [CameraFocus] = layout.evidence.keys.map { .evidence($0) } + layout.suspects.keys.map { .suspect($0) }
        focuses += layout.containers.keys.map { .container($0) } + layout.orderedRooms.map { .room($0) }
        focuses.append(.reveal(.prizeFound))
        for focus in focuses {
            guard let room = ShotPlanner.room(of: focus, layout: layout), let box = layout.rooms[room] else { continue }
            for covered in [ShotPlanner.Covered(), ShotPlanner.Covered(bottom: 0.45)] {
                for aspect: Float in [390.0 / 844.0, 466.0 / 678.0, 440.0 / 956.0] {
                    let shot = ShotPlanner.shot(for: focus, layout: layout, aspect: aspect, covered: covered)
                    #expect(ShotPlanner.clearsCeiling(shot, room: box), "\(focus) \(covered.bottom) \(aspect)")
                }
            }
        }
    }

    /// PLAN-GAME 8.6: on the Duo's outer display every suspect, item and container is on screen in the overview
    /// and at least 44 pt to the finger, and every guest spot is on screen.
    @Test func everyTargetIsTappableOnTheSmallestDisplay() throws {
        let size = SIMD2<Float>(466, 678), aspect = size.x / size.y
        let shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: ShotPlanner.Covered(),
                                    wing: D.wingID)
        for item in BlueprintWalk.interactables(blueprint.root) {
            switch item.target {
            case .suspect, .evidence, .container: break
            default: continue
            }
            let p = try #require(ShotPlanner.project(item.center, shot: shot, aspect: aspect))
            let v = ShotPlanner.viewPoint(ndc: p, viewSize: size)
            #expect(v.x > 0 && v.x < size.x && v.y > 0 && v.y < size.y, "\(item.target) on screen")
            let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
            let effective = max(min(projected.x, projected.y), 2 * StageCoordinator.snapRadius)
            #expect(effective >= 44, "\(item.target): \(projected)")
        }
        for (id, spot) in layout.guestSpot {
            let p = try #require(ShotPlanner.project(spot, shot: shot, aspect: aspect))
            #expect(abs(p.x) < 1 && abs(p.y) < 1, "guest spot of \(id.rawValue) on screen")
        }
    }

    // MARK: 10. Façade

    @Test func theHouseCurtainIsTheFacade() throws {
        let panels = visits().filter { if case .facade? = $0.node.role { true } else { false } }
        #expect(panels.count == 2)
        #expect(Set(panels.compactMap { if case .facade(let l)? = $0.node.role { l } else { nil } }) == [true, false])
        var triangles = 0
        let stage = layout.rooms[D.stage]!
        for panel in panels {
            #expect(panel.node.material == Palette.velvet)
            let shape = try #require(panel.node.shape)
            triangles += MeshMath.estimatedTriangles(shape)
            let mesh = try #require(MeshMath.mesh(for: shape))
            // Authored open: drawn into the stage, inside its room.
            let open = try #require(MeshMath.box(around: mesh.transformed(by: panel.world).positions))
            #expect(Self.contains(stage, open, slack: 0.12), "open curtain inside the stage: \(open)")
            // Closed (yaw 0 about the hinge): spans its half of the proscenium and meets the other at x 0.
            let hinge = MeshMath.transform(position: panel.node.position)
            let closed = try #require(MeshMath.box(around: mesh.transformed(by: hinge).positions))
            #expect(abs(closed.size.x - PromptBookEnvelope.proscenium) < 0.08 && abs(closed.center.x) < PromptBookEnvelope.proscenium)
            #expect(abs(abs(closed.center.x) - PromptBookEnvelope.proscenium / 2) < 0.05)
        }
        #expect(triangles <= 300, "façade triangles \(triangles)")
    }
}
