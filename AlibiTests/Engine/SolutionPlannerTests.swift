// AlibiTests/Engine/SolutionPlannerTests.swift
// The planner on a small case: costs, warm-ups, budgets, searching, and the edges (ready, closed,
// unreachable). The bundled cases are played blindly in CaseCatalogTests.
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct SolutionPlannerTests {
    typealias M = MiniCase

    /// Executes a plan against the real minds and checks it ends solved within its own cost.
    func execute(_ plan: [PlanStep], _ c: CaseFile, rooms: [EvidenceID: String] = [:], containers: [EvidenceID: String] = [:],
                 game: EngineHarness? = nil) async throws -> (RulesResult, Int) {
        let entry = CatalogEntry(file: c, walkthrough: Walkthrough(
            caseID: c.id,
            staging: .init(evidenceRooms: Dictionary(uniqueKeysWithValues: rooms.map { ($0.rawValue, $1) }), concealed: [:],
                           containers: Dictionary(uniqueKeysWithValues: containers.map { ($0.rawValue, $1) }),
                           prize: .init(name: "", home: "", hidden: "", container: "", containerID: "")),
            pending: [], moves: [], expected: .init(outcome: .solved, groups: [], stars: 0)))
        let game = game ?? EngineHarness(c)
        let result = try await CatalogPlayer.execute(plan, entry: entry, on: game)
        return (RulesResult(outcome: result.outcome, satisfied: Set(result.groups.compactMap(ProofGroup.Kind.init(rawValue:)))),
                result.questions)
    }

    @Test func freshPlanSolvesAtItsCost() async throws {
        let c = M.make()
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:]))
        #expect(plan.last == .accuse)
        #expect(SolutionPlanner.cost(of: plan) == 3)
        let (rules, questions) = try await execute(plan, c)
        #expect(rules.outcome == .solved)
        #expect(questions == 3)
        #expect(SolutionPlanner.questions(in: plan).values.reduce(0, +) == 3)
    }

    @Test func warmUpsCountEarlierQuestions() throws {
        let c = M.make()
        // Only Bo's secret proves the motive, and only Bo's broken story the opportunity.
        var only = c
        only.solution.requiredProof = [
            ProofGroup(id: .opportunity, anyOf: [M.cl("bo-where/admission")]),
            ProofGroup(id: .motive, anyOf: [M.cl("bo-secret/admission")]),
        ]
        let plan = try #require(SolutionPlanner.plan(caseFile: only, evidenceRooms: [:]))
        // Present the ticket (rapport 1), one warm-up (2), then the question that reaches 3.
        #expect(plan == [.present(M.ev("ticket"), to: M.bo), .pin(M.bo, M.memory("bo-where")),
                         .warmUp(M.bo, .pressing), .ask(M.bo, M.topic("secret")), .pin(M.bo, M.memory("bo-secret")),
                         .accuse])
        // Already warm: no warm-up at all.
        let resumed = try #require(SolutionPlanner.plan(caseFile: only, state: GameState(caseFile: only),
                                                        minds: [M.bo: MindSnapshot(rapport: 2)], evidenceRooms: [:]))
        #expect(!resumed.contains { if case .warmUp = $0 { true } else { false } })
        #expect(SolutionPlanner.cost(of: resumed) == 2)
    }

    @Test func aGuardedMemoryWithAProofIsWarmedThenShown() async throws {
        var c = M.make()
        c.solution.requiredProof = [
            ProofGroup(id: .means, anyOf: [M.cl("ada-key/admission")]),
            ProofGroup(id: .opportunity, anyOf: [M.cl("bo-where/admission")]),
        ]
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:]))
        let adaSteps = plan.filter { $0.suspect == M.ada }
        #expect(adaSteps == [.warmUp(M.ada, .warm), .present(M.ev("note"), to: M.ada), .pin(M.ada, M.memory("ada-key"))])
        let (rules, questions) = try await execute(plan, c)
        #expect(rules.outcome == .solved && questions == 3)
    }

    @Test func coversAreHeardBeforeTheirStoriesBreak() async throws {
        var c = M.make()
        c.solution.requiredProof = [
            ProofGroup(id: .opportunity, anyOf: [M.cl("bo-where/admission")]),
            ProofGroup(id: .motive, anyOf: [M.cl("bo-where/cover")]),
        ]
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:]))
        let ask = try #require(plan.firstIndex(of: .ask(M.bo, M.topic("where"))))
        let present = try #require(plan.firstIndex(of: .present(M.ev("ticket"), to: M.bo)))
        #expect(ask < present)
        let (rules, _) = try await execute(plan, c)
        #expect(rules.outcome == .solved)
    }

    @Test func aSteadySuspectMustBreakBeforeWarming() async throws {
        var c = M.make()
        c.solution.requiredProof = [
            ProofGroup(id: .motive, anyOf: [M.cl("cy-secret/admission")]),
            ProofGroup(id: .opportunity, anyOf: [M.cl("bo-where/admission")]),
        ]
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: [:]))
        #expect(plan.filter { $0.suspect == M.cy } == [.present(M.ev("stub"), to: M.cy), .ask(M.cy, M.topic("secret")),
                                                        .pin(M.cy, M.memory("cy-secret"))])
        let (rules, questions) = try await execute(plan, c)
        #expect(rules.outcome == .solved && questions == 3)
    }

    @Test func itemsAreFoundBeforeAnythingElse() async throws {
        var c = M.make()
        for i in c.evidence.indices { c.evidence[i].availableAtStart = false }
        let rooms: [EvidenceID: String] = [EvidenceID(rawValue: "note"): "hall", EvidenceID(rawValue: "ticket"): "study",
                                           EvidenceID(rawValue: "stub"): "study", EvidenceID(rawValue: "vase"): "hall"]
        let containers = [EvidenceID(rawValue: "note"): "drawer"]
        let plan = try #require(SolutionPlanner.plan(caseFile: c, evidenceRooms: rooms, containers: containers))
        let finds = plan.prefix { if case .search = $0 { true } else if case .open = $0 { true } else { false } }
        #expect(!finds.isEmpty)
        #expect(plan.dropFirst(finds.count).allSatisfy { if case .search = $0 { false } else if case .open = $0 { false } else { true } })
        let (rules, _) = try await execute(plan, c, rooms: rooms, containers: containers)
        #expect(rules.outcome == .solved)
        // An item with no known room cannot be found.
        var lost = c
        lost.solution.requiredProof = [ProofGroup(id: .opportunity, anyOf: [M.cl("bo-where/admission")]),
                                       ProofGroup(id: .means, anyOf: [M.ev("note")])]
        #expect(SolutionPlanner.plan(caseFile: lost, evidenceRooms: [EvidenceID(rawValue: "ticket"): "study"]) == nil)
    }

    @Test func edges() throws {
        let c = M.make()
        // Unreachable within one question per suspect.
        #expect(SolutionPlanner.plan(caseFile: M.make(questions: 1), evidenceRooms: [:]) == nil)
        // Two questions are enough: Bo's story and Ada's secret.
        let tight = try #require(SolutionPlanner.plan(caseFile: M.make(questions: 2), evidenceRooms: [:]))
        #expect(SolutionPlanner.questions(in: tight).values.allSatisfy { $0 <= 2 })
        // Ready.
        var state = GameState(caseFile: c)
        let statement = Statement(id: UUID(), suspect: M.bo, text: "x",
                                  claims: [M.claim("bo-where/admission"), M.claim("bo-secret/admission")])
        _ = state.note(statement)
        #expect(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [:]) == [.accuse])
        let cited = try #require(SolutionPlanner.citations(caseFile: c, state: state))
        #expect(cited.count == 1)
        // Closed.
        state.close(with: Verdict(rules: RulesResult(outcome: .solved, satisfied: []), motive: .partial, means: .partial,
                                  opportunity: .partial, summary: "", irrelevantItems: [], solutionNarrative: "", origin: .scripted))
        #expect(SolutionPlanner.plan(caseFile: c, state: state, minds: [:], evidenceRooms: [:]) == [])
        #expect(SolutionPlanner.citations(caseFile: c, state: GameState(caseFile: c)) == nil)
    }

    @Test func questionsReadAsTheirTopic() throws {
        for c in [M.make(), try EngineFixtures.halley()] {
            let matcher = TopicMatcher(topics: c.topics)
            for topic in c.topics {
                let question = SolutionPlanner.question(about: topic.id, in: c)
                #expect(matcher.topics(in: question).first == topic.id, "\(c.id): '\(question)'")
            }
            #expect(matcher.topics(in: SolutionPlanner.warmUpQuestion).isEmpty)
        }
    }

    @Test func chainDepths() throws {
        #expect(SolutionPlanner.chainDepth(of: M.make()) == 0)
        #expect(SolutionPlanner.chainDepth(of: try EngineFixtures.halley()) == 0)
        var chained = M.make()
        chained.solution.groupsNeededToSolve = 1
        chained.solution.requiredProof = [ProofGroup(id: .opportunity, anyOf: [M.cl("ada-secret/admission")])]
        for s in chained.suspects.indices where chained.suspects[s].id == M.ada {
            chained.suspects[s].memories[1].guarded = nil
            chained.suspects[s].memories[1].policy = .withhold(deflection: "d", admission: "a",
                                                               unlockedBy: [M.cl("bo-where/admission")])
        }
        #expect(SolutionPlanner.chainDepth(of: chained) == 1)
        #expect(SolutionPlanner.chainProfile(of: chained)?.deepGroups == 1)
    }

    @Test func stepsCodeAndCount() throws {
        let steps: [PlanStep] = [.search(room: "hall"), .open(container: "drawer", room: "hall"), .ask(M.bo, M.topic("where")),
                                 .warmUp(M.ada, .warm), .present(M.ev("note"), to: M.ada), .pin(M.ada, M.memory("ada-key")), .accuse]
        #expect(try JSONDecoder().decode([PlanStep].self, from: JSONEncoder().encode(steps)) == steps)
        #expect(SolutionPlanner.cost(of: steps) == 3)
        #expect(steps.map(\.suspect) == [nil, nil, M.bo, M.ada, M.ada, M.ada, nil])
    }
}
