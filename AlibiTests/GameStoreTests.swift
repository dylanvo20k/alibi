// AlibiTests/GameStoreTests.swift
// GameStore behavior against an in-test stub AI provider and a small in-test case. Owned by workstream C.
import Foundation
import Testing
@testable import Alibi

// MARK: - Fixture case

private enum Fixture {
    static let ada = SuspectID(rawValue: "ada")
    static let bob = SuspectID(rawValue: "bob")
    static let till = EvidenceID(rawValue: "till")
    static let adaWhere = MemoryID(rawValue: "ada-where")
    static let adaAdmission = ClaimID(rawValue: "ada-where/admission")
    static let adaCover = ClaimID(rawValue: "ada-where/cover")
    static let cap = 3

    static func fallback(_ name: String) -> FallbackLines {
        FallbackLines(dontKnow: "\(name) doesn't know.", deflect: "Ask me about the evening.", noEffect: "So?")
    }

    static let caseFile = CaseFile(
        id: "fixture",
        title: "The Fixture",
        briefing: "Something went missing. Find out who took it.",
        setting: "A small party in a house.",
        topics: [
            Topic(id: TopicID(rawValue: "where"), label: "Whereabouts", keywords: ["where"]),
            Topic(id: TopicID(rawValue: "why"), label: "Motive", keywords: ["why"]),
        ],
        facts: [],
        suspects: [
            Suspect(id: ada, name: "Ada Lane", role: "Host",
                    persona: Persona(voice: "Brisk.", demeanor: "Guarded.", openers: []),
                    memories: [
                        Memory(id: adaWhere, topic: TopicID(rawValue: "where"), about: nil,
                               policy: .lie(cover: "I was in the shop.", admission: "I was in the study.",
                                            brokenBy: [.evidence(till)])),
                        Memory(id: MemoryID(rawValue: "ada-why"), topic: TopicID(rawValue: "why"), about: nil,
                               policy: .truthful(text: "I hated the sale.")),
                    ],
                    fallbackLines: fallback("Ada")),
            Suspect(id: bob, name: "Bob Reed", role: "Guest",
                    persona: Persona(voice: "Slow.", demeanor: "Calm.", openers: []),
                    memories: [
                        Memory(id: MemoryID(rawValue: "bob-where"), topic: TopicID(rawValue: "where"), about: nil,
                               policy: .truthful(text: "I was in the garden.")),
                    ],
                    fallbackLines: fallback("Bob")),
        ],
        evidence: [
            Evidence(id: till, title: "Till log", detail: "The shop closed early.", availableAtStart: true),
        ],
        contradictions: [],
        solution: Solution(
            culprit: ada, motive: "The sale.", method: "Walked in.", narrative: "Ada did it.",
            requiredProof: [
                ProofGroup(id: .opportunity, anyOf: [.claim(adaAdmission)]),
                ProofGroup(id: .means, anyOf: [.evidence(till)]),
                ProofGroup(id: .motive, anyOf: [.claim(ClaimID(rawValue: "ada-why/truth"))]),
            ],
            groupsNeededToSolve: 2),
        questionsPerSuspect: cap)
}

// MARK: - Stub AI

/// Drives the real `SuspectMind`, so claim IDs and disclosure are the engine's.
private struct StubInterrogator: Interrogating {
    let suspect: Suspect
    let mind: SuspectMind
    /// When true, yields one partial and then waits until cancelled.
    let hangs: Bool

    func prewarm() async {}

    func ask(_ move: PlayerMove) -> AsyncThrowingStream<InterrogationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if hangs {
                        continuation.yield(.partial("Well…"))
                        try await Task.sleep(for: .seconds(60))
                    }
                    await mind.beginTurn()
                    var broke: [MemoryID] = []
                    var texts: [String] = []
                    switch move {
                    case .question(let text):
                        texts = await mind.recall(matching: text).map(\.text)
                    case .present(let proof, _, _):
                        if case .broke(let claims) = await mind.present(proof) {
                            broke = claims.map(\.memory)
                            texts = claims.map(\.text)
                        }
                    }
                    let claims = await mind.endTurn()
                    let text = texts.isEmpty ? suspect.fallbackLines.dontKnow : texts.joined(separator: " ")
                    continuation.yield(.partial(text))
                    continuation.yield(.final(SuspectReply(
                        text: text, claims: claims, brokeMemories: broke, origin: .scripted,
                        countsAgainstLimit: true, isPinnable: !claims.isEmpty)))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private struct StubJudge: Judging {
    func prewarm() async {}

    func verdict(for accusation: Accusation, rules: RulesResult) async -> Verdict {
        func grade(_ kind: ProofGroup.Kind) -> Support { rules.satisfied.contains(kind) ? .established : .unsupported }
        return Verdict(rules: rules, motive: grade(.motive), means: grade(.means), opportunity: grade(.opportunity),
                       summary: "Stub summary.", irrelevantItems: [], solutionNarrative: "Ada did it.",
                       origin: .scripted)
    }

    func compare(_ a: Statement, _ b: Statement) async -> ContradictionFinding {
        ContradictionFinding(relation: .contradict, explanation: "They conflict.", isAuthored: false)
    }
}

private struct StubProvider: AIProvider {
    var hanging: Set<SuspectID> = []
    var mode: AIMode { .scripted(.forced) }

    func makeInterrogator(for suspect: Suspect, mind: SuspectMind, in caseFile: CaseFile) -> any Interrogating {
        StubInterrogator(suspect: suspect, mind: mind, hangs: hanging.contains(suspect.id))
    }

    func makeJudge(for caseFile: CaseFile) -> any Judging { StubJudge() }
}

// MARK: - Tests

@MainActor
@Suite("GameStore")
struct GameStoreTests {
    private func makeStore(hanging: Set<SuspectID> = []) -> GameStore {
        let store = GameStore(provider: StubProvider(hanging: hanging), repository: CaseRepository())
        store.start(Fixture.caseFile)
        store.beginInvestigation()
        return store
    }

    private func ask(_ store: GameStore, _ text: String) async {
        store.draft = text
        store.send()
        await store.activeTurn?.value
    }

    private func tillEntry(_ store: GameStore) throws -> NotebookEntry {
        try #require(store.notebook.first { $0.content == .evidence(Fixture.till) })
    }

    @Test func startGoesToBriefingThenInvestigation() {
        let store = GameStore(provider: StubProvider(), repository: CaseRepository())
        #expect(store.phase == .title)
        store.start(Fixture.caseFile)
        #expect(store.phase == .briefing)
        #expect(store.notebook.count == 1)
        store.beginInvestigation()
        #expect(store.phase == .investigation)
    }

    @Test func sendRecordsQuestionAndReply() async {
        let store = makeStore()
        store.select(Fixture.ada)
        await ask(store, "Where were you?")

        let transcript = store.transcript(for: Fixture.ada)
        #expect(transcript.count == 2)
        #expect(transcript.first?.author == .player)
        #expect(transcript.first?.text == "Where were you?")
        #expect(transcript.last?.text == "I was in the shop.")
        #expect(transcript.last?.reply?.claims == [Fixture.adaCover])
        #expect(store.questionsLeft(for: Fixture.ada) == Fixture.cap - 1)
        #expect(store.draft.isEmpty)
        #expect(!store.isAnswering)
        #expect(store.streamingText == nil)
        #expect(store.pendingMove == nil)
    }

    @Test func sendIgnoresBlankDraftAndNoSelection() async {
        let store = makeStore()
        store.draft = "Where were you?"
        store.send()                                    // no suspect selected
        #expect(store.activeTurn == nil)
        #expect(store.draft == "Where were you?")

        store.select(Fixture.ada)
        store.draft = "   "
        store.send()
        #expect(store.activeTurn == nil)
        #expect(store.transcript(for: Fixture.ada).isEmpty)
    }

    @Test func sendIsBlockedWhileAnswering() async {
        let store = makeStore(hanging: [Fixture.ada])
        store.select(Fixture.ada)
        store.draft = "Where were you?"
        store.send()
        #expect(store.isAnswering)
        store.draft = "Why?"
        store.send()
        #expect(store.draft == "Why?")                  // second send did nothing
        #expect(!store.canSendMove)
        store.restart()
    }

    @Test func draftIsCappedAt200Characters() {
        let store = makeStore()
        store.draft = String(repeating: "a", count: 300)
        #expect(store.draft.count == GameStore.draftLimit)
    }

    @Test func presentBreaksTheLie() async throws {
        let store = makeStore()
        store.select(Fixture.ada)
        store.present(try tillEntry(store))
        await store.activeTurn?.value

        let transcript = store.transcript(for: Fixture.ada)
        #expect(transcript.count == 2)
        #expect(transcript.first?.presented == .evidence(Fixture.till))
        #expect(transcript.last?.reply?.brokeMemories == [Fixture.adaWhere])
        #expect(transcript.last?.reply?.claims == [Fixture.adaAdmission])
        #expect(transcript.last?.text == "I was in the study.")
    }

    @Test func presentUsesDraftAsComment() async throws {
        let store = makeStore()
        store.select(Fixture.ada)
        store.draft = "Explain this."
        store.present(try tillEntry(store))
        await store.activeTurn?.value
        #expect(store.transcript(for: Fixture.ada).first?.text == "Explain this.")
        #expect(store.draft.isEmpty)
    }

    @Test func pinAddsStatementOnce() async throws {
        let store = makeStore()
        store.select(Fixture.ada)
        await ask(store, "Where were you?")
        let reply = try #require(store.transcript(for: Fixture.ada).last)
        #expect(store.canPin(reply))

        store.pin(messageID: reply.id)
        #expect(store.statementEntries.count == 1)
        #expect(store.isPinned(reply))
        #expect(!store.canPin(reply))

        store.pin(messageID: reply.id)
        #expect(store.statementEntries.count == 1)

        // A player message is never pinnable.
        let question = try #require(store.transcript(for: Fixture.ada).first)
        store.pin(messageID: question.id)
        #expect(store.statementEntries.count == 1)
    }

    @Test func questionCapStopsSending() async {
        let store = makeStore()
        store.select(Fixture.bob)
        for _ in 0..<Fixture.cap { await ask(store, "Where were you?") }
        #expect(store.questionsLeft(for: Fixture.bob) == 0)
        #expect(store.state?.canAsk(Fixture.bob) == false)
        #expect(!store.canSendMove)

        await ask(store, "Where were you?")
        #expect(store.transcript(for: Fixture.bob).count == Fixture.cap * 2)
        // Other suspects are unaffected.
        #expect(store.questionsLeft(for: Fixture.ada) == Fixture.cap)
    }

    @Test func switchingSuspectMidStreamCancelsAndRefunds() async throws {
        let store = makeStore(hanging: [Fixture.ada])
        store.select(Fixture.ada)
        store.draft = "Where were you?"
        store.send()
        let turn = try #require(store.activeTurn)
        for _ in 0..<1_000 where store.streamingText != "Well…" { await Task.yield() }
        #expect(store.streamingText == "Well…")
        #expect(store.answeringSuspect == Fixture.ada)

        store.select(Fixture.bob)
        #expect(!store.isAnswering)
        #expect(store.streamingText == nil)
        #expect(store.pendingMove == nil)
        await turn.value

        #expect(store.transcript(for: Fixture.ada).isEmpty)
        #expect(store.questionsLeft(for: Fixture.ada) == Fixture.cap)
        #expect(store.selectedSuspect == Fixture.bob)
        // The withdrawn question goes back into the field (QA-11).
        #expect(store.draft == "Where were you?")

        // The new suspect can be questioned right away.
        store.draft = ""
        await ask(store, "Where were you?")
        #expect(store.transcript(for: Fixture.bob).count == 2)
    }

    @Test func reselectingSameSuspectDoesNotCancel() async {
        let store = makeStore(hanging: [Fixture.ada])
        store.select(Fixture.ada)
        store.draft = "Where were you?"
        store.send()
        store.select(Fixture.ada)
        #expect(store.isAnswering)
        store.restart()
        #expect(!store.isAnswering)
    }

    @Test func compareAddsContradictionNote() async throws {
        let store = makeStore()
        store.select(Fixture.ada)
        await ask(store, "Where were you?")
        store.select(Fixture.bob)
        await ask(store, "Where were you?")
        for suspect in [Fixture.ada, Fixture.bob] {
            store.pin(messageID: try #require(store.transcript(for: suspect).last).id)
        }
        let statements = store.statementEntries
        #expect(statements.count == 2)

        await store.compare(statements[0], statements[1])
        #expect(store.lastFinding?.relation == .contradict)
        await store.compare(statements[1], statements[0])  // same pair, no duplicate
        let notes = store.notebook.filter { if case .contradiction = $0.content { true } else { false } }
        #expect(notes.count == 1)
    }

    @Test func accuseWithEnoughProofSolves() async throws {
        let store = makeStore()
        store.select(Fixture.ada)
        store.present(try tillEntry(store))
        await store.activeTurn?.value
        let admission = try #require(store.transcript(for: Fixture.ada).last)
        store.pin(messageID: admission.id)
        let statement = try #require(store.statementEntries.first)

        await store.accuse(Accusation(culprit: Fixture.ada, cited: [try tillEntry(store), statement], theory: ""))
        #expect(store.phase == .verdict)
        #expect(store.state?.verdict?.rules.outcome == .solved)
        #expect(store.state?.verdict?.rules.satisfied == [.means, .opportunity])
        #expect(store.lastAccusation?.culprit == Fixture.ada)
        #expect(!store.canSendMove)

        // The reveal marks Ada's lie as broken.
        let reveal = store.lieReveal()
        #expect(reveal.count == 1)
        #expect(reveal.first?.broken == true)
        #expect(store.wasDeceptive(statement) == false)
    }

    @Test func accuseWrongCulprit() async throws {
        let store = makeStore()
        await store.accuse(Accusation(culprit: Fixture.bob, cited: [try tillEntry(store)], theory: ""))
        #expect(store.state?.verdict?.rules.outcome == .wrongCulprit)
        #expect(store.phase == .verdict)
    }

    @Test func accuseRejectsBadCitationCounts() async throws {
        let store = makeStore()
        await store.accuse(Accusation(culprit: Fixture.ada, cited: [], theory: ""))
        #expect(store.phase == .investigation)
        let till = try tillEntry(store)
        await store.accuse(Accusation(culprit: Fixture.ada, cited: Array(repeating: till, count: 5), theory: ""))
        #expect(store.state?.verdict == nil)
    }

    @Test func accuseCancelsTurnInFlight() async throws {
        let store = makeStore(hanging: [Fixture.ada])
        store.select(Fixture.ada)
        store.draft = "Where were you?"
        store.send()
        #expect(store.isAnswering)
        await store.accuse(Accusation(culprit: Fixture.ada, cited: [try tillEntry(store)], theory: ""))
        #expect(!store.isAnswering)
        #expect(store.transcript(for: Fixture.ada).isEmpty)
        #expect(store.state?.verdict?.rules.outcome == .rightCulpritWeakCase)
    }

    @Test func claimKindParsesClaimIDs() {
        let store = makeStore()
        #expect(store.claimKind(Fixture.adaCover) == .cover)
        #expect(store.claimKind(Fixture.adaAdmission) == .admission)
        #expect(store.claimKind(ClaimID(rawValue: "nonsense")) == nil)
    }

    @Test func restartReturnsHome() async {
        let store = makeStore()
        store.select(Fixture.ada)
        await ask(store, "Where were you?")
        store.restart()
        #expect(store.phase == .title)
        #expect(store.caseFile == nil)
        #expect(store.state == nil)
        #expect(store.selectedSuspect == nil)
    }
}
