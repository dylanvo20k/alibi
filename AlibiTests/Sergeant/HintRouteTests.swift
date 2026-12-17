// AlibiTests/Sergeant/HintRouteTests.swift
// The Sergeant's route planner: cheapest remaining route from the notebook and transcripts alone.
import Foundation
import Testing
@testable import Alibi

@Suite("Hint route")
struct HintRouteTests {
    private static func game() throws -> (CaseFile, GameState) {
        let caseFile = try EngineFixtures.shippedHalley()
        return (caseFile, GameState(caseFile: caseFile))
    }

    private static func hear(_ state: inout GameState, from suspect: SuspectID, claims: [ClaimID],
                             broke: [MemoryID] = [], pinnable: Bool = true) -> UUID {
        _ = state.recordPlayerMove(.question("Tell me."), to: suspect)
        let reply = SuspectReply(text: "Said.", claims: claims, brokeMemories: broke, origin: .scripted,
                                 countsAgainstLimit: true, isPinnable: pinnable)
        state.recordReply(reply, from: suspect)
        return state.transcripts[suspect]!.last!.id
    }

    @Test func aFreshGameHasARouteEndingInAnAccusationOfTheCulprit() throws {
        let (caseFile, state) = try Self.game()
        let route = try #require(HintRoute.plan(caseFile: caseFile, state: state))
        guard case .accuse(let culprit, let cite) = try #require(route.last) else {
            Issue.record("Route does not end in an accusation: \(route)"); return
        }
        #expect(culprit == caseFile.solution.culprit)
        #expect(cite.count == caseFile.solution.groupsNeededToSolve)
        // Only the last step accuses, and each prerequisite comes before it is used.
        #expect(route.dropLast().allSatisfy { if case .accuse = $0 { false } else { true } })
        for (index, step) in route.enumerated() {
            guard case .present(.evidence(let item), _) = step else { continue }
            let found = route[..<index].contains(.search(item)) || state.hasCollected(item)
            #expect(found, "Presents \(item.rawValue) before taking it")
        }
    }

    @Test func theRouteFitsTheQuestionCaps() throws {
        let (caseFile, state) = try Self.game()
        let route = try #require(HintRoute.plan(caseFile: caseFile, state: state))
        for (suspect, used) in HintRoute.cost(of: route) {
            #expect(used <= state.questionsLeft[suspect, default: 0])
        }
    }

    @Test func heldProofsAreNotPlannedAgain() throws {
        var (caseFile, state) = try Self.game()
        let before = try #require(HintRoute.plan(caseFile: caseFile, state: state))
        for case .search(let item) in before { _ = state.collect(item) }
        let after = try #require(HintRoute.plan(caseFile: caseFile, state: state))
        #expect(!after.contains { if case .search = $0 { true } else { false } } || after.count < before.count)
        for case .search(let item) in after { #expect(!state.hasCollected(item)) }
    }

    @Test func aHeardButUnpinnedClaimIsPinnedNotAskedAgain() throws {
        var (caseFile, state) = try Self.game()
        let route = try #require(HintRoute.plan(caseFile: caseFile, state: state))
        guard let pin = route.first(where: { if case .pin = $0 { true } else { false } }),
              case .pin(let suspect, let claim) = pin else { return }
        _ = Self.hear(&state, from: suspect, claims: [claim],
                      broke: claim.kind == .admission ? [try #require(claim.memoryID)] : [])
        let recipes = HintRoute.Recipes(caseFile: caseFile, state: state).all()
        #expect(recipes[.claim(claim)]?.steps == [.pin(suspect, claim)])
    }

    @Test func aBrokenMemorysAdmissionIsAskedForWhenNotHeard() throws {
        var (caseFile, state) = try Self.game()
        let suspect = try #require(caseFile.suspects.first { $0.memories.contains(where: \.isDisclosable) })
        let memory = try #require(suspect.memories.first { $0.isDisclosable })
        // Broken through an unpinnable reply: the break is known, the admission was not served pinnably.
        _ = Self.hear(&state, from: suspect.id, claims: [], broke: [memory.id], pinnable: false)
        let recipes = HintRoute.Recipes(caseFile: caseFile, state: state).all()
        let admission = ClaimID(memory: memory.id, kind: .admission)
        #expect(recipes[.claim(admission)]?.steps == [.ask(suspect.id, memory.topic), .pin(suspect.id, admission)])
        // Its cover can no longer be heard.
        let cover = ClaimID(memory: memory.id, kind: memory.allClaims(of: suspect.id)[0].kind)
        #expect(recipes[.claim(cover)] == nil)
    }

    @Test func noQuestionsLeftMeansNoRoute() throws {
        var (caseFile, state) = try Self.game()
        for suspect in caseFile.suspects {
            for _ in 0..<caseFile.questionsPerSuspect { _ = Self.hear(&state, from: suspect.id, claims: [], pinnable: false) }
        }
        #expect(HintRoute.plan(caseFile: caseFile, state: state) == nil)
        #expect(MonologuePlanner.lead(caseFile: caseFile, state: state, strength: .answer) == .stuck)
    }

    @Test func aClosedCaseHasNoRoute() throws {
        var (caseFile, state) = try Self.game()
        state.close(with: Verdict(rules: RulesResult(outcome: .solved, satisfied: []), motive: .established,
                                  means: .established, opportunity: .established, summary: "", irrelevantItems: [],
                                  solutionNarrative: "", origin: .scripted))
        #expect(HintRoute.plan(caseFile: caseFile, state: state) == nil)
    }

    @Test func mergingPaysASharedStepOnce() {
        let a = SuspectID(rawValue: "a")
        let shared = HintStep.ask(a, TopicID(rawValue: "t"))
        let one = HintRoute.Recipe(steps: [shared, .pin(a, ClaimID(rawValue: "m/truth"))])
        let two = HintRoute.Recipe(steps: [shared, .present(.evidence(EvidenceID(rawValue: "e")), to: a)])
        let merged = one.merged(two)
        #expect(merged.steps.count == 3)
        #expect(merged.cost == [a: 2])
        #expect(merged.total == 2)
        #expect(!merged.fits([a: 1]))
        #expect(merged.fits([a: 2]))
    }

    @Test func combinatoricsAreComplete() {
        #expect(HintRoute.combinations([1, 2, 3], choose: 2).count == 3)
        #expect(HintRoute.combinations([1, 2], choose: 3).isEmpty)
        #expect(HintRoute.product([[1, 2], [3, 4, 5]]).count == 6)
    }

    /// SF1: a guarded memory below its rapport is reached through warm-ups in the suspect's favoured
    /// approach, one per level, and fewer once the mind is already warmer.
    @Test func guardedMemoriesAreWarmedUpToTheirThreshold() throws {
        let caseFile = try CaseRepository().loadCase(id: "ghost-orchid")
        let state = GameState(caseFile: caseFile)
        let webb = SuspectID(rawValue: "webb")
        let route = try #require(HintRoute.plan(caseFile: caseFile, state: state))
        let levels = route.compactMap { step -> Int? in
            if case .warmUp(webb, .warm, let level) = step { level } else { nil }
        }
        #expect(levels == [1, 2, 3])
        var warmer = MindSnapshot()
        warmer.rapport = 2
        let shorter = try #require(HintRoute.plan(caseFile: caseFile, state: state, minds: [webb: warmer]))
        #expect(shorter.filter { if case .warmUp(webb, _, _) = $0 { true } else { false } }.count == 1)
    }
}
