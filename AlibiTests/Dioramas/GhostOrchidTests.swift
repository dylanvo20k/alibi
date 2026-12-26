import Foundation
import simd
import Testing
@testable import Alibi

/// The Ghost Orchid's diorama (docs/specs/DIO-orchid.md section 9): it matches the content, places everything
/// where staging says, fits PLAN-GAME 4.5's budgets, keeps its rooms reusable as modules, and is tappable and
/// framable on the smallest display.
@Suite struct GhostOrchidTests {
    typealias D = GhostOrchidDiorama

    let caseFile: CaseFile
    let spec: DioramaSpec
    let blueprint: SceneBlueprint
    let walkthrough: WalkFile
    var layout: SceneLayout { blueprint.layout }

    init() throws {
        caseFile = try CaseRepository().loadCase(id: D.caseID)
        spec = try #require(DioramaCatalog.ghostOrchid())
        blueprint = try #require(DioramaCatalog.blueprint(for: caseFile))
        walkthrough = try WalkFile.load(D.caseID)
    }

    // MARK: Fixtures

    /// The walkthrough's staging and moves (only what this suite reads; ENG's harness owns the full format).
    struct WalkFile: Decodable {
        struct Prize: Decodable { var home: String; var hidden: String; var containerID: String? }
        struct Staging: Decodable {
            var evidenceRooms: [String: String]
            var concealed: [String: String]
            var containers: [String: String]?
            var prize: Prize
        }
        struct Move: Decodable { var move: String; var evidence: String? }
        var staging: Staging
        var moves: [Move]

        static func load(_ id: String) throws -> WalkFile {
            let name = "\(id)-walkthrough"
            let url = try #require(Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Walkthroughs")
                ?? Bundle.main.url(forResource: name, withExtension: "json"), "no walkthrough for \(id)")
            return try JSONDecoder().decode(WalkFile.self, from: Data(contentsOf: url))
        }
    }

    /// Where each suspect stands (section 4 of the spec).
    static let figureRooms: [String: RoomID] = ["reyes": D.Room.judgesRoom, "webb": D.Room.fernery,
                                                 "osei": D.Room.boilerRoom, "quill": D.Room.palmHouse]
    /// The containers ENG's staging names for the concealed items, and the prize's.
    static let containers: [String: String] = ["share-cert": D.Container.judgesCoat, "pen": D.Container.galleryPlanter,
                                               "pot-ring": D.Container.pottingSack]

    var rooms: [RoomSpec] { spec.wings.flatMap(\.rooms) }

    func room(_ id: RoomID) throws -> RoomSpec { try #require(rooms.first { $0.id == id }, "\(id.rawValue)") }

    static func walk(_ b: SceneBlueprint) -> [(node: NodeSpec, world: simd_float4x4)] {
        var out: [(node: NodeSpec, world: simd_float4x4)] = []
        MeshMath.walk(b.root) { out.append((node: $0, world: $1)) }
        return out
    }

    static func point(_ m: simd_float4x4, _ p: SIMD3<Float> = .zero) -> SIMD3<Float> {
        let v = m * SIMD4(p, 1)
        return SIMD3(v.x, v.y, v.z)
    }

    static func contains(_ box: SceneLayout.Box, _ p: SIMD3<Float>, slack: Float = 0.01) -> Bool {
        all(simd_abs(p - box.center) .<= box.size / 2 + slack)
    }

    static func lo(_ b: SceneLayout.Box) -> SIMD3<Float> { b.center - b.size / 2 }
    static func hi(_ b: SceneLayout.Box) -> SIMD3<Float> { b.center + b.size / 2 }

    /// A room's merged static geometry in world space (shell and furniture; not figures, items or openings).
    static func statics(of room: RoomID, in b: SceneBlueprint) -> [Mesh] {
        walk(b).compactMap { item in
            guard item.node.name.hasPrefix("room.\(room.rawValue)."), let shape = item.node.shape,
                  let mesh = MeshMath.mesh(for: shape) else { return nil }
            return mesh.transformed(by: item.world)
        }
    }

    /// Distance straight down from `origin` to the first static surface.
    static func drop(from origin: SIMD3<Float>, onto meshes: [Mesh]) -> Float? {
        meshes.compactMap { MeshMath.raycast(origin: origin, direction: [0, -1, 0], mesh: $0) }.min()
    }

    /// True when the point (world) rests on static geometry: a ray from 12 cm above lands within 3 cm of it.
    static func rests(_ p: SIMD3<Float>, on meshes: [Mesh]) -> Bool {
        guard let d = drop(from: p + [0, 0.12, 0], onto: meshes) else { return false }
        return abs(d - 0.12) < 0.03
    }

    func origin(of id: RoomID) throws -> SIMD3<Float> {
        let wing = try #require(spec.wings.first { $0.rooms.contains { $0.id == id } })
        return wing.roomOrigin(try room(id))
    }

    // MARK: Content

    @Test func roomsAreTheContentsInTwoWings() throws {
        #expect(spec.wings.map(\.id) == [D.glasshouseID, D.lodgeID])
        #expect(spec.wings[0].rooms.map(\.id) == D.Room.glasshouse)
        #expect(spec.wings[1].rooms.map(\.id) == D.Room.lodge)
        let content = Set(caseFile.meta.audio.rooms.keys)
        #expect(Set(rooms.map(\.id.rawValue)) == content)
        #expect(rooms.count == content.count, "no room twice")
        #expect(layout.roomOrder == D.Room.glasshouse + D.Room.lodge)
        for id in D.Room.glasshouse { #expect(layout.roomWing[id] == D.glasshouseID, "\(id.rawValue)") }
        for id in D.Room.lodge { #expect(layout.roomWing[id] == D.lodgeID, "\(id.rawValue)") }
        let titles = rooms.map(\.title)
        #expect(Set(titles).count == titles.count && titles.allSatisfy { !$0.isEmpty && Lettering.canLetter($0) })
        #expect(layout.roomTitles[D.Room.judgesRoom] == "Judges' Room")
        #expect(layout.wingTitles[D.lodgeID] == "The Lodge")
        for wing in spec.wings { #expect(wing.rooms.count <= DioramaBuilder.maxRoomsPerWing) }
        #expect(DioramaBuilder.problems(in: spec).isEmpty)
        #expect(DioramaCatalog.hasDiorama(D.caseID))
        #expect(blueprint.caseID == D.caseID && blueprint.theme == .glasshouse)
        #expect(Lettering.canLetter(spec.plinthTitle) && spec.plinthTitle.count <= 24)
        #expect(layout.briefingRoom == D.Room.orchidRoom)
    }

    @Test func everyItemIsPlacedOnceInItsStagingRoom() {
        let placed = spec.evidence.map(\.id)
        #expect(Set(placed).count == placed.count, "no item placed twice")
        #expect(Set(placed) == Set(caseFile.evidence.map(\.id)))
        #expect(Set(layout.evidence.keys) == Set(caseFile.evidence.map(\.id)))
        for (item, room) in walkthrough.staging.evidenceRooms {
            #expect(layout.evidenceRoom[EvidenceID(rawValue: item)] == RoomID(room), "\(item) in \(room)")
        }
        #expect(walkthrough.staging.evidenceRooms.count == caseFile.evidence.count)
    }

    @Test func concealedItemsSitInsideTheirContainers() throws {
        #expect(Set(walkthrough.staging.concealed.keys) == Set(Self.containers.keys))
        if let named = walkthrough.staging.containers { #expect(named == Self.containers, "ENG's container IDs") }
        for (item, container) in Self.containers {
            let id = EvidenceID(rawValue: item)
            #expect(spec.evidence.first { $0.id == id }?.concealedIn == container)
            #expect(layout.evidenceContainer[id] == container)
            #expect(layout.containerRoom[container] == layout.evidenceRoom[id], "\(container) is in \(item)'s room")
            let box = try #require(layout.evidence[id])
            #expect(Self.contains(try #require(layout.containers[container]), box.center), "\(item) sits in \(container)")
        }
        #expect(layout.evidenceContainer.count == Self.containers.count, "nothing else is hidden")
        let nodes = Self.walk(blueprint)
        let taps = nodes.compactMap { item -> String? in
            if case .interactable(.container(let c), _)? = item.node.role { c } else { nil }
        }
        #expect(Set(taps) == Set(Self.containers.values) && taps.count == Self.containers.count,
                "each hiding container is tappable; the cold frame opens only in the reveal")
        for c in Self.containers.values + [D.Container.coldFrame] {
            #expect(nodes.filter { $0.node.role == .opening(c) }.count == 1, "\(c) has one moving part")
            #expect(nodes.filter { $0.node.name == DioramaBuilder.openPoseName(c) }.count == 1, "\(c) has an open pose")
        }
    }

    @Test func thePrizeMatchesStagingAndStartsInTheColdFrame() throws {
        let staged = walkthrough.staging.prize
        #expect(layout.prizeRoom == RoomID(staged.home))
        #expect(layout.hidingRoom == RoomID(staged.hidden))
        #expect(layout.hidingContainer == D.Container.coldFrame)
        if let id = staged.containerID { #expect(id == D.Container.coldFrame) }
        #expect(layout.containerRoom[D.Container.coldFrame] == D.Room.pottingShed)
        #expect(layout.hidingPlace == layout.containers[D.Container.coldFrame])
        let prize = try #require(Self.walk(blueprint).first { $0.node.role == .prize })
        // The prize hangs straight under the untransformed scene and diorama roots, so its own bounds are world.
        let placed = try #require(MeshMath.worldBounds(of: prize.node, parent: matrix_identity_float4x4))
        #expect(Self.contains(layout.hidingPlace, Self.lo(placed), slack: 0.02)
                && Self.contains(layout.hidingPlace, Self.hi(placed), slack: 0.02), "the whole prize fits under the lid")
        let home = try #require(layout.rooms[D.Room.orchidRoom])
        #expect(Self.contains(home, layout.prizeHome.center))
        let standTop = try origin(of: D.Room.orchidRoom).y + GhostOrchidProps.standTop
        let displayedBottom = layout.prizeHome.center.y + layout.prizeHome.size.y * 0.1 - GhostOrchidProps.prizeHeight / 2
        #expect(abs(displayedBottom - standTop) < 0.03, "on display the jar's foot sits on the stand's cloth")
    }

    @Test func everySuspectHasOneFigureWhereTheSpecPutsThem() {
        let figures = spec.figures.map(\.look.suspect)
        #expect(Set(figures).count == figures.count)
        #expect(Set(figures) == Set(caseFile.suspects.map(\.id)))
        for (who, room) in Self.figureRooms { #expect(layout.suspectRoom[SuspectID(rawValue: who)] == room, "\(who)") }
        for look in spec.figures.map(\.look) {
            #expect(FigureSpec.heightScaleRange.contains(look.heightScale))
            #expect(![PaletteColor.coat5, .coat8].contains(look.coat), "coats 5 and 8 are dressing in this case")
        }
    }

    // MARK: Layout

    @Test func everythingStaysInsideItsRoomAndWing() throws {
        for (id, box) in layout.evidence {
            let roomKey = try #require(layout.evidenceRoom[id])
            let room = try #require(layout.rooms[roomKey])
            #expect(Self.contains(room, box.center), "\(id.rawValue) inside its room")
        }
        for (id, box) in layout.suspects {
            let roomKey = try #require(layout.suspectRoom[id])
            let room = try #require(layout.rooms[roomKey])
            #expect(Self.contains(room, SIMD3(box.center.x, room.center.y, box.center.z)), "\(id.rawValue) inside its room")
            #expect(abs(Self.lo(box).y - Self.lo(room).y) < 0.06, "\(id.rawValue) stands on the floor")
        }
        for (id, room) in layout.rooms {
            let wingKey = try #require(layout.roomWing[id])
            let wing = try #require(layout.wingBounds[wingKey])
            #expect(Self.contains(wing, room.center), "\(id.rawValue) inside its wing")
        }
        for (c, box) in layout.containers {
            let roomKey = try #require(layout.containerRoom[c])
            let room = try #require(layout.rooms[roomKey])
            #expect(Self.contains(room, box.center), "\(c) inside its room")
        }
    }

    @Test func nothingFloats() throws {
        for (id, box) in layout.evidence {
            let room = try #require(layout.evidenceRoom[id])
            let base = SIMD3(box.center.x, Self.lo(box).y, box.center.z)
            #expect(Self.rests(base, on: Self.statics(of: room, in: blueprint)), "\(id.rawValue) rests on something")
        }
        // A container is merged into its room's statics, so a ray would land on the container itself: its foot
        // must be at the height of what it stands on instead (the floor, or the potting bench's top).
        for (c, box) in layout.containers {
            let roomKey = try #require(layout.containerRoom[c])
            let room = try #require(layout.rooms[roomKey])
            let floor = Self.lo(room).y
            let support = c == D.Container.pottingSack ? floor + GhostOrchidProps.pottingBenchTop : floor
            #expect(abs(Self.lo(box).y - support) < 0.01, "\(c) stands at \(Self.lo(box).y), its support at \(support)")
        }
    }

    @Test func evidenceTapBoxesNeverOverlap() {
        let items = BlueprintWalk.interactables(blueprint.root).filter {
            if case .evidence = $0.target { true } else { false }
        }
        #expect(items.count == caseFile.evidence.count)
        for (i, a) in items.enumerated() {
            for b in items[(i + 1)...] {
                let apart = simd_abs(a.center - b.center) .>= a.halfExtents + b.halfExtents
                #expect(any(apart), "\(a.target) and \(b.target) overlap")
            }
        }
    }

    @Test func guestSpotsAreClearFloorBesideEachFigure() throws {
        #expect(Set(layout.guestSpot.keys) == Set(layout.suspects.keys))
        for (id, spot) in layout.guestSpot {
            let roomKey = try #require(layout.suspectRoom[id])
            let room = try #require(layout.rooms[roomKey])
            #expect(abs(spot.y - Self.lo(room).y) < 1e-3, "\(id.rawValue) on the floor")
            #expect(abs(spot.x - room.center.x) <= room.size.x / 2 - DioramaBuilder.guestWallMargin + 1e-3)
            #expect(abs(spot.z - room.center.z) <= room.size.z / 2 - DioramaBuilder.guestWallMargin + 1e-3)
            let host = try #require(layout.suspects[id]).center
            #expect(simd_distance(SIMD2(spot.x, spot.z), SIMD2(host.x, host.z)) < 1.2, "\(id.rawValue) beside the host")
            let meshes = Self.statics(of: try #require(layout.suspectRoom[id]), in: blueprint)
            #expect(Self.drop(from: spot + [0, 1.9, 0], onto: meshes).map { abs($0 - 1.9) < 0.02 } == true,
                    "\(id.rawValue)'s visitor stands on bare floor")
        }
    }

    @Test func everyRoomHasOneLampAndEachWingStaysUnderSix() {
        for wing in spec.wings {
            #expect(wing.rooms.allSatisfy { $0.lamp != nil }, "\(wing.id.rawValue)")
            #expect(wing.rooms.count <= 6)
        }
        let lamps = Self.walk(blueprint).filter { if case .roomLamp? = $0.node.light?.role { true } else { false } }
        #expect(lamps.count == rooms.count)
    }

    // MARK: Room modules (SF5)

    @Test func everyRoomExportsAnchorsThatHold() throws {
        for r in rooms {
            let label = r.id.rawValue
            let figure = try #require(r.anchors["figure"], "\(label) has a figure anchor")
            #expect(r.anchors["evidence0"] != nil, "\(label) has an evidence anchor")
            let o = try origin(of: r.id)
            let box = try #require(layout.rooms[r.id])
            let meshes = Self.statics(of: r.id, in: blueprint)
            for probe: SIMD3<Float> in [.zero, [0.25, 0, 0], [-0.25, 0, 0], [0, 0, 0.25], [0, 0, -0.25]] {
                let p = o + figure + probe
                #expect(Self.drop(from: p + [0, 1.9, 0], onto: meshes).map { abs($0 - 1.9) < 0.02 } == true,
                        "\(label): the figure anchor is bare floor")
            }
            for (name, at) in r.anchors where name.hasPrefix("evidence") {
                #expect(Self.contains(box, o + at), "\(label).\(name) inside the room")
                #expect(Self.rests(o + at, on: meshes), "\(label).\(name) rests on a surface")
            }
        }
        #expect(try room(D.Room.orchidRoom).anchors["prize"] != nil)
        #expect(try room(D.Room.pottingShed).anchors["hide"] == D.coldFrameAt)
    }

    /// PLAN-GAME 4.6: a figure and an item at every anchor of every room still build, stay in their rooms, rest on
    /// their surfaces and get their own tap targets.
    @Test func roomsWorkAsModulesWithSomethingAtEveryAnchor() throws {
        var moduleSpec = spec
        var file = caseFile
        var figures: [FigurePlacement] = [], items: [EvidencePlacement] = []
        var suspects: [Suspect] = [], evidence: [Evidence] = []
        let looks = spec.figures.map(\.look)
        for (i, r) in rooms.enumerated() {
            var look = looks[i % looks.count]
            look.suspect = SuspectID(rawValue: "module-\(r.id.rawValue)")
            figures.append(FigurePlacement(look: look, room: r.id, feet: try #require(r.anchors["figure"])))
            var s = caseFile.suspects[i % caseFile.suspects.count]
            s.id = look.suspect
            suspects.append(s)
            for (k, (name, at)) in r.anchors.filter({ $0.key.hasPrefix("evidence") }).sorted(by: { $0.key < $1.key }).enumerated() {
                let id = EvidenceID(rawValue: "module-\(r.id.rawValue)-\(name)")
                let form = EvidenceForm.allCases.filter { $0 != .displayCase }[(i + k) % 11]
                items.append(EvidencePlacement(id: id, form: form, room: r.id, at: at))
                var e = caseFile.evidence[0]
                e.id = id
                evidence.append(e)
            }
        }
        moduleSpec.figures = figures
        moduleSpec.evidence = items
        file.suspects = suspects
        file.evidence = evidence
        let b = try #require(DioramaBuilder.blueprint(for: moduleSpec, caseFile: file))
        let l = b.layout
        #expect(l.suspects.count == rooms.count && l.evidence.count == items.count)
        for f in figures {
            #expect(l.suspectRoom[f.look.suspect] == f.room)
            let box = try #require(l.suspects[f.look.suspect])
            let room = try #require(l.rooms[f.room])
            #expect(Self.contains(room, SIMD3(box.center.x, room.center.y, box.center.z)), "\(f.room.rawValue) figure")
        }
        for e in items {
            let box = try #require(l.evidence[e.id])
            let room = try #require(l.rooms[e.room])
            #expect(Self.contains(room, box.center), "\(e.id.rawValue) inside")
            #expect(Self.rests(SIMD3(box.center.x, Self.lo(box).y, box.center.z), on: Self.statics(of: e.room, in: b)),
                    "\(e.id.rawValue) rests on its surface")
        }
        let targets = BlueprintWalk.interactables(b.root).map(\.target)
        for e in items { #expect(targets.filter { $0 == .evidence(e.id) }.count == 1) }
    }

    // MARK: Budgets (PLAN-GAME 4.5)

    @Test func staysWithinTheBudgets() {
        let whole = blueprint.stats
        #expect(whole.nodes <= 700, "nodes \(whole.nodes)")
        #expect(whole.triangles <= 120_000, "triangles \(whole.triangles)")
        #expect(whole.materials <= 20, "materials \(whole.materials)")
        #expect(whole.lights <= 18, "lights \(whole.lights)")
        for wing in layout.wings {
            let s = blueprint.stats(activeWing: wing)
            let label = wing.rawValue
            #expect(s.nodes <= 350, "\(label): nodes \(s.nodes)")
            #expect(s.drawnMeshes <= 150, "\(label): draws \(s.drawnMeshes)")
            #expect(s.triangles <= 60_000, "\(label): triangles \(s.triangles)")
            #expect(s.materials <= 20, "\(label): materials \(s.materials)")
            #expect(s.lights <= 10, "\(label): lights \(s.lights)")
            #expect(s.shadowLights <= 2, "\(label): shadow lights \(s.shadowLights)")
        }
    }

    @Test func wingsFitTheEnvelopeAndThePlinth() {
        for wing in spec.wings {
            #expect(wing.width <= DioramaBuilder.wingEnvelope.x && wing.height <= DioramaBuilder.wingEnvelope.y)
        }
        for (wing, box) in layout.wingBounds {
            #expect(box.size.x <= DioramaBuilder.wingEnvelope.x + 0.5 && box.size.y <= DioramaBuilder.wingEnvelope.y + 0.5
                    && box.size.z <= DioramaBuilder.wingEnvelope.z, "\(wing.rawValue): \(box.size)")
        }
        let (lo, hi, _) = DioramaBuilder.footprint(spec)
        let inset = DioramaBuilder.plinthInset
        for (wing, box) in layout.wingBounds {
            #expect(Self.lo(box).z >= lo.y - inset && Self.hi(box).z <= hi.y + inset,
                    "\(wing.rawValue) stays on the plinth: \(Self.lo(box)) \(Self.hi(box))")
            #expect(Self.lo(box).x >= lo.x - inset && Self.hi(box).x <= hi.x + inset, "\(wing.rawValue): \(Self.lo(box)) \(Self.hi(box))")
        }
    }

    @Test func proxiesAndFacadePanelsKeepTheirCaps() throws {
        for wing in layout.wings {
            let proxy = try #require(Self.walk(blueprint).first { $0.node.role == .wingProxy(wing) })
            var meshes = 0, triangles = 0, taps = 0
            MeshMath.walk(proxy.node) { n, _ in
                if let s = n.shape { meshes += 1; triangles += MeshMath.estimatedTriangles(s) }
                if case .interactable(.wing(wing), _)? = n.role { taps += 1 }
            }
            #expect(meshes <= 3 && triangles <= 1_500, "\(wing.rawValue): \(meshes) meshes, \(triangles) triangles")
            #expect(taps == 1)
            // The proxy is the wing's near end, the stand-in an overview draws beside the other wing (decision
            // D37): it stands where that end of the wing does, as tall and as deep as the wing.
            var points: [SIMD3<Float>] = []
            MeshMath.walk(proxy.node) { n, world in
                if let s = n.shape, let mesh = MeshMath.mesh(for: s) { points += mesh.transformed(by: world).positions }
            }
            let bounds = try #require(MeshMath.box(around: points))
            let wingBox = try #require(layout.wingBounds[wing])
            let other = try #require(layout.wings.first { $0 != wing })
            // It starts where the stand-in starts and is as long as the longest stand-in; beside a narrow
            // wing the stand-in itself is shorter and the stage veils the rest.
            let standIn = try #require(ShotPlanner.standIn(beside: other, layout: layout))
            let near = standIn.isTrailing ? standIn.box.center.x - standIn.box.size.x / 2 : standIn.box.center.x + standIn.box.size.x / 2
            let drawnNear = standIn.isTrailing ? bounds.center.x - bounds.size.x / 2 : bounds.center.x + bounds.size.x / 2
            // (Within the width of an eaves beam: the wing's box is measured to its outermost edge.)
            #expect(abs(drawnNear - near) < 0.15 && abs(bounds.size.x - ShotPlanner.standInLength) < 0.2,
                    "\(wing.rawValue)'s proxy stands where the near end of the wing does")
            #expect(bounds.size.x >= standIn.box.size.x - 0.05)
            #expect(abs(bounds.size.z - wingBox.size.z) < 0.6 && bounds.size.y > wingBox.size.y - 1.6)
        }
        let panels = GhostOrchidEnvelope.facadePanels()
        #expect(panels.map(\.role) == [.facade(left: true), .facade(left: false)])
        var triangles = 0
        for panel in panels { MeshMath.walk(panel) { n, _ in if let s = n.shape { triangles += MeshMath.estimatedTriangles(s) } } }
        #expect(triangles <= 300, "façade panels: \(triangles) triangles")
        #expect(panels[0].position.x == GhostOrchidEnvelope.palmArch.x0 && panels[1].position.x == GhostOrchidEnvelope.lodge.x1,
                "hinged at the outer edges")
    }

    /// PLAN-GAME 4.5: under 300 ms. Debug builds on a busy host run several times slower than a device in
    /// Release, so the reference is also The Halley Lens built in the same run: this diorama, with twice the rooms,
    /// may take at most twice as long.
    @Test func buildsFast() throws {
        // Decision D29: the thread's processor time, best of three.
        func best(_ build: () -> Void) -> Double { BuildClock.best(of: 3, build) }
        let halleySpec = try #require(DioramaCatalog.halleyLens())
        let halleyFile = try EngineFixtures.shippedHalley()
        let reference = best { _ = DioramaBuilder.blueprint(for: halleySpec, caseFile: halleyFile) }
        let ours = best { _ = DioramaBuilder.blueprint(for: spec, caseFile: caseFile) }
        let making = best { _ = GhostOrchidDiorama.makeSpec() }
        #expect(ours < max(0.3, 2 * reference), "build took \(ours) s; The Halley Lens \(reference) s")
        #expect(making < 0.3, "the spec took \(making) s")
    }

    @Test func noSystemShapesAndBrassOnlyWhereItMeansSomething() {
        for (node, _) in Self.walk(blueprint) {
            switch node.shape {
            case .text?: Issue.record("system text \(node.name)")
            case .sphere?: Issue.record("system sphere \(node.name)")
            case .box(_, let r)? where r > 0: Issue.record("rounded box \(node.name)")
            default: break
            }
            if node.name.hasPrefix("building."), node.material == Palette.brass {
                Issue.record("brass in the envelope: \(node.name)")
            }
        }
    }

    // MARK: Figures and theme

    @Test func figuresAreDistinct() {
        let figures = spec.figures.map { FigureSpec(look: $0.look) }
        for (i, a) in figures.enumerated() {
            for b in figures[(i + 1)...] {
                let label = "\(a.suspect.rawValue) vs \(b.suspect.rawValue)"
                #expect(a.look.build != b.look.build && a.look.coat != b.look.coat && a.look.hair != b.look.hair, "\(label)")
                let radius = zip(a.silhouette(), b.silhouette()).map { abs($0 - $1) }.max() ?? 0
                #expect(radius >= 0.04 || abs(a.height - b.height) >= 0.08, "\(label) silhouette")
            }
        }
    }

    static func luminance(_ c: PaletteColor) -> Float {
        let v = Palette.rgb(c, theme: .glasshouse)
        func lin(_ x: Float) -> Float { x <= 0.04045 ? x / 12.92 : powf((x + 0.055) / 1.055, 2.4) }
        return dot(SIMD3(lin(v.x), lin(v.y), lin(v.z)), SIMD3(0.2126, 0.7152, 0.0722))
    }

    static func contrast(_ a: PaletteColor, _ b: PaletteColor) -> Float {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    @Test func theGlasshouseThemeKeepsItsRoles() {
        let row = Palette.row(for: .glasshouse)
        #expect(Set(row.keys) == Palette.themedSlots, "the theme sets every structural slot")
        #expect(Self.luminance(.slateDeep) < Self.luminance(.slate) && Self.luminance(.slate) < Self.luminance(.slateLight))
        #expect(Self.contrast(.slateDeep, .slate) > 1.15)
        #expect(Self.contrast(.slate, .slateLight) > 1.3)
        #expect(Self.contrast(.plywood, .slate) > 4)
        for slot in Palette.themedSlots { #expect(Self.luminance(slot) > 0.005, "\(slot) is not black") }
        for f in spec.figures {
            #expect(Self.contrast(f.look.coat, .slate) >= 3, "\(f.look.suspect.rawValue)'s coat against the walls")
        }
        let wall = Palette.rgb(.slate, theme: .glasshouse)
        #expect(wall.y > wall.x && wall.y > wall.z, "green walls")
        #expect(Palette.hex(.slate, theme: .glasshouse) != Palette.hex(.slate))
    }

    // MARK: Shots

    /// Every target of each wing (suspects, items, containers) and every guest spot is on screen in that wing's
    /// overview on the Duo's outer display, and at least 44 pt to the finger.
    @Test func everyWingsTargetsAreTappableOnTheSmallestDisplay() throws {
        let size = SIMD2<Float>(466, 678), aspect = size.x / size.y
        for wing in layout.wings {
            let shot = ShotPlanner.shot(for: .overview, layout: layout, aspect: aspect, covered: .init(), wing: wing)
            for item in BlueprintWalk.interactables(blueprint.root) {
                let room: RoomID?
                switch item.target {
                case .suspect(let s): room = layout.suspectRoom[s]
                case .evidence(let e): room = layout.evidenceRoom[e]
                case .container(let c): room = layout.containerRoom[c]
                default: continue
                }
                guard room.flatMap({ layout.roomWing[$0] }) == wing else { continue }
                let p = try #require(ShotPlanner.project(item.center, shot: shot, aspect: aspect))
                let v = ShotPlanner.viewPoint(ndc: p, viewSize: size)
                #expect(v.x > 0 && v.x < size.x && v.y > 0 && v.y < size.y, "\(item.target) on screen")
                let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
                let effective = max(min(projected.x, projected.y), 2 * StageCoordinator.snapRadius)
                #expect(effective >= 44, "\(item.target): \(projected)")
            }
            for (id, spot) in layout.guestSpot where layout.suspectRoom[id].flatMap({ layout.roomWing[$0] }) == wing {
                let p = try #require(ShotPlanner.project(spot, shot: shot, aspect: aspect))
                #expect(abs(p.x) < 1 && abs(p.y) < 1, "guest spot of \(id.rawValue) on screen")
            }
        }
    }

    /// QA-8 for this diorama: close-ups of everything in a room see it under that room's ceiling.
    @Test func closeUpsSeeTheirTargetUnderTheCeiling() throws {
        var focuses: [CameraFocus] = layout.evidence.keys.map { .evidence($0) } + layout.suspects.keys.map { .suspect($0) }
        focuses += layout.containers.keys.map { .container($0) } + [.reveal(.prizeFound)]
        focuses += layout.roomOrder.map { .room($0) }
        for focus in focuses {
            guard let room = ShotPlanner.room(of: focus, layout: layout), let box = layout.rooms[room] else { continue }
            for covered in [ShotPlanner.Covered(), .init(bottom: 0.45)] {
                for aspect: Float in [466.0 / 678.0, 440.0 / 956.0] {
                    let shot = ShotPlanner.shot(for: focus, layout: layout, aspect: aspect, covered: covered)
                    #expect(ShotPlanner.clearsCeiling(shot, room: box), "\(focus) \(covered.bottom)")
                }
            }
        }
    }

    // MARK: The case through the diorama

    @Test func theWalkthroughSolvesWithWhatTheDioramaShows() {
        let inScene = Set(layout.evidence.keys)
        #expect(CaseValidator().validate(caseFile, discoverable: inScene) == [])
        for move in walkthrough.moves where move.move == "take" {
            #expect(move.evidence.map { inScene.contains(EvidenceID(rawValue: $0)) } == true, "\(move.evidence ?? "?")")
        }
        let targets = BlueprintWalk.interactables(blueprint.root).map(\.target)
        for s in caseFile.suspects { #expect(targets.filter { $0 == .suspect(s.id) }.count == 1, "\(s.id.rawValue)") }
        for e in caseFile.evidence { #expect(targets.filter { $0 == .evidence(e.id) }.count == 1, "\(e.id.rawValue)") }
        for r in layout.roomOrder { #expect(targets.filter { $0 == .room(r) }.count == 1, "\(r.rawValue)") }
    }

    @Test func debugStatesCoverEveryWingRoomItemAndContainer() {
        let states = StageDebug.allStates(layout: layout)
        for wing in layout.wings { #expect(states.contains("wing-\(wing.rawValue)")) }
        for room in layout.roomOrder { #expect(states.contains("room-\(room.rawValue)")) }
        for c in layout.containers.keys { #expect(states.contains("open-\(c)")) }
        for state in states { #expect(StageDebug.snapshot(for: state, layout: layout) != nil, "\(state)") }
    }
}
