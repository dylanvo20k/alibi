// AlibiTests/MonologueTests.swift
// The inner monologue hint: lead planning, grounding, budget, rating, scripted voice and the UI state object.
import Foundation
import Testing
@testable import Alibi

private enum M {
    static let vance = SuspectID(rawValue: "vance")
    static let park = SuspectID(rawValue: "park")
    static let bell = SuspectID(rawValue: "bell")
    static let till = EvidenceID(rawValue: "till-log")
    static let keys = EvidenceID(rawValue: "key-log")

    static func game() throws -> (CaseFile, GameState) {
        let caseFile = try EngineFixtures.shippedHalley()
        return (caseFile, GameState(caseFile: caseFile))
    }

    /// Records a question and a reply serving `claims`, as the turn pipeline would.
    static func hear(_ state: inout GameState, from suspect: SuspectID, _ text: String, claims: [String],
                     broke: [String] = []) -> UUID {
        _ = state.recordPlayerMove(.question("Tell me."), to: suspect)
        let reply = SuspectReply(text: text, claims: claims.map(ClaimID.init(rawValue:)),
                                 brokeMemories: broke.map(MemoryID.init(rawValue:)), origin: .scripted,
                                 countsAgainstLimit: true, isPinnable: true)
        state.recordReply(reply, from: suspect)
        return state.transcripts[suspect]!.last!.id
    }

    static func verdict(_ outcome: Outcome, satisfied: Set<ProofGroup.Kind>) -> Verdict {
        Verdict(rules: RulesResult(outcome: outcome, satisfied: satisfied), motive: .established, means: .partial,
                opportunity: .unsupported, summary: "s", irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }
}

/// A voice that takes its time, so a thought can be preempted mid-generation.
private struct SlowVoice: Monologuing {
    func think(_ brief: MonologueBrief, hintNumber: Int) async -> MonologueThought {
        try? await Task.sleep(for: .seconds(30))
        return ScriptedMonologue.thought(for: brief, hintNumber: hintNumber)
    }
}

@Suite("Monologue planner")
struct MonologuePlannerTests {
    @Test func emptyGameAsksForAFirstLook() throws {
        let (caseFile, state) = try M.game()
        #expect(MonologuePlanner.lead(caseFile: caseFile, state: state) == .firstLook)
    }

    @Test func heldBreakerForAnUnaskedSubjectIsAProbe() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        let lead = MonologuePlanner.lead(caseFile: caseFile, state: state)
        guard case .probe(let suspect, _, _, let item) = lead else {
            Issue.record("Expected a probe, got \(lead)"); return
        }
        #expect(suspect == M.vance)
        #expect(item == "gift shop till log")
    }

    @Test func heardStoryPlusBreakerIsAConfrontation() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        _ = M.hear(&state, from: M.vance, "I was in the gift shop counting the till.", claims: ["vance-whereabouts/cover"])
        let lead = MonologuePlanner.lead(caseFile: caseFile, state: state)
        #expect(lead == .confront(suspect: M.vance, name: "Dr. Imogen Vance",
                                  story: "I was in the gift shop counting the till.", item: "gift shop till log"))
        #expect(lead.suspect == M.vance)
    }

    @Test func brokenStoryIsNotConfrontedAgainAndTheAdmissionShouldBePinned() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        _ = M.hear(&state, from: M.vance, "Gift shop.", claims: ["vance-whereabouts/cover", "vance-gift-shop/cover"])
        let id = M.hear(&state, from: M.vance, "Fine, it was closed.",
                        claims: ["vance-whereabouts/admission", "vance-gift-shop/admission"],
                        broke: ["vance-whereabouts", "vance-gift-shop"])
        let lead = MonologuePlanner.lead(caseFile: caseFile, state: state)
        guard case .pin(let who, _, _) = lead else { Issue.record("Expected pin, got \(lead)"); return }
        #expect(who == M.vance)

        _ = state.pin(messageID: id)
        let next = MonologuePlanner.lead(caseFile: caseFile, state: state)
        if case .pin = next { Issue.record("Still asked to pin after pinning") }
        if case .confront(let s, _, _, _) = next { #expect(s != M.vance) }
    }

    @Test func pinnedConflictingStatementsAskForACompare() throws {
        var (caseFile, state) = try M.game()
        let pair = try #require(caseFile.contradictions.first)
        guard let sa = pair.a.memoryID.flatMap({ m in caseFile.suspects.first { $0.memories.contains { $0.id == m } } }),
              let sb = pair.b.memoryID.flatMap({ m in caseFile.suspects.first { $0.memories.contains { $0.id == m } } })
        else { Issue.record("Contradiction claims have no owners"); return }
        let a = M.hear(&state, from: sa.id, "A.", claims: [pair.a.rawValue])
        let b = M.hear(&state, from: sb.id, "B.", claims: [pair.b.rawValue])
        _ = state.pin(messageID: a)
        _ = state.pin(messageID: b)
        // A pinned statement may itself be a breaker; confrontations rank first. Remove that by breaking all.
        let lead = MonologuePlanner.lead(caseFile: caseFile, state: state)
        switch lead {
        case .compare, .confront: break
        default: Issue.record("Expected compare (or a confrontation outranking it), got \(lead)")
        }
        if case .compare = lead {
            let finding = ContradictionFinding(relation: .contradict, explanation: "x", isAuthored: true)
            let entries = state.notebook.filter { if case .statement = $0.content { true } else { false } }
            state.addContradiction(finding, a: entries[0].id, b: entries[1].id)
            if case .compare = MonologuePlanner.lead(caseFile: caseFile, state: state) {
                Issue.record("Asked to compare a pair already compared")
            }
        }
    }

    @Test func everyoneQuestionedAndAllFoundMeansDecide() throws {
        var (caseFile, state) = try M.game()
        for item in caseFile.evidence { _ = state.collect(item.id) }
        // Hear every admission and pin it, so nothing is left to confront, probe or pin.
        for suspect in caseFile.suspects {
            for memory in suspect.memories where memory.isDisclosable {
                let id = M.hear(&state, from: suspect.id, "Admitted.", claims: ["\(memory.id.rawValue)/admission"],
                                broke: [memory.id.rawValue])
                _ = state.pin(messageID: id)
            }
            _ = M.hear(&state, from: suspect.id, "Hello.", claims: [])
        }
        let lead = MonologuePlanner.lead(caseFile: caseFile, state: state)
        // Statements from the pinned admissions may still form an uncompared authored pair.
        switch lead {
        case .decide, .compare: break
        default: Issue.record("Expected decide or compare, got \(lead)")
        }
    }

    @Test func briefHoldsNoGroundTruth() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        _ = state.collect(M.keys)
        _ = M.hear(&state, from: M.vance, "I was in the gift shop.", claims: ["vance-whereabouts/cover"])
        let brief = MonologuePlanner.brief(caseFile: caseFile, state: state)
        let text = brief.sourceText
        #expect(!text.contains(caseFile.solution.narrative))
        #expect(!text.contains(caseFile.solution.motive))
        for fact in caseFile.facts { #expect(!text.contains(fact.text)) }
        for suspect in caseFile.suspects {
            for memory in suspect.memories {
                guard case .lie(_, let admission, _) = memory.policy else { continue }
                #expect(!text.contains(admission))
            }
        }
        // Uncollected evidence titles are not in the brief.
        #expect(!text.contains("Coat-check ticket"))
    }

    @Test func notebookLinesAreCappedAndClipped() throws {
        var (caseFile, state) = try M.game()
        for item in caseFile.evidence { _ = state.collect(item.id) }
        for n in 0..<8 {
            let id = M.hear(&state, from: M.bell, String(repeating: "word ", count: 60) + "\(n)", claims: [])
            _ = state.pin(messageID: id)
        }
        let lines = MonologuePlanner.notebookLines(caseFile: caseFile, state: state)
        #expect(lines.count == MonologuePlanner.maxNotebookLines)
        #expect(lines.allSatisfy { $0.count <= MonologuePlanner.maxLineCharacters })
    }

    @Test func lowercasedFirstKeepsProperNames() {
        #expect(MonologuePlanner.lowercasedFirst("Gift shop till log") == "gift shop till log")
        #expect(MonologuePlanner.lowercasedFirst("The Halley Lens") == "the Halley Lens")
        #expect(MonologuePlanner.lowercasedFirst("CCTV still") == "CCTV still")
    }
}

@Suite("Monologue rules")
struct MonologueRulesTests {
    @Test func budgetAllowsThreeThenStopsAndKeepsTheStrongest() {
        var budget = MonologueBudget()
        #expect(budget.spend(.direction) == 1)
        #expect(budget.spend(.answer) == 2)
        #expect(budget.spend(.nudge) == 3)
        #expect(budget.spend() == nil)
        #expect(budget.remaining == 0)
        #expect(budget.strongest == .answer)
    }

    @Test func leadStrengthFollowsTheSergeantsScale() {
        #expect(MonologueLead.firstLook.strength == .nudge)
        #expect(MonologueLead.meet(suspect: M.bell, name: "Marcus Bell").strength == .nudge)
        #expect(MonologueLead.probe(suspect: M.bell, name: "B", topic: "t", item: "i").strength == .direction)
        #expect(MonologueLead.confront(suspect: M.vance, name: "V", story: "s", item: "i").strength == .answer)
    }

    @Test func hintsLiveInGameStateAndSurviveSaveAndResume() throws {
        var (_, state) = try M.game()
        #expect(state.takeHint(.direction) == 1)
        let decoded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(state))
        #expect(decoded.hints.used == 1)
        #expect(decoded.hints.strongest == .direction)
    }

    @Test func noHintsAfterTheVerdict() throws {
        var (_, state) = try M.game()
        state.close(with: M.verdict(.solved, satisfied: []))
        #expect(state.takeHint(.nudge) == nil)
    }

    @Test func starsFollowThePlanRules() throws {
        let (caseFile, fresh) = try M.game()
        let all = Set(caseFile.solution.requiredProof.map(\.id))
        func score(_ outcome: Outcome, satisfied: Set<ProofGroup.Kind>, hint: HintStrength? = nil,
                   collectAll: Bool = true) -> CaseScore {
            var state = fresh
            if collectAll { caseFile.evidence.forEach { _ = state.collect($0.id) } }
            if let hint { _ = state.takeHint(hint) }
            state.close(with: M.verdict(outcome, satisfied: satisfied))
            return CaseScore.score(caseFile: caseFile, state: state)!
        }
        #expect(CaseScore.score(caseFile: caseFile, state: fresh) == nil)
        #expect(score(.wrongCulprit, satisfied: []).stars == 0)
        #expect(score(.rightCulpritWeakCase, satisfied: [.motive]).stars == 1)
        #expect(score(.solved, satisfied: all).stars == 3)
        #expect(score(.solved, satisfied: all, hint: .direction).stars == 3)
        #expect(score(.solved, satisfied: all, hint: .answer).stars == 2)
        #expect(score(.solved, satisfied: [.motive, .means]).stars == 2)
        let genuine = CaseScore.genuineEvidence(in: caseFile)
        #expect(!genuine.isEmpty)
        if genuine.contains(where: { id in !caseFile.evidence.contains { $0.id == id && $0.availableAtStart } }) {
            #expect(score(.solved, satisfied: all, collectAll: false).stars == 2)
        }
        #expect(score(.solved, satisfied: all, hint: .answer).hintLine.contains("No third star"))
    }

    @Test func guardKeepsThoughtsOnTheBrief() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        _ = M.hear(&state, from: M.vance, "I was in the gift shop until 9:15.", claims: ["vance-whereabouts/cover"])
        let brief = MonologuePlanner.brief(caseFile: caseFile, state: state)
        #expect(MonologueGuard.accepts("Vance swore she was at the till until 9:15. The gift shop till log disagrees.",
                                       brief: brief, caseFile: caseFile))
        // A time nobody wrote down.
        #expect(!MonologueGuard.accepts("Something happened at 8:35 that nobody mentions.", brief: brief, caseFile: caseFile))
        // Evidence not yet found.
        #expect(!MonologueGuard.accepts("That coat-check ticket keeps nagging at me.", brief: brief, caseFile: caseFile))
        // Naming a culprit.
        #expect(!MonologueGuard.accepts("Vance is the culprit, plain as day.", brief: brief, caseFile: caseFile))
        #expect(!MonologueGuard.accepts("Hmm.", brief: brief, caseFile: caseFile))
    }

    @Test func nudgeMustStayOnTheLead() {
        let lead = MonologueLead.confront(suspect: M.vance, name: "Dr. Imogen Vance", story: "x", item: "gift shop till log")
        #expect(MonologueGuard.staysOnLead("Time to show Vance what I found.", lead: lead))
        #expect(MonologueGuard.staysOnLead("That till log doesn't sit right.", lead: lead))
        #expect(!MonologueGuard.staysOnLead("Maybe I should get some sleep.", lead: lead))
        #expect(MonologueGuard.staysOnLead("Anything.", lead: .decide))
    }

    @Test func featureFlagDefaultsOn() {
        #expect(MonologueFeature.isEnabled([]))
        #expect(MonologueFeature.isEnabled(["-AlibiFeaturemonologue", "YES"]))
        #expect(MonologueFeature.isEnabled(["-AlibiFeaturemonologue"]))
        #expect(!MonologueFeature.isEnabled(["-AlibiFeaturemonologue", "NO"]))
    }
}

@Suite("Scripted monologue")
struct ScriptedMonologueTests {
    @Test func everyLeadHasANudgeThatStaysOnIt() {
        let leads: [MonologueLead] = [
            .firstLook,
            .confront(suspect: M.vance, name: "Dr. Imogen Vance", story: "I was in the shop.", item: "gift shop till log"),
            .compare(first: "Dr. Imogen Vance's statement", second: "Theo Park's statement"),
            .pin(suspect: M.park, name: "Theo Park", topic: "the master key"),
            .probe(suspect: M.bell, name: "Marcus Bell", topic: "the coat check", item: "coat-check ticket"),
            .meet(suspect: M.bell, name: "Marcus Bell"),
            .search(found: 2, total: 5),
            .decide,
        ]
        for lead in leads {
            let nudge = ScriptedMonologue.nudge(lead)
            #expect(!nudge.isEmpty)
            #expect(MonologueGuard.staysOnLead(nudge, lead: lead), "Off lead: \(nudge)")
        }
    }

    @Test func recapCountsTheNotebook() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        let id = M.hear(&state, from: M.bell, "I stayed downstairs.", claims: ["bell-whereabouts/cover"])
        _ = state.pin(messageID: id)
        let brief = MonologuePlanner.brief(caseFile: caseFile, state: state)
        let recap = ScriptedMonologue.recap(brief, hintNumber: 1)
        #expect(recap.contains("one piece of evidence"))
        #expect(recap.contains("one statement"))
        #expect(MonologueGuard.accepts(recap, brief: brief, caseFile: caseFile))
    }
}

@Suite("Detective monologue state")
@MainActor
struct DetectiveMonologueTests {
    private func store() throws -> GameStore {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository())
        try store.startCase(id: "halley-lens")
        return store
    }

    @Test func thinkingSpendsAHintAndProducesAThought() async throws {
        let store = try store()
        let monologue = DetectiveMonologue(isEnabled: true)
        #expect(!monologue.canThink(in: store))   // still on the briefing
        store.beginInvestigation()
        monologue.think(in: store)
        await monologue.activeThought?.value
        #expect(store.state?.hints.used == 1)
        #expect(store.state?.hints.strongest == .nudge)
        #expect(monologue.thought?.lead == .firstLook)
        #expect(monologue.thought?.origin == .scripted)
        #expect(!monologue.isThinking)
    }

    @Test func budgetRunsOutAndResetRestoresIt() async throws {
        let store = try store()
        store.beginInvestigation()
        let monologue = DetectiveMonologue(isEnabled: true)
        for _ in 0..<5 {
            monologue.think(in: store)
            await monologue.activeThought?.value
        }
        #expect(monologue.budget(in: store).used == MonologueBudget.hintsPerCase)
        #expect(!monologue.canThink(in: store))
        monologue.reset()
        #expect(monologue.thought == nil)
        try store.startCase(id: "halley-lens")
        #expect(monologue.budget(in: store).used == 0)
    }

    @Test func aPreemptedThoughtCostsNothingAndFreesTheLane() async throws {
        let store = try store()
        store.beginInvestigation()
        let monologue = DetectiveMonologue(isEnabled: true, makeVoice: { _, _ in SlowVoice() })
        monologue.think(in: store)
        #expect(monologue.isThinking)
        #expect(store.generations.isBackgroundBusy)
        store.generations.preemptBackground()   // what a question or the judge does first
        await monologue.activeThought?.value
        #expect(!monologue.isThinking)
        #expect(monologue.thought == nil)
        #expect(store.state?.hints.used == 0)
        #expect(!store.generations.isBackgroundBusy)
    }

    @Test func waitsWhileOtherBackgroundWorkHoldsTheLane() async throws {
        let store = try store()
        store.beginInvestigation()
        let claim = store.generations.beginBackground(foregroundBusy: false, preempt: {})
        let monologue = DetectiveMonologue(isEnabled: true)
        #expect(!monologue.canThink(in: store))
        monologue.think(in: store)
        #expect(!monologue.isThinking)
        if let claim { store.generations.end(claim) }
        #expect(monologue.canThink(in: store))
    }

    @Test func disabledFeatureNeverThinksOrRates() async throws {
        let store = try store()
        store.beginInvestigation()
        let monologue = DetectiveMonologue(isEnabled: false)
        monologue.think(in: store)
        await monologue.activeThought?.value
        #expect(monologue.thought == nil)
        #expect(store.state?.hints.used == 0)
    }
}
