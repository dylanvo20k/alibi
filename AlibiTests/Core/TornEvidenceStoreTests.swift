// AlibiTests/Core/TornEvidenceStoreTests.swift
// Torn evidence through the store (docs/DECISIONS.md D33, D38), on The Ludgate Negative with a layout made
// from its staging: taking a piece, what the store publishes for the views, the room list's numbers, the
// moment an item becomes whole, and saves at every move of the walkthrough. Dark rooms are in
// AlibiTests/Scene/TornEvidenceDioramaTests.swift, where a built diorama has one.
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite("Torn evidence: the store", .serialized)
struct TornEvidenceStoreTests {
    static let id = "ludgate-negative"
    static let print = EvidenceID(rawValue: "depot-print")
    static let a = PieceID(rawValue: "print-piece-a")
    static let b = PieceID(rawValue: "print-piece-b")
    static let c = PieceID(rawValue: "print-piece-c")
    static let box = "spentTypeBox"

    /// A layout that says where the staging puts things: rooms, items, pieces and containers. No geometry.
    static func layout(_ entry: CatalogEntry) -> SceneLayout {
        let unit = SceneLayout.Box(center: .zero, size: [1, 1, 1])
        let staging = entry.walkthrough.staging
        let rooms = entry.file.meta.audio.rooms.keys.sorted().map { RoomID($0) }
        var layout = SceneLayout(bounds: unit, rooms: Dictionary(uniqueKeysWithValues: rooms.map { ($0, unit) }),
                                 suspects: [:], suspectRoom: [:],
                                 evidence: entry.evidenceRooms.mapValues { _ in unit },
                                 evidenceRoom: entry.evidenceRooms.mapValues { RoomID($0) },
                                 hidingPlace: unit, prizeHome: unit)
        layout.roomOrder = rooms
        layout.evidenceContainer = entry.containers
        layout.pieces = entry.pieceRooms.mapValues { _ in unit }
        layout.pieceRoom = entry.pieceRooms.mapValues { RoomID($0) }
        layout.pieceContainer = entry.pieceContainers
        for (hidden, container) in staging.containers {
            layout.containers[container] = unit
            layout.containerTitles[container] = staging.concealed[hidden]
            let room = staging.evidenceRooms[hidden] ?? staging.pieceRooms?[hidden]
            layout.containerRoom[container] = room.map { RoomID($0) }
        }
        return layout
    }

    struct Game {
        var store: GameStore
        var entry: CatalogEntry
        var feature: RecordingFeature
    }

    /// The case open in the investigation, with the staging's layout.
    func open(saves: any SaveStoring = MemorySaveStore(), investigating: Bool = true) throws -> Game {
        let entry = try Catalog.load(Self.id)
        let store = CoreFixtures.store(saves: saves)
        let feature = RecordingFeature()
        store.register(feature)
        store.start(entry.file)
        store.sceneLayout = Self.layout(entry)
        if investigating { store.beginInvestigation() }
        return Game(store: store, entry: entry, feature: feature)
    }

    func piece(_ id: PieceID, in file: CaseFile) throws -> EvidencePiece {
        try #require(file.evidence.flatMap { $0.pieces ?? [] }.first { $0.id == id })
    }

    // MARK: Taking

    @Test func aPieceIsTakenFreeOnceAndIsNotAnEntry() async throws {
        let game = try open()
        let store = game.store
        #expect(store.piecesInHand.isEmpty)
        #expect(store.tornProgress == [TornProgress(id: Self.print, found: 0, total: 3)])
        let questions = store.state?.questionsLeft

        store.take(piece: Self.a)
        let authored = try piece(Self.a, in: game.entry.file)
        #expect(store.piecesInHand == [PieceInHand(id: Self.a, item: Self.print, title: authored.title, fragment: authored.detail)])
        #expect(store.hasTaken(piece: Self.a) && !store.hasTaken(piece: Self.c))
        #expect(store.tornProgress == [TornProgress(id: Self.print, found: 1, total: 3)])
        #expect(store.tornProgress.first?.isWhole == false)
        #expect(store.notebook.isEmpty, "a piece is not a notebook entry")
        #expect(!store.hasTaken(Self.print) && store.evidenceProgress == (0, 11))
        #expect(store.state?.questionsLeft == questions, "taking a piece is free")
        #expect(store.lastJoin == nil)
        #expect(game.feature.count("evidenceTaken") == 0, "nothing was taken into the notebook")

        // Twice does nothing; it autosaves the first time.
        store.take(piece: Self.a)
        #expect(store.piecesInHand.map(\.id) == [Self.a])
        await store.flushSaves()
        #expect(store.hasSave(Self.id))
        #expect(store.makeSavedGame()?.state.foundPieces == [Self.a])
    }

    @Test func onlyAPieceOfTheCaseCanBeTakenAndOnlyWhileInvestigating() throws {
        let briefing = try open(investigating: false)
        briefing.store.take(piece: Self.a)
        #expect(briefing.store.piecesInHand.isEmpty, "not at the briefing")

        let store = try open().store
        for other in ["depot-print", "gloves", "print-piece-z", ""] { store.take(piece: PieceID(rawValue: other)) }
        #expect(store.piecesInHand.isEmpty && store.notebook.isEmpty)
        // The whole item is never taken in one step, and a piece's ID is not an item.
        store.take(Self.print)
        store.take(EvidenceID(rawValue: Self.a.rawValue))
        #expect(store.notebook.isEmpty && store.piecesInHand.isEmpty)
    }

    /// A concealed piece obeys its container: closed, it cannot be taken.
    @Test func aPieceInsideAClosedContainerIsRefused() throws {
        let game = try open()
        let store = game.store
        #expect(store.isConcealed(Self.b) && !store.isConcealed(Self.a))
        store.take(piece: Self.b)
        #expect(!store.hasTaken(piece: Self.b), "the box of spent type is shut")
        store.open(container: Self.box)
        #expect(!store.isConcealed(Self.b))
        #expect(game.feature.count("containerOpened") == 1)
        store.take(piece: Self.b)
        #expect(store.piecesInHand.map(\.id) == [Self.b])
    }

    // MARK: Whole

    @Test func theLastPieceMakesTheItemWholeAndSaysSoOnce() throws {
        let game = try open()
        let store = game.store
        store.open(container: Self.box)
        store.take(piece: Self.c)
        store.take(piece: Self.a)
        #expect(store.lastJoin == nil && store.notebook.isEmpty)
        #expect(store.tornProgress == [TornProgress(id: Self.print, found: 2, total: 3)])

        store.take(piece: Self.b)
        let entry = try #require(store.notebook.first)
        #expect(store.notebook.count == 1 && entry.content == .evidence(Self.print))
        #expect(store.lastJoin == PieceFind(piece: Self.b, item: Self.print, whole: entry))
        #expect(store.hasTaken(Self.print) && store.evidenceProgress == (1, 11), "the item counts once, when whole")
        #expect(store.tornProgress.first?.isWhole == true)
        #expect(store.piecesInHand.map(\.id) == [Self.c, Self.a, Self.b], "in the order found, and kept once whole")
        // Exactly what taking an item emits, once: the item's ID, as any feature hears it.
        #expect(game.feature.count("evidenceTaken") == 1 && game.feature.tally.takes == 1)
        // The entry reads as the whole item does.
        let whole = try #require(game.entry.file.evidence.first { $0.id == Self.print })
        #expect(store.title(for: entry) == whole.title && store.detail(for: entry) == whole.detail)

        for piece in [Self.a, Self.b, Self.c] { store.take(piece: piece) }
        store.take(Self.print)
        #expect(store.notebook.count == 1 && game.feature.count("evidenceTaken") == 1)
        #expect(store.piecesInHand.count == 3)
    }

    // MARK: The room list

    @Test func theRoomListCountsAPieceAsOneThingInItsRoom() throws {
        let game = try open()
        let store = game.store
        func count(_ room: String) -> [Int] {
            let progress = store.searchProgress(in: RoomID(room))
            return [progress.taken, progress.total]
        }
        // Editor's office: the proof, the dummy and the first scrap. Composing room: the schedule and the
        // second. Press hall: the blank scrap of newsprint and the third.
        #expect(count("editorsOffice") == [0, 3] && count("composingRoom") == [0, 2] && count("pressHall") == [0, 2])
        #expect(count("darkroom") == [0, 1] && count("newsroom") == [0, 3] && count("dispatchDock") == [0, 2])
        let rooms = try #require(store.sceneLayout?.orderedRooms)
        #expect(rooms.reduce(0) { $0 + store.searchProgress(in: $1).total } == 13, "ten whole items and three pieces")
        #expect(store.evidenceProgress == (0, 11), "the scene's count is items: the print once")

        store.take(piece: Self.a)
        store.take(EvidenceID(rawValue: "ad-dummy"))
        #expect(count("editorsOffice") == [2, 3])
        #expect(store.evidenceProgress == (1, 11))
        store.open(container: Self.box)
        store.take(piece: Self.b)
        store.take(piece: Self.c)
        #expect(count("composingRoom") == [1, 2] && count("pressHall") == [1, 2])
        #expect(store.evidenceProgress == (2, 11), "the dummy, and now the print")
        #expect(rooms.reduce(0) { $0 + store.searchProgress(in: $1).taken } == 4)

        // Without a layout nothing has a room: everything counts wherever it is asked for.
        store.sceneLayout = nil
        #expect(count("pressHall") == [4, 13])
    }

    // MARK: The Sergeant

    @Test func theSergeantIsToldWhereTheMissingPiecesLie() throws {
        let game = try open()
        let store = game.store
        var sites = store.pieceSites
        #expect(sites.rooms == [Self.a: "editors office", Self.b: "composing room", Self.c: "press hall"])
        #expect(sites.containers == [Self.b: "the box of spent type at the foot of the back stair"])
        #expect(sites.dark.isEmpty)
        store.take(piece: Self.a)
        sites = store.pieceSites
        #expect(sites.rooms.keys.sorted { $0.rawValue < $1.rawValue } == [Self.b, Self.c])

        // The answer for the concealed piece, in the words the store hands the Sergeant.
        let state = try #require(store.state)
        #expect(MonologuePlanner.tornLine(Self.b, strength: .answer, state: state, pieces: sites)
            == "A piece of what was torn up is in the composing room, inside the box of spent type "
            + "at the foot of the back stair. Open it and take the piece.")
        #expect(MonologuePlanner.tornLine(Self.c, strength: .nudge, state: state, pieces: sites)
            == "Something was torn up here. One of its three pieces is in hand.")
    }

    // MARK: Saves

    struct Outcome: Equatable {
        var notebook: [String]
        var pieces: [PieceID]
        var questionsLeft: [SuspectID: Int]
        var tally: RecordingFeature.Tally
        var result: CaseResult?
    }

    /// One run of the walkthrough. With `interrupt`, the store is thrown away after every move and a new one
    /// resumes from disk; what is in hand is compared across each resume.
    func run(interrupt: Bool) async throws -> Outcome {
        let saves = FileSaveStore(directory: CoreFixtures.directory())
        defer { try? FileManager.default.removeItem(at: saves.directory) }
        var game = try open(saves: saves)
        let file = game.entry.file
        let walkthrough = try StoreWalkthrough.load(Self.id)
        for (index, move) in walkthrough.moves.enumerated() {
            let label = "\(Self.id) move \(index + 1) (\(move.move))"
            try await StoreDriver.play(move, on: game.store, label: label)
            guard interrupt, move.move != "accuse" else { continue }
            await game.store.flushSaves()
            let before = (StoreDriver.normalisedNotebook(game.store), game.store.piecesInHand, game.store.tornProgress,
                          game.store.opened, game.store.state?.questionsLeft)
            let store = CoreFixtures.store(saves: saves)
            let feature = RecordingFeature()
            store.register(feature)
            #expect(store.resumeSave(of: file), "\(label): did not resume")
            store.sceneLayout = Self.layout(game.entry)
            await store.mindsReady?.value
            game = Game(store: store, entry: game.entry, feature: feature)
            #expect(store.phase == .investigation, "\(label)")
            #expect(StoreDriver.normalisedNotebook(store) == before.0, "\(label): notebook changed")
            #expect(store.piecesInHand == before.1, "\(label): the pieces in hand changed")
            #expect(store.tornProgress == before.2, "\(label): the count of pieces changed")
            #expect(store.opened == before.3, "\(label): containers changed")
            #expect(store.state?.questionsLeft == before.4, "\(label): questions changed")
            #expect(store.lastJoin == nil, "\(label): a resume is not the moment an item becomes whole")
            // Nothing in hand can be taken again, and the item is whole exactly when its three pieces are.
            for piece in store.piecesInHand { store.take(piece: piece.id) }
            #expect(store.piecesInHand == before.1 && feature.count("evidenceTaken") == 0, "\(label)")
            #expect(store.hasTaken(Self.print) == (store.piecesInHand.count == 3), "\(label)")
        }
        await game.store.flushSaves()
        #expect(saves.loadGame(caseID: Self.id, revision: file.meta.revision) == nil, "a save was left after the verdict")
        return Outcome(notebook: StoreDriver.normalisedNotebook(game.store), pieces: game.store.piecesInHand.map(\.id),
                       questionsLeft: game.store.state?.questionsLeft ?? [:], tally: game.feature.tally,
                       result: game.store.lastResult)
    }

    @Test func piecesSurviveSaveAndResumeAfterEveryMove() async throws {
        let straight = try await run(interrupt: false)
        let interrupted = try await run(interrupt: true)
        #expect(straight.notebook == interrupted.notebook)
        #expect(straight.pieces == interrupted.pieces && straight.pieces == [Self.a, Self.b, Self.c])
        #expect(straight.questionsLeft == interrupted.questionsLeft)
        #expect(straight.result == interrupted.result)
        // The walkthrough takes eight items one by one (it leaves the two decoys) and makes the print whole:
        // nine takes, the three pieces not among them.
        #expect(straight.tally.takes == 9)
        let expected = try StoreWalkthrough.load(Self.id).expected
        #expect(straight.result?.outcome == expected.outcome && straight.result?.stars == expected.stars)
        #expect(straight.result?.evidenceFound == straight.result?.evidenceTotal)
    }

    /// A save with one piece in hand, read back as the game it was.
    @Test func aSaveKeepsThePiecesInTheOrderFound() async throws {
        let saves = MemorySaveStore()
        let game = try open(saves: saves)
        game.store.take(piece: Self.c)
        game.store.take(piece: Self.a)
        await game.store.flushSaves()
        let saved = try #require(saves.loadGame(caseID: Self.id, revision: game.entry.file.meta.revision))
        #expect(saved.state.foundPieces == [Self.c, Self.a])
        #expect(saved.state.notebook.isEmpty && saved.phase == .investigation)

        let resumed = CoreFixtures.store(saves: saves)
        #expect(resumed.resumeSave(of: game.entry.file))
        #expect(resumed.piecesInHand.map(\.id) == [Self.c, Self.a])
        #expect(resumed.tornProgress == [TornProgress(id: Self.print, found: 2, total: 3)])
        #expect(resumed.lastJoin == nil)
    }
}
