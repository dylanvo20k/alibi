// AlibiTests/ScriptedPlaythroughTests.swift
// End-to-end scripted playthroughs through `Interrogating` and `Judging`, plus scripted-path
// edge cases and the app gate rules. Owned by workstream D.
import Foundation
import Testing
@testable import Alibi

// MARK: - Fixture

/// One game: real engine, scripted AI with no streaming delay, moves recorded in `GameState`.
@MainActor
final class ScriptedGame {
    static let caseID = "halley-lens"

    let caseFile: CaseFile
    let judge: any Judging
    var state: GameState
    private var interrogators: [SuspectID: any Interrogating] = [:]
    private(set) var log: [String] = []

    init(wordDelay: Duration = .zero) throws {
        caseFile = try CaseRepository().loadCase(id: Self.caseID)
        let provider = ScriptedAIProvider(reason: .forced, wordDelay: wordDelay)
        for suspect in caseFile.suspects {
            let mind = SuspectMind(suspect: suspect, caseFile: caseFile)
            interrogators[suspect.id] = provider.makeInterrogator(for: suspect, mind: mind, in: caseFile)
        }
        judge = provider.makeJudge(for: caseFile)
        state = GameState(caseFile: caseFile)
    }

    // Lookups by the names and titles in PLAN section 3, so the test does not guess IDs.

    func suspect(named fragment: String) throws -> Suspect {
        try #require(caseFile.suspects.first { $0.name.localizedCaseInsensitiveContains(fragment) },
                     "No suspect named like \(fragment)")
    }

    func evidence(titled fragments: String...) throws -> Evidence {
        try #require(caseFile.evidence.first { item in
            fragments.allSatisfy { item.title.localizedCaseInsensitiveContains($0) }
        }, "No evidence titled like \(fragments)")
    }

    /// The evidence titled like `fragment` that breaks one of `suspect`'s memories.
    func breaker(for suspect: Suspect, titled fragment: String) throws -> Evidence {
        try #require(caseFile.evidence.first { item in
            item.title.localizedCaseInsensitiveContains(fragment)
                && suspect.memories.contains { Self.breakers(of: $0).contains(.evidence(item.id)) }
        }, "No evidence titled like \(fragment) breaks a memory of \(suspect.name)")
    }

    static func breakers(of memory: Memory) -> [Proof] {
        switch memory.policy {
        case .lie(_, _, let proofs), .withhold(_, _, let proofs): proofs
        case .truthful: []
        }
    }

    func interrogator(for suspect: Suspect) throws -> any Interrogating {
        try #require(interrogators[suspect.id])
    }

    /// The memory of `suspect` whose lie or withhold is broken by `evidence`.
    func memory(of suspect: Suspect, brokenBy evidence: Evidence) throws -> Memory {
        try #require(suspect.memories.first { Self.breakers(of: $0).contains(.evidence(evidence.id)) }, "\(suspect.name) has no memory broken by \(evidence.title)")
    }

    /// A question that touches `topic`, built from its first keyword.
    func question(about topic: TopicID) throws -> String {
        let topic = try #require(caseFile.topics.first { $0.id == topic })
        let keyword = try #require(topic.keywords.first)
        return "Tell me about the \(keyword)."
    }

    // Moves

    struct Turn {
        var partials: [String]
        var reply: SuspectReply
        var messageID: UUID
    }

    @discardableResult
    func ask(_ suspect: Suspect, _ text: String) async throws -> Turn {
        try await play(.question(text), to: suspect)
    }

    @discardableResult
    func present(_ evidence: Evidence, to suspect: Suspect) async throws -> Turn {
        try await play(.present(.evidence(evidence.id), title: evidence.title, comment: nil), to: suspect)
    }

    private func play(_ move: PlayerMove, to suspect: Suspect) async throws -> Turn {
        let interrogator = try #require(interrogators[suspect.id])
        _ = state.recordPlayerMove(move, to: suspect.id)
        var partials: [String] = []
        var final: SuspectReply?
        for try await event in interrogator.ask(move) {
            switch event {
            case .partial(let text):
                partials.append(text)
                log.append("P|\(suspect.id.rawValue)|\(text)")
            case .final(let reply):
                #expect(final == nil, "More than one .final event")
                final = reply
                log.append("F|\(suspect.id.rawValue)|\(Self.render(reply))")
            }
        }
        let reply = try #require(final, "Stream ended without .final")
        state.recordReply(reply, from: suspect.id)
        let messageID = try #require(state.transcripts[suspect.id]?.last?.id)
        return Turn(partials: partials, reply: reply, messageID: messageID)
    }

    func pin(_ turn: Turn) throws -> NotebookEntry {
        let entry = state.pin(messageID: turn.messageID)
        return try #require(entry, "Reply was not pinnable")
    }

    /// Evidence is found in the scene: take it (collect) the first time it is needed.
    func notebookEntry(for evidence: Evidence) throws -> NotebookEntry {
        if let entry = state.notebook.first(where: { $0.content == .evidence(evidence.id) }) { return entry }
        let collected = state.collect(evidence.id)
        return try #require(collected, "\(evidence.title) could not be collected")
    }

    func accuse(_ culprit: Suspect, citing cited: [NotebookEntry], theory: String = "") async -> (RulesResult, Verdict) {
        let accusation = Accusation(culprit: culprit.id, cited: cited, theory: theory)
        let rules = VerdictRules(caseFile: caseFile).evaluate(accusation)
        let verdict = await judge.verdict(for: accusation, rules: rules)
        return (rules, verdict)
    }

    static func render(_ reply: SuspectReply) -> String {
        [
            reply.text,
            reply.claims.map(\.rawValue).joined(separator: ","),
            reply.brokeMemories.map(\.rawValue).joined(separator: ","),
            "\(reply.origin)",
            "\(reply.countsAgainstLimit)",
            "\(reply.isPinnable)",
        ].joined(separator: "|")
    }
}

func claimID(_ memory: Memory, _ kind: ClaimKind) -> ClaimID {
    ClaimID(rawValue: "\(memory.id.rawValue)/\(kind.rawValue)")
}

// MARK: - Reference playthrough

/// The reference solution from PLAN section 3, played through the scripted AI.
@MainActor
struct ReferenceRun {
    let game: ScriptedGame
    let vance: Suspect, park: Suspect, bell: Suspect
    let vanceAdmission: NotebookEntry
    let parkAdmission: NotebookEntry
    let bellAdmission: NotebookEntry
    let saleMemo: NotebookEntry

    static func play(in game: ScriptedGame) async throws -> ReferenceRun {
        let vance = try game.suspect(named: "Vance")
        let park = try game.suspect(named: "Park")
        let bell = try game.suspect(named: "Bell")
        #expect(game.caseFile.solution.culprit == vance.id)

        // Vance: alibi (gift shop) broken by the till log.
        let tillLog = try game.breaker(for: vance, titled: "till")
        let alibi = try game.memory(of: vance, brokenBy: tillLog)
        let vanceCover = try await game.ask(vance, try game.question(about: alibi.topic))
        #expect(vanceCover.reply.claims.contains(claimID(alibi, .cover)))
        #expect(!vanceCover.reply.claims.contains(claimID(alibi, .admission)))
        let vanceBreak = try await game.present(tillLog, to: vance)
        #expect(vanceBreak.reply.brokeMemories.contains(alibi.id))
        #expect(vanceBreak.reply.claims.contains(claimID(alibi, .admission)))

        // Park: withholds the key until shown the key cabinet log.
        let keyLog = try game.breaker(for: park, titled: "key")
        let key = try game.memory(of: park, brokenBy: keyLog)
        let parkDeflects = try await game.ask(park, try game.question(about: key.topic))
        #expect(parkDeflects.reply.claims.contains(claimID(key, .deflection)))
        let parkUnlock = try await game.present(keyLog, to: park)
        #expect(parkUnlock.reply.brokeMemories.contains(key.id))
        #expect(parkUnlock.reply.claims.contains(claimID(key, .admission)))

        // Bell: never left the reception, until the coat-check ticket.
        let ticket = try game.breaker(for: bell, titled: "coat")
        let reception = try game.memory(of: bell, brokenBy: ticket)
        let bellCover = try await game.ask(bell, try game.question(about: reception.topic))
        #expect(bellCover.reply.claims.contains(claimID(reception, .cover)))
        let bellBreak = try await game.present(ticket, to: bell)
        #expect(bellBreak.reply.brokeMemories.contains(reception.id))

        return ReferenceRun(
            game: game, vance: vance, park: park, bell: bell,
            vanceAdmission: try game.pin(vanceBreak),
            parkAdmission: try game.pin(parkUnlock),
            bellAdmission: try game.pin(bellBreak),
            saleMemo: try game.notebookEntry(for: try game.evidence(titled: "sale"))
        )
    }

    /// Opportunity (Vance's broken alibi), means (Park's key admission), motive (sale memo).
    var referenceCitations: [NotebookEntry] { [vanceAdmission, parkAdmission, saleMemo] }
}

@MainActor
@Suite("Scripted playthrough")
struct ScriptedPlaythroughTests {
    @Test func referenceSolutionIsSolved() async throws {
        let game = try ScriptedGame()
        let run = try await ReferenceRun.play(in: game)
        let (rules, verdict) = await game.accuse(run.vance, citing: run.referenceCitations,
                                                  theory: "She borrowed the key and hid the lens.")
        #expect(rules.outcome == .solved)
        #expect(rules.satisfied == [.motive, .means, .opportunity])
        #expect(verdict.rules == rules)
        #expect(verdict.motive == .established)
        #expect(verdict.means == .established)
        #expect(verdict.opportunity == .established)
        #expect(verdict.origin == .scripted)
        #expect(verdict.irrelevantItems.isEmpty)
        #expect(verdict.solutionNarrative == game.caseFile.solution.narrative)
        #expect(verdict.summary.contains(run.vance.name))
        #expect(game.state.questionsLeft[run.vance.id] == game.caseFile.questionsPerSuspect - 2)
    }

    @Test func wrongCulpritIsRejected() async throws {
        let game = try ScriptedGame()
        let run = try await ReferenceRun.play(in: game)
        let (rules, verdict) = await game.accuse(run.bell, citing: [run.bellAdmission, run.parkAdmission, run.saleMemo])
        #expect(rules.outcome == .wrongCulprit)
        #expect(verdict.rules.outcome == .wrongCulprit)
        #expect(verdict.summary.contains(run.bell.name))
        #expect(verdict.solutionNarrative == game.caseFile.solution.narrative)
    }

    @Test func rightCulpritWithThinCaseIsWeak() async throws {
        let game = try ScriptedGame()
        let run = try await ReferenceRun.play(in: game)
        let (rules, verdict) = await game.accuse(run.vance, citing: [run.saleMemo])
        #expect(rules.outcome == .rightCulpritWeakCase)
        #expect(verdict.opportunity == .unsupported)
        #expect(verdict.means == .unsupported)
    }

    @Test func repliesAreByteForByteDeterministic() async throws {
        let first = try ScriptedGame()
        _ = try await ReferenceRun.play(in: first)
        let second = try ScriptedGame()
        _ = try await ReferenceRun.play(in: second)
        #expect(!first.log.isEmpty)
        #expect(first.log == second.log)
    }
}

// MARK: - Scripted interrogator behavior

@MainActor
@Suite("Scripted interrogator")
struct ScriptedInterrogatorTests {
    @Test func streamingIsCumulativeAndEndsInFinal() async throws {
        let game = try ScriptedGame()
        let vance = try game.suspect(named: "Vance")
        let alibi = try game.memory(of: vance, brokenBy: try game.breaker(for: vance, titled: "till"))
        let turn = try await game.ask(vance, try game.question(about: alibi.topic))
        #expect(!turn.partials.isEmpty)
        for (earlier, later) in zip(turn.partials, turn.partials.dropFirst()) {
            #expect(later.hasPrefix(earlier) && later.count > earlier.count)
        }
        #expect(turn.partials.last == turn.reply.text)
        #expect(turn.reply.origin == .scripted)
        #expect(turn.reply.isPinnable)
        #expect(turn.reply.countsAgainstLimit)
    }

    @Test func unmatchedQuestionGetsDontKnow() async throws {
        let game = try ScriptedGame()
        let park = try game.suspect(named: "Park")
        let turn = try await game.ask(park, "Xylophone quokka zeppelin?")
        #expect(turn.reply.text == park.fallbackLines.dontKnow)
        #expect(turn.reply.claims.isEmpty)
        #expect(!turn.reply.isPinnable)
    }

    @Test func irrelevantEvidenceGetsNoEffect() async throws {
        let game = try ScriptedGame()
        for suspect in game.caseFile.suspects {
            let breakers = Set(suspect.memories.flatMap(ScriptedGame.breakers(of:)))
            guard let unrelated = game.caseFile.evidence.first(where: { !breakers.contains(.evidence($0.id)) }) else {
                continue
            }
            let turn = try await game.present(unrelated, to: suspect)
            #expect(turn.reply.text == suspect.fallbackLines.noEffect)
            #expect(turn.reply.brokeMemories.isEmpty)
            #expect(turn.reply.claims.isEmpty)
            #expect(!turn.reply.isPinnable)
            return
        }
        Issue.record("Every evidence item affects every suspect; nothing to test")
    }

    @Test func coverAndAdmissionNeverServedTogether() async throws {
        let game = try ScriptedGame()
        let vance = try game.suspect(named: "Vance")
        let tillLog = try game.breaker(for: vance, titled: "till")
        let alibi = try game.memory(of: vance, brokenBy: tillLog)
        let question = try game.question(about: alibi.topic)

        let before = try await game.ask(vance, question)
        #expect(before.reply.claims.contains(claimID(alibi, .cover)))
        #expect(!before.reply.claims.contains(claimID(alibi, .admission)))

        try await game.present(tillLog, to: vance)
        let after = try await game.ask(vance, question)
        #expect(after.reply.claims.contains(claimID(alibi, .admission)))
        #expect(!after.reply.claims.contains(claimID(alibi, .cover)))
    }

    @Test func cancellingTheStreamThrowsCancellation() async throws {
        let game = try ScriptedGame(wordDelay: .milliseconds(200))
        let vance = try game.suspect(named: "Vance")
        let alibi = try game.memory(of: vance, brokenBy: try game.breaker(for: vance, titled: "till"))
        let question = try game.question(about: alibi.topic)
        let interrogator = try game.interrogator(for: vance)
        let consumer = Task {
            var finals = 0
            for try await event in interrogator.ask(.question(question)) {
                if case .final = event { finals += 1 }
            }
            return finals
        }
        try await Task.sleep(for: .milliseconds(50))
        consumer.cancel()
        let result = await consumer.result
        switch result {
        case .success(let finals): #expect(finals == 0, "Turn completed despite cancellation")
        case .failure(let error): #expect(error is CancellationError)
        }
    }

    @Test(arguments: [
        ("Look, ...", "I was in the shop.", "Look, I was in the shop."),
        ("Look, ...", "The shop was dark.", "Look, the shop was dark."),
        ("Honestly,", "Theo had the key.", "Honestly, Theo had the key."),
        ("Well.", "The shop was dark.", "Well. The shop was dark."),
        ("", "The shop was dark.", "The shop was dark."),
        ("Look\u{2026}", "I'm sure.", "Look, I'm sure."),
        ("Detective,", "Right after the toast I went down.", "Detective, right after the toast I went down."),
    ])
    func openerJoining(opener: String, body: String, expected: String) {
        #expect(ScriptedReplyComposer.join(opener: opener, body: body) == expected)
    }

    @Test func judgeTruncatesOnAWordBoundary() {
        #expect(ScriptedJudge.truncate("I went to photograph the lens before the sale.", to: 30) == "I went to photograph the\u{2026}")
        #expect(ScriptedJudge.truncate("Short.", to: 30) == "Short.")
    }

    @Test func partialsEndWithFullText() {
        let text = "One two  three."
        let partials = ScriptedReplyComposer.partials(of: text)
        #expect(partials.last == text)
        #expect(partials.first == "One")
    }
}

// MARK: - Scripted judge

@MainActor
@Suite("Scripted judge")
struct ScriptedJudgeTests {
    @Test func compareFindsAuthoredContradiction() async throws {
        let caseFile = try CaseRepository().loadCase(id: ScriptedGame.caseID)
        let authored = try #require(caseFile.contradictions.first, "Case has no authored contradictions")
        let judge = ScriptedJudge(caseFile: caseFile)
        let someone = try #require(caseFile.suspects.first).id
        let a = Statement(id: UUID(), suspect: someone, text: "A", claims: [authored.a])
        let b = Statement(id: UUID(), suspect: someone, text: "B", claims: [authored.b])

        let finding = await judge.compare(a, b)
        #expect(finding.relation == .contradict)
        #expect(finding.isAuthored)
        #expect(finding.explanation == authored.explanation)
        #expect(await judge.compare(b, a).relation == .contradict)
    }

    @Test func compareUnrelatedStatements() async throws {
        let caseFile = try CaseRepository().loadCase(id: ScriptedGame.caseID)
        let judge = ScriptedJudge(caseFile: caseFile)
        let someone = try #require(caseFile.suspects.first).id
        let a = Statement(id: UUID(), suspect: someone, text: "A", claims: [])
        let b = Statement(id: UUID(), suspect: someone, text: "B", claims: [])
        let finding = await judge.compare(a, b)
        #expect(finding.relation == .unrelated)
        #expect(!finding.isAuthored)
    }

    @Test func listFormatting() {
        #expect(ScriptedJudge.list([]) == "nothing")
        #expect(ScriptedJudge.list(["motive"]) == "motive")
        #expect(ScriptedJudge.list(["motive", "means"]) == "motive and means")
        #expect(ScriptedJudge.list(["motive", "means", "opportunity"]) == "motive, means, and opportunity")
    }
}

// MARK: - App gate

@Suite("App environment")
struct AppEnvironmentTests {
    @Test func forcedArgumentParsing() {
        #expect(AppEnvironment.isForcedScripted(["Alibi", "-AlibiForceScripted", "YES"]))
        #expect(AppEnvironment.isForcedScripted(["Alibi", "-AlibiForceScripted", "1"]))
        #expect(AppEnvironment.isForcedScripted(["Alibi", "-AlibiForceScripted"]))
        #expect(!AppEnvironment.isForcedScripted(["Alibi", "-AlibiForceScripted", "NO"]))
        #expect(!AppEnvironment.isForcedScripted(["Alibi"]))
    }

    @Test func gateRules() {
        #expect(AppEnvironment.gate(for: .live, isDebugBuild: false) == .play)
        #expect(AppEnvironment.gate(for: .live, isDebugBuild: true) == .play)
        #expect(AppEnvironment.gate(for: .scripted(.forced), isDebugBuild: false) == .play)
        #expect(AppEnvironment.gate(for: .scripted(.intelligenceOff), isDebugBuild: true) == .play)
        #expect(AppEnvironment.gate(for: .scripted(.intelligenceOff), isDebugBuild: false)
                == .requiresIntelligence(.intelligenceOff))
        #expect(AppEnvironment.gate(for: .scripted(.deviceNotEligible), isDebugBuild: false)
                == .requiresIntelligence(.deviceNotEligible))
    }

    @MainActor
    @Test func forcedEnvironmentPlaysScripted() {
        let environment = AppEnvironment.make(arguments: ["Alibi", "-AlibiForceScripted", "YES"])
        #expect(environment.gate == .play)
        #expect(environment.store.mode == .scripted(.forced))
    }
}
