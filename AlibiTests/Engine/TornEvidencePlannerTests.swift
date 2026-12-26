// AlibiTests/Engine/TornEvidencePlannerTests.swift
// Torn evidence in play (docs/DECISIONS.md D38): the planner finds a torn item piece by piece, with the
// rooms, containers and dark rooms of its pieces, and the Sergeant words a piece without ever saying what
// the whole will show. The bundled case with a torn item is played blindly in CaseCatalogTests and
// SergeantCampaignTests.
import Foundation
import Testing
@testable import Alibi

// MARK: - Planner

@MainActor
@Suite("Torn evidence: planner")
struct TornPlannerTests {
    typealias T = TornCase
    typealias M = MiniCase

    static let rooms: [PieceID: String] = [T.top: "hall", T.middle: "study", T.bottom: "cellar"]

    /// Only the means and the opportunity prove this case, so the note is needed.
    static func needsTheNote() -> CaseFile {
        var c = T.make()
        c.solution.requiredProof.removeAll { $0.id == .motive }
        return c
    }

    static func staged(_ c: CaseFile, rooms: [EvidenceID: String] = [:], containers: [String: String] = [:],
                       pieceRooms: [PieceID: String] = TornPlannerTests.rooms) -> CatalogEntry {
        CatalogEntry(file: c, walkthrough: Walkthrough(
            caseID: c.id,
            staging: .init(evidenceRooms: Dictionary(uniqueKeysWithValues: rooms.map { ($0.rawValue, $1) }), concealed: [:],
                           containers: containers,
                           prize: .init(name: "", home: "", hidden: "", container: "", containerID: ""),
                           pieceRooms: Dictionary(uniqueKeysWithValues: pieceRooms.map { ($0.rawValue, $1) })),
            pending: [], moves: [], expected: .init(outcome: .solved, groups: [], stars: 0)))
    }

    static func finds(_ plan: [PlanStep]) -> [PlanStep] {
        plan.filter {
            switch $0 {
            case .light, .search, .open: true
            default: false
            }
        }
    }

    /// One search per piece, in the case's order of pieces, before the item is used; then the item is whole.
    @Test func aTornItemIsFoundPieceByPiece() async throws {
        let c = Self.needsTheNote()
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:], pieceRooms: Self.rooms))
        #expect(Self.finds(plan) == [.search(room: "hall"), .search(room: "study"), .search(room: "cellar")])
        let lastFind = try #require(plan.lastIndex(of: .search(room: "cellar")))
        let use = try #require(plan.firstIndex(of: .present(.evidence(T.note), to: M.ada)))
        #expect(lastFind < use, "every piece is in hand before the item is shown")

        let game = EngineHarness(c)
        let result = try await CatalogPlayer.execute(plan, entry: Self.staged(c), on: game)
        #expect(result.outcome == .solved)
        #expect(result.questions == SolutionPlanner.cost(of: plan))
        #expect(game.state.foundPieces == T.pieces)
        #expect(T.entries(of: T.note, in: game.state).count == 1)
    }

    /// Finding is free: the torn case costs the questions of the same case with the note in hand.
    @Test func piecesCostNoQuestions() throws {
        var plain = M.make()
        plain.solution.requiredProof.removeAll { $0.id == .motive }
        let whole = try #require(SolutionPlanner.plan(caseFile: plain, evidenceRooms: [:]))
        let torn = try #require(SolutionPlanner.plan(caseFile: Self.needsTheNote(), evidenceRooms: [:], pieceRooms: Self.rooms))
        #expect(SolutionPlanner.cost(of: torn) == SolutionPlanner.cost(of: whole))
        #expect(SolutionPlanner.questions(in: torn) == SolutionPlanner.questions(in: whole))
        #expect(torn.filter(\.costsQuestion) == whole.filter(\.costsQuestion))
    }

    /// A piece that is not needed is not fetched: the cheapest route of the three-group case avoids the note.
    @Test func aTornItemTheRouteDoesNotNeedIsLeftWhereItLies() throws {
        let plan = try #require(SolutionPlanner.plan(caseFile: T.make(), evidenceRooms: [:], pieceRooms: Self.rooms))
        #expect(Self.finds(plan).isEmpty)
        #expect(!plan.contains(.present(.evidence(T.note), to: M.ada)))
    }

    /// A concealed piece is behind its container: the plan opens it and does not search the room for it.
    @Test func aConcealedPieceIsTakenByOpeningItsContainer() async throws {
        let c = Self.needsTheNote()
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:], pieceRooms: Self.rooms,
                                                     pieceContainers: [T.middle: "tin"]))
        #expect(Self.finds(plan) == [.search(room: "hall"), .open(container: "tin", room: "study"), .search(room: "cellar")])
        let game = EngineHarness(c)
        let entry = Self.staged(c, containers: ["note-middle": "tin"])
        let result = try await CatalogPlayer.execute(plan, entry: entry, on: game)
        #expect(result.outcome == .solved && game.state.foundPieces == T.pieces)
        #expect(!plan.contains(.search(room: "study")), "nothing lies in the open in the study")
    }

    /// A search takes the items and the pieces of a room together, and an opening what its container holds.
    @Test func oneSearchTakesTheItemsAndThePiecesOfARoom() async throws {
        var c = Self.needsTheNote()
        let ticket = EvidenceID(rawValue: "ticket"), stub = EvidenceID(rawValue: "stub")
        for index in c.evidence.indices where [ticket, stub].contains(c.evidence[index].id) {
            c.evidence[index].availableAtStart = false
        }
        let rooms = [ticket: "hall", stub: "study"]
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: rooms, containers: [stub: "tin"],
                                                     pieceRooms: Self.rooms, pieceContainers: [T.middle: "tin"]))
        // The ticket and the first scrap share the hall; the stub (not needed here) shares the tin.
        #expect(plan.filter { $0 == .search(room: "hall") }.count == 1)
        #expect(Self.finds(plan) == [.search(room: "hall"), .open(container: "tin", room: "study"), .search(room: "cellar")])
        let game = EngineHarness(c)
        let entry = Self.staged(c, rooms: rooms, containers: ["stub": "tin", "note-middle": "tin"])
        let result = try await CatalogPlayer.execute(plan, entry: entry, on: game)
        #expect(result.outcome == .solved)
        #expect(game.state.hasCollected(ticket) && game.state.hasCollected(stub) && game.state.hasCollected(T.note))
    }

    /// Pieces obey dark rooms exactly as items do: the lamp is lit, for free, before the room is searched.
    @Test func piecesInADarkRoomWaitForTheLamp() throws {
        let c = Self.needsTheNote()
        let lit = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:], pieceRooms: Self.rooms))
        let dark = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:], darkRooms: ["study", "attic"],
                                                     pieceRooms: Self.rooms, pieceContainers: [T.middle: "tin"]))
        #expect(Self.finds(dark) == [.search(room: "hall"), .light(room: "study"), .open(container: "tin", room: "study"),
                                     .search(room: "cellar")])
        #expect(SolutionPlanner.cost(of: dark) == SolutionPlanner.cost(of: lit))
        #expect(!dark.contains(.light(room: "attic")), "a dark room with nothing wanted in it is left dark")
    }

    /// With some pieces found the item is still to be found, and only the rooms of the missing pieces are
    /// visited; whole, it is in hand. A room given for the torn item itself counts for nothing.
    @Test func thePlannerReadsTheItemAsHeldOnlyWhenWhole() throws {
        let c = Self.needsTheNote()
        var state = GameState(caseFile: c)
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: T.middle)
        #expect(!PlannerStart(caseFile: c, state: state, minds: [:], findable: []).collected.contains(T.note))
        #expect(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [:]) == nil,
                "the missing piece has no room, and the item is not whole")
        #expect(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [T.note: "study"]) == nil,
                "a room for the torn item itself is no room for its missing piece")
        #expect(SolutionPlanner.findable(caseFile: c, state: state, evidenceRooms: [T.note: "study"], pieceRooms: [:]).isEmpty)
        let partial = try #require(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [:],
                                                        pieceRooms: [T.bottom: "cellar"]))
        #expect(Self.finds(partial) == [.search(room: "cellar")])

        _ = state.collect(piece: T.bottom)
        #expect(PlannerStart(caseFile: c, state: state, minds: [:], findable: []).collected.contains(T.note))
        let whole = try #require(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [:]))
        #expect(Self.finds(whole).isEmpty)
        #expect(SolutionPlanner.cost(of: whole) == SolutionPlanner.cost(of: partial))
    }

    /// A walkthrough takes pieces by their own IDs with the ordinary `take` move.
    @Test func aWalkthroughTakesPiecesByID() async throws {
        let c = Self.needsTheNote()
        let moves = try JSONDecoder().decode([Walkthrough.Move].self, from: Data("""
        [{"move": "take", "evidence": "note-bottom"}, {"move": "take", "evidence": "note-top"},
         {"move": "take", "evidence": "note-middle"}]
        """.utf8))
        var entry = Self.staged(c)
        entry.walkthrough.moves = moves
        let game = EngineHarness(c)
        var whole: [Bool] = []
        try await CatalogPlayer.play(entry, on: game) { _ in whole.append(game.state.hasCollected(T.note)) }
        #expect(whole == [false, false, true])
        #expect(game.state.foundPieces == [T.bottom, T.top, T.middle])
    }

    /// The bundled torn item: the plan reaches every piece where the staging puts it, and nothing is listed
    /// for the item itself.
    @Test func theLudgatePrintIsPlannedThroughItsThreeRooms() async throws {
        let entry = try Catalog.load("ludgate-negative")
        #expect(entry.walkthrough.staging.evidenceRooms["depot-print"] == nil)
        let plan = try #require(SolutionPlanner.plan(caseFile: entry.file, evidenceRooms: entry.evidenceRooms,
                                                     containers: entry.containers, pieceRooms: entry.pieceRooms,
                                                     pieceContainers: entry.pieceContainers))
        let print = EvidenceID(rawValue: "depot-print")
        guard plan.contains(where: { if case .present(.evidence(print), _) = $0 { true } else { false } }) else {
            Issue.record("the cheapest route of case 7 shows the whole print: \(plan)")
            return
        }
        let wanted: [PlanStep] = [.search(room: "editorsOffice"), .open(container: "spentTypeBox", room: "composingRoom"),
                                  .search(room: "pressHall")]
        #expect(Self.finds(plan).filter(wanted.contains) == wanted, "the pieces in the order of the walk: \(plan)")
        // Without the pieces' rooms the print cannot be found, and the route goes another way or not at all.
        let blind = SolutionPlanner.plan(caseFile: entry.file, evidenceRooms: entry.evidenceRooms, containers: entry.containers)
        #expect(blind?.contains { if case .present(.evidence(print), _) = $0 { true } else { false } } != true)
    }
}

// MARK: - The Sergeant

@Suite("Torn evidence: the Sergeant")
struct TornSergeantTests {
    typealias T = TornCase
    typealias M = MiniCase

    /// Only the means proves this case, so the route begins with the pieces of the note.
    static func startsWithTheNote() -> CaseFile {
        var c = T.make()
        c.solution.requiredProof.removeAll { $0.id != .means }
        c.solution.groupsNeededToSolve = 1
        return c
    }

    static let sites = PieceSites(rooms: [T.top: "hall", T.middle: "study", T.bottom: "cellar"],
                                  containers: [T.middle: "the biscuit tin"])

    static func pieces(in route: [HintStep]) -> [PieceID] {
        route.compactMap { if case .piece(let id) = $0 { id } else { nil } }
    }

    /// What the torn item and its pieces say: the Sergeant uses none of it. (The item's title is left out
    /// here only because this fixture calls it "The note", which is inside "the notebook"; the bundled case
    /// is held to its title too, in SergeantCampaignTests.)
    static func secrets(_ c: CaseFile) -> [String] {
        let note = c.evidence.first { $0.id == T.note }
        return [note?.detail].compactMap { $0 } + (note?.pieces ?? []).flatMap { [$0.title, $0.detail] }
            + ["scrap", "greeting", "signature", "Dear B", "the sum"]
    }

    @Test func theRouteTakesTheMissingPiecesInOrderBeforeItUsesTheItem() throws {
        let c = Self.startsWithTheNote()
        var state = GameState(caseFile: c)
        let route = try #require(HintRoute.plan(caseFile: c, state: state))
        #expect(Self.pieces(in: route) == T.pieces)
        #expect(!route.contains(.search(T.note)), "a torn item is never one find")
        let last = try #require(route.lastIndex(of: .piece(T.bottom)))
        let use = try #require(route.firstIndex(of: .present(.evidence(T.note), to: M.ada)))
        #expect(last < use)
        #expect(HintRoute.cost(of: route) == HintRoute.cost(of: route.filter { if case .piece = $0 { false } else { true } }),
                "a piece costs no question")

        _ = state.collect(piece: T.middle)
        #expect(Self.pieces(in: try #require(HintRoute.plan(caseFile: c, state: state))) == [T.top, T.bottom])
        _ = state.collect(piece: T.top)
        _ = state.collect(piece: T.bottom)
        let whole = try #require(HintRoute.plan(caseFile: c, state: state))
        #expect(Self.pieces(in: whole).isEmpty && !whole.contains(.search(T.note)))
        #expect(whole.contains(.present(.evidence(T.note), to: M.ada)))
    }

    /// D38. A nudge: something was torn up, and how many pieces are in hand.
    @Test func aNudgeSaysSomethingWasTornUpAndHowManyPiecesAreInHand() throws {
        let c = Self.startsWithTheNote()
        var state = GameState(caseFile: c)
        var lines: [String] = []
        for piece in [T.middle, T.top] {
            let brief = MonologuePlanner.brief(caseFile: c, state: state, strength: .nudge, pieces: Self.sites)
            #expect(brief.lead == .lookAgain && brief.strength == .nudge && !brief.isFree)
            lines.append(try #require(brief.tornLine))
            _ = state.collect(piece: piece)
        }
        lines.append(try #require(MonologuePlanner.brief(caseFile: c, state: state, strength: .nudge, pieces: Self.sites).tornLine))
        #expect(lines == ["Something was torn up here. None of its three pieces is in hand yet.",
                          "Something was torn up here. One of its three pieces is in hand.",
                          "Something was torn up here. Two of its three pieces are in hand."])
        for line in lines {
            #expect(MonologueGuard.staysVague(line, caseFile: c))
            #expect(!["hall", "study", "cellar", "tin"].contains { line.contains($0) }, "a nudge names no place: \(line)")
        }
        #expect(MonologuePlanner.piecesInHand(3, of: 4) == "Three of its four pieces are in hand.")
        #expect(MonologuePlanner.piecesInHand(0, of: 2) == "None of its two pieces is in hand yet.")
    }

    /// A direction: the room of a missing piece. An answer: where in that room, the container if any.
    @Test func aDirectionNamesTheRoomAndAnAnswerWhereInIt() throws {
        let c = Self.startsWithTheNote()
        var state = GameState(caseFile: c)
        var direction = MonologuePlanner.brief(caseFile: c, state: state, strength: .direction, pieces: Self.sites)
        #expect(direction.lead == .searchRoom(room: "hall"))
        #expect(direction.tornLine == "A piece of what was torn up is in the hall.")
        var answer = MonologuePlanner.brief(caseFile: c, state: state, strength: .answer, pieces: Self.sites)
        #expect(answer.lead == .take(item: MonologuePlanner.tornPieceName, room: "hall") && answer.strength == .answer)
        #expect(answer.tornLine == "A piece of what was torn up lies in the open in the hall. Take it.")

        _ = state.collect(piece: T.top)
        direction = MonologuePlanner.brief(caseFile: c, state: state, strength: .direction, pieces: Self.sites)
        #expect(direction.lead == .searchRoom(room: "study"))
        #expect(direction.tornLine == "A piece of what was torn up is in the study.")
        #expect(direction.tornLine?.contains("tin") == false, "a direction names the room and no more")
        answer = MonologuePlanner.brief(caseFile: c, state: state, strength: .answer, pieces: Self.sites)
        #expect(answer.tornLine == "A piece of what was torn up is in the study, inside the biscuit tin. Open it and take the piece.")

        // Without the diorama's rooms he can still say that a piece is missing.
        let bare = MonologuePlanner.brief(caseFile: c, state: state, strength: .direction)
        #expect(bare.lead == .searchRoom(room: nil))
        #expect(bare.tornLine == "A piece of what was torn up is still out in the rooms.")
    }

    /// Whatever the voice makes of the lead, the pointer is the Sergeant's own line, and neither it nor
    /// anything the voice is given says what the whole will show.
    @Test func heNeverSaysWhatTheWholeWillShow() throws {
        let c = Self.startsWithTheNote()
        var state = GameState(caseFile: c)
        _ = state.collect(piece: T.top)
        let secrets = Self.secrets(c)
        for strength in [HintStrength.nudge, .direction, .answer] {
            let brief = MonologuePlanner.brief(caseFile: c, state: state, strength: strength, pieces: Self.sites)
            let line = try #require(brief.tornLine)
            let thought = brief.settled(ScriptedMonologue.thought(for: brief, hintNumber: 1))
            #expect(thought.nudge == line && thought.darkRoom == nil && thought.strength == strength)
            for text in [line, brief.lead.plainText, brief.sourceText, thought.recap, thought.nudge] + brief.lead.anchors {
                for secret in secrets {
                    #expect(!text.localizedCaseInsensitiveContains(secret), "\(strength): \"\(secret)\" in \"\(text)\"")
                }
            }
        }
    }

    /// Pieces obey dark rooms as items do: the thought only says the room is dark, and it is free (D35).
    @Test func aPieceInADarkRoomGetsTheDarkRoomLine() throws {
        let c = Self.startsWithTheNote()
        let state = GameState(caseFile: c)
        var sites = Self.sites
        sites.dark = [T.top: "hall"]
        #expect(HintRoute.darkRoom(before: .piece(T.top), darkRooms: [:], darkPieces: sites.dark) == "hall")
        #expect(HintRoute.darkRoom(before: .piece(T.middle), darkRooms: [:], darkPieces: sites.dark) == nil)
        #expect(HintRoute.darkRoomAhead(caseFile: c, state: state, darkRooms: [:], darkPieces: sites.dark) == "hall")
        for strength in [HintStrength.nudge, .direction, .answer] {
            let brief = MonologuePlanner.brief(caseFile: c, state: state, strength: strength, pieces: sites)
            #expect(brief.darkRoom == "hall" && brief.isFree && brief.tornLine == nil, "\(strength)")
            #expect(brief.strength != .answer)
            let thought = brief.settled(ScriptedMonologue.thought(for: brief, hintNumber: 1))
            #expect(thought.nudge == "The hall is still dark. Light its lamp first.")
        }
    }

    /// Once the item is whole, and for every step that is not a piece, the thought is the voice's own.
    @Test func otherStepsAreWordedAsBefore() throws {
        let c = Self.startsWithTheNote()
        var state = GameState(caseFile: c)
        T.pieces.forEach { _ = state.collect(piece: $0) }
        for strength in [HintStrength.nudge, .direction, .answer] {
            let brief = MonologuePlanner.brief(caseFile: c, state: state, strength: strength, pieces: Self.sites)
            #expect(brief.tornLine == nil && brief.darkRoom == nil)
            let thought = ScriptedMonologue.thought(for: brief, hintNumber: 1)
            #expect(brief.settled(thought) == thought)
        }
        // A case with no torn item never gets the line.
        let plain = try EngineFixtures.shippedHalley()
        let brief = MonologuePlanner.brief(caseFile: plain, state: GameState(caseFile: plain), strength: .direction,
                                           pieces: Self.sites)
        #expect(brief.tornLine == nil)
    }

    /// At the very start of a case nothing is in hand: the first nudge is to look around, and says no more.
    @Test func theFirstNudgeOfACaseIsStillToLookAround() throws {
        let file = try CaseRepository().loadCase(id: "ludgate-negative")
        var state = GameState(caseFile: file)
        let fresh = MonologuePlanner.brief(caseFile: file, state: state, strength: .nudge)
        #expect(fresh.lead == .firstLook && fresh.tornLine == nil)
        // With one scrap in hand it is no longer the first look, though the notebook is still empty.
        _ = state.collect(piece: PieceID(rawValue: "print-piece-a"))
        #expect(state.notebook.isEmpty)
        #expect(MonologuePlanner.lead(caseFile: file, state: state, strength: .nudge) != .firstLook)
    }
}
