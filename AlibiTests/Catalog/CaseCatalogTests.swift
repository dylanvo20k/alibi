// AlibiTests/Catalog/CaseCatalogTests.swift
// Every bundled case, checked by the validator (structure, the authoring rules of PLAN-GAME 5.3 and its
// row of the difficulty table, 2.2), against its staging, its own walkthrough and the planner's route.
// Content comes from content/cases/*.py through scripts/build_cases.py, which runs mirrors of the same
// rules while authoring; these tests are the binding copy. Owned by ENG.
import Foundation
import Testing
@testable import Alibi

@MainActor
struct CaseCatalogTests {
    /// Campaign order, as PLAN-GAME section 3 names the cases.
    static let campaign = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup",
                           "ludgate-negative"]

    @Test func catalogIsTheCampaignInOrder() throws {
        let ids = Catalog.ids()
        let present = Self.campaign.filter(ids.contains)
        #expect(Set(ids) == Set(present), "a bundled case is not in the campaign: \(ids)")
        #expect(present == Array(Self.campaign.prefix(present.count)), "the campaign has a gap: \(present)")
        for (index, id) in present.enumerated() {
            let entry = try Catalog.load(id)
            #expect(entry.file.meta.order == index + 1, "\(id) has order \(entry.file.meta.order)")
            #expect(entry.walkthrough.caseID == id)
            #expect(entry.file.meta.isTutorial == (index == 0))
        }
    }

    /// Waivers the owner has accepted (docs/specs/ENG-engine.md, section 9). Anything else pending fails.
    static let acceptedWaivers: [String: Set<String>] = ["halley-lens": ["unused:display-case"]]

    @Test(arguments: Catalog.ids())
    func auditsCleanWithOnlyAcceptedWaivers(_ id: String) throws {
        let entry = try Catalog.load(id)
        let pending = Set(entry.walkthrough.pending)
        #expect(pending.isSubset(of: Self.acceptedWaivers[id] ?? []), "\(id): waivers left: \(pending)")
        let errors = CaseValidator().audit(entry.file, discoverable: entry.discoverable, waivers: pending)
        #expect(errors.isEmpty, "\(id): \(errors)")
        #expect(CaseValidator().validate(entry.file, discoverable: entry.discoverable).isEmpty)
        #expect(entry.file.evidence.allSatisfy { !$0.availableAtStart }, "\(id): items are found in the scene, not given")
    }

    @Test(arguments: Catalog.ids())
    func measuresItsDifficultyRow(_ id: String) throws {
        let entry = try Catalog.load(id)
        let row = try #require(DifficultyRow.campaign[entry.file.meta.order], "no row for order \(entry.file.meta.order)")
        let m = try #require(CaseValidator().measure(entry.file, discoverable: entry.discoverable), "\(id) cannot be solved")
        // The validator compares every knob; these restate the ones the plan calls out by name.
        #expect(m.chainDepth == row.chainDepth, "\(id): chain depth \(m.chainDepth)")
        if let deep = row.deepGroups { #expect(m.deepGroups == deep, "\(id): \(m.deepGroups) groups at depth \(m.chainDepth)") }
        #expect(m.guarded == row.guarded && m.guardedRequired == row.guardedRequired, "\(id): guarded \(m.guarded) (\(m.guardedRequired))")
        #expect(m.freeConflicts == row.freeConflicts, "\(id): \(m.freeConflicts) free clock conflicts")
        #expect(entry.walkthrough.staging.concealed.count == row.concealed, "\(id): concealed")
        let cheapest = try #require(m.cheapest)
        #expect(Double(entry.file.meta.parQuestions) >= CaseValidator.parSlack * Double(cheapest), "\(id): par vs \(cheapest)")
    }

    @Test(arguments: Catalog.ids())
    func stagingPlacesEverythingOnce(_ id: String) throws {
        let entry = try Catalog.load(id)
        let staging = entry.walkthrough.staging
        let rooms = Set(entry.file.meta.audio.rooms.keys)
        // A torn item has no place of its own (D38): its pieces do (`stagingPlacesEveryPieceOfATornItem`).
        #expect(Set(staging.evidenceRooms.keys) == Set(entry.file.evidence.filter { !$0.isTorn }.map(\.id.rawValue)))
        #expect(staging.evidenceRooms.values.allSatisfy(rooms.contains))
        #expect(Set(staging.containers.keys) == Set(staging.concealed.keys), "\(id): every concealed item has a container ID")
        let containerIDs = Array(staging.containers.values) + [staging.prize.containerID]
        #expect(Set(containerIDs).count == containerIDs.count, "\(id): container IDs repeat")
        #expect(containerIDs.allSatisfy { !$0.isEmpty && !rooms.contains($0) && $0.first?.isLowercase == true })
        #expect(rooms.contains(staging.prize.home) && rooms.contains(staging.prize.hidden))
    }

    /// D33, D38: every piece of a torn item has a room of its own, a concealed piece has a container, and
    /// the torn item itself is placed nowhere.
    @Test(arguments: Catalog.ids())
    func stagingPlacesEveryPieceOfATornItem(_ id: String) throws {
        let entry = try Catalog.load(id)
        let staging = entry.walkthrough.staging
        let rooms = Set(entry.file.meta.audio.rooms.keys)
        #expect(Set(entry.pieceRooms.keys) == Set(entry.pieces), "\(id): every piece has a room, and nothing else")
        #expect(entry.pieceRooms.values.allSatisfy(rooms.contains))
        let placed = Set(entry.file.evidence.map(\.id.rawValue)).union(entry.pieces.map(\.rawValue))
        #expect(Set(staging.containers.keys).isSubset(of: placed), "\(id): a container hides an item or a piece")
        for item in entry.file.evidence where item.isTorn {
            let pieceRooms = (item.pieces ?? []).compactMap { entry.pieceRooms[$0.id] }
            #expect(Set(pieceRooms).count == (item.pieces ?? []).count, "\(id): pieces of \(item.id.rawValue) share a room")
            #expect(staging.evidenceRooms[item.id.rawValue] == nil, "\(id): torn item \(item.id.rawValue) is given a room")
            #expect(entry.containers[item.id] == nil, "\(id): a torn item is never concealed whole")
        }
        // The walkthrough takes every piece by its own ID and never the torn item.
        let taken = Set(entry.walkthrough.moves.filter { $0.move == "take" }.compactMap(\.evidence))
        #expect(Set(entry.pieces.map(\.rawValue)).isSubset(of: taken), "\(id): the walkthrough leaves a piece behind")
        #expect(entry.file.evidence.allSatisfy { !$0.isTorn || !taken.contains($0.id.rawValue) })
    }

    @Test(arguments: Catalog.ids())
    func audioTagsAreComplete(_ id: String) throws {
        let file = try Catalog.load(id).file
        let suspects = Set(file.suspects.map(\.id.rawValue))
        #expect(Set(file.meta.audio.voices.keys) == suspects)
        #expect(Set(file.meta.audio.voices.values).count == suspects.count, "\(id): two suspects share a voice")
        #expect(file.meta.clockStart < file.meta.clockEnd)
    }

    @Test(arguments: Catalog.ids())
    func instructionsHoldNoSecrets(_ id: String) throws {
        let file = try Catalog.load(id).file
        SuspectPromptBuilderTests.assertNoSecrets(in: file)
        for suspect in file.suspects {
            let length = SuspectPromptBuilder(suspect: suspect, caseFile: file).instructions().count
            #expect(length < 2000, "\(id): \(suspect.id.rawValue) instructions are \(length) characters")
            for memory in suspect.memories where memory.opensAt != nil {
                let admission = memory.claim(of: suspect.id, disclosed: true).text
                #expect(!SuspectPromptBuilder(suspect: suspect, caseFile: file).instructions().contains(admission),
                        "\(id): guarded text of \(memory.id.rawValue) is in the instructions")
            }
        }
    }

    @Test(arguments: Catalog.ids())
    func walkthroughReachesItsExpectedResult(_ id: String) async throws {
        let entry = try Catalog.load(id)
        let result = try #require(try await CatalogPlayer.play(entry, on: EngineHarness(entry.file)), "\(id): no accusation")
        let expected = entry.walkthrough.expected
        #expect(result.outcome == expected.outcome, "\(id): \(result.outcome)")
        #expect(result.groups == expected.groups.sorted(), "\(id): \(result.groups)")
        #expect(result.stars == expected.stars, "\(id): \(result.stars) stars with \(result.questions) questions")
        for (suspect, used) in result.perSuspect {
            #expect(used <= entry.file.questionsPerSuspect, "\(id): \(used) questions with \(suspect.rawValue)")
        }
    }

    /// PLAN-GAME 8.4: the planner's plan, executed blindly, solves the case, and its cost is the
    /// validator's cheapest solution.
    @Test(arguments: Catalog.ids())
    func plannerSolvesEveryCaseBlindly(_ id: String) async throws {
        let entry = try Catalog.load(id)
        let plan = try #require(SolutionPlanner.plan(caseFile: entry.file, evidenceRooms: entry.evidenceRooms,
                                                     containers: entry.containers, pieceRooms: entry.pieceRooms,
                                                     pieceContainers: entry.pieceContainers), "\(id): no plan")
        let game = EngineHarness(entry.file)
        let result = try await CatalogPlayer.execute(plan, entry: entry, on: game)
        #expect(result.outcome == .solved, "\(id): \(result.outcome) with \(plan)")
        // A torn item the plan used was found piece by piece: every room of a piece was searched or opened.
        for item in entry.file.evidence where item.isTorn && game.state.hasCollected(item.id) {
            for piece in item.pieces ?? [] {
                let room = try #require(entry.pieceRooms[piece.id])
                let step: PlanStep = entry.pieceContainers[piece.id].map { .open(container: $0, room: room) } ?? .search(room: room)
                #expect(plan.contains(step), "\(id): the plan never takes \(piece.id.rawValue)")
            }
        }
        #expect(result.questions == SolutionPlanner.cost(of: plan), "\(id): used \(result.questions), planned \(SolutionPlanner.cost(of: plan))")
        let measure = try #require(CaseValidator().measure(entry.file, discoverable: entry.discoverable))
        #expect(measure.cheapest == SolutionPlanner.cost(of: plan), "\(id): validator \(String(describing: measure.cheapest))")
        for (suspect, used) in result.perSuspect { #expect(used <= entry.file.questionsPerSuspect, "\(id): \(suspect.rawValue)") }
    }

    /// From halfway through the walkthrough, with real minds and a real transcript, the planner still finds
    /// a route and the route still works.
    @Test(arguments: Catalog.ids())
    func plannerResumesFromTheMiddleOfAWalkthrough(_ id: String) async throws {
        let entry = try Catalog.load(id)
        let game = EngineHarness(entry.file)
        let half = entry.walkthrough.moves.count / 2
        try await CatalogPlayer.play(entry, on: game, limit: half)
        let minds = await game.snapshots()
        let plan = try #require(SolutionPlanner.plan(caseFile: entry.file, state: game.state, minds: minds,
                                                     evidenceRooms: entry.evidenceRooms, containers: entry.containers,
                                                     pieceRooms: entry.pieceRooms, pieceContainers: entry.pieceContainers),
                                "\(id): no plan from move \(half)")
        let before = game.state.questionsUsed
        let result = try await CatalogPlayer.execute(plan, entry: entry, on: game)
        #expect(result.outcome == .solved, "\(id): \(result.outcome)")
        #expect(result.questions - before == SolutionPlanner.cost(of: plan))
    }

    /// PLAN-GAME 8.4: `recall` is identical before and after snapshot and restore, at every move.
    @Test(arguments: Catalog.ids())
    func mindsSurviveASaveAtEveryMove(_ id: String) async throws {
        let entry = try Catalog.load(id)
        let game = EngineHarness(entry.file)
        try await CatalogPlayer.play(entry, on: game) { _ in
            for suspect in entry.file.suspects {
                let mind = try #require(game.minds[suspect.id])
                let saved = await mind.snapshot()
                let decoded = try JSONDecoder().decode(MindSnapshot.self, from: JSONEncoder().encode(saved))
                #expect(decoded == saved)
                let restored = SuspectMind(suspect: suspect, caseFile: entry.file, restoring: decoded)
                #expect(await restored.snapshot() == saved)
                #expect(await restored.rapport == mind.rapport)
                for topic in entry.file.topics {
                    #expect(await restored.recall(topic: topic.id) == mind.recall(topic: topic.id))
                }
                #expect(await restored.allowedTerms() == mind.allowedTerms())
            }
        }
    }

    /// SF3: with every item and every first-heard claim in the notebook, the clock shows exactly the row's
    /// free conflicts; the truth alone shows none.
    @Test(arguments: Catalog.ids())
    func freeClockConflictsAreExactlyTheRow(_ id: String) throws {
        let entry = try Catalog.load(id)
        let row = try #require(DifficultyRow.campaign[entry.file.meta.order])
        #expect(CaseValidator.freeMarks(entry.file).count == row.freeConflicts)
        let truthSpans = Timeline.truth(caseFile: entry.file).map {
            TimelineSpan(place: $0, source: UUID(), isClaim: false)
        }
        #expect(Timeline.conflicts(in: truthSpans, caseFile: entry.file).isEmpty, "\(id): the truth contradicts itself")
        #expect(Timeline.spans(notebook: [], caseFile: entry.file).isEmpty)
    }
}
