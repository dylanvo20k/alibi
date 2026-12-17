import Foundation
import simd
import Testing
@testable import Alibi

/// The Kestrel Violin's diorama (docs/specs/DIO-kestrel.md, PLAN-GAME 8.7): the spec against the case's content,
/// the theme, the envelope, and the built blueprint's placements, budgets, modules and tap targets.
@Suite struct KestrelViolinTests {
    typealias D = KestrelViolinDiorama
    typealias K = KestrelViolinProps
    typealias E = KestrelViolinEnvelope

    // MARK: Fixtures

    /// The walkthrough's staging block: where the content puts each item, the concealed ones and the prize.
    struct Walkthrough: Decodable {
        struct Staging: Decodable {
            struct Prize: Decodable { var name: String; var home: String; var hidden: String; var container: String }
            var evidenceRooms: [String: String]
            var concealed: [String: String]
            var prize: Prize
        }
        struct Move: Decodable { var move: String; var evidence: String? }
        var staging: Staging
        var moves: [Move]
    }

    static func caseFile() throws -> CaseFile { try CaseRepository().loadCase(id: D.caseID) }

    static func walkthrough() throws -> Walkthrough {
        let name = "\(D.caseID)-walkthrough"
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Walkthroughs")
            ?? Bundle.main.url(forResource: name, withExtension: "json"))
        return try JSONDecoder().decode(Walkthrough.self, from: Data(contentsOf: url))
    }

    static func spec() throws -> DioramaSpec { try #require(DioramaCatalog.kestrelViolin()) }

    static func blueprint() throws -> SceneBlueprint {
        try #require(DioramaCatalog.blueprint(for: caseFile()), "the Kestrel Violin builds")
    }

    static func room(_ spec: DioramaSpec, _ id: RoomID) -> RoomSpec? {
        spec.wings.flatMap(\.rooms).first { $0.id == id }
    }

    static func opening(_ spec: DioramaSpec, _ id: String) -> (room: RoomID, placement: PropPlacement, opening: OpeningSpec)? {
        for room in spec.wings.flatMap(\.rooms) {
            for prop in room.props { if let o = prop.opening, o.id == id { return (room.id, prop, o) } }
        }
        return nil
    }

    static var builds: Bool { DioramaBuilder.isAvailable }

    // MARK: The spec against the content

    @Test func theSpecIsStructurallySound() throws {
        let spec = try Self.spec()
        #expect(DioramaBuilder.problems(in: spec).isEmpty, "\(DioramaBuilder.problems(in: spec))")
        #expect(spec.caseID == D.caseID && spec.theme == .sleeper)
        #expect(spec.wings.count == 1)
        let wing = try #require(spec.wings.first)
        #expect(wing.rooms.count <= DioramaBuilder.maxRoomsPerWing)
        #expect(wing.width <= DioramaBuilder.wingEnvelope.x + 1e-4 && wing.height <= DioramaBuilder.wingEnvelope.y)
        #expect(wing.rooms.allSatisfy { $0.storey == D.carStorey }, "one car, one storey of rooms")
        #expect(spec.plinthTitle.count <= 24 && Lettering.canLetter(spec.plinthTitle))
        #expect(spec.briefingRoom == D.compartments)
    }

    @Test func roomsAreTheContentsRoomsInTheCarsOrder() throws {
        let spec = try Self.spec(), file = try Self.caseFile()
        let ids = spec.wings.flatMap(\.rooms).map(\.id)
        #expect(ids == D.rooms)
        #expect(Set(ids.map(\.rawValue)) == Set(file.meta.audio.rooms.keys))
        #expect(ids.map(\.rawValue) == ["luggageVan", "galley", "diningSaloon", "compartments", "conductorCabin"])
        // Every room the content's whereabouts and facts name is in the diorama.
        var named = Set<String>()
        for suspect in file.suspects {
            for memory in suspect.memories { named.formUnion((memory.coverPlaces + memory.truthPlaces).map(\.room)) }
        }
        for item in file.evidence { named.formUnion(item.whereabouts.map(\.room)) }
        named.formUnion(file.facts.compactMap(\.room))
        #expect(named.isSubset(of: Set(ids.map(\.rawValue))), "\(named.subtracting(ids.map(\.rawValue)))")
        let titles = spec.wings.flatMap(\.rooms).map(\.title)
        #expect(titles == ["Luggage Van", "Galley", "Dining Saloon", "Compartments", "Conductor's Cabin"])
        #expect(titles.allSatisfy(Lettering.canLetter))
    }

    @Test func everyItemIsPlacedOnceInItsStagingRoom() throws {
        let spec = try Self.spec(), file = try Self.caseFile(), staging = try Self.walkthrough().staging
        let placed = spec.evidence.map(\.id)
        #expect(placed.count == Set(placed).count, "no item placed twice")
        #expect(Set(placed) == Set(file.evidence.map(\.id)), "every item, and nothing the case does not have")
        for e in spec.evidence {
            #expect(e.room.rawValue == staging.evidenceRooms[e.id.rawValue], "\(e.id.rawValue) in \(e.room.rawValue)")
        }
    }

    @Test func concealedItemsSitInContainersInTheirRoom() throws {
        let spec = try Self.spec(), staging = try Self.walkthrough().staging
        let concealed = spec.evidence.filter { $0.concealedIn != nil }
        #expect(Set(concealed.map(\.id.rawValue)) == Set(staging.concealed.keys))
        for e in concealed {
            let container = try #require(Self.opening(spec, e.concealedIn!))
            #expect(container.room == e.room, "\(e.id.rawValue)'s container is in its room")
            #expect(container.opening.title == "the steward's locker")
            #expect(staging.concealed[e.id.rawValue]?.hasPrefix(container.opening.title) == true)
        }
    }

    @Test func thePrizeIsHomeInTheCompartmentsAndHiddenInTheBreadBin() throws {
        let spec = try Self.spec(), prize = try Self.walkthrough().staging.prize
        #expect(spec.prize.name == prize.name)
        #expect(spec.prize.homeRoom.rawValue == prize.home && spec.prize.hidingRoom.rawValue == prize.hidden)
        let bin = try #require(Self.opening(spec, spec.prize.hiddenIn))
        #expect(bin.room == spec.prize.hidingRoom)
        #expect(bin.opening.title == prize.container)
        #expect(!spec.evidence.contains { $0.concealedIn == spec.prize.hiddenIn }, "the bin hides only the violin")
        let bounds = try #require(spec.prize.parts.bounds)
        #expect(bounds.size.x > 0.5 && bounds.size.x < K.breadBinSize.x, "a violin's length, and it fits the bin")
        #expect(bounds.size.z < K.breadBinSize.z && bounds.size.y < K.breadBinSize.y)
    }

    @Test func everySuspectHasExactlyOneFigure() throws {
        let spec = try Self.spec(), file = try Self.caseFile()
        let figures = spec.figures.map(\.look.suspect)
        #expect(figures.count == Set(figures).count)
        #expect(Set(figures) == Set(file.suspects.map(\.id)))
        // Each stands where the content's night ends for them.
        let rooms = Dictionary(uniqueKeysWithValues: spec.figures.map { ($0.look.suspect.rawValue, $0.room.rawValue) })
        #expect(rooms == ["hale": "galley", "brandt": "conductorCabin", "fenn": "diningSaloon"])
    }

    @Test func figuresAreDistinct() throws {
        let figures = try Self.spec().figures.map { FigureSpec(look: $0.look) }
        for f in figures {
            #expect(FigureSpec.heightScaleRange.contains(f.look.heightScale), "\(f.suspect.rawValue)")
            #expect(f.look.coat != .coat2, "coat 2 sits beside brass")
        }
        for i in figures.indices {
            for j in figures.indices where i < j {
                let a = figures[i], b = figures[j]
                #expect(a.look.build != b.look.build && a.look.coat != b.look.coat && a.look.hair != b.look.hair)
                let radius = zip(a.silhouette(), b.silhouette()).map { abs($0 - $1) }.max() ?? 0
                #expect(radius >= 0.04 || abs(a.height - b.height) >= 0.08, "\(a.suspect.rawValue) vs \(b.suspect.rawValue)")
            }
        }
    }

    // MARK: Theme

    static func luminance(_ c: PaletteColor) -> Float {
        let v = Palette.rgb(c, theme: .sleeper)
        func lin(_ x: Float) -> Float { x <= 0.04045 ? x / 12.92 : powf((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(v.x) + 0.7152 * lin(v.y) + 0.0722 * lin(v.z)
    }

    static func contrast(_ a: PaletteColor, _ b: PaletteColor) -> Float {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func saturation(_ c: PaletteColor) -> Float {
        let v = Palette.rgb(c, theme: .sleeper)
        let mx = v.max(), mn = v.min()
        return mx > 0 ? (mx - mn) / mx : 0
    }

    @Test func theSleeperThemeKeepsItsRoles() throws {
        let row = Palette.row(for: .sleeper)
        #expect(Set(row.keys) == Palette.themedSlots, "every structural slot is the carriage's own")
        let floor = Self.luminance(.slateDeep), wall = Self.luminance(.slate), trim = Self.luminance(.slateLight)
        #expect(floor < wall && wall < trim)
        #expect(Self.contrast(.slateDeep, .slate) > 1.15)
        #expect(Self.contrast(.slate, .slateLight) > 1.3)
        #expect(Self.contrast(.plywood, .slate) > 4, "cut edges read against the panelling")
        #expect(Self.luminance(.night) < floor, "the night is darker than anything in the car")
        #expect(Self.saturation(.slateLight) < Self.saturation(.brass) * 0.5, "cream trim never reads as brass")
        for figure in try Self.spec().figures {
            #expect(Self.contrast(figure.look.coat, .slate) >= 3, "\(figure.look.suspect.rawValue) against the walls")
            #expect(Self.contrast(figure.look.coat, .slateDeep) >= 3, "\(figure.look.suspect.rawValue) against the floor")
        }
        for slot in Palette.themedSlots { #expect(Self.luminance(slot) > 0.005, "\(slot) is not pure black") }
    }

    // MARK: Anchors (SF5 room modules)

    @Test func everyRoomIsAModule() throws {
        let spec = try Self.spec()
        for room in spec.wings.flatMap(\.rooms) {
            let label = room.id.rawValue
            #expect(room.lamp != nil, "\(label) has its lamp")
            #expect(room.anchors["figure"] != nil, "\(label) has a figure anchor")
            #expect(room.anchors["evidence0"] != nil, "\(label) has an evidence anchor")
            let half = spec.wings[0].interior(column: room.column).width / 2
            for (name, p) in room.anchors {
                #expect(abs(p.x) < half && p.z > RoomBuilder.backFace && p.z < RoomBuilder.front && p.y >= 0
                        && p.y < RoomBuilder.height, "\(label).\(name) inside the room")
            }
        }
        #expect(Self.room(spec, D.compartments)?.anchors["prize"] == spec.prize.home)
        let hide = try #require(Self.room(spec, D.galley)?.anchors["hide"])
        #expect(hide == Self.opening(spec, D.breadBin)?.placement.at)
    }

    // MARK: Envelope

    static func car() -> E.Car { D.car }

    @Test func theCarSitsOnItsGrid() {
        let car = Self.car()
        #expect(abs(car.x0 - -5.9) < 1e-4 && abs(car.x1 - 5.95) < 1e-4)
        #expect(car.floor == 1 && car.ground == -RoomBuilder.slabThickness)
        #expect(car.wallTop + E.lidLift + 0.8 < DioramaBuilder.wingEnvelope.y, "the lid stays inside the wing's height")
        // The wheels stand on the rails and clear the floor slab.
        #expect(E.railTop + 2 * E.wheelRadius < car.slabBottom - 0.15)
    }

    @Test func theEnvelopeUsesNoBrassAndNamesItsNodes() throws {
        let envelope = try Self.spec().envelope
        var all: [NodeSpec] = []
        for node in envelope.nodes + E.facade(Self.car()) + envelope.proxies.values.flatMap({ $0 }) {
            MeshMath.walk(node) { n, _ in all.append(n) }
        }
        for node in all {
            #expect(node.material?.color != .brass, "\(node.name): brass is for things to tap")
            #expect(node.name.hasPrefix("building"), "\(node.name)")
        }
    }

    @Test func flakesNeverHangInFrontOfTheOpenSide() {
        let car = Self.car()
        let flakes = E.flakes(car)
        #expect(flakes.triangleCount > 0 && flakes.triangleCount < 1_000)
        for p in flakes.positions {
            let overLid = p.y > car.wallTop + 0.3
            let behind = p.z < car.back
            let beyondEnds = p.x < car.x0 - 0.2 || p.x > car.x1 + 0.2
            #expect(overLid || behind || beyondEnds, "flake vertex at \(p)")
        }
    }

    @Test func facadePanelsHingeAtTheCarsEndsAndStayLight() throws {
        let car = Self.car(), spec = try Self.spec()
        let panels = E.facade(car)
        #expect(panels.count == 2)
        #expect(panels.map(\.role) == [.facade(left: true), .facade(left: false)])
        #expect(abs(panels[0].position.x - car.x0) < 1e-4 && abs(panels[1].position.x - car.x1) < 1e-4)
        var triangles = 0
        var box: SceneLayout.Box?
        for panel in panels {
            triangles += Self.triangles(panel)
            box = MeshMath.union(box, MeshMath.worldBounds(of: panel))
        }
        #expect(triangles <= 300, "\(triangles) triangles")
        let b = box!
        #expect(abs((b.center.x - b.size.x / 2) - car.x0) < 0.01 && abs((b.center.x + b.size.x / 2) - car.x1) < 0.01)
        #expect(b.center.z > car.front, "in front of the open side")
        // Not handed to the builder until a plugin opens them (see the spec).
        #expect(E.includesFacade || spec.envelope.facade.isEmpty)
    }

    @Test func theProxyIsThreeMeshesUnderBudget() throws {
        let proxy = try #require(try Self.spec().envelope.proxies[D.wingID])
        var meshes = 0, triangles = 0
        for node in proxy { MeshMath.walk(node) { n, _ in if let s = n.shape { meshes += 1; triangles += MeshMath.estimatedTriangles(s) } } }
        #expect(meshes <= 3 && triangles <= 1_500, "\(meshes) meshes, \(triangles) triangles")
    }

    static func triangles(_ node: NodeSpec) -> Int {
        var n = 0
        MeshMath.walk(node) { node, _ in if let s = node.shape { n += MeshMath.estimatedTriangles(s) } }
        return n
    }

    // MARK: The blueprint

    @Test(.enabled(if: builds)) func itBuildsAndTheGameCanStageIt() throws {
        let b = try Self.blueprint()
        #expect(b.caseID == D.caseID && b.theme == .sleeper)
        #expect(DioramaCatalog.hasDiorama(D.caseID))
        let l = b.layout
        #expect(l.roomOrder == D.rooms && l.wings == [D.wingID])
        #expect(l.roomTitles[D.conductorCabin] == "Conductor's Cabin")
        #expect(Set(l.suspects.keys) == Set(["hale", "brandt", "fenn"].map(SuspectID.init(rawValue:))))
        #expect(l.prizeRoom == D.compartments && l.hidingRoom == D.galley && l.hidingContainer == D.breadBin)
        #expect(l.briefingRoom == D.compartments)
    }

    @Test(.enabled(if: builds)) func budgetsHold() throws {
        let b = try Self.blueprint()
        let s = b.stats
        #expect(s.nodes <= 700 && s.triangles <= 120_000 && s.materials <= 20 && s.lights <= 18, "\(s)")
        let v = b.stats(activeWing: D.wingID)
        #expect(v.nodes <= 350 && v.drawnMeshes <= 150 && v.triangles <= 60_000, "\(v)")
        #expect(v.materials <= 20 && v.lights <= 10 && v.shadowLights <= 2, "\(v)")
        let spec = try Self.spec(), file = try Self.caseFile()
        var best = Double.infinity
        for _ in 0..<3 {
            let start = Date()
            _ = DioramaBuilder.blueprint(for: spec, caseFile: file)
            best = min(best, Date().timeIntervalSince(start))
        }
        #expect(best < 0.3, "build took \(best) s")
    }

    @Test(.enabled(if: builds)) func noSystemShapes() throws {
        MeshMath.walk(try Self.blueprint().root) { node, _ in
            switch node.shape {
            case .text?: Issue.record("system text \(node.name)")
            case .sphere?: Issue.record("system sphere \(node.name)")
            case .box(_, let r)? where r > 0: Issue.record("rounded box \(node.name)")
            default: break
            }
        }
    }

    // MARK: Geometry helpers

    /// Each room's static meshes in room space (its merged furniture, shell and plate), and the room's origin.
    static func statics(_ b: SceneBlueprint) -> [RoomID: (origin: SIMD3<Float>, meshes: [Mesh])] {
        var out: [RoomID: (origin: SIMD3<Float>, meshes: [Mesh])] = [:]
        MeshMath.walk(b.root) { node, world in
            guard case .roomShell(let id)? = node.role else { return }
            let meshes = node.children.filter { $0.role == nil && $0.light == nil && $0.children.isEmpty }
                .compactMap { $0.shape.flatMap(MeshMath.mesh(for:)) }
            out[id] = (SIMD3(world.columns.3.x, world.columns.3.y, world.columns.3.z), meshes)
        }
        return out
    }

    /// Distance along `direction` from `origin` to the nearest static surface, if any.
    static func hit(_ meshes: [Mesh], from origin: SIMD3<Float>, along direction: SIMD3<Float>) -> Float? {
        meshes.compactMap { MeshMath.raycast(origin: origin, direction: direction, mesh: $0) }.min()
    }

    /// Bare floor in a disc around `point` (room space): five rays from head height all land on the floor.
    static func isClearFloor(_ meshes: [Mesh], at point: SIMD3<Float>, radius: Float = 0.22) -> Bool {
        let probes: [SIMD3<Float>] = [.zero, [radius, 0, 0], [-radius, 0, 0], [0, 0, radius], [0, 0, -radius]]
        return probes.allSatisfy { o in
            guard let d = hit(meshes, from: [point.x + o.x, 1.9, point.z + o.z], along: [0, -1, 0]) else { return false }
            return abs(d - 1.9) < 0.02
        }
    }

    /// Something to stand on just under `point` (room space).
    static func restsOnSurface(_ meshes: [Mesh], at point: SIMD3<Float>) -> Bool {
        guard let d = hit(meshes, from: point + [0, 0.05, 0], along: [0, -1, 0]) else { return false }
        return abs(d - 0.05) < 0.02
    }

    static func intersects(_ a: SceneLayout.Box, _ b: SceneLayout.Box) -> Bool {
        all(simd_abs(a.center - b.center) .< (a.size + b.size) / 2)
    }

    static func contains(_ outer: SceneLayout.Box, _ p: SIMD3<Float>, slack: Float = 0.01) -> Bool {
        all(simd_abs(p - outer.center) .<= outer.size / 2 + slack)
    }

    // MARK: Placements in the blueprint

    @Test(.enabled(if: builds)) func evidenceRestsInItsRoomWithoutOverlapping() throws {
        let b = try Self.blueprint(), spec = try Self.spec(), l = b.layout
        let rooms = Self.statics(b)
        for e in spec.evidence {
            let box = try #require(l.evidence[e.id], "\(e.id.rawValue) is in the layout")
            #expect(l.evidenceRoom[e.id] == e.room)
            #expect(Self.contains(l.rooms[e.room]!, box.center), "\(e.id.rawValue) inside \(e.room.rawValue)")
            let statics = try #require(rooms[e.room]).meshes
            if e.id.rawValue == "key-hook" {
                // Mounted on the galley's back wall beside the locker, facing into the room.
                let d = Self.hit(statics, from: e.at + [0, 0, 0.05], along: [0, 0, -1])
                #expect(d.map { abs($0 - 0.05) < 0.02 } == true, "the hook is on the wall: \(String(describing: d))")
            } else {
                #expect(Self.restsOnSurface(statics, at: e.at), "\(e.id.rawValue) rests on something")
            }
        }
        let boxes = l.evidence.sorted { $0.key.rawValue < $1.key.rawValue }
        for i in boxes.indices {
            for j in boxes.indices where i < j {
                #expect(!Self.intersects(boxes[i].value, boxes[j].value), "\(boxes[i].key.rawValue) / \(boxes[j].key.rawValue)")
            }
            for (who, figure) in l.suspects {
                #expect(!Self.intersects(boxes[i].value, figure), "\(boxes[i].key.rawValue) / \(who.rawValue)")
            }
        }
    }

    @Test(.enabled(if: builds)) func theTelegramWaitsInTheLockerAndTheViolinInTheBin() throws {
        let b = try Self.blueprint(), l = b.layout
        let telegram = EvidenceID(rawValue: "telegram")
        #expect(l.evidenceContainer == [telegram: D.stewardsLocker])
        #expect(l.containerRoom[D.stewardsLocker] == D.galley && l.containerRoom[D.breadBin] == D.galley)
        #expect(Self.contains(l.containers[D.stewardsLocker]!, l.evidence[telegram]!.center))
        var lockerTaps = 0, binTaps = 0, opens = Set<String>()
        var prize: SIMD3<Float>?
        MeshMath.walk(b.root) { node, world in
            if case .interactable(.container(let id), _)? = node.role {
                if id == D.stewardsLocker { lockerTaps += 1 }
                if id == D.breadBin { binTaps += 1 }
            }
            if case .opening(let id)? = node.role { opens.insert(id) }
            if node.role == .prize { prize = SIMD3(world.columns.3.x, world.columns.3.y, world.columns.3.z) }
        }
        #expect(lockerTaps == 1, "the locker can be tapped open: it hides the telegram")
        #expect(binTaps == 0, "the bin opens only in the reveal")
        #expect(opens == [D.stewardsLocker, D.breadBin])
        #expect(Self.contains(l.hidingPlace, try #require(prize)), "the violin starts in the bread bin")
        // Home: in the compartments, lying in the violin case on the berth.
        let home = l.prizeHome
        #expect(Self.contains(l.rooms[D.compartments]!, home.center))
        #expect(Self.intersects(home, l.evidence[EvidenceID(rawValue: "violin-case")]!))
    }

    @Test(.enabled(if: builds)) func figuresAndGuestsStandOnClearFloor() throws {
        let b = try Self.blueprint(), spec = try Self.spec(), l = b.layout
        let rooms = Self.statics(b)
        for f in spec.figures {
            let statics = try #require(rooms[f.room]).meshes
            #expect(Self.isClearFloor(statics, at: f.feet), "\(f.look.suspect.rawValue) stands clear")
        }
        #expect(Set(l.guestSpot.keys) == Set(l.suspects.keys))
        for (id, spot) in l.guestSpot {
            let roomID = try #require(l.suspectRoom[id])
            let room = try #require(rooms[roomID])
            let local = spot - room.origin
            #expect(abs(local.y) < 1e-3, "\(id.rawValue)'s guest stands on the floor")
            #expect(Self.isClearFloor(room.meshes, at: local), "\(id.rawValue)'s guest spot is clear")
            let box = l.rooms[roomID]!
            #expect(abs(spot.x - box.center.x) <= box.size.x / 2 - DioramaBuilder.guestWallMargin + 1e-3)
            for (other, figure) in l.suspects where other != id {
                #expect(simd_distance(SIMD2(spot.x, spot.z), SIMD2(figure.center.x, figure.center.z)) >= 0.7)
            }
        }
    }

    /// SF5: every room as a module: a figure fits at its figure anchor, items rest at its evidence anchors, the
    /// hiding anchor is a surface.
    @Test(.enabled(if: builds)) func everyAnchorHoldsWhatItNames() throws {
        let b = try Self.blueprint(), spec = try Self.spec()
        let rooms = Self.statics(b)
        for room in spec.wings.flatMap(\.rooms) {
            let statics = try #require(rooms[room.id]).meshes
            for (name, p) in room.anchors.sorted(by: { $0.key < $1.key }) {
                let label = "\(room.id.rawValue).\(name)"
                switch name {
                case "figure": #expect(Self.isClearFloor(statics, at: p), "\(label)")
                case "prize": #expect(Self.contains(b.layout.prizeHome, p + rooms[room.id]!.origin), "\(label)")
                case "hide":
                    let world = p + rooms[room.id]!.origin
                    let inContainer = b.layout.containers.values.contains { Self.contains($0, world) }
                    #expect(inContainer || Self.restsOnSurface(statics, at: p), "\(label)")
                default: #expect(Self.restsOnSurface(statics, at: p), "\(label)")
                }
            }
        }
    }

    // MARK: Shots

    static let displays: [(String, SIMD2<Float>)] = [("Duo outer", [466, 678]), ("16 Pro Max", [440, 956])]

    @Test(.enabled(if: builds)) func everyTargetIsTappableInTheOverview() throws {
        let b = try Self.blueprint(), l = b.layout
        for (name, size) in Self.displays {
            let aspect = size.x / size.y
            let shot = ShotPlanner.shot(for: .overview, layout: l, aspect: aspect, covered: .init(), wing: D.wingID)
            var seen = 0
            for item in BlueprintWalk.interactables(b.root) {
                switch item.target {
                case .suspect, .evidence, .container: break
                default: continue
                }
                if case .evidence(let e) = item.target, l.evidenceContainer[e] != nil { continue }
                seen += 1
                let p = try #require(ShotPlanner.project(item.center, shot: shot, aspect: aspect))
                let v = ShotPlanner.viewPoint(ndc: p, viewSize: size)
                #expect(v.x > 0 && v.x < size.x && v.y > 0 && v.y < size.y, "\(name) \(item.target) on screen")
                let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
                #expect(max(min(projected.x, projected.y), 2 * StageCoordinator.snapRadius) >= 44, "\(name) \(item.target)")
            }
            #expect(seen == 3 + 6 + 1, "three people, six items in view, the locker")
            for (id, spot) in l.guestSpot {
                let p = try #require(ShotPlanner.project(spot, shot: shot, aspect: aspect))
                #expect(abs(p.x) < 1 && abs(p.y) < 1, "\(name) guest spot of \(id.rawValue)")
            }
        }
    }

    @Test(.enabled(if: builds)) func closeUpsLookUnderTheCeiling() throws {
        let l = try Self.blueprint().layout
        var focuses: [CameraFocus] = l.evidence.keys.map { .evidence($0) } + l.suspects.keys.map { .suspect($0) }
        focuses += l.containers.keys.map { .container($0) } + l.roomOrder.map { .room($0) } + [.reveal(.prizeFound)]
        for focus in focuses {
            guard let room = ShotPlanner.room(of: focus, layout: l), let box = l.rooms[room] else { continue }
            for covered in [ShotPlanner.Covered(), ShotPlanner.Covered(bottom: 0.45)] {
                for (_, size) in Self.displays {
                    let shot = ShotPlanner.shot(for: focus, layout: l, aspect: size.x / size.y, covered: covered)
                    #expect(ShotPlanner.clearsCeiling(shot, room: box), "\(focus)")
                }
            }
        }
    }

    // MARK: The case still plays

    @Test(.enabled(if: builds)) func theWalkthroughFindsEverythingItNeedsInTheDiorama() throws {
        let file = try Self.caseFile(), l = try Self.blueprint().layout
        let discoverable = Set(l.evidence.keys)
        #expect(discoverable == Set(file.evidence.map(\.id)))
        let validator = CaseValidator()
        #expect(validator.validate(file, discoverable: discoverable) == validator.validate(file, discoverable: Set(file.evidence.map(\.id))))
        for move in try Self.walkthrough().moves where move.move == "take" {
            let id = EvidenceID(rawValue: try #require(move.evidence))
            #expect(discoverable.contains(id), "\(id.rawValue) can be found")
        }
    }
}
