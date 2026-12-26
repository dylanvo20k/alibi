import Foundation
import RealityKit
import simd
import Testing
@testable import Alibi

/// The Fairweather Cup's diorama (docs/specs/DIO-fairweather.md section 10): the spec against the content, the
/// tall grid and its adjacency, the built layout, the kit's invariants, the room modules, budgets, the theme,
/// the shots, the beacon and the façade.
@Suite struct FairweatherCupTests {
    typealias D = FairweatherCupDiorama
    typealias E = FairweatherCupEnvelope
    typealias Props = FairweatherCupProps
    typealias Box = SceneLayout.Box

    let file: CaseFile
    let spec: DioramaSpec
    let blueprint: SceneBlueprint
    var layout: SceneLayout { blueprint.layout }

    init() throws {
        file = try CaseRepository().loadCase(id: D.caseID)
        spec = try #require(DioramaCatalog.fairweatherCup())
        blueprint = try #require(DioramaBuilder.blueprint(for: spec, caseFile: file))
    }

    /// The same checks over another build of the diorama: a spec with something moved, to see a check fail.
    init(building spec: DioramaSpec) throws {
        file = try CaseRepository().loadCase(id: D.caseID)
        self.spec = spec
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

    /// The envelope's static meshes (`building.*`) in world space, with their names.
    func building() -> [(name: String, mesh: Mesh)] {
        visits().compactMap { v in
            guard v.node.name.hasPrefix("building."), let s = v.node.shape, let m = MeshMath.mesh(for: s) else { return nil }
            return (v.node.name, m.transformed(by: v.world))
        }
    }

    /// The case's walkthrough staging, read straight from the bundled JSON.
    struct Walk: Decodable {
        struct Prize: Decodable { var name: String; var home: String; var hidden: String; var container: String; var containerID: String }
        struct Staging: Decodable {
            var evidenceRooms: [String: String]
            var concealed: [String: String]
            var containers: [String: String]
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
        #expect(DioramaCatalog.caseIDs.contains(D.caseID))
        #expect(DioramaCatalog.hasDiorama(D.caseID))
        #expect(DioramaCatalog.blueprint(for: file) != nil)
        #expect(blueprint.caseID == D.caseID && blueprint.theme == .lighthouse)
        #expect(Lettering.canLetter(spec.plinthTitle) && spec.plinthTitle.count <= 24)
        #expect(spec.plinthTitle == file.meta.location)
    }

    @Test func roomsAreTheContentsRooms() throws {
        let ids = Set(rooms.map(\.id.rawValue))
        #expect(ids == Set(file.meta.audio.rooms.keys))
        let walk = try Self.walkthrough()
        #expect(Set(walk.staging.evidenceRooms.values).isSubset(of: ids))
        #expect(ids.contains(walk.staging.prize.home) && ids.contains(walk.staging.prize.hidden))
        #expect(rooms.count == 6 && spec.wings.count == 1)
        #expect(layout.roomOrder == [D.lanternRoom, D.watchRoom, D.quarters, D.lampStore, D.kitchen, D.boathouse])
        #expect(Set(layout.roomOrder) == Set(layout.rooms.keys))
        for room in rooms {
            #expect(room.lamp != nil, "\(room.id.rawValue) has a lamp")
            #expect(layout.roomTitles[room.id] == room.title && !room.title.isEmpty)
            #expect(Lettering.canLetter(room.title), "\(room.title) can be lettered")
        }
        #expect(layout.briefingRoom == D.watchRoom)
    }

    /// Decision D25: one tall wing. Three columns (boathouse, kitchen, tower), four storeys in the tower column
    /// only, inside the tall envelope and too tall for the wide one.
    @Test func theWingIsTallAndKeepsTheTallRule() throws {
        let wing = spec.wings[0]
        #expect(DioramaBuilder.isTall(wing))
        #expect(DioramaBuilder.envelope(for: wing) == DioramaBuilder.tallWingEnvelope)
        #expect(wing.columnWidths.count == 3 && wing.columnWidths.count <= DioramaBuilder.tallWingColumns)
        #expect(wing.storeys == 4 && wing.storeyHeight >= DioramaBuilder.tallWingStorey)
        #expect(wing.width <= DioramaBuilder.tallWingEnvelope.x && wing.height <= DioramaBuilder.tallWingEnvelope.y)
        #expect(wing.height > DioramaBuilder.wingEnvelope.y, "it would not fit the wide envelope")
        let box = try #require(layout.wingBounds[D.wingID])
        let envelope = DioramaBuilder.tallWingEnvelope
        #expect(box.size.x <= envelope.x + 0.5 && box.size.y <= envelope.y + 0.5 && box.size.z <= envelope.z, "\(box.size)")
        let byID = Dictionary(uniqueKeysWithValues: rooms.map { ($0.id, $0) })
        let cells: [RoomID: (Int, Int)] = [D.boathouse: (0, 0), D.kitchen: (1, 0), D.lampStore: (2, 0), D.quarters: (2, 1),
                                           D.watchRoom: (2, 2), D.lanternRoom: (2, 3)]
        for (id, cell) in cells {
            #expect(byID[id]?.column == cell.0 && byID[id]?.storey == cell.1, "\(id.rawValue)")
        }
    }

    /// CASE-fairweather-cup section 9: the watch room is over the quarters and the kitchen is beside the
    /// boathouse; the kitchen never touches the quarters. So exactly two pairs can be overheard.
    @Test func adjacencyGivesExactlyTheTwoOverheardPairs() {
        let adjacent = RoomAdjacency.adjacentRooms(in: layout)
        let expected: Set<Set<RoomID>> = [[D.lanternRoom, D.watchRoom], [D.watchRoom, D.quarters], [D.quarters, D.lampStore],
                                          [D.lampStore, D.kitchen], [D.kitchen, D.boathouse]]
        #expect(adjacent == expected, "\(adjacent.map { $0.map(\.rawValue).sorted() })")
        #expect(!adjacent.contains([D.kitchen, D.quarters]))
        let pairs = RoomAdjacency.neighbouringSuspects(in: layout, order: file.suspects.map(\.id))
        #expect(Set(pairs) == [SuspectPair(D.who("marrow"), D.who("fane")), SuspectPair(D.who("calder"), D.who("tolley"))])
        #expect(pairs.count == 2)
    }

    // MARK: 2. Content

    @Test func everySuspectHasOneFigureInItsRoom() {
        let suspects = file.suspects.map(\.id)
        #expect(spec.figures.count == suspects.count)
        for s in suspects { #expect(spec.figures.filter { $0.look.suspect == s }.count == 1, "\(s.rawValue)") }
        let expected: [SuspectID: RoomID] = [D.who("calder"): D.kitchen, D.who("marrow"): D.watchRoom,
                                             D.who("tolley"): D.boathouse, D.who("fane"): D.quarters]
        #expect(layout.suspectRoom == expected)
        for f in spec.figures {
            #expect((0.92...1.08).contains(f.look.heightScale), "\(f.look.suspect.rawValue) height")
        }
    }

    /// CASE-fairweather-cup section 6: build, coat and hair differ across the four, and Tolley's hand is empty.
    @Test func theFourFiguresAreDistinct() throws {
        let looks = spec.figures.map(\.look)
        #expect(Set(looks.map(\.build)).count == 4 && Set(looks.map(\.coat)).count == 4 && Set(looks.map(\.hair)).count == 4)
        #expect(Set(looks.map(\.accessory)).count == 4 && Set(looks.map(\.habit)).count == 4)
        func look(_ id: String) throws -> FigureLook { try #require(looks.first { $0.suspect == D.who(id) }) }
        let calder = try look("calder"), marrow = try look("marrow"), tolley = try look("tolley"), fane = try look("fane")
        #expect(calder.build == .tall && calder.coat == .coat8 && calder.hair == .bun && calder.handProp == .clipboard)
        #expect(marrow.build == .broad && marrow.coat == .coat1 && marrow.hair == .peakedCap && marrow.accessory == .beltAndKeys)
        #expect(marrow.handProp == .lantern)
        #expect(tolley.build == .slight && tolley.coat == .coat2 && tolley.hair == .curls && tolley.handProp == .none)
        #expect(fane.build == .stout && fane.coat == .coat6 && fane.hair == .slick && fane.handProp == .rolledChart)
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
        #expect(layout.evidenceContainer == [D.ev("key-tag"): D.oilskinPocket, D.ev("report"): D.surveySatchel,
                                             D.ev("fuse-link"): D.instrumentCase])
        let nodes = visits()
        for item in concealed {
            let container = try #require(item.concealedIn)
            #expect(walk.staging.containers[item.id.rawValue] == container, "\(item.id.rawValue) in \(container)")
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
        // The lifebuoy locker hides only the prize: it opens in the reveal and is no tap target.
        #expect(!nodes.contains { if case .interactable(.container(D.buoyLocker), _)? = $0.node.role { true } else { false } })
        #expect(nodes.filter { $0.node.role == .opening(D.buoyLocker) }.count == 1)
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
            // Nor does the container's fixed part, or anything else in the room, stand in the way.
            let room = try #require(layout.evidenceRoom[item])
            let fixed = supportMeshes(in: room)
            let blocked = fixed.compactMap { MeshMath.raycast(origin: top + eye * 3, direction: -eye, mesh: $0) }.min()
            #expect(blocked == nil || blocked! > 3 - 0.03, "\(item.rawValue) is not hidden by the room (\(String(describing: blocked)))")
        }
    }

    @Test func prizeMatchesStaging() throws {
        let walk = try Self.walkthrough()
        #expect(walk.staging.prize.home == D.watchRoom.rawValue && layout.prizeRoom == D.watchRoom)
        #expect(walk.staging.prize.hidden == D.boathouse.rawValue && layout.hidingRoom == D.boathouse)
        #expect(walk.staging.prize.containerID == D.buoyLocker && spec.prize.hiddenIn == D.buoyLocker)
        #expect(openings[spec.prize.hiddenIn]?.title == walk.staging.prize.container)
        #expect(layout.hidingContainer == D.buoyLocker && layout.containerRoom[D.buoyLocker] == D.boathouse)
        #expect(layout.containers[D.buoyLocker] == layout.hidingPlace)
        #expect(spec.prize.name.lowercased() == walk.staging.prize.name.lowercased())
    }

    @Test func theCupHidesInTheLockerAndStandsInItsCaseWhenRestored() throws {
        let prize = try #require(visits().first { $0.node.role == .prize })
        let centre = Self.point(prize.world)
        let half = Props.cupSize / 2
        #expect(Self.contains(layout.hidingPlace, Box(center: centre, size: half * 2)), "the cup fits in the locker")
        let parts = try #require(Props.cup().bounds)
        #expect(simd_distance(parts.center, .zero) < 0.01 && all(parts.size .<= Props.cupSize + 0.012), "\(parts)")
        // The reveal lifts it 0.45 m (Effects.apply(prize:)); it must clear the closed locker's lid.
        let lockerTop = layout.hidingPlace.center.y + layout.hidingPlace.size.y / 2
        #expect(centre.y + 0.45 - half.y > lockerTop - 0.02, "the cup rises out of the open locker")
        // Restored, it stands on the baize of the travelling case, which is both an item and the prize's home.
        let shown = layout.prizeHome.center + [0, layout.prizeHome.size.y * 0.1, 0]
        let travellingCase = try #require(layout.evidence[D.ev("travelling-case")])
        let room = try #require(layout.rooms[D.watchRoom])
        #expect(Self.contains(room, layout.prizeHome.center))
        let floor = room.center.y - room.size.y / 2
        #expect(abs(shown.y - half.y - (floor + Props.watchTableTop + Props.caseFloor)) < 0.01, "on the baize")
        #expect(abs(shown.x - travellingCase.center.x) < 0.1 && Self.contains(travellingCase, shown))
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
            // Clear floor: nothing of the room stands over the spot.
            let statics = supportMeshes(in: layout.suspectRoom[id]!)
            for offset: SIMD3<Float> in [.zero, [0.2, 0, 0], [-0.2, 0, 0], [0, 0, 0.2], [0, 0, -0.2]] {
                let d = Self.drop(from: spot + offset + [0, 1.9, 0], meshes: statics)
                #expect(d != nil && abs(d! - 1.9) < 0.02, "\(id.rawValue)'s guest spot is clear floor")
            }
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
        // Containers stand on something too: the floor, the trunk, the wall's peg rail.
        for id in [D.surveySatchel, D.instrumentCase, D.buoyLocker] {
            let box = layout.containers[id]!
            let d = Self.drop(from: [box.center.x, box.center.y - box.size.y / 2 + 0.03, box.center.z], meshes: supports)
            #expect(d != nil && d! <= 0.04, "\(id) gap \(String(describing: d))")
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
        for (id, box) in layout.evidence where layout.evidenceContainer[id] == nil {
            for item in items {
                guard case .container = item.target else { continue }
                #expect(!Self.overlaps(item.box, box), "\(id.rawValue) is clear of \(item.target)")
            }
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
            #expect(normals.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(v.node.name) normals")
            #expect(MeshMathTests.windingAgrees(Mesh(positions: positions, normals: normals, indices: indices)),
                    "\(v.node.name) winding")
        }
    }

    /// One lamp a room, ten lights in all. The hero spot hangs in the lantern room's hatch, straight over the
    /// travelling case in the room below: nothing static stands between it and the cup's place.
    @Test func lightsFitTheRigAndTheHeroReachesTheTravellingCase() {
        let lights = visits().compactMap { v -> (LightSpec, simd_float4x4)? in v.node.light.map { ($0, v.world) } }
        let roles = lights.map(\.0.role)
        for r in rooms { #expect(roles.filter { $0 == .roomLamp(r.id) }.count == 1, "\(r.id.rawValue) lamp") }
        #expect(lights.count <= 10 && lights.filter(\.0.castsShadow).count <= 2)
        let hero = lights.first { $0.0.role == .hero }!.1
        let from = Self.point(hero), to = layout.prizeHome.center
        #expect(from.y > layout.rooms[D.lanternRoom]!.center.y - RoomBuilder.height / 2, "the spot hangs above the lantern floor")
        let length = simd_distance(from, to)
        let supports = supportMeshes()
        // The centre of the beam and four rays towards the edge of its inner cone.
        let axis = simd_normalize(to - from)
        let side = simd_normalize(simd_cross(axis, [1, 0, 0])), across = simd_cross(axis, side)
        let spread = tan(Float(8) * .pi / 180)
        for offset in [SIMD3<Float>.zero, side * spread, -side * spread, across * spread, -across * spread] {
            let direction = simd_normalize(axis + offset)
            let hit = supports.compactMap { MeshMath.raycast(origin: from, direction: direction, mesh: $0) }.min()
            #expect(hit == nil || hit! > length - 0.35, "nothing shades the travelling case (hit at \(String(describing: hit)) of \(length))")
        }
    }

    /// D26: the three rooms that will start dark each have a hand lantern on a hook as their lamp, at a height a
    /// player looks at, on the back wall where the open front shows it.
    @Test func theDarkRoomsHaveAHandLanternEach() throws {
        #expect(D.darkRooms == [D.lanternRoom, D.lampStore, D.boathouse])
        #expect(Set(D.darkRooms).isSubset(of: Set(layout.rooms.keys)))
        let lamps = visits().filter { v in if case .roomLamp? = v.node.light?.role { true } else { false } }
        for room in D.darkRooms {
            let lamp = try #require(lamps.first { $0.node.light?.role == .roomLamp(room) })
            let box = try #require(layout.rooms[room])
            let at = Self.point(lamp.world)
            let height = at.y - (box.center.y - box.size.y / 2)
            #expect((1.4...2.0).contains(height), "\(room.rawValue) lantern at \(height) m")
            #expect(at.z < box.center.z - box.size.z / 2 + 0.3, "\(room.rawValue) lantern hangs on the back wall")
            #expect(Self.contains(box, at))
            let placed = try #require(rooms.first { $0.id == room }?.lamp)
            #expect(placed.lamp.globeRadius == Props.handLantern().globeRadius, "\(room.rawValue) uses the hand lantern")
            // Nothing in the room hides it from the front.
            let eye = simd_normalize(SIMD3<Float>(0, 0.2, 1))
            let statics = supportMeshes(in: room)
            let hit = statics.compactMap { MeshMath.raycast(origin: at + eye * 0.12, direction: eye, mesh: $0) }.min()
            #expect(hit == nil, "\(room.rawValue): something stands in front of the lantern")
        }
    }

    /// The lighthouse's silhouette: a tower far above the roofs at its foot, a gallery that stands out beyond the
    /// tower's skin, a cupola on top, and a block of sea beyond the seaward end.
    @Test func theTowerMakesTheSilhouette() {
        var towerTop: Float = -.infinity, lowTop: Float = -.infinity, right: Float = -.infinity, left: Float = .infinity
        // The grey batch is left out: the rain is merged into it and hangs in the air over the low roofs. What
        // is left still has the chimney, the brackets under the gallery, the ball vent and the sea.
        for (name, mesh) in building() where !name.contains("beacon") && !name.hasSuffix(Palette.name(Palette.trim)) {
            for p in mesh.positions {
                if p.x > E.towerLeft { towerTop = max(towerTop, p.y) } else if p.x < E.towerLeft - 1 { lowTop = max(lowTop, p.y) }
                right = max(right, p.x)
                left = min(left, p.x)
            }
        }
        #expect(towerTop > lowTop + 7, "tower \(towerTop) over roofs \(lowTop)")
        #expect(towerTop > E.towerTop + 1, "the cupola rises over the lantern")
        #expect(abs(layout.bounds.center.y + layout.bounds.size.y / 2 - E.lanternTop) < 0.05, "the rod's tip is the top")
        #expect(right > E.towerRight + E.skin + 0.4, "the gallery stands out from the tower")
        #expect(left < E.columns[0] - 1, "the sea lies beyond the seaward end")
        // Tall, not wide: what the wide shots frame is taller than it is wide.
        #expect(layout.bounds.size.y > layout.bounds.size.x, "\(layout.bounds.size)")
        #expect(layout.bounds.size.x < 13.5 && layout.bounds.size.z < 6.8, "\(layout.bounds.size)")
    }

    // MARK: 5. The beacon

    @Test func theBeaconIsOneNodeOnTheTowersAxis() throws {
        let all = visits()
        let beacons = all.filter { $0.node.name == BeaconPlugin.nodeName }
        #expect(beacons.count == 1)
        let beacon = try #require(beacons.first)
        let at = Self.point(beacon.world)
        let lantern = try #require(layout.rooms[D.lanternRoom])
        #expect(Self.contains(lantern, at) && abs(at.x - lantern.center.x) < 0.01, "the optic stands in the lantern room")
        #expect(beacon.node.rotation.angle == 0, "authored with the beam out to sea")
        #expect(beacon.node.children.count == 1 && beacon.node.children.allSatisfy { !$0.castsShadow })
        #expect(beacon.node.children.compactMap(\.material) == [Palette.glow], "the beam is light, one draw")
        // The beam reaches out over the low roofs, and stays inside the model's width where it is authored.
        let box = try #require(MeshMath.worldBounds(of: beacon.node, parent: beacon.ancestors.reduce(matrix_identity_float4x4) {
            $0 * MeshMath.transform(of: $1)
        }))
        #expect(box.center.x - box.size.x / 2 < E.columns[1], "the beam passes over the kitchen")
        #expect(box.center.x - box.size.x / 2 > E.seaEdge && box.center.x + box.size.x / 2 < E.galleryOuter.x1 + 0.3)
        #expect(box.center.y - box.size.y / 2 > E.kitchenRidge, "it clears the roofs")
    }

    @MainActor @Test func theBeaconTurnsAndStandsStillUnderReduceMotion() throws {
        let scene = try Realizer.realize(blueprint)
        let entity = try #require(scene.dioramaRoot.findEntity(named: BeaconPlugin.nodeName))
        let rest = entity.orientation
        var snapshot = SceneSnapshot()
        snapshot.focus = .overview
        let plugin = BeaconPlugin()
        plugin.attach(to: scene, layout: layout)
        plugin.apply(old: nil, new: snapshot, options: StageOptions())
        plugin.update(deltaTime: 1)
        let turned = entity.orientation
        #expect(abs(simd_dot(turned.vector, rest.vector)) < 0.9999, "the optic turns")
        #expect(abs(turned.axis.y) > 0.999, "about its vertical axis")
        #expect(abs(plugin.angle - 2 * .pi / BeaconPlugin.period) < 1e-4)
        // Frozen: no time passes, it stops where it is.
        plugin.update(deltaTime: 0)
        #expect(entity.orientation == turned)
        // Reduce Motion: back to the authored pose, and it stays there.
        plugin.apply(old: snapshot, new: snapshot, options: StageOptions(reduceMotion: true))
        #expect(entity.orientation == rest)
        plugin.update(deltaTime: 1)
        #expect(entity.orientation == rest && plugin.angle == 0)
        #expect(BeaconPlugin.advanced(2 * .pi - 0.01, by: BeaconPlugin.period / 2) < 2 * .pi)
        // A diorama without a beacon is left alone.
        let other = try Realizer.realize(StageFixtures.shippedBlueprint())
        let idle = BeaconPlugin()
        idle.attach(to: other, layout: StageFixtures.shippedBlueprint().layout)
        idle.update(deltaTime: 1)
        #expect(idle.angle == 0)
    }

    // MARK: Face to Face across storeys

    /// A visitor leaps from the kitchen to the watch room, two storeys up, and back, inside the longest leap.
    /// The cap that makes that possible (`FaceToFaceStaging.leapPush`) is never reached by a leap of one storey,
    /// so every trip in the five wide dioramas keeps the curve it had.
    @Test func twoStoreyLeapsStayLeapsAndOneStoreyLeapsAreUnchanged() throws {
        typealias F = FaceToFaceStaging
        func route(_ visitor: SuspectID, _ host: SuspectID, _ l: SceneLayout) throws -> F.Route? {
            let home = try #require(F.feet(of: visitor, in: l)), spot = try #require(F.guestSpot(for: host, in: l))
            return F.route(from: home, in: l.suspectRoom[visitor], to: spot, in: l.suspectRoom[host], layout: l,
                           ignoring: [visitor])
        }
        for (a, b) in [("calder", "marrow"), ("marrow", "calder"), ("tolley", "marrow"), ("marrow", "tolley")] {
            let r = try #require(try route(D.who(a), D.who(b), layout), "\(a) to \(b)")
            #expect(r.legs.count == 3 && r.legs[1].duration < F.maxLeapDuration, "\(a) to \(b): \(r.legs[1].duration) s")
            #expect(abs(r.legs[1].to.y - r.legs[1].from.y) > 5, "two storeys apart")
        }
        for id in DioramaBudgetTests.wideCases where id != KitFixtures.caseID {
            let other = try CaseRepository().loadCase(id: id)
            let l = try #require(DioramaCatalog.blueprint(for: other)).layout
            for visitor in other.suspects { for host in other.suspects where host.id != visitor.id {
                guard let r = try route(visitor.id, host.id, l), r.legs.count == 3 else { continue }
                let leap = r.legs[1]
                let peak = max(leap.from.y, leap.to.y) + F.leapLift
                #expect(abs(leap.control1.y - (leap.from.y + (peak - leap.from.y) * 4 / 3)) < 1e-4, "\(id) \(visitor.id.rawValue)")
                #expect(abs(leap.control2.y - (leap.to.y + (peak - leap.to.y) * 4 / 3)) < 1e-4, "\(id) \(host.id.rawValue)")
            } }
        }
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
        // The anchors of the rooms with a figure are where the figures stand.
        for f in spec.figures {
            #expect(rooms.first { $0.id == f.room }?.anchors["figure"] == f.feet, "\(f.look.suspect.rawValue)")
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
        #expect(DioramaBuilder.blueprint(for: D.makeSpec(), caseFile: file) == blueprint, "a fresh spec builds the same")
    }

    // MARK: 8. Theme

    static func luminance(_ c: PaletteColor) -> Float {
        func lin(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4) }
        let rgb = Palette.rgb(c, theme: .lighthouse)
        return dot(SIMD3(lin(rgb.x), lin(rgb.y), lin(rgb.z)), SIMD3(0.2126, 0.7152, 0.0722))
    }

    static func contrast(_ a: PaletteColor, _ b: PaletteColor) -> Float {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    @Test func theLighthouseThemeKeepsItsRoles() {
        #expect(Set(Palette.lighthouseRow.keys).isSubset(of: Palette.themedSlots))
        #expect(Palette.row(for: .lighthouse) == Palette.lighthouseRow)
        #expect(Self.luminance(.slateDeep) < Self.luminance(.slate) && Self.luminance(.slate) < Self.luminance(.slateLight))
        #expect(Self.contrast(.slateDeep, .slate) > 1.15 && Self.contrast(.slate, .slateLight) > 1.3)
        #expect(Self.contrast(.plywood, .slate) > 4)
        for slot in Palette.themedSlots { #expect(Self.luminance(slot) > 0.002, "\(slot) is not pure black") }
        for f in spec.figures {
            #expect(Self.contrast(f.look.coat, .slate) >= 3, "\(f.look.suspect.rawValue)'s coat against the sea-green wall")
            let d = abs(Palette.hue(f.look.coat) - Palette.hue(.brass))
            #expect(min(d, 360 - d) >= 25 || f.look.coat == .coat2, "\(f.look.suspect.rawValue)'s coat never reads as brass")
        }
        // Cold whites, sea green-black, one warm colour: the lamp is the only warm slot.
        func warmth(_ c: PaletteColor) -> Float { let v = Palette.rgb(c, theme: .lighthouse); return v.x - v.z }
        for slot in Palette.themedSlots where slot != .lampWarm && slot != .walnut {
            #expect(warmth(slot) <= 0.01, "\(slot) is cold")
        }
        #expect(warmth(.lampWarm) > 0.5)
        #expect(Self.luminance(.plywood) > 0.75, "the tower's skin is white")
        // Distinct from the other five, so the six cases read apart.
        for theme in PaletteTheme.allCases where theme != .lighthouse {
            #expect(Palette.hex(.slate, theme: theme) != Palette.hex(.slate, theme: .lighthouse), "\(theme)")
            #expect(Palette.hex(.plywood, theme: theme) != Palette.hex(.plywood, theme: .lighthouse), "\(theme)")
        }
    }

    /// The tower reads white from outside: its cladding and its cut edges use the whitewash slot.
    @Test func theTowersSkinIsWhitewash() {
        let cut = building().filter { $0.name.hasSuffix(Palette.name(Palette.cut)) }
        #expect(cut.count == 1)
        let right = cut.flatMap(\.mesh.positions).filter { $0.x > E.towerRight + E.skin - 0.01 && $0.y > 1 }
        #expect(right.map(\.y).max() ?? 0 > E.towerTop - 0.3 && right.map(\.z).min() ?? 0 < E.back + 0.1,
                "the cladding covers the tower's landward side from the foot to the lantern")
    }

    // MARK: 9. Shots

    @Test func closeUpsSeeTheirTargetUnderTheCeiling() {
        var focuses: [CameraFocus] = layout.evidence.keys.map { .evidence($0) } + layout.suspects.keys.map { .suspect($0) }
        focuses += layout.containers.keys.map { .container($0) } + layout.orderedRooms.map { .room($0) }
        focuses.append(.reveal(.prizeFound))
        for focus in focuses {
            guard let room = ShotPlanner.room(of: focus, layout: layout), let box = layout.rooms[room] else { continue }
            for covered in [ShotPlanner.Covered(), ShotPlanner.Covered(bottom: 0.45)] {
                for aspect: Float in [390.0 / 844.0, 466.0 / 678.0, 440.0 / 956.0, 466.0 / 363.0] {
                    let shot = ShotPlanner.shot(for: focus, layout: layout, aspect: aspect, covered: covered)
                    #expect(ShotPlanner.clearsCeiling(shot, room: box), "\(focus) \(covered.bottom) \(aspect)")
                }
            }
        }
    }

    /// The aspects close-ups are checked at: two phones upright, the Duo's outer display, and its split stage pane.
    static let closeUpAspects: [Float] = [390.0 / 844.0, 440.0 / 956.0, 466.0 / 678.0, 466.0 / 363.0]
    static let closeUpCoverings = [ShotPlanner.Covered(), ShotPlanner.Covered(bottom: 0.45), ShotPlanner.Covered(bottom: 0.6)]

    /// Whether the segment from `a` to `b` passes through `box`.
    static func segment(_ a: SIMD3<Float>, _ b: SIMD3<Float>, crosses box: Box) -> Bool {
        let lo = box.center - box.size / 2, hi = box.center + box.size / 2
        var t0: Float = 0, t1: Float = 1
        for axis in 0..<3 {
            let d = b[axis] - a[axis]
            if abs(d) < 1e-6 {
                if a[axis] < lo[axis] || a[axis] > hi[axis] { return false }
                continue
            }
            let u = (lo[axis] - a[axis]) / d, v = (hi[axis] - a[axis]) / d
            t0 = max(t0, min(u, v))
            t1 = min(t1, max(u, v))
            if t0 > t1 { return false }
        }
        return true
    }

    /// Every place where something static stands between a suspect close-up's camera and the figure's head,
    /// chest or either shoulder, in this build of the diorama.
    func figuresHiddenInTheirCloseUps() -> [String] {
        var faults: [String] = []
        let supports = supportMeshes()
        for (id, box) in layout.suspects.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let top = box.center.y + box.size.y / 2
            let points: [SIMD3<Float>] = [
                [box.center.x, top - 0.25, box.center.z], [box.center.x, box.center.y, box.center.z],
                [box.center.x - box.size.x * 0.4, box.center.y, box.center.z],
                [box.center.x + box.size.x * 0.4, box.center.y, box.center.z],
            ]
            for aspect in Self.closeUpAspects { for covered in Self.closeUpCoverings {
                let shot = ShotPlanner.shot(for: .suspect(id), layout: layout, aspect: aspect, covered: covered)
                let camera = ShotPlanner.cameraPosition(shot)
                for point in points {
                    let length = simd_distance(camera, point)
                    let direction = (point - camera) / length
                    let hit = supports.compactMap { MeshMath.raycast(origin: camera, direction: direction, mesh: $0) }.min()
                    if let hit, hit <= length - 0.45 {
                        faults.append("\(id.rawValue) at \(aspect), \(covered.bottom): something \(length - hit) m in front of the figure")
                    }
                }
            } }
        }
        return faults
    }

    /// A suspect's close-up sees the whole figure: no wall, floor or piece of furniture stands between the
    /// camera and the figure's head, chest or either shoulder. (The Commodore stood nearer the tower's outer wall
    /// once, and his close-up, taken from the right, looked through the end of it.)
    @Test func suspectCloseUpsSeeTheWholeFigure() {
        let faults = figuresHiddenInTheirCloseUps()
        #expect(faults.isEmpty, "\(faults.prefix(6))")
    }

    /// The check above was written after its fault was mended by hand and had never been seen to fail. Here a
    /// wall is moved in front of the Commodore, between him and his close-up's camera, and the check must catch
    /// it, for him and for nobody else.
    @Test func aWallInFrontOfAFigureIsCaught() throws {
        var bad = spec
        let rooms = bad.wings[0].rooms
        let quarters = try #require(rooms.firstIndex { $0.id == D.quarters })
        var wall = Parts()
        wall.box([1.4, 2.3, 0.08], Palette.wall, at: [0, 1.15, 0], bevel: 0)
        bad.wings[0].rooms[quarters].props.append(PropPlacement(parts: wall, at: D.faneAt + [0, 0, 0.7]))
        let faults = try FairweatherCupTests(building: bad).figuresHiddenInTheirCloseUps()
        #expect(!faults.isEmpty, "a wall 0.7 m in front of the Commodore goes unnoticed")
        #expect(faults.allSatisfy { $0.hasPrefix("fane ") }, "\(faults.filter { !$0.hasPrefix("fane ") }.prefix(3))")
        // Every aspect and covering sees it: the wall is wider and taller than he is.
        #expect(faults.count >= Self.closeUpAspects.count * Self.closeUpCoverings.count)
        // And he once stood nearer the outer wall: that position is caught too.
        var old = spec
        let fane = try #require(old.figures.firstIndex { $0.look.suspect == D.who("fane") })
        old.figures[fane].feet.x = D.halfWidth(column: D.towerColumn) - 0.3
        let then = try FairweatherCupTests(building: old).figuresHiddenInTheirCloseUps()
        #expect(then.contains { $0.hasPrefix("fane ") }, "the Commodore against the outer wall goes unnoticed")
    }

    /// Every item close-up whose line from the camera to the item passes through a figure, or whose camera
    /// stands inside one, in this build of the diorama.
    func itemCloseUpsThroughAFigure() -> [String] {
        var faults: [String] = []
        for (item, box) in layout.evidence.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            for aspect in Self.closeUpAspects { for covered in Self.closeUpCoverings {
                let shot = ShotPlanner.shot(for: .evidence(item), layout: layout, aspect: aspect, covered: covered)
                let camera = ShotPlanner.cameraPosition(shot)
                for (suspect, body) in layout.suspects.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                    if Self.segment(camera, box.center, crosses: body) {
                        faults.append("\(item.rawValue) at \(aspect), \(covered.bottom): the close-up looks through \(suspect.rawValue)")
                    }
                    if Self.contains(body, camera, slack: 0.1) {
                        faults.append("\(item.rawValue): the camera is inside \(suspect.rawValue)")
                    }
                }
            } }
        }
        return faults
    }

    /// An item's close-up never looks through a suspect: the line from the camera to the item misses every
    /// figure. (The rider lay behind the Commodore once, and its close-up was taken from inside his head.)
    @Test func itemCloseUpsNeverLookThroughASuspect() {
        let faults = itemCloseUpsThroughAFigure()
        #expect(faults.isEmpty, "\(faults.prefix(6))")
    }

    /// The check above had never been seen to fail either. Here the Commodore is moved onto the line from the
    /// rider's close-up to the rider, where he once stood, and the check must catch it: for the rider, through
    /// him, and for no other item.
    @Test func aFigureOnTheLineToAnItemIsCaught() throws {
        var bad = spec
        let fane = try #require(bad.figures.firstIndex { $0.look.suspect == D.who("fane") })
        // On the floor in front of the cot, between the rider and the open front.
        bad.figures[fane].feet = [D.riderAt.x, 0, D.riderAt.z + 0.55]
        let faults = try FairweatherCupTests(building: bad).itemCloseUpsThroughAFigure()
        #expect(!faults.isEmpty, "the Commodore standing in front of the rider goes unnoticed")
        #expect(faults.contains { $0.hasPrefix("rider ") && $0.hasSuffix("looks through fane") })
        #expect(faults.allSatisfy { $0.contains("fane") }, "\(faults.filter { !$0.contains("fane") }.prefix(3))")
        // The segment test itself: through the box, past it, and stopping short of it.
        let box = Box(center: [0, 1, 0], size: [1, 2, 1])
        #expect(Self.segment([0, 1, 5], [0, 1, -5], crosses: box))
        #expect(!Self.segment([2, 1, 5], [2, 1, -5], crosses: box))
        #expect(!Self.segment([0, 1, 5], [0, 1, 1], crosses: box))
        #expect(Self.segment([0, 3, 2], [0, 0.5, 0], crosses: box), "down into it from above and in front")
    }

    /// PLAN-GAME 8.6: on the Duo's outer display every suspect, item and container is on screen in the overview
    /// and at least 44 pt to the finger, and every guest spot is on screen. The same on the phones' portrait
    /// aspects, and the whole tower with its cupola is in frame.
    @Test func everyTargetIsTappableOnTheSmallestDisplay() throws {
        for size: SIMD2<Float> in [[466, 678], [390, 844], [440, 956], [466, 363]] {
            let aspect = size.x / size.y
            let shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: ShotPlanner.Covered(),
                                        wing: D.wingID)
            for item in BlueprintWalk.interactables(blueprint.root) {
                switch item.target {
                case .suspect, .evidence, .container: break
                default: continue
                }
                let p = try #require(ShotPlanner.project(item.center, shot: shot, aspect: aspect))
                let v = ShotPlanner.viewPoint(ndc: p, viewSize: size)
                #expect(v.x > 0 && v.x < size.x && v.y > 0 && v.y < size.y, "\(item.target) on screen at \(size)")
                let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
                let effective = max(min(projected.x, projected.y), 2 * StageCoordinator.snapRadius)
                #expect(effective >= 44, "\(item.target): \(projected)")
            }
            for (id, spot) in layout.guestSpot {
                let p = try #require(ShotPlanner.project(spot, shot: shot, aspect: aspect))
                #expect(abs(p.x) < 1 && abs(p.y) < 1, "guest spot of \(id.rawValue) on screen")
            }
            for corner in ShotPlanner.corners(layout.bounds) {
                let p = try #require(ShotPlanner.project(corner, shot: shot, aspect: aspect))
                #expect(abs(p.x) <= 1.001 && abs(p.y) <= 1.001, "the whole model is in frame at \(size)")
            }
        }
    }

    /// Decision D25: in a viewport wider than it is tall every room is itself a 44 pt target in the overview.
    @Test func everyRoomIsATargetInAWideViewport() throws {
        let roomItems = BlueprintWalk.interactables(blueprint.root).filter { if case .room = $0.target { true } else { false } }
        #expect(roomItems.count == 6)
        for size in ShotPlannerKitTests.wideViewports {
            let aspect = size.x / size.y
            let shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: ShotPlanner.Covered(),
                                        wing: D.wingID)
            for item in roomItems {
                let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
                #expect(min(projected.x, projected.y) >= 44, "\(item.target) at \(size): \(projected)")
            }
        }
    }

    // MARK: 10. Façade

    /// SF6: two panels authored closed, hinged at the station's outer edges, under 300 triangles together. The
    /// seaward one covers the boathouse and the kitchen, the landward one the tower.
    @Test func theStationsFrontIsTheFacade() throws {
        let panels = visits().filter { if case .facade? = $0.node.role { true } else { false } }
        #expect(panels.count == 2)
        #expect(Set(panels.compactMap { if case .facade(let l)? = $0.node.role { l } else { nil } }) == [true, false])
        var triangles = 0, draws = 0
        for panel in panels {
            guard case .facade(let left)? = panel.node.role else { continue }
            #expect(panel.node.rotation.angle == 0, "authored closed")
            #expect(abs(panel.node.position.x - (left ? E.columns[0] : E.towerRight)) < 1e-4, "hinged at the outer edge")
            #expect(panel.node.position.z > E.front, "in front of the open side")
            var points: [SIMD3<Float>] = []
            MeshMath.walk(panel.node, parent: panel.ancestors.reduce(matrix_identity_float4x4) { $0 * MeshMath.transform(of: $1) }) { n, world in
                guard let shape = n.shape, let mesh = MeshMath.mesh(for: shape) else { return }
                triangles += MeshMath.estimatedTriangles(shape)
                draws += 1
                points += mesh.transformed(by: world).positions
            }
            let box = try #require(MeshMath.box(around: points))
            let lo = box.center - box.size / 2, hi = box.center + box.size / 2
            if left {
                #expect(abs(lo.x - E.columns[0]) < 0.01 && abs(hi.x - E.towerLeft) < 0.01 && abs(hi.y - E.eaves) < 0.01, "\(box)")
            } else {
                #expect(abs(lo.x - E.towerLeft) < 0.01 && abs(hi.x - E.towerRight) < 0.01 && abs(hi.y - E.towerTop) < 0.01, "\(box)")
            }
            #expect(lo.y >= -0.01 && lo.z >= E.front)
        }
        #expect(triangles <= 300, "façade triangles \(triangles)")
        // One draw a panel: the tower's windows are openings onto the lit rooms, not glowing panes of its own.
        #expect(draws == 2)
        for panel in panels {
            MeshMath.walk(panel.node) { n, _ in #expect(n.material == nil || n.material == Palette.cut, "\(n.name)") }
        }
    }
}
