// AlibiTests/DarkRooms/DarkRoomsPlannerTests.swift
// Dark rooms for the planner and the Sergeant (D26): lighting a lamp is a free step before the first take in
// that room, and a hint for an item in a dark room names the room, never the item.
import Foundation
import Testing
@testable import Alibi

@Suite struct DarkRoomsPlannerTests {
    typealias M = MiniCase

    static func index(of step: PlanStep, in plan: [PlanStep]) -> Int? { plan.firstIndex(of: step) }

    static func isLight(_ step: PlanStep) -> Bool { if case .light = step { true } else { false } }

    @Test func thePlanLightsARoomBeforeItsFirstTakeAndCostsTheSame() throws {
        var c = M.make()
        for i in c.evidence.indices { c.evidence[i].availableAtStart = false }
        let rooms: [EvidenceID: String] = [EvidenceID(rawValue: "note"): "hall", EvidenceID(rawValue: "ticket"): "study",
                                           EvidenceID(rawValue: "stub"): "study", EvidenceID(rawValue: "vase"): "hall"]
        let containers = [EvidenceID(rawValue: "note"): "drawer"]
        let plain = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: rooms, containers: containers))
        #expect(!plain.contains(where: Self.isLight), "no dark rooms, no light step")

        let dark = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: rooms, containers: containers,
                                                     darkRooms: ["hall", "study", "cellar"]))
        #expect(SolutionPlanner.cost(of: dark) == SolutionPlanner.cost(of: plain), "lighting is free")
        #expect(dark.filter { !Self.isLight($0) } == plain, "with every room dark alike, the route is the same one")
        #expect(!dark.contains(.light(room: "cellar")), "a room the route never enters is left alone")

        // Every room the route takes from is lit once, before the first search or opening there.
        var lit = Set<String>()
        var took = false
        for step in dark {
            switch step {
            case .light(let room):
                #expect(lit.insert(room).inserted, "\(room) lit twice")
            case .search(let room), .open(_, let room):
                took = true
                #expect(lit.contains(room), "\(step) before the lamp of \(room)")
            default:
                break
            }
        }
        #expect(took && !lit.isEmpty)
        // The free steps still come first.
        let free = dark.prefix { !$0.costsQuestion && $0 != .accuse && $0.suspect == nil }
        #expect(dark.dropFirst(free.count).allSatisfy { !Self.isLight($0) })
    }

    @Test func onlyRoomsStillDarkAreLit() throws {
        var c = M.make()
        for i in c.evidence.indices { c.evidence[i].availableAtStart = false }
        let rooms: [EvidenceID: String] = [EvidenceID(rawValue: "note"): "hall", EvidenceID(rawValue: "ticket"): "study",
                                           EvidenceID(rawValue: "stub"): "study", EvidenceID(rawValue: "vase"): "hall"]
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: rooms, darkRooms: ["study"]))
        for step in plan {
            if case .light(let room) = step { #expect(room == "study") }
        }
        // Something already in the notebook needs no lamp.
        var state = GameState(caseFile: c)
        for item in c.evidence { _ = state.collect(item.id) }
        let holding = try #require(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: rooms,
                                                        darkRooms: ["hall", "study"]))
        #expect(!holding.contains(where: Self.isLight))
    }

    @Test func theLightStepIsFreeAndCodes() throws {
        let step = PlanStep.light(room: "boathouse")
        #expect(!step.costsQuestion && step.suspect == nil)
        #expect(SolutionPlanner.cost(of: [step, .search(room: "boathouse"), .accuse]) == 0)
        #expect(try JSONDecoder().decode([PlanStep].self, from: JSONEncoder().encode([step])) == [step])
    }

    /// The Halley Lens with the archive and the gift shop dark, as the debug switch stages it.
    @Test func aShippedCasePlansThroughDarkRooms() throws {
        let file = try EngineFixtures.shippedHalley()
        let layout = try #require(DioramaCatalog.blueprint(for: file)).layout
        let rooms = layout.evidenceRoom.mapValues(\.rawValue)
        let plain = try #require(SolutionPlanner.plan(caseFile: file, evidenceRooms: rooms))
        let dark = try #require(SolutionPlanner.plan(caseFile: file, evidenceRooms: rooms, darkRooms: ["archive", "giftShop"]))
        #expect(SolutionPlanner.cost(of: dark) == SolutionPlanner.cost(of: plain))
        // Among routes that cost the same, the shorter one wins, so the plan lights no more lamps than it must:
        // here it reads the key log in the lit key nook where the plain plan reads the till log in the gift shop.
        #expect(dark.filter(Self.isLight) == [.light(room: "archive")])
        for room in ["archive", "giftShop"] {
            guard let search = Self.index(of: .search(room: room), in: dark) else { continue }
            let light = try #require(Self.index(of: .light(room: room), in: dark), "\(room) is searched in the dark")
            #expect(light < search)
        }
        #expect(dark.contains(where: Self.isLight))
    }

    // MARK: The Sergeant

    @Test func theHintForAnItemInADarkRoomNamesTheRoomNotTheItem() throws {
        let file = try EngineFixtures.shippedHalley()
        let state = GameState(caseFile: file)
        let first = try #require(HintRoute.plan(caseFile: file, state: state)?.first)
        guard case .search(let item) = first else {
            Issue.record("the route of a fresh game starts with something to take, not \(first)")
            return
        }
        let title = MonologuePlanner.itemName(.evidence(item), in: file)
        let rooms = [item: "archive"]
        #expect(HintRoute.darkRoom(before: first, darkRooms: rooms) == "archive")
        #expect(HintRoute.darkRoomAhead(caseFile: file, state: state, darkRooms: rooms) == "archive")

        for strength in [HintStrength.nudge, .direction, .answer] {
            let brief = MonologuePlanner.brief(caseFile: file, state: state, strength: strength, rooms: rooms,
                                               darkRooms: rooms)
            #expect(brief.darkRoom == "archive" && brief.isFree, "\(strength)")
            #expect(brief.strength <= max(strength, .nudge) && brief.strength != .answer, "\(strength): never an answer")
            #expect(!brief.lead.plainText.contains(title) && !brief.lead.anchors.contains(title), "\(strength)")
            #expect(!brief.sourceText.contains(title), "\(strength): the voice is never told the item")
            let thought = brief.settled(ScriptedMonologue.thought(for: brief, hintNumber: 1))
            #expect(thought.nudge == "The archive is still dark. Light its lamp first.", "\(strength)")
            #expect(!thought.nudge.contains(title) && !thought.recap.contains(title))
            #expect(thought.darkRoom == "archive" && thought.strength == brief.strength)
        }
        #expect(MonologuePlanner.darkRoomLine("boathouse") == "The boathouse is still dark. Light its lamp first.")
    }

    @Test func onceTheLampIsLitTheHintIsTheOrdinaryOne() throws {
        let file = try EngineFixtures.shippedHalley()
        let state = GameState(caseFile: file)
        let first = try #require(HintRoute.plan(caseFile: file, state: state)?.first)
        guard case .search(let item) = first else { return }
        let title = MonologuePlanner.itemName(.evidence(item), in: file)
        // The dark room is somewhere else: it is not in the way of this step.
        let other = try #require(file.evidence.first { $0.id != item }?.id)
        let elsewhere: [[EvidenceID: String]] = [[:], [other: "gift shop"]]
        for darkRooms in elsewhere {
            let answer = MonologuePlanner.brief(caseFile: file, state: state, strength: .answer, rooms: [item: "archive"],
                                                darkRooms: darkRooms)
            #expect(answer.darkRoom == nil && !answer.isFree)
            #expect(answer.lead == .take(item: title, room: "archive"))
            let thought = ScriptedMonologue.thought(for: answer, hintNumber: 1)
            #expect(answer.settled(thought) == thought, "an ordinary thought is the voice's own")
        }
        // A step that takes nothing is never blocked by the dark.
        let suspect = try #require(file.suspects.first?.id), topic = try #require(file.topics.first?.id)
        #expect(HintRoute.darkRoom(before: .ask(suspect, topic), darkRooms: [item: "archive"]) == nil)
        #expect(HintRoute.darkRoom(before: .search(item), darkRooms: [:]) == nil)
    }
}
