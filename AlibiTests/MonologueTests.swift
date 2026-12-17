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

    @Test func everyStrengthWordsTheRoutesFirstStep() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        _ = M.hear(&state, from: M.vance, "I was in the gift shop counting the till.", claims: ["vance-whereabouts/cover"])
        let route = try #require(HintRoute.plan(caseFile: caseFile, state: state))
        let step = try #require(route.first)
        let heard = MonologuePlanner.heardClaims(state)
        for strength in [HintStrength.nudge, .direction, .answer] {
            let lead = MonologuePlanner.lead(caseFile: caseFile, state: state, strength: strength)
            #expect(lead == MonologuePlanner.word(step, strength: strength, caseFile: caseFile, state: state,
                                                  heard: heard, rooms: [:]))
            #expect(lead.strength == strength)
        }
    }

    @Test func confrontationQuotesTheStoryThePlayerHeard() throws {
        var (caseFile, state) = try M.game()
        _ = state.collect(M.till)
        _ = M.hear(&state, from: M.vance, "I was in the gift shop counting the till.", claims: ["vance-whereabouts/cover"])
        let heard = MonologuePlanner.heardClaims(state)
        let lead = MonologuePlanner.word(.present(.evidence(M.till), to: M.vance), strength: .answer,
                                         caseFile: caseFile, state: state, heard: heard, rooms: [:])
        #expect(lead == .confront(suspect: M.vance, name: "Dr. Imogen Vance",
                                  story: "I was in the gift shop counting the till.", item: "gift shop till log"))
        #expect(lead.suspect == M.vance)
        let direction = MonologuePlanner.word(.present(.evidence(M.till), to: M.vance), strength: .direction,
                                              caseFile: caseFile, state: state, heard: heard, rooms: [:])
        guard case .pressOn(let who, _, _) = direction else { Issue.record("Expected pressOn, got \(direction)"); return }
        #expect(who == M.vance)
        #expect(!direction.plainText.contains("till log"))
    }

    @Test func searchNamesTheRoomOnlyFromDirectionUp() throws {
        let (caseFile, state) = try M.game()
        let item = try #require(caseFile.evidence.first { !$0.availableAtStart })
        let rooms = [item.id: "dome room"]
        func word(_ s: HintStrength) -> MonologueLead {
            MonologuePlanner.word(.search(item.id), strength: s, caseFile: caseFile, state: state, heard: [:], rooms: rooms)
        }
        #expect(word(.nudge) == .lookAgain)
        #expect(word(.direction) == .searchRoom(room: "dome room"))
        #expect(word(.answer) == .take(item: MonologuePlanner.lowercasedFirst(item.title), room: "dome room"))
        #expect(!word(.direction).plainText.contains(MonologuePlanner.lowercasedFirst(item.title)))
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
    @Test func budgetKeepsTheStrongestAndStopsAtTheCeiling() {
        var budget = MonologueBudget()
        #expect(budget.spend(.direction) == 1)
        #expect(budget.spend(.answer) == 2)
        #expect(budget.spend(.nudge) == 3)
        #expect(budget.remaining == 0)
        #expect(budget.strongest == .answer)
        #expect(budget.spend() == 4)
        #expect(budget.spend() == 5)
        #expect(budget.spend() == nil)
    }

    @Test func leadStrengthFollowsTheSergeantsScale() {
        #expect(MonologueLead.firstLook.strength == .nudge)
        #expect(MonologueLead.unasked.strength == .nudge)
        #expect(MonologueLead.talkTo(suspect: M.bell, name: "Marcus Bell").strength == .direction)
        #expect(MonologueLead.pressOn(suspect: M.bell, name: "B", topic: "t").strength == .direction)
        #expect(MonologueLead.confront(suspect: M.vance, name: "V", story: "s", item: "i").strength == .answer)
        #expect(HintStrength.nudge.stronger == .direction)
        #expect(HintStrength.answer.stronger == nil)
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
        let story = M.hear(&state, from: M.vance, "I was in the gift shop until 9:15.", claims: ["vance-whereabouts/cover"])
        _ = state.pin(messageID: story)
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
        #expect(MonologueGuard.staysOnLead("Anything.", lead: .enoughToClose))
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
            .firstLook, .lookAgain, .unasked, .doesNotSquare, .worthKeeping, .enoughToClose, .stuck,
            .searchRoom(room: "dome room"), .searchRoom(room: nil),
            .talkTo(suspect: M.bell, name: "Marcus Bell"),
            .pressOn(suspect: M.vance, name: "Dr. Imogen Vance", topic: "the gift shop"),
            .pinFrom(suspect: M.park, name: "Theo Park", topic: "the master key"),
            .reviewAndDecide(items: ["gift shop till log", "statement from Theo Park"]),
            .take(item: "coat-check ticket", room: "cloakroom"), .take(item: "coat-check ticket", room: nil),
            .ask(suspect: M.bell, name: "Marcus Bell", topic: "the coat check"),
            .confront(suspect: M.vance, name: "Dr. Imogen Vance", story: "I was in the shop.", item: "gift shop till log"),
            .confront(suspect: M.vance, name: "Dr. Imogen Vance", story: nil, item: "gift shop till log"),
            .pin(suspect: M.park, name: "Theo Park", topic: "the master key"),
            .warmUp(suspect: M.park, name: "Theo Park", approach: .warm),
            .warmUp(suspect: M.vance, name: "Dr. Imogen Vance", approach: .pressing),
            .warmUp(suspect: M.bell, name: "Marcus Bell", approach: .neutral),
            .accuse(suspect: M.vance, name: "Dr. Imogen Vance", cite: ["gift shop till log"]),
        ]
        for lead in leads {
            let nudge = ScriptedMonologue.nudge(lead)
            #expect(!nudge.isEmpty)
            #expect(MonologueGuard.staysOnLead(nudge, lead: lead), "Off lead: \(nudge)")
            if lead.strength == .nudge {
                #expect(!nudge.contains("Vance") && !nudge.contains("Park") && !nudge.contains("Bell"), "Not vague: \(nudge)")
            }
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
        #expect(monologue.budget(in: store).used == MonologueBudget.allowance(for: try #require(store.caseFile)))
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

    @Test func theChosenStrengthReachesTheGame() async throws {
        let store = try store()
        store.beginInvestigation()
        let monologue = DetectiveMonologue(isEnabled: true)
        monologue.think(in: store, strength: .answer)
        await monologue.activeThought?.value
        #expect(store.state?.hints.strongest == .answer)
        #expect(monologue.thought?.strength == .answer)
        #expect(store.state?.hints.used == 1)
    }

    @Test func roomTitlesReadAsPlainWords() {
        let layout = SceneLayout(bounds: .init(center: .zero, size: .one), rooms: [:], suspects: [:], suspectRoom: [:],
                                 evidence: [:], evidenceRoom: [:], hidingPlace: .init(center: .zero, size: .one),
                                 prizeHome: .init(center: .zero, size: .one),
                                 roomTitles: [RoomID("domeRoom"): "Dome Room"])
        #expect(DetectiveMonologue.roomTitle(RoomID("domeRoom"), layout: layout) == "dome room")
        #expect(DetectiveMonologue.roomTitle(RoomID("orchidRoom"), layout: layout) == "orchid room")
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
