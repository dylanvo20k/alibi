// AlibiTests/Scene/TornEvidenceDioramaTests.swift
// Torn evidence in the diorama (docs/DECISIONS.md D33, D38), on a fixture: The Halley Lens under another
// name with its sale memo torn in three. One scrap lies on the archive desk where the memo lay, one is shut
// in a chest in the gift shop, and one lies in the key nook, which starts dark. The builder places and
// checks the pieces, the stage shows and gates them, and the fixture is solved by the planner and by the
// walkthrough player through the store.
import Foundation
import RealityKit
import Testing
import simd
@testable import Alibi

enum TornFixture {
    static let caseID = "torn-evidence-fixture"
    static let memo = EvidenceID(rawValue: "sale-memo")
    static let top = PieceID(rawValue: "memo-top")
    static let middle = PieceID(rawValue: "memo-middle")
    static let foot = PieceID(rawValue: "memo-foot")
    static let pieces = [top, middle, foot]
    /// The chest in the gift shop that hides the middle scrap.
    static let chest = "memoChest"
    static let chestAt = SIMD3<Float>(0.9, 0, 0.9)
    /// The room that starts dark, with the last scrap in it.
    static let darkRoom = RoomID.keyNook

    static func caseFile() throws -> CaseFile {
        var file = try EngineFixtures.shippedHalley()
        file.id = caseID
        file.meta.isTutorial = false
        let index = try #require(file.evidence.firstIndex { $0.id == memo })
        file.evidence[index].pieces = [
            EvidencePiece(id: top, title: "Memo scrap: a letterhead", detail: "The top of a typed sheet. A printed heading and a date."),
            EvidencePiece(id: middle, title: "Memo scrap: a figure", detail: "The middle of a typed sheet. One line holds a sum in pounds."),
            EvidencePiece(id: foot, title: "Memo scrap: initials", detail: "The foot of a typed sheet. Two initials in ink."),
        ]
        return file
    }

    /// The Halley Lens with the memo's placement taken out and three pieces put in.
    static func spec() throws -> DioramaSpec {
        var spec = try #require(DioramaCatalog.halleyLens())
        spec.caseID = caseID
        let whole = try #require(spec.evidence.first { $0.id == memo })
        spec.evidence.removeAll { $0.id == memo }
        for w in spec.wings.indices {
            for r in spec.wings[w].rooms.indices where spec.wings[w].rooms[r].id == .giftShop {
                spec.wings[w].rooms[r].props.append(KitFixtures.chest(chest, at: chestAt))
            }
        }
        spec.pieces = [
            PiecePlacement(id: top, form: .memo, room: .archive, at: whole.at, yawDegrees: whole.yawDegrees),
            PiecePlacement(id: middle, form: .memo, room: .giftShop, at: chestAt + [0, 0.05, 0], concealedIn: chest),
            PiecePlacement(id: foot, form: .memo, room: darkRoom, at: [-0.9, 0, 0.6], yawDegrees: 30),
        ]
        spec.darkRooms = [darkRoom]
        return spec
    }

    /// The fixture's diorama, built from its spec and put where the catalog looks, so a store stages it the
    /// way it stages a bundled case.
    @discardableResult
    static func stage() throws -> SceneBlueprint {
        let file = try caseFile()
        let key = BlueprintCache.Key(file)
        if let cached = BlueprintCache.shared[key] { return cached }
        let built = try #require(DioramaBuilder.blueprint(for: spec(), caseFile: file))
        BlueprintCache.shared[key] = built
        return built
    }

    /// A store in the investigation of the fixture, with its layout staged.
    @MainActor
    static func investigation(saves: any SaveStoring = MemorySaveStore()) throws -> GameStore {
        let blueprint = try stage()
        let store = CoreFixtures.store(saves: saves)
        store.start(try caseFile())
        store.sceneLayout = blueprint.layout
        store.beginInvestigation()
        return store
    }

    /// The Halley Lens's walkthrough with its one take of the memo made three takes of the scraps.
    static func walkthrough() throws -> [StoreWalkthrough.Move] {
        let halley = try StoreWalkthrough.load("halley-lens")
        return try halley.moves.flatMap { move -> [StoreWalkthrough.Move] in
            guard move.move == "take", move.evidence == memo.rawValue else { return [move] }
            return try pieces.map { piece in
                try JSONDecoder().decode(StoreWalkthrough.Move.self,
                                         from: Data(#"{"move": "take", "evidence": "\#(piece.rawValue)"}"#.utf8))
            }
        }
    }
}

// MARK: - The builder

@Suite("Torn evidence: the diorama builder")
struct TornDioramaBuilderTests {
    typealias F = TornFixture

    static func nodes(_ blueprint: SceneBlueprint) -> [NodeSpec] {
        var out: [NodeSpec] = []
        MeshMath.walk(blueprint.root) { node, _ in out.append(node) }
        return out
    }

    static func contains(_ outer: SceneLayout.Box, _ inner: SceneLayout.Box, slack: Float = 0.02) -> Bool {
        let lo = outer.center - outer.size / 2 - SIMD3(repeating: slack), hi = outer.center + outer.size / 2 + SIMD3(repeating: slack)
        let a = inner.center - inner.size / 2, b = inner.center + inner.size / 2
        return a.x >= lo.x && a.y >= lo.y && a.z >= lo.z && b.x <= hi.x && b.y <= hi.y && b.z <= hi.z
    }

    @Test func theFixtureIsAValidCase() throws {
        let file = try F.caseFile()
        #expect(CaseValidator().validate(file, discoverable: Set(file.evidence.map(\.id))) == [])
        #expect(file.evidence.filter(\.isTorn).map(\.id) == [F.memo])
    }

    @Test func everyPieceIsAPropWithItsOwnTargetInItsOwnRoom() throws {
        let file = try F.caseFile()
        let spec = try F.spec()
        #expect(DioramaBuilder.problems(in: spec, caseFile: file) == [])
        let blueprint = try F.stage()
        let l = blueprint.layout
        #expect(Set(l.pieces.keys) == Set(F.pieces))
        #expect(l.pieceRoom == [F.top: .archive, F.middle: .giftShop, F.foot: F.darkRoom])
        #expect(l.pieceContainer == [F.middle: F.chest])
        #expect(l.containerRoom[F.chest] == .giftShop && l.containers[F.chest] != nil)
        #expect(l.containerTitles[F.chest] == "the \(F.chest)" && l.containerTitles["starChartBox"] == "the star-chart box")
        #expect(Set(l.containerTitles.keys) == Set(l.containers.keys), "every container has a title")
        // The torn item has no prop and no place; the other four items are where they were.
        #expect(l.evidence[F.memo] == nil && l.evidenceRoom[F.memo] == nil)
        #expect(l.evidence.count == 4 && l.evidenceContainer.isEmpty)
        for (id, box) in l.pieces {
            let room = try #require(l.pieceRoom[id].flatMap { l.rooms[$0] })
            #expect(Self.contains(room, box), "\(id.rawValue) lies inside its room")
            #expect(box.size.x > 0.05 && box.size.z > 0.05, "\(id.rawValue) has a prop")
        }
        let chest = try #require(l.containers[F.chest]), scrap = try #require(l.pieces[F.middle])
        #expect(Self.contains(chest, scrap, slack: 0.1), "the concealed scrap is inside its chest")

        let nodes = Self.nodes(blueprint)
        for id in F.pieces {
            let target = try #require(nodes.first { node in
                if case .interactable(.piece(id), _)? = node.role { true } else { false }
            }, "\(id.rawValue) has a tap target")
            #expect(target.name == "piece.\(id.rawValue)")
            #expect(target.children.map(\.role) == [.pieceProp(id)], "the prop hangs under its target")
            #expect(nodes.filter { $0.role == .pieceProp(id) }.count == 1)
        }
        // A container that hides a piece takes taps, like one that hides an item.
        #expect(nodes.contains { if case .interactable(.container(F.chest), _)? = $0.role { true } else { false } })
        #expect(!nodes.contains { $0.role == .evidenceProp(F.memo) })
        #expect(blueprint.darkRooms == [F.darkRoom])
    }

    /// A piece is one small prop: the fixture stays inside the budget every diorama is held to.
    @Test func theFixtureStaysWithinBudget() throws {
        let s = try F.stage().stats
        #expect(s.nodes <= 700 && s.drawnMeshes <= 150 && s.triangles <= 60_000 && s.materials <= 20 && s.lights <= 18)
    }

    func problems(_ change: (inout DioramaSpec) throws -> Void) throws -> [String] {
        var spec = try F.spec()
        try change(&spec)
        let file = try F.caseFile()
        let problems = DioramaBuilder.problems(in: spec, caseFile: file)
        #expect((DioramaBuilder.blueprint(for: spec, caseFile: file) == nil) == !problems.isEmpty, "a spec with problems does not build")
        return problems
    }

    @Test func everyPieceOfEveryTornItemIsPlacedExactlyOnce() throws {
        #expect(try problems { $0.pieces.removeAll { $0.id == F.middle } } == ["piece memo-middle of sale-memo is not placed"])
        #expect(try problems { $0.pieces = [] }.count == 3)
        let twice = try problems { spec in
            var again = try #require(spec.pieces.first { $0.id == F.top })
            again.room = .reception
            spec.pieces.append(again)
        }
        #expect(twice == ["piece memo-top is placed twice"])
    }

    @Test func thePiecesOfOneItemLieInDifferentRooms() throws {
        let together = try problems { spec in
            let index = try #require(spec.pieces.firstIndex { $0.id == F.foot })
            spec.pieces[index].room = .archive
            spec.pieces[index].at = [0.2, 0, 0.9]
        }
        #expect(together == ["the pieces of sale-memo must lie in different rooms"])
    }

    @Test func theWholeTornItemIsNotPlaced() throws {
        let whole = try problems { spec in
            spec.evidence.append(EvidencePlacement(id: F.memo, form: .memo, room: .reception, at: [0.4, 0, 0.8]))
        }
        #expect(whole == ["torn item sale-memo is placed whole; only its pieces are placed"])
    }

    @Test func aPieceNeedsARoomAndAContainerThatExist() throws {
        let lost = try problems { spec in
            spec.pieces[0].room = RoomID("cellar")
            spec.pieces[1].concealedIn = "hatbox"
        }
        #expect(lost.contains("piece memo-top lies in unknown room cellar"))
        #expect(lost.contains("piece memo-middle is hidden in unknown container hatbox"))
        // The spec alone says so too, before it is held against a case.
        var spec = try F.spec()
        spec.pieces[0].room = RoomID("cellar")
        #expect(DioramaBuilder.problems(in: spec) == ["piece memo-top lies in unknown room cellar"])
    }

    /// Placing pieces adds only the pieces: placements for pieces a case does not have are passed over, and
    /// the blueprint is the one built without them.
    @Test func placementsForPiecesTheCaseDoesNotHaveChangeNothing() throws {
        let file = try CaseRepository().loadCase(id: "halley-lens")
        let plain = try #require(DioramaCatalog.halleyLens())
        var withPieces = plain
        withPieces.pieces = try F.spec().pieces.filter { $0.concealedIn == nil }
        #expect(DioramaBuilder.problems(in: withPieces, caseFile: file) == [])
        let a = try #require(DioramaBuilder.blueprint(for: plain, caseFile: file))
        let b = try #require(DioramaBuilder.blueprint(for: withPieces, caseFile: file))
        #expect(a == b)
        #expect(a.layout.pieces.isEmpty && a.layout.pieceRoom.isEmpty && a.layout.pieceContainer.isEmpty)
    }

    /// No playable case has a torn item, so none has a piece anywhere in its tree or its layout.
    @Test func noPlayableDioramaHoldsAPiece() throws {
        for (id, blueprint) in try DioramaBuilderTests.catalogBlueprints() {
            let l = blueprint.layout
            #expect(l.pieces.isEmpty && l.pieceRoom.isEmpty && l.pieceContainer.isEmpty, "\(id)")
            #expect(Set(l.containerTitles.keys) == Set(l.containers.keys), "\(id)")
            for node in Self.nodes(blueprint) {
                if case .pieceProp? = node.role { Issue.record("\(id): \(node.name) is a piece") }
                if case .interactable(.piece, _)? = node.role { Issue.record("\(id): \(node.name) is a piece's target") }
            }
            #expect(!StageDebug.allStates(layout: l).contains { $0.hasPrefix("piece-") }, "\(id)")
        }
        #expect(DioramaCatalog.all.allSatisfy { $0.pieces.isEmpty })
    }
}

// MARK: - The directors

@MainActor
@Suite("Torn evidence: the scene")
struct TornSceneTests {
    typealias F = TornFixture

    @Test func piecesGlintUntilTheyAreTaken() throws {
        let store = try F.investigation()
        var snapshot = store.sceneSnapshot
        #expect(snapshot.pieces == [F.top: .undiscovered, F.middle: .undiscovered, F.foot: .undiscovered])
        #expect(snapshot.evidence[F.memo] == .undiscovered, "the whole item is not in hand")
        store.take(piece: F.top)
        snapshot = store.sceneSnapshot
        #expect(snapshot.pieces[F.top] == .collected && snapshot.pieces[F.middle] == .undiscovered)
        #expect(snapshot.evidence[F.memo] == .undiscovered)

        // A case with no torn item has no pieces in its snapshot.
        let plain = try DarkFixture.investigation()
        #expect(plain.sceneSnapshot.pieces.isEmpty)
    }

    @Test func theDarkRoomsDirectorGatesAPieceLikeAnItem() throws {
        let layout = try F.stage().layout
        let dark: Set<RoomID> = [F.darkRoom]
        #expect(DarkRoomsDirector.darkRoom(of: .piece(F.foot), dark: dark, layout: layout) == F.darkRoom)
        #expect(DarkRoomsDirector.darkRoom(of: .piece(F.top), dark: dark, layout: layout) == nil)
        #expect(DarkRoomsDirector.darkRoom(of: .piece(F.foot), dark: [], layout: layout) == nil)
        #expect(DarkRoomsDirector.darkRoom(of: .piece(PieceID(rawValue: "nothing")), dark: dark, layout: layout) == nil)
        // Without the pieces' rooms nothing is known about a piece, as before.
        #expect(DarkRoomsDirector.darkRoom(of: .piece(F.foot), dark: dark, evidenceRoom: layout.evidenceRoom,
                                           containerRoom: layout.containerRoom) == nil)

        // A highlight never points into the dark, at a piece or at anything else.
        var input = SceneInput(phase: .investigation, caseFile: try F.caseFile(), state: nil, selectedSuspect: nil,
                               answeringSuspect: nil, isStreaming: false, talkPulse: 0, pendingMove: nil, isJudging: false,
                               examining: nil, focusedRoom: nil, accusationOpen: false, accusationCulprit: nil, revealBeat: nil)
        input.features.darkRooms = DarkRoomsSceneInput(startDark: [F.darkRoom], lit: [])
        input.features.tutorial.highlight = .piece(F.foot)
        #expect(SceneDirector.snapshot(from: input, layout: layout).highlight == nil)
        input.features.tutorial.highlight = .piece(F.top)
        #expect(SceneDirector.snapshot(from: input, layout: layout).highlight == .piece(F.top))
        #expect(TutorialDirector.exists(.piece(F.top), in: layout))
        #expect(!TutorialDirector.exists(.piece(PieceID(rawValue: "nothing")), in: layout))
    }

    @Test func theDebugStatesListEveryPiece() throws {
        let layout = try F.stage().layout
        let states = StageDebug.allStates(layout: layout)
        #expect(states.filter { $0.hasPrefix("piece-") } == ["piece-memo-foot", "piece-memo-middle", "piece-memo-top"])
        #expect(!states.contains("examine-sale-memo"), "the whole item has no prop to look at")
        let concealed = try #require(StageDebug.snapshot(for: "piece-memo-middle", layout: layout))
        #expect(concealed.focus == .room(.giftShop) && concealed.opened == [F.chest])
        #expect(Set(concealed.pieces.keys) == Set(F.pieces))
        #expect(StageDebug.snapshot(for: "piece-nothing", layout: layout) == nil)
        #expect(StageDebug.describe(.piece(F.top)) == "piece:memo-top")
    }
}

// MARK: - The stage

@MainActor
@Suite("Torn evidence: the stage", .serialized)
struct TornStageTests {
    typealias F = TornFixture
    static let size = SIMD2<Float>(390, 844)
    static let frozen = StageOptions(frozen: true)

    static func snapshot(_ layout: SceneLayout, dark: Set<RoomID> = [], opened: Set<String> = [],
                         taken: Set<PieceID> = []) -> SceneSnapshot {
        var s = SceneSnapshot()
        s.focus = .overview
        s.lighting = .gala
        for id in layout.suspects.keys { s.suspects[id] = SuspectVisual() }
        for id in layout.evidence.keys { s.evidence[id] = .undiscovered }
        for id in layout.pieces.keys { s.pieces[id] = taken.contains(id) ? .collected : .undiscovered }
        s.dark = dark
        s.opened = opened
        return s
    }

    static func sparkle(_ coordinator: StageCoordinator, _ id: PieceID) throws -> Entity {
        let prop = try #require(coordinator.realized.pieceProps[id])
        return try #require(prop.children.first { $0.name == "stage.glint.\(id.rawValue)" })
    }

    static func tag(_ coordinator: StageCoordinator, _ id: PieceID) throws -> Entity {
        let prop = try #require(coordinator.realized.pieceProps[id])
        return try #require(prop.children.first { $0.name == "stage.tag.\(id.rawValue)" })
    }

    @Test func aPieceGlintsLikeAnItemUntilItIsTaken() throws {
        let blueprint = try F.stage()
        let coordinator = try StageCoordinator(blueprint: blueprint)
        #expect(Set(coordinator.realized.pieceProps.keys) == Set(F.pieces))
        #expect(coordinator.realized.evidenceProps[F.memo] == nil)
        for id in F.pieces { #expect(coordinator.realized.interactables[.piece(id)] != nil) }

        coordinator.apply(Self.snapshot(blueprint.layout), options: Self.frozen, viewSize: Self.size)
        #expect(try Self.sparkle(coordinator, F.top).isEnabled && !Self.tag(coordinator, F.top).isEnabled)
        // An item glints the same way beside it.
        let itemProp = try #require(coordinator.realized.evidenceProps[EvidenceID(rawValue: "till-log")])
        #expect(itemProp.children.contains { $0.name == "stage.glint.till-log" && $0.isEnabled })

        coordinator.apply(Self.snapshot(blueprint.layout, taken: [F.top]), options: Self.frozen, viewSize: Self.size)
        #expect(try !Self.sparkle(coordinator, F.top).isEnabled && Self.tag(coordinator, F.top).isEnabled)
        #expect(try Self.sparkle(coordinator, F.foot).isEnabled, "the others still glint")
    }

    @Test func aConcealedPieceIsHiddenUntilItsContainerOpens() throws {
        let blueprint = try F.stage()
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let target = try #require(coordinator.realized.interactables[.piece(F.middle)])
        coordinator.apply(Self.snapshot(blueprint.layout), options: Self.frozen, viewSize: Self.size)
        #expect(!target.isEnabled, "shut in the chest")
        #expect(coordinator.realized.interactables[.piece(F.top)]?.isEnabled == true)
        coordinator.apply(Self.snapshot(blueprint.layout, opened: [F.chest]), options: Self.frozen, viewSize: Self.size)
        #expect(target.isEnabled)
    }

    @Test func aPieceInADarkRoomDoesNotGlintOrTakeTaps() throws {
        let blueprint = try F.stage()
        let coordinator = try StageCoordinator(blueprint: blueprint)
        let target = try #require(coordinator.realized.interactables[.piece(F.foot)])
        coordinator.apply(Self.snapshot(blueprint.layout, dark: [F.darkRoom]), options: Self.frozen, viewSize: Self.size)
        #expect(try !Self.sparkle(coordinator, F.foot).isEnabled, "nothing glints in the dark")
        #expect(try Self.sparkle(coordinator, F.top).isEnabled)
        #expect(target.components[AccessibilityComponent.self]?.isAccessibilityElement == false)
        // A tap there falls through to the room.
        let centre = try #require(coordinator.camera.project(target.position(relativeTo: nil), viewSize: Self.size))
        #expect(coordinator.snapCandidate(near: centre) != .piece(F.foot))

        coordinator.apply(Self.snapshot(blueprint.layout), options: Self.frozen, viewSize: Self.size)
        #expect(try Self.sparkle(coordinator, F.foot).isEnabled)
        #expect(target.components[AccessibilityComponent.self]?.isAccessibilityElement == true)
    }

    @Test func aTapLandsOnAPieceBeforeItsRoomAndItsContainer() {
        let piece = SceneTarget.piece(F.top)
        #expect(StageCoordinator.resolve(hits: [.room(.archive), piece], snap: nil) == piece)
        #expect(StageCoordinator.resolve(hits: [.container(F.chest), .piece(F.middle), .room(.giftShop)], snap: nil)
            == .piece(F.middle))
        #expect(StageCoordinator.resolve(hits: [.room(.archive)], snap: piece) == piece)
    }

    @Test func voiceOverReadsAPieceByItsOwnTitle() throws {
        let store = try F.investigation()
        let file = try F.caseFile()
        let labels = store.sceneAccessibility
        let memo = try #require(file.evidence.first { $0.id == F.memo })
        for piece in memo.pieces ?? [] {
            let text = try #require(labels[.piece(piece.id)])
            #expect(text.label == piece.title && text.label != memo.title)
        }
        #expect(labels[.piece(F.top)]?.value == "Archive" && labels[.piece(F.middle)]?.value == "Gift Shop")

        let coordinator = try StageCoordinator(blueprint: try F.stage())
        coordinator.label(labels)
        let entity = try #require(coordinator.realized.interactables[.piece(F.top)])
        let component = try #require(entity.components[AccessibilityComponent.self])
        #expect(component.label.map { String(localized: $0) } == "Memo scrap: a letterhead")
    }
}

// MARK: - The store on the fixture

@MainActor
@Suite("Torn evidence: a whole game on the fixture", .serialized)
struct TornFixtureGameTests {
    typealias F = TornFixture

    @Test func aTapTakesAPiece() throws {
        let store = try F.investigation()
        store.handleSceneTap(.piece(F.top))
        #expect(store.piecesInHand.map(\.id) == [F.top])
        #expect(store.examining == nil, "there is no close-up for a piece yet")
        #expect(store.room(of: .piece(F.top)) == .archive && store.room(of: .piece(F.foot)) == F.darkRoom)
        #expect(store.searchProgress(in: .archive).total == 1 && store.searchProgress(in: .archive).taken == 1)
        #expect(store.evidenceProgress == (0, 5))
    }

    /// Pieces obey dark rooms exactly as items do: nothing is taken in the dark, and the tap lights the lamp.
    @Test func aPieceInADarkRoomIsRefusedUntilTheLampIsLit() throws {
        let store = try F.investigation()
        #expect(store.features.darkRooms.dark(in: store) == [F.darkRoom])
        #expect(store.isInTheDark(F.foot) && store.isInTheDark(.piece(F.foot)) && !store.isInTheDark(F.top))
        store.take(piece: F.foot)
        #expect(!store.hasTaken(piece: F.foot), "refused in the dark")
        // The item beside it is refused the same way.
        store.take(EvidenceID(rawValue: "key-log"))
        #expect(!store.hasTaken(EvidenceID(rawValue: "key-log")))

        store.handleSceneTap(.piece(F.foot))
        #expect(!store.hasTaken(piece: F.foot), "the first tap lights the lamp")
        #expect(store.features.darkRooms.dark(in: store).isEmpty && store.focusedRoom == F.darkRoom)
        store.handleSceneTap(.piece(F.foot))
        #expect(store.hasTaken(piece: F.foot))
    }

    @Test func aConcealedPieceIsRefusedUntilItsContainerIsOpened() throws {
        let store = try F.investigation()
        store.handleSceneTap(.piece(F.middle))
        #expect(!store.hasTaken(piece: F.middle) && store.isConcealed(F.middle))
        store.handleSceneTap(.container(F.chest))
        #expect(store.opened == [F.chest])
        store.handleSceneTap(.piece(F.middle))
        #expect(store.hasTaken(piece: F.middle))
    }

    /// While the next piece lies in the dark the Sergeant says only that the room is dark, for free; once
    /// it is lit he points at the piece in his own words.
    @Test func theSergeantFollowsTheStore() throws {
        let store = try F.investigation()
        #expect(store.pieceSites.rooms == [F.top: "archive", F.middle: "gift shop", F.foot: "key nook"])
        #expect(store.pieceSites.containers == [F.middle: "the \(F.chest)"])
        #expect(store.pieceSites.dark == [F.foot: "key nook"])
        store.handleSceneTap(.piece(F.top))
        store.handleSceneTap(.container(F.chest))
        store.handleSceneTap(.piece(F.middle))
        // The next piece lies in the dark: whatever is asked, he is handed the dark room for it.
        let state = try #require(store.state)
        #expect(HintRoute.darkRoom(before: .piece(F.foot), darkRooms: store.features.darkRooms.darkRoomTitles(in: store),
                                   darkPieces: store.pieceSites.dark) == "key nook")
        store.lightLamp(in: F.darkRoom)
        let sites = store.pieceSites
        #expect(sites.dark.isEmpty && sites.rooms == [F.foot: "key nook"] && sites.containers.isEmpty)
        #expect(HintRoute.darkRoom(before: .piece(F.foot), darkRooms: [:], darkPieces: sites.dark) == nil)
        #expect(MonologuePlanner.tornLine(F.foot, strength: .nudge, state: state, pieces: sites)
            == "Something was torn up here. Two of its three pieces are in hand.")
        #expect(MonologuePlanner.tornLine(F.foot, strength: .direction, state: state, pieces: sites)
            == "A piece of what was torn up is in the key nook.")
        #expect(MonologuePlanner.tornLine(F.foot, strength: .answer, state: state, pieces: sites)
            == "A piece of what was torn up lies in the open in the key nook. Take it.")
        #expect(MonologuePlanner.word(.piece(F.foot), strength: .direction, caseFile: try F.caseFile(), state: state,
                                      heard: [:], rooms: DetectiveMonologue.rooms(in: store), pieces: sites)
            == .searchRoom(room: "key nook"))
    }

    /// The planner solves the fixture with what its layout says: it lights the key nook, opens the chest and
    /// searches the archive before it uses the memo, at no more questions than The Halley Lens costs.
    @Test func thePlannerSolvesTheFixture() async throws {
        let file = try F.caseFile()
        let layout = try F.stage().layout
        let plan = try #require(SolutionPlanner.plan(
            caseFile: file, evidenceRooms: layout.evidenceRoom.mapValues(\.rawValue), containers: layout.evidenceContainer,
            darkRooms: [F.darkRoom.rawValue], pieceRooms: layout.pieceRoom.mapValues(\.rawValue),
            pieceContainers: layout.pieceContainer))
        let halley = try CaseRepository().loadCase(id: "halley-lens")
        let halleyLayout = try #require(DioramaCatalog.blueprint(for: halley)).layout
        let whole = try #require(SolutionPlanner.plan(caseFile: halley, evidenceRooms: halleyLayout.evidenceRoom.mapValues(\.rawValue),
                                                      containers: halleyLayout.evidenceContainer))
        #expect(SolutionPlanner.cost(of: plan) == SolutionPlanner.cost(of: whole), "pieces cost no questions")

        // Through the store, as a player would: light, open, search, ask, present, pin, accuse.
        let store = try F.investigation()
        let temperament = Dictionary(uniqueKeysWithValues: file.suspects.map { ($0.id, $0.persona.temperament) })
        for step in plan {
            await store.mindsReady?.value
            switch step {
            case .light(let room):
                store.handleSceneTap(.room(RoomID(room)))
                #expect(!store.features.darkRooms.isDark(RoomID(room), in: store))
            case .search(let room):
                for (id, at) in layout.evidenceRoom where at.rawValue == room && layout.evidenceContainer[id] == nil {
                    store.take(id)
                }
                for (id, at) in layout.pieceRoom where at.rawValue == room && layout.pieceContainer[id] == nil {
                    store.handleSceneTap(.piece(id))
                }
            case .open(let container, _):
                store.handleSceneTap(.container(container))
                for (id, inside) in layout.evidenceContainer where inside == container { store.take(id) }
                for (id, inside) in layout.pieceContainer where inside == container { store.handleSceneTap(.piece(id)) }
            case .ask(let suspect, let topic):
                try await ask(suspect, SolutionPlanner.question(about: topic, in: file),
                              temperament[suspect]?.favouredApproach ?? .neutral, store)
            case .warmUp(let suspect, let approach):
                try await ask(suspect, SolutionPlanner.warmUpQuestion, approach, store)
            case .present(let proof, let suspect):
                let entry = try #require(StoreDriver.notebookEntry(for: proof, in: store), "the plan shows \(proof) before it is held")
                store.select(suspect)
                store.chosenApproach = temperament[suspect]?.favouredApproach ?? .neutral
                store.present(entry)
                await store.activeTurn?.value
            case .pin(let suspect, let memory):
                let message = try #require(store.transcript(for: suspect).last { $0.reply?.claims.contains { $0.memoryID == memory } == true })
                store.pin(messageID: message.id)
            case .accuse:
                let state = try #require(store.state)
                let cited = try #require(SolutionPlanner.citations(caseFile: file, state: state))
                await store.accuse(Accusation(culprit: file.solution.culprit, cited: cited, theory: ""))
            }
        }
        #expect(store.state?.verdict?.rules.outcome == .solved)
        #expect(store.state?.questionsUsed == SolutionPlanner.cost(of: plan))
        guard store.hasTaken(F.memo) else {
            Issue.record("the cheapest route of the fixture uses the memo: \(plan)")
            return
        }
        // Every piece where it lies, the lamp before the search of its room; the order among rooms is the
        // route's (the key nook is lit early here, for the key log).
        let wanted: [PlanStep] = [.search(room: "archive"), .open(container: F.chest, room: "giftShop"),
                                  .light(room: "keyNook"), .search(room: "keyNook")]
        #expect(wanted.allSatisfy(plan.contains), "\(plan)")
        let lamp = try #require(plan.firstIndex(of: .light(room: "keyNook")))
        let search = try #require(plan.firstIndex(of: .search(room: "keyNook")))
        #expect(lamp < search)
        #expect(Set(store.piecesInHand.map(\.id)) == Set(F.pieces) && store.piecesInHand.count == 3)
    }

    private func ask(_ suspect: SuspectID, _ text: String, _ approach: Approach, _ store: GameStore) async throws {
        store.select(suspect)
        store.chosenApproach = approach
        store.draft = text
        store.send()
        await store.activeTurn?.value
    }

    /// The walkthrough player solves the fixture through the store, saved and resumed after every move.
    @Test func theWalkthroughSolvesTheFixtureAcrossSaves() async throws {
        let file = try F.caseFile()
        let layout = try F.stage().layout
        let saves = FileSaveStore(directory: CoreFixtures.directory())
        defer { try? FileManager.default.removeItem(at: saves.directory) }
        var store = try F.investigation(saves: saves)
        var joins = 0
        for (index, move) in try F.walkthrough().enumerated() {
            let label = "fixture move \(index + 1) (\(move.move) \(move.evidence ?? ""))"
            try await StoreDriver.play(move, on: store, label: label)
            if store.lastJoin != nil { joins += 1 }
            guard move.move != "accuse" else { continue }
            await store.flushSaves()
            let before = (store.piecesInHand, store.opened, store.features.darkRooms.lit, StoreDriver.normalisedNotebook(store))
            store = CoreFixtures.store(saves: saves)
            #expect(store.resumeSave(of: file), "\(label): did not resume")
            store.sceneLayout = layout
            await store.mindsReady?.value
            #expect(store.piecesInHand == before.0, "\(label): pieces")
            #expect(store.opened == before.1 && store.features.darkRooms.lit == before.2, "\(label): what was opened and lit")
            #expect(StoreDriver.normalisedNotebook(store) == before.3, "\(label): notebook")
        }
        #expect(joins == 1, "the memo became whole once")
        let expected = try StoreWalkthrough.load("halley-lens").expected
        #expect(store.lastResult?.outcome == expected.outcome && store.lastResult?.stars == expected.stars)
        #expect(store.lastResult?.evidenceFound == 5 && store.lastResult?.evidenceTotal == 5)
    }

    /// The walkthrough console takes a piece the way a player does: it lights the room, opens the container
    /// and taps the piece.
    @Test func theWalkthroughConsoleTakesPieces() async throws {
        let store = try F.investigation()
        let file = ShellWalkthrough.File(caseID: F.caseID, staging: .init(containers: [F.middle.rawValue: F.chest]),
                                         moves: [], expected: nil)
        for piece in [F.foot, F.middle, F.top] {
            let move = try JSONDecoder().decode(ShellWalkthrough.Move.self,
                                                from: Data(#"{"move": "take", "evidence": "\#(piece.rawValue)"}"#.utf8))
            try await ShellWalkthrough.perform(move, file: file, store: store)
        }
        #expect(store.piecesInHand.map(\.id) == [F.foot, F.middle, F.top])
        #expect(store.hasTaken(F.memo) && store.opened == [F.chest] && store.features.darkRooms.dark(in: store).isEmpty)
        // An item is still taken as before.
        let item = try JSONDecoder().decode(ShellWalkthrough.Move.self, from: Data(#"{"move": "take", "evidence": "till-log"}"#.utf8))
        try await ShellWalkthrough.perform(item, file: file, store: store)
        #expect(store.hasTaken(EvidenceID(rawValue: "till-log")))
    }
}
