// AlibiTests/Interrogation/FaceToFaceTests.swift
// SF2 Face to Face: who a statement can be put to, the play over a real store, the aside under the claim
// guard, and the pressure a confrontation adds. Owned by INT.
import Foundation
import Testing
@testable import Alibi

enum F2F {
    static let vance = SuspectID(rawValue: "vance")
    static let park = SuspectID(rawValue: "park")
    static let bell = SuspectID(rawValue: "bell")
    static let parkStairs = ClaimID(rawValue: "park-stairs/truth")
    static let bellStairs = MemoryID(rawValue: "bell-stairs")

    /// A store in the Halley investigation, scripted and instant.
    @MainActor static func store(wordDelay: Duration = .zero) throws -> GameStore {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: wordDelay),
                              repository: CaseRepository())
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        store.features.faceToFace.timing = .instant
        store.features.faceToFace.makeAside = { _, _ in ScriptedAside(wordDelay: .zero) }
        return store
    }

    /// Asks Park about the stairs and pins his answer. Returns the notebook entry.
    @MainActor static func pinParkOnStairs(_ store: GameStore) async throws -> NotebookEntry {
        store.select(park)
        store.draft = "Did you see anyone on the stairs?"
        store.send()
        await store.activeTurn?.value
        let reply = try #require(store.transcript(for: park).last)
        #expect(reply.reply?.claims.contains(parkStairs) == true)
        store.pin(messageID: reply.id)
        return try #require(store.statementEntries.last)
    }

    static func statement(by suspect: SuspectID, claims: [ClaimID] = []) -> NotebookEntry {
        NotebookEntry(id: UUID(), content: .statement(Statement(id: UUID(), suspect: suspect, text: "…", claims: claims)))
    }
}

// MARK: - Rules

@Suite struct FaceToFaceRulesTests {
    @Test func statementsGoToEveryOtherSuspectInCaseOrder() throws {
        let caseFile = try EngineFixtures.halley()
        let state = GameState(caseFile: caseFile)
        let hosts = FaceToFaceRules.hosts(for: F2F.statement(by: F2F.park), caseFile: caseFile, state: state)
        #expect(hosts.map(\.id) == [F2F.vance, F2F.bell])
        let everyoneCanBeAsked = hosts.allSatisfy { $0.canAsk }
        #expect(everyoneCanBeAsked)
    }

    @Test func evidenceAndContradictionsCannotBeBrought() throws {
        let caseFile = try EngineFixtures.halley()
        let state = GameState(caseFile: caseFile)
        let evidence = NotebookEntry(id: UUID(), content: .evidence(EvidenceID(rawValue: "till-log")))
        let contradiction = NotebookEntry(id: UUID(), content: .contradiction(a: UUID(), b: UUID(), explanation: "x"))
        #expect(FaceToFaceRules.hosts(for: evidence, caseFile: caseFile, state: state).isEmpty)
        #expect(FaceToFaceRules.hosts(for: contradiction, caseFile: caseFile, state: state).isEmpty)
        #expect(FaceToFaceRules.visitor(of: evidence) == nil)
    }

    @Test func unknownSpeakerOrClosedCaseOffersNothing() throws {
        let caseFile = try EngineFixtures.halley()
        var state = GameState(caseFile: caseFile)
        #expect(FaceToFaceRules.hosts(for: F2F.statement(by: SuspectID(rawValue: "nobody")), caseFile: caseFile,
                                      state: state).isEmpty)
        state.close(with: Verdict(rules: RulesResult(outcome: .wrongCulprit, satisfied: []), motive: .unsupported,
                                  means: .unsupported, opportunity: .unsupported, summary: "", irrelevantItems: [],
                                  solutionNarrative: "", origin: .scripted))
        #expect(FaceToFaceRules.hosts(for: F2F.statement(by: F2F.park), caseFile: caseFile, state: state).isEmpty)
    }

    @Test func busyOrOutOfQuestionsCannotConfront() throws {
        let caseFile = try EngineFixtures.halley()
        var state = GameState(caseFile: caseFile)
        let entry = F2F.statement(by: F2F.park)
        #expect(FaceToFaceRules.canConfront(F2F.bell, with: entry, caseFile: caseFile, state: state, busy: false))
        #expect(!FaceToFaceRules.canConfront(F2F.bell, with: entry, caseFile: caseFile, state: state, busy: true))
        #expect(!FaceToFaceRules.canConfront(F2F.park, with: entry, caseFile: caseFile, state: state, busy: false))
        for _ in 0..<caseFile.questionsPerSuspect {
            _ = state.recordPlayerMove(.question("Where?"), to: F2F.bell)
            state.recordReply(SuspectReply(text: "Here.", claims: [], brokeMemories: [], origin: .scripted,
                                           countsAgainstLimit: true, isPinnable: false), from: F2F.bell)
        }
        let bell = try #require(FaceToFaceRules.hosts(for: entry, caseFile: caseFile, state: state).first { $0.id == F2F.bell })
        #expect(!bell.canAsk)
        #expect(!FaceToFaceRules.canConfront(F2F.bell, with: entry, caseFile: caseFile, state: state, busy: false))
    }

    @Test func outcomeReadsTheReplyAfterThePresentation() {
        let presented = ChatMessage(id: UUID(), author: .player, text: "Look", reply: nil, presented: .claim(F2F.parkStairs))
        func reply(broke: [MemoryID]) -> ChatMessage {
            ChatMessage(id: UUID(), author: .suspect(F2F.bell), text: "…",
                        reply: SuspectReply(text: "…", claims: [], brokeMemories: broke, origin: .scripted,
                                            countsAgainstLimit: true, isPinnable: true), presented: nil)
        }
        #expect(FaceToFaceRules.outcome(in: [presented, reply(broke: [F2F.bellStairs])], presentedAt: 0) == (.broke, F2F.parkStairs))
        #expect(FaceToFaceRules.outcome(in: [presented, reply(broke: [])], presentedAt: 0) == (.held, F2F.parkStairs))
        #expect(FaceToFaceRules.outcome(in: [presented], presentedAt: 0).0 == .cancelled)
        #expect(FaceToFaceRules.outcome(in: [], presentedAt: 0).0 == .cancelled)
    }

    @Test func visitorOfAMessageIsTheClaimsSpeakerWhenNotTheHost() throws {
        let caseFile = try EngineFixtures.halley()
        let message = ChatMessage(id: UUID(), author: .player, text: "Look", reply: nil, presented: .claim(F2F.parkStairs))
        #expect(FaceToFaceRules.visitor(in: message, host: F2F.bell, caseFile: caseFile) == F2F.park)
        #expect(FaceToFaceRules.visitor(in: message, host: F2F.park, caseFile: caseFile) == nil)
        let evidence = ChatMessage(id: UUID(), author: .player, text: "Look", reply: nil,
                                   presented: .evidence(EvidenceID(rawValue: "till-log")))
        #expect(FaceToFaceRules.visitor(in: evidence, host: F2F.bell, caseFile: caseFile) == nil)
    }
}

// MARK: - The play over a real store

@MainActor @Suite struct FaceToFaceModelTests {
    @Test func aBreakingConfrontationCostsTheHostOneQuestionAndPlaysTheAside() async throws {
        let store = try F2F.store()
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        let bellBefore = store.questionsLeft(for: F2F.bell)
        let parkBefore = store.questionsLeft(for: F2F.park)

        #expect(model.confront(F2F.bell, with: entry, in: store))
        #expect(model.current?.stage == .crossing)
        #expect(model.current?.host == F2F.bell && model.current?.visitor == F2F.park)
        #expect(store.selectedSuspect == F2F.bell)
        // Only one at a time.
        #expect(!model.confront(F2F.vance, with: entry, in: store))

        var stages: [FaceToFaceStage] = []
        let watcher = Task { @MainActor in
            while model.current != nil {
                if let stage = model.current?.stage, stages.last != stage { stages.append(stage) }
                await Task.yield()
            }
        }
        await model.task?.value
        await watcher.value

        #expect(model.current == nil)
        #expect(store.questionsLeft(for: F2F.bell) == bellBefore - 1)
        #expect(store.questionsLeft(for: F2F.park) == parkBefore)
        let record = try #require(model.history.last)
        #expect(record.outcome == .broke)
        #expect(record.claim == F2F.parkStairs)
        let aside = try #require(record.aside)
        #expect(aside.contains("8:55"))
        #expect(stages.first == .crossing)
        #expect(stages.contains(.aside))
        // The aside is not part of the game: Park's transcript has only the question and answer.
        #expect(store.transcript(for: F2F.park).count == 2)
        #expect(store.transcript(for: F2F.bell).last?.reply?.brokeMemories.contains(F2F.bellStairs) == true)
    }

    @Test func aConfrontationThatHoldsHasNoAside() async throws {
        let store = try F2F.store()
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        #expect(model.confront(F2F.vance, with: entry, in: store))
        await model.task?.value
        let record = try #require(model.history.last)
        #expect(record.outcome == .held)
        #expect(record.aside == nil)
    }

    @Test func aRestartDropsTheConfrontation() async throws {
        let store = try F2F.store()
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        model.timing.crossing = .seconds(30)
        #expect(model.confront(F2F.bell, with: entry, in: store))
        store.restart()
        model.reset()
        await model.task?.value
        #expect(model.current == nil)
        #expect(model.history.isEmpty)
    }

    @Test func turningAwayCancelsAndRefunds() async throws {
        let store = try F2F.store(wordDelay: .milliseconds(40))
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        let bellBefore = store.questionsLeft(for: F2F.bell)
        #expect(model.confront(F2F.bell, with: entry, in: store))
        store.select(F2F.vance)          // cancels Bell's reply, refunded
        await model.task?.value
        #expect(model.history.last?.outcome == .cancelled)
        #expect(store.questionsLeft(for: F2F.bell) == bellBefore)
        #expect(store.pressure.confrontation == nil)
    }

    @Test func nothingWhileAnsweringOrForTheSpeakerThemself() async throws {
        let store = try F2F.store(wordDelay: .milliseconds(40))
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        #expect(!model.confront(F2F.park, with: entry, in: store))
        store.select(F2F.vance)
        store.draft = "Where were you after the toast?"
        store.send()
        #expect(store.isAnswering)
        #expect(!model.canConfront(F2F.bell, with: entry, in: store))
        #expect(!model.confront(F2F.bell, with: entry, in: store))
        await store.activeTurn?.value
        #expect(model.canConfront(F2F.bell, with: entry, in: store))
    }

    @Test func sceneInputCarriesTheStageAndTheAsideWords() async throws {
        let store = try F2F.store()
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        model.timing.readBase = .seconds(30)
        model.timing.readCap = .seconds(30)
        #expect(model.confront(F2F.bell, with: entry, in: store))
        #expect(store.sceneInput.features.faceToFace.stage == .crossing)
        for _ in 0..<100_000 where model.current?.stage != .aside || model.current?.asideOrigin == nil {
            await Task.yield()
        }
        #expect(model.current?.stage == .aside)
        let input = store.sceneInput.features.faceToFace
        #expect(input.host == F2F.bell && input.visitor == F2F.park)
        #expect(input.asideWords > 3)
        let snapshot = store.sceneSnapshot
        #expect(snapshot.suspects[F2F.park]?.visiting == F2F.bell)
        #expect(snapshot.suspects[F2F.park]?.activity == .talking)
        #expect(snapshot.suspects[F2F.bell]?.mood == .caught)
        model.reset()
    }

    @Test func historySurvivesASaveBlob() async throws {
        let store = try F2F.store()
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        #expect(model.encode() == nil)
        model.confront(F2F.bell, with: entry, in: store)
        await model.task?.value
        let blob = try #require(model.encode())
        let restored = FaceToFaceModel()
        restored.restore(from: blob)
        #expect(restored.history == model.history)
        restored.restore(from: Data("junk".utf8))
        #expect(restored.history.isEmpty)
    }

    @Test func overheardWaitsWhileAConfrontationPlays() async throws {
        let store = try F2F.store()
        store.overheard = OverheardDesk { _ in ScriptedOverheard() }
        let entry = try await F2F.pinParkOnStairs(store)
        let model = store.features.faceToFace
        model.timing.crossing = .seconds(30)
        #expect(model.confront(F2F.bell, with: entry, in: store))
        #expect(store.overheard?.cue(in: store) == nil)
        model.reset()
    }
}

// MARK: - Pressure

@MainActor @Suite struct FaceToFacePressureTests {
    @Test func aConfrontationPressesTheHostHarderThanAPresentation() async throws {
        let plain = try F2F.store()
        let plainEntry = try await F2F.pinParkOnStairs(plain)
        plain.select(F2F.bell)
        plain.present(plainEntry)
        await plain.activeTurn?.value

        let staged = try F2F.store()
        let stagedEntry = try await F2F.pinParkOnStairs(staged)
        staged.features.faceToFace.confront(F2F.bell, with: stagedEntry, in: staged)
        await staged.features.faceToFace.task?.value

        guard plain.pressure.isEnabled else { return }
        #expect(staged.pressure.temper(for: F2F.bell).pressure
                == plain.pressure.temper(for: F2F.bell).pressure + PressureTuning.confrontation)
        // Park's word held up: he eases.
        #expect(staged.pressure.temper(for: F2F.park).rapport
                == plain.pressure.temper(for: F2F.park).rapport + PressureTuning.vindicationRapport)
        #expect(staged.pressure.confrontation == nil)
    }

    @Test func ledgerConfrontationRules() {
        var ledger = PressureLedger()
        ledger.recordConfrontation(broke: false, comment: nil, host: F2F.bell, visitor: F2F.park)
        #expect(ledger.temper(for: F2F.bell).pressure == PressureTuning.presentation + PressureTuning.confrontation)
        #expect(ledger.temper(for: F2F.park) == Temper())    // no relief when the story held

        var broke = PressureLedger()
        broke.record(.accusatory, for: F2F.park)
        let before = broke.temper(for: F2F.park)
        broke.recordConfrontation(broke: true, comment: nil, host: F2F.bell, visitor: F2F.park)
        #expect(broke.temper(for: F2F.park).pressure == before.pressure - PressureTuning.vindicationRelief)
        #expect(broke.temper(for: F2F.park).rapport == before.rapport + PressureTuning.vindicationRapport)
        #expect(broke.temper(for: F2F.park).turns == before.turns)   // relief is not a turn

        let move = PlayerMove.present(.claim(F2F.parkStairs), title: "Park", comment: nil)
        let projected = PressureLedger().projected(move, tone: nil, for: F2F.bell, confrontedBy: F2F.park)
        #expect(projected.pressure == PressureTuning.presentation + PressureTuning.confrontation)
        let question = PressureLedger().projected(.question("Where?"), tone: .neutral, for: F2F.bell, confrontedBy: F2F.park)
        #expect(question == PressureLedger().projected(.question("Where?"), tone: .neutral, for: F2F.bell))
    }

    @Test func trackerClearsTheStagedConfrontation() {
        let tracker = PressureTracker(classifier: HeuristicToneClassifier(), isEnabled: true)
        tracker.stageConfrontation(host: F2F.bell, visitor: F2F.park)
        #expect(tracker.confrontation?.host == F2F.bell)
        tracker.discard()
        #expect(tracker.confrontation == nil)
        tracker.stageConfrontation(host: F2F.bell, visitor: F2F.park)
        tracker.cancelConfrontation()
        #expect(tracker.confrontation == nil)
        tracker.stageConfrontation(host: F2F.bell, visitor: F2F.park)
        tracker.reset()
        #expect(tracker.confrontation == nil)
    }
}
