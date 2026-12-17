import Foundation
import simd
import Testing
@testable import Alibi

/// The Wren Chart's diorama (docs/specs/DIO-wren.md section 8): the spec against the content, the built
/// blueprint's physical sanity, budgets, figures, theme, shots, room modules and the walkthrough.
@Suite struct WrenChartTests {
    typealias D = WrenChartDiorama
    typealias Covered = ShotPlanner.Covered

    static let caseID = "wren-chart"
    /// The iPhone Duo's outer display, the smallest the game runs on.
    static let duoOuter = SIMD2<Float>(466, 678)

    let file: CaseFile
    let spec: DioramaSpec
    let blueprint: SceneBlueprint

    init() throws {
        file = try CaseRepository().loadCase(id: Self.caseID)
        spec = try #require(DioramaCatalog.wrenChart())
        blueprint = try #require(DioramaBuilder.blueprint(for: spec, caseFile: file))
    }

    // MARK: Helpers

    struct Visit {
        var node: NodeSpec
        var world: simd_float4x4
        var ancestors: [NodeSpec]
    }

    static func visits(_ b: SceneBlueprint) -> [Visit] {
        var out: [Visit] = []
        func go(_ n: NodeSpec, _ parent: simd_float4x4, _ path: [NodeSpec]) {
            let w = parent * MeshMath.transform(of: n)
            out.append(Visit(node: n, world: w, ancestors: path))
            for c in n.children { go(c, w, path + [n]) }
        }
        go(b.root, matrix_identity_float4x4, [])
        return out
    }

    static func point(_ m: simd_float4x4, _ p: SIMD3<Float> = .zero) -> SIMD3<Float> {
        let v = m * SIMD4(p, 1)
        return SIMD3(v.x, v.y, v.z)
    }

    static func contains(_ outer: SceneLayout.Box, _ p: SIMD3<Float>, slack: Float = 0.01) -> Bool {
        all(simd_abs(p - outer.center) .<= outer.size / 2 + slack)
    }

    static func contains(_ outer: SceneLayout.Box, _ inner: SceneLayout.Box, slack: Float = 0.01) -> Bool {
        let lo = outer.center - outer.size / 2 - slack, hi = outer.center + outer.size / 2 + slack
        return all(inner.center - inner.size / 2 .>= lo) && all(inner.center + inner.size / 2 .<= hi)
    }

    static func overlaps(_ a: SceneLayout.Box, _ b: SceneLayout.Box) -> Bool {
        let d = simd_abs(a.center - b.center), s = (a.size + b.size) / 2
        return d.x < s.x - 1e-4 && d.y < s.y - 1e-4 && d.z < s.z - 1e-4
    }

    /// True when a node or one of its ancestors moves, lights, or is a tap target: not furniture to stand on.
    static func isLoose(_ v: Visit) -> Bool {
        (v.ancestors + [v.node]).contains { n in
            switch n.role {
            case .interactable?, .prize?, .hidingLid?, .opening?, .figure?, .wingProxy?, .facade?: return true
            default: return n.light != nil
            }
        }
    }

    /// World meshes of everything that holds things up: statics, plus every opening in its open pose.
    static func supports(_ b: SceneBlueprint) -> [Mesh] {
        let all = visits(b)
        var meshes = all.compactMap { v -> Mesh? in
            guard !isLoose(v), let shape = v.node.shape, let mesh = MeshMath.mesh(for: shape) else { return nil }
            return mesh.transformed(by: v.world)
        }
        meshes += openMeshes(b, all: all).values.flatMap { $0 }
        return meshes
    }

    /// Each opening's moving meshes, moved to its open pose.
    static func openMeshes(_ b: SceneBlueprint, all: [Visit]) -> [String: [Mesh]] {
        var out: [String: [Mesh]] = [:]
        for v in all {
            guard case .opening(let id)? = v.node.role,
                  let pose = all.first(where: { $0.node.name == DioramaBuilder.openPoseName(id) }) else { continue }
            let openWorld = pose.world
            var meshes: [Mesh] = []
            MeshMath.walk(v.node) { n, local in
                // `local` includes the opening node's own transform; replace it with the open pose.
                guard let shape = n.shape, let mesh = MeshMath.mesh(for: shape) else { return }
                let rest = MeshMath.transform(of: v.node)
                meshes.append(mesh.transformed(by: openWorld * rest.inverse * local))
            }
            out[id] = meshes
        }
        return out
    }

    static func drop(below box: SceneLayout.Box, onto meshes: [Mesh]) -> Float? {
        let origin = SIMD3<Float>(box.center.x, box.center.y - box.size.y / 2 + 0.005, box.center.z)
        return meshes.compactMap { MeshMath.raycast(origin: origin, direction: [0, -1, 0], mesh: $0) }.min()
    }

    static func interactables(_ b: SceneBlueprint) -> [(target: SceneTarget, box: SceneLayout.Box)] {
        visits(b).compactMap { v in
            guard case let .interactable(target, collision)? = v.node.role else { return nil }
            let size: SIMD3<Float>
            switch collision {
            case let .box(s, _): size = s
            case let .cylinder(h, r): size = [2 * r, max(h, 2 * r), 2 * r]
            default: size = MeshMath.localBounds(of: collision)?.size ?? .zero
            }
            let corners = MeshMath.corners(of: SceneLayout.Box(center: .zero, size: size)).map { point(v.world, $0) }
            return (target, MeshMath.box(around: corners)!)
        }
    }

    struct Staging: Decodable {
        struct Prize: Decodable { var home: String; var hidden: String; var containerID: String? }
        var evidenceRooms: [String: String]
        var concealed: [String: String]
        var containers: [String: String]?
        var prize: Prize
    }

    static func staging() throws -> Staging {
        struct Walk: Decodable { var staging: Staging }
        let name = "\(caseID)-walkthrough"
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Walkthroughs")
            ?? Bundle.main.url(forResource: name, withExtension: "json"))
        return try JSONDecoder().decode(Walk.self, from: Data(contentsOf: url)).staging
    }

    /// The containers this diorama hides each item in (ENG's IDs).
    static let containers = ["deposit-receipt": D.catalogueDeskDrawer, "dispatch-label": D.labelDrawer,
                             "order-book": D.workshopBenchDrawer, "watermark": D.frameBacking]

    // MARK: The spec against the content

    @Test func specBuildsAndTheCaseIsPlayable() throws {
        #expect(DioramaBuilder.problems(in: spec).isEmpty, "\(DioramaBuilder.problems(in: spec))")
        #expect(DioramaCatalog.hasDiorama(Self.caseID))
        #expect(blueprint.caseID == Self.caseID && blueprint.theme == .auction)
        #expect(spec.plinthTitle.count <= 24 && Lettering.canLetter(spec.plinthTitle))
        for wing in spec.wings { for room in wing.rooms { #expect(Lettering.canLetter(room.title), "\(room.title)") } }
        #expect(spec.briefingRoom == D.gallery)
    }

    @Test func roomsAreTheContentsRoomsInTwoWings() {
        let content = Set(file.meta.audio.rooms.keys)
        let built = Set(spec.wings.flatMap { $0.rooms.map(\.id.rawValue) })
        #expect(built == content)
        let l = blueprint.layout
        #expect(l.wings == [D.sale, D.service])
        #expect(l.wingTitles == [D.sale: "Sale Wing", D.service: "Service Wing"])
        let saleRooms: Set<String> = ["saleroom", "entranceHall", "library", "gallery", "auctioneersOffice"]
        for room in l.roomOrder {
            #expect(l.roomWing[room] == (saleRooms.contains(room.rawValue) ? D.sale : D.service), "\(room.rawValue)")
        }
        #expect(l.roomTitles[D.auctioneersOffice] == "Auctioneer's Office")
        #expect(l.roomTitles[D.portersLodge] == "Porter's Lodge")
        #expect(l.orderedRooms.count == 10 && Set(l.rooms.keys).count == 10)
    }

    @Test func evidenceIsPlacedOnceInItsStagingRoom() throws {
        let staging = try Self.staging()
        for item in file.evidence {
            let placed = spec.evidence.filter { $0.id == item.id }
            #expect(placed.count == 1, "\(item.id.rawValue) placed \(placed.count) times")
            #expect(placed.first?.room.rawValue == staging.evidenceRooms[item.id.rawValue], "\(item.id.rawValue)")
        }
        #expect(Set(spec.evidence.map(\.id)) == Set(file.evidence.map(\.id)))
        let l = blueprint.layout
        for (id, room) in staging.evidenceRooms { #expect(l.evidenceRoom[EvidenceID(rawValue: id)]?.rawValue == room, "\(id)") }
    }

    @Test func concealedItemsAndThePrizeAreInTheirContainers() throws {
        let staging = try Self.staging()
        let concealed = Dictionary(uniqueKeysWithValues: spec.evidence.compactMap { e in e.concealedIn.map { (e.id.rawValue, $0) } })
        #expect(Set(concealed.keys) == Set(staging.concealed.keys))
        #expect(concealed == Self.containers)
        if let ids = staging.containers { #expect(ids == concealed, "the walkthrough's container IDs") }
        #expect(spec.prize.homeRoom.rawValue == staging.prize.home && spec.prize.hidingRoom.rawValue == staging.prize.hidden)
        #expect(spec.prize.hiddenIn == (staging.prize.containerID ?? D.mapTube))
        let l = blueprint.layout
        #expect(l.evidenceContainer == Dictionary(uniqueKeysWithValues: concealed.map { (EvidenceID(rawValue: $0.key), $0.value) }))
        #expect(l.hidingContainer == D.mapTube && l.containerRoom[D.mapTube] == D.packingRoom)
        #expect(l.prizeRoom == D.gallery && l.hidingRoom == D.packingRoom)
        #expect(Set(l.containers.keys) == Set(Self.containers.values).union([D.mapTube]))
    }

    @Test func everySuspectHasOneFigureInItsRoom() {
        for s in file.suspects { #expect(spec.figures.filter { $0.look.suspect == s.id }.count == 1, "\(s.id.rawValue)") }
        #expect(spec.figures.count == file.suspects.count)
        let rooms = Dictionary(uniqueKeysWithValues: spec.figures.map { ($0.look.suspect.rawValue, $0.room) })
        #expect(rooms == ["sorel": D.library, "finch": D.portersLodge, "vane": D.saleroom, "pike": D.conservationWorkshop,
                          "harrow": D.auctioneersOffice])
        #expect(blueprint.layout.suspectRoom.count == 5)
    }

    // MARK: The blueprint

    @Test func everythingSitsInsideItsRoom() {
        let l = blueprint.layout
        for (id, box) in l.suspects {
            let room = l.rooms[l.suspectRoom[id]!]!
            #expect(Self.contains(room, box), "\(id.rawValue)")
            #expect(abs((box.center.y - box.size.y / 2) - (room.center.y - room.size.y / 2)) < 0.01, "\(id.rawValue) on its floor")
        }
        for (id, box) in l.evidence { #expect(Self.contains(l.rooms[l.evidenceRoom[id]!]!, box), "\(id.rawValue)") }
        for (id, box) in l.containers { #expect(Self.contains(l.rooms[l.containerRoom[id]!]!, box.center), "\(id)") }
        #expect(Self.contains(l.rooms[D.gallery]!, l.prizeHome))
        let rooms = Array(l.rooms.values)
        for i in rooms.indices { for j in rooms.indices where i < j { #expect(!Self.overlaps(rooms[i], rooms[j])) } }
    }

    @Test func nothingFloatsOrSinks() {
        let supports = Self.supports(blueprint)
        for (id, box) in blueprint.layout.evidence {
            let d = Self.drop(below: box, onto: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
        for (id, box) in blueprint.layout.suspects {
            let d = Self.drop(below: box, onto: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
    }

    /// Concealed items appear where the open container holds them: inside its open drawer or under its lifted lid.
    @Test func concealedItemsLieInTheirOpenContainers() {
        let all = Self.visits(blueprint)
        let open = Self.openMeshes(blueprint, all: all)
        for (item, container) in blueprint.layout.evidenceContainer {
            let box = blueprint.layout.evidence[item]!
            let moving = open[container].flatMap { MeshMath.box(around: $0.flatMap(\.positions)) }
            let rest = blueprint.layout.containers[container]!
            let inside = Self.contains(rest, box.center) || moving.map { Self.contains($0, box.center, slack: 0.02) } == true
            #expect(inside, "\(item.rawValue) in \(container)")
            #expect(all.filter { $0.node.role == .opening(container) }.count == 1, "\(container) opening")
            #expect(all.contains { $0.node.name == DioramaBuilder.openPoseName(container) }, "\(container) open pose")
            #expect(all.contains { if case .interactable(.container(container), _)? = $0.node.role { true } else { false } },
                    "\(container) can be tapped")
        }
        #expect(!all.contains { if case .interactable(.container(D.mapTube), _)? = $0.node.role { true } else { false } },
                "the map tube opens only in the reveal")
    }

    @Test func thePrizeStartsInTheMapTubeAndGoesBackToTheFrame() throws {
        let all = Self.visits(blueprint)
        let prize = try #require(all.first { $0.node.role == .prize })
        let l = blueprint.layout
        #expect(Self.contains(l.hidingPlace, Self.point(prize.world)))
        #expect(l.containers[l.hidingContainer] == l.hidingPlace)
        // The original goes back in front of the facsimile on the easel.
        #expect(Self.contains(l.evidence[EvidenceID(rawValue: "frame")]!, l.prizeHome.center, slack: 0.12),
                "the chart goes back to its frame")
        #expect(all.filter { $0.node.role == .opening(D.mapTube) }.count == 1)
    }

    /// The hero spot over Lot 12 casts shadows: nothing that casts one may stand between it and the frame.
    @Test func theHeroSpotReachesTheFrame() throws {
        let all = Self.visits(blueprint)
        let hero = try #require(all.first { $0.node.light?.role == .hero })
        let from = Self.point(hero.world), to = blueprint.layout.prizeHome.center
        let dir = simd_normalize(to - from), length = simd_distance(from, to)
        for v in all where v.node.castsShadow && !Self.isLoose(v) {
            guard let shape = v.node.shape, let mesh = MeshMath.mesh(for: shape) else { continue }
            if let hit = MeshMath.raycast(origin: from, direction: dir, mesh: mesh.transformed(by: v.world)) {
                #expect(hit > length - 0.25, "\(v.node.name) blocks the hero spot at \(hit) of \(length)")
            }
        }
    }

    @Test func tapTargetsDoNotOverlap() {
        let concealed = blueprint.layout.evidenceContainer
        let items = Self.interactables(blueprint).filter {
            switch $0.target {
            case .room, .wing: false
            default: true
            }
        }
        // An item may share a tap volume with its own container, and the desk diary lies on the catalogue desk
        // whose drawer is a container: picking ranks evidence first, so the diary still wins its own taps.
        let onTop: [EvidenceID: String] = [EvidenceID(rawValue: "desk-diary"): D.catalogueDeskDrawer]
        func pair(_ a: SceneTarget, _ b: SceneTarget) -> Bool {
            if case .evidence(let e) = a, case .container(let c) = b { return concealed[e] == c || onTop[e] == c }
            if case .evidence(let e) = b, case .container(let c) = a { return concealed[e] == c || onTop[e] == c }
            return false
        }
        for i in items.indices { for j in items.indices where i < j && !pair(items[i].target, items[j].target) {
            #expect(!Self.overlaps(items[i].box, items[j].box), "\(items[i].target) overlaps \(items[j].target)")
        } }
        for (id, box) in blueprint.layout.evidence {
            #expect(Self.contains(items.first { $0.target == .evidence(id) }!.box, box), "\(id.rawValue) tap box covers it")
        }
    }

    @Test func brassMeansTapMe() {
        let all = Self.visits(blueprint)
        for v in all where v.node.material?.color == .brass {
            let allowed = (v.ancestors + [v.node]).contains { n in
                switch n.role {
                case .evidenceProp?, .prize?: return true
                default: return n.name.hasPrefix("plinth.")
                }
            }
            #expect(allowed, "\(v.node.name) is brass but not evidence, the prize or the title")
        }
        for e in file.evidence {
            let prop = all.first { $0.node.role == .evidenceProp(e.id) }!
            var materials = Set<MaterialSpec>()
            var draws = 0
            MeshMath.walk(prop.node) { n, _ in if let m = n.material, n.shape != nil { materials.insert(m); draws += 1 } }
            #expect(materials.contains(Palette.brass) && materials.count >= 2, "\(e.id.rawValue)")
            #expect(draws <= 3, "\(e.id.rawValue): \(draws) draws")
        }
    }

    @Test func everyMaterialComesFromThePalette() {
        let table = Set(Palette.materials)
        for v in Self.visits(blueprint) where v.node.shape != nil {
            #expect(v.node.material.map(table.contains) == true, "\(v.node.name)")
        }
    }

    // MARK: Budgets (PLAN-GAME 4.5)

    @Test func staysWithinTheBudgets() {
        let s = blueprint.stats
        #expect(s.nodes <= 700 && s.triangles <= 120_000 && s.materials <= 20 && s.lights <= 18, "\(s)")
        for wing in blueprint.layout.wings {
            let w = blueprint.stats(activeWing: wing)
            let label = wing.rawValue
            #expect(w.nodes <= 350, "\(label): nodes \(w.nodes)")
            #expect(w.drawnMeshes <= 150, "\(label): draws \(w.drawnMeshes)")
            #expect(w.triangles <= 60_000, "\(label): triangles \(w.triangles)")
            #expect(w.materials <= 20, "\(label): materials \(w.materials)")
            #expect(w.lights <= 10 && w.shadowLights <= 2, "\(label): lights \(w.lights)")
        }
        for wing in spec.wings {
            #expect(wing.rooms.count == 5 && wing.width <= DioramaBuilder.wingEnvelope.x && wing.height <= DioramaBuilder.wingEnvelope.y)
        }
        for (wing, box) in blueprint.layout.wingBounds {
            #expect(box.size.x <= DioramaBuilder.wingEnvelope.x + 0.5 && box.size.y <= DioramaBuilder.wingEnvelope.y + 0.5
                    && box.size.z <= DioramaBuilder.wingEnvelope.z, "\(wing.rawValue): \(box.size)")
        }
    }

    /// PLAN-GAME 4.5 budgets 300 ms on device for a release build. A debug build in the simulator is many times
    /// slower, so the test holds this diorama to the cost of The Halley Lens per room: ten rooms against six.
    @Test func buildsFast() throws {
        func best(_ build: () -> Void) -> Double {
            (0..<3).map { _ in let start = Date(); build(); return Date().timeIntervalSince(start) }.min()!
        }
        let halleyFile = try EngineFixtures.shippedHalley()
        let halleySpec = try #require(DioramaCatalog.halleyLens())
        let halley = best { _ = DioramaBuilder.blueprint(for: halleySpec, caseFile: halleyFile) }
        let wren = best { _ = DioramaBuilder.blueprint(for: spec, caseFile: file) }
        #expect(wren < 0.3 || wren < halley * 10 / 6 * 1.25, "build took \(wren) s; Halley \(halley) s")
        #expect(DioramaBuilder.blueprint(for: spec, caseFile: file) == blueprint, "deterministic")
    }

    @Test func proxiesAreLightAndTappable() throws {
        let all = Self.visits(blueprint)
        for wing in blueprint.layout.wings {
            let proxy = try #require(all.first { $0.node.role == .wingProxy(wing) })
            var meshes = 0, triangles = 0, taps = 0
            MeshMath.walk(proxy.node) { n, _ in
                if let s = n.shape { meshes += 1; triangles += MeshMath.estimatedTriangles(s) }
                if case .interactable(.wing(wing), _)? = n.role { taps += 1 }
            }
            #expect(meshes <= 3 && triangles <= 1_500 && taps == 1, "\(wing.rawValue): \(meshes) meshes, \(triangles) tris")
        }
    }

    @MainActor @Test func eachWingLightsOnlyItsOwnLamps() {
        let l = blueprint.layout
        for wing in l.wings {
            var s = SceneSnapshot()
            s.focus = .overview
            s.lighting = .gala
            s.wing = wing
            let lit = Set(LightRig.levels(for: s, layout: l).lamps.keys)
            #expect(lit == Set(l.roomOrder.filter { l.roomWing[$0] == wing }) && lit.count == 5, "\(wing.rawValue)")
        }
        let lamps = Self.visits(blueprint).filter { if case .roomLamp? = $0.node.light?.role { true } else { false } }
        #expect(lamps.count == 10)
    }

    @Test func facadePanelsAreReadyButNotAttached() {
        let panels = WrenChartEnvelope.facadePanels(wings: spec.wings)
        #expect(panels.map(\.role) == [.facade(left: true), .facade(left: false)])
        var triangles = 0
        for p in panels { MeshMath.walk(p) { n, _ in if let s = n.shape { triangles += MeshMath.estimatedTriangles(s) } } }
        #expect(triangles <= 300, "\(triangles) triangles")
        #expect(spec.envelope.facade.isEmpty == !WrenChartEnvelope.attachFacade)
    }

    // MARK: Figures and theme

    @Test func figuresAreDistinct() {
        let figures = spec.figures.map { FigureSpec(look: $0.look) }
        #expect(Set(figures.map(\.look.build)).count == 5)
        #expect(Set(figures.map(\.look.coat)).count == 5)
        #expect(Set(figures.map(\.look.hair)).count == 5)
        for f in spec.figures { #expect((0.92...1.08).contains(f.look.heightScale), "\(f.look.suspect.rawValue)") }
        for i in figures.indices { for j in figures.indices where i < j {
            let a = figures[i], b = figures[j]
            let radius = zip(a.silhouette(), b.silhouette()).map { abs($0 - $1) }.max() ?? 0
            #expect(radius >= 0.04 || abs(a.height - b.height) >= 0.08, "\(a.suspect.rawValue) vs \(b.suspect.rawValue)")
        } }
    }

    static func luminance(_ c: PaletteColor) -> Float {
        let v = Palette.rgb(c, theme: .auction)
        func lin(_ x: Float) -> Float { x <= 0.04045 ? x / 12.92 : powf((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(v.x) + 0.7152 * lin(v.y) + 0.0722 * lin(v.z)
    }

    static func contrast(_ a: PaletteColor, _ b: PaletteColor) -> Float {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    @Test func theAuctionThemeReads() {
        let row = Palette.row(for: .auction)
        #expect(!row.isEmpty && Set(row.keys).isSubset(of: Palette.themedSlots))
        #expect(Self.luminance(.slateDeep) < Self.luminance(.slate) && Self.luminance(.slate) < Self.luminance(.slateLight))
        #expect(Self.contrast(.slateDeep, .slate) > 1.15 && Self.contrast(.slate, .slateLight) > 1.3)
        #expect(Self.contrast(.plywood, .slate) > 4)
        // Oxblood walls: red dominates; green baize: green dominates.
        let wall = Palette.rgb(.slate, theme: .auction), baize = Palette.rgb(.velvet, theme: .auction)
        #expect(wall.x > wall.y * 2 && baize.y > baize.x * 1.5)
        for f in spec.figures {
            let coat = f.look.coat
            #expect(Self.contrast(coat, .slate) >= 3, "\(f.look.suspect.rawValue): \(Self.contrast(coat, .slate))")
            guard coat != .coat2 else { continue }   // Halley's mustard, exempt as in PaletteTests
            let d = abs(Palette.hue(coat) - Palette.hue(.brass))
            #expect(min(d, 360 - d) >= 25, "\(f.look.suspect.rawValue)")
        }
        // The case's materials fit the table with room to spare.
        #expect(blueprint.stats.materials <= 20)
    }

    // MARK: Shots

    @Test func everyTargetIsTappableOnTheSmallestDisplay() throws {
        let size = Self.duoOuter, aspect = size.x / size.y
        let l = blueprint.layout
        for wing in l.wings {
            let shot = ShotPlanner.shot(for: .overview, layout: l, aspect: aspect, covered: Covered(), wing: wing)
            for item in BlueprintWalk.interactables(blueprint.root) {
                let room: RoomID?
                switch item.target {
                case .suspect(let s): room = l.suspectRoom[s]
                case .evidence(let e): room = l.evidenceRoom[e]
                case .container(let c): room = l.containerRoom[c]
                default: continue
                }
                guard room.flatMap({ l.roomWing[$0] }) == wing else { continue }
                let p = try #require(ShotPlanner.project(item.center, shot: shot, aspect: aspect))
                let v = ShotPlanner.viewPoint(ndc: p, viewSize: size)
                #expect(v.x > 0 && v.x < size.x && v.y > 0 && v.y < size.y, "\(item.target) on screen")
                let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
                #expect(max(min(projected.x, projected.y), 2 * StageCoordinator.snapRadius) >= 44, "\(item.target)")
            }
            for (id, spot) in l.guestSpot where l.roomWing[l.suspectRoom[id]!] == wing {
                let p = try #require(ShotPlanner.project(spot, shot: shot, aspect: aspect))
                #expect(abs(p.x) < 1 && abs(p.y) < 1, "guest spot of \(id.rawValue)")
            }
        }
    }

    @Test func closeUpsSeeUnderTheCeiling() {
        let l = blueprint.layout
        var focuses: [CameraFocus] = l.evidence.keys.map { .evidence($0) } + l.suspects.keys.map { .suspect($0) }
        focuses += l.containers.keys.map { .container($0) } + l.roomOrder.map { .room($0) } + [.reveal(.prizeFound)]
        for focus in focuses {
            guard let room = ShotPlanner.room(of: focus, layout: l), let box = l.rooms[room] else { continue }
            for covered in [Covered(), Covered(bottom: 0.45)] {
                for aspect: Float in [466.0 / 678.0, 440.0 / 956.0] {
                    let shot = ShotPlanner.shot(for: focus, layout: l, aspect: aspect, covered: covered)
                    #expect(ShotPlanner.clearsCeiling(shot, room: box), "\(focus) \(covered.bottom) \(aspect)")
                }
            }
        }
    }

    @Test func guestSpotsAreClearFloorBesideEachFigure() throws {
        let l = blueprint.layout
        #expect(Set(l.guestSpot.keys) == Set(l.suspects.keys))
        for (id, spot) in l.guestSpot {
            let room = try #require(l.rooms[l.suspectRoom[id]!])
            #expect(abs(spot.y - (room.center.y - room.size.y / 2)) < 1e-3, "\(id.rawValue) on the floor")
            #expect(Self.contains(room, spot), "\(id.rawValue) inside the room")
            let host = l.suspects[id]!.center
            #expect(simd_distance(SIMD2(spot.x, spot.z), SIMD2(host.x, host.z)) < 1.2, "\(id.rawValue) beside the host")
        }
    }

    // MARK: The walkthrough, with evidence found in the diorama

    @Test func theCaseValidatesWithTheDioramasEvidence() {
        let inScene = Set(blueprint.layout.evidence.keys)
        #expect(inScene == Set(file.evidence.map(\.id)))
        #expect(CaseValidator().validate(file, discoverable: inScene) == [])
    }

    @MainActor @Test func theWalkthroughStillReachesItsVerdict() async throws {
        let entry = try Catalog.load(Self.caseID)
        let inScene = Set(blueprint.layout.evidence.keys)
        for move in entry.walkthrough.moves where move.move == "take" {
            #expect(inScene.contains(EvidenceID(rawValue: move.evidence ?? "")), "\(move.evidence ?? "") is in the diorama")
        }
        let result = try #require(try await CatalogPlayer.play(entry, on: EngineHarness(entry.file)), "no accusation")
        #expect(result.outcome == entry.walkthrough.expected.outcome)
        #expect(result.stars == entry.walkthrough.expected.stars)
    }

    // MARK: Room modules (SF5)

    /// Probe figures at every `figure` anchor and probe items at every `evidence` anchor, built as a case of
    /// their own: each stands on something inside its room and is a 44 pt target in its wing's overview.
    @Test func everyRoomIsAReusableModule() throws {
        var probe = spec
        var figures: [FigurePlacement] = []
        var items: [EvidencePlacement] = []
        let builds = FigureLook.Build.allCases
        for wing in spec.wings { for room in wing.rooms {
            #expect(room.anchors["figure"] != nil, "\(room.id.rawValue) has a figure anchor")
            #expect(room.anchors["evidence0"] != nil, "\(room.id.rawValue) has an evidence anchor")
            for (name, at) in room.anchors.sorted(by: { $0.key < $1.key }) {
                if name == "figure" {
                    let look = FigureLook(suspect: SuspectID(rawValue: "probe-\(room.id.rawValue)"),
                                          build: builds[figures.count % builds.count], coat: .coat5, skin: .skinMid,
                                          hair: .bob, accessory: .scarf, handProp: .none, habit: .glasses)
                    figures.append(FigurePlacement(look: look, room: room.id, feet: at))
                } else if name.hasPrefix("evidence") {
                    items.append(EvidencePlacement(id: EvidenceID(rawValue: "probe-\(room.id.rawValue)-\(name)"), form: .memo,
                                                   room: room.id, at: at))
                }
            }
        } }
        probe.figures = figures
        probe.evidence = items
        var probeFile = file
        let base = file.suspects[0], template = file.evidence[0]
        probeFile.suspects = figures.map { f in var s = base; s.id = f.look.suspect; return s }
        probeFile.evidence = items.map { i in var e = template; e.id = i.id; return e }
        let b = try #require(DioramaBuilder.blueprint(for: probe, caseFile: probeFile))
        let l = b.layout
        #expect(l.suspects.count == figures.count && l.evidence.count == items.count)
        let supports = Self.supports(b)
        for (id, box) in l.evidence {
            #expect(Self.contains(l.rooms[l.evidenceRoom[id]!]!, box), "\(id.rawValue) inside")
            let d = Self.drop(below: box, onto: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
        for (id, box) in l.suspects {
            #expect(Self.contains(l.rooms[l.suspectRoom[id]!]!, box), "\(id.rawValue) inside")
            let d = Self.drop(below: box, onto: supports)
            #expect(d != nil && d! <= 0.015, "\(id.rawValue) gap \(String(describing: d))")
        }
        let size = Self.duoOuter, aspect = size.x / size.y
        for wing in l.wings {
            let shot = ShotPlanner.shot(for: .overview, layout: l, aspect: aspect, covered: Covered(), wing: wing)
            for item in BlueprintWalk.interactables(b.root) {
                let room: RoomID?
                switch item.target {
                case .suspect(let s): room = l.suspectRoom[s]
                case .evidence(let e): room = l.evidenceRoom[e]
                default: continue
                }
                guard room.flatMap({ l.roomWing[$0] }) == wing else { continue }
                let p = try #require(ShotPlanner.project(item.center, shot: shot, aspect: aspect))
                let v = ShotPlanner.viewPoint(ndc: p, viewSize: size)
                #expect(v.x > 0 && v.x < size.x && v.y > 0 && v.y < size.y, "\(item.target) on screen")
                let projected = BlueprintWalk.projectedSize(item, shot: shot, viewSize: size)
                #expect(max(min(projected.x, projected.y), 2 * StageCoordinator.snapRadius) >= 44, "\(item.target)")
            }
        }
        // The prize and hiding anchors name the real prize home and hiding container.
        let rooms = spec.wings.flatMap(\.rooms)
        #expect(rooms.first { $0.id == D.gallery }?.anchors["prize"] == spec.prize.home)
        #expect(rooms.first { $0.id == D.packingRoom }?.anchors["hide"] == D.tubeAt)
    }
}
