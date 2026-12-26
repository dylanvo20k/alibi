// AlibiTests/Core/CampaignStoreTests.swift
// The store's campaign surface: play, resume, results, reopen and show solution (D4), modifiers, events
// and the app lifecycle (PLAN-GAME 1.1 to 1.7, 8.5). Owned by CORE.
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite("Campaign store", .serialized)
struct CampaignStoreTests {
    static let halley = CoreFixtures.halley
    static let park = SuspectID(rawValue: "park")

    /// Plays Halley's walkthrough up to the accusation and returns the accusation it would make.
    func playToAccusation(_ store: GameStore) async throws -> Accusation {
        let walkthrough = try StoreWalkthrough.load(Self.halley)
        if store.phase == .briefing { store.beginInvestigation() }
        var accusation: Accusation?
        for (index, move) in walkthrough.moves.enumerated() {
            if move.move == "accuse" {
                var cited: [NotebookEntry] = []
                for proof in try #require(move.cite) {
                    cited.append(try #require(StoreDriver.notebookEntry(for: proof, in: store)))
                }
                accusation = Accusation(culprit: SuspectID(rawValue: try #require(move.culprit)), cited: cited, theory: "")
            } else {
                try await StoreDriver.play(move, on: store, label: "halley move \(index + 1)")
            }
        }
        return try #require(accusation)
    }

    /// Waits for queued writes and their completions on the main actor.
    func settle(_ store: GameStore, until condition: (GameStore) -> Bool) async {
        await store.flushSaves()
        for _ in 0..<100 where !condition(store) { try? await Task.sleep(for: .milliseconds(5)) }
    }

    func wrong(_ accusation: Accusation) -> Accusation {
        var copy = accusation
        copy.culprit = Self.park
        return copy
    }

    // MARK: Playing and phases

    @Test func storeStartsAtTheTitleWithTheCatalog() {
        let store = CoreFixtures.store()
        #expect(store.phase == .title)
        #expect(store.catalog.map(\.meta.order) == [1, 2, 3, 4, 5, 6, 7])
        #expect(store.isUnlocked(Self.halley))
        #expect(!store.isUnlocked("kestrel-violin"))
        #expect(store.continueSummary == nil)
        #expect(!store.hasSave(Self.halley))
    }

    @Test func playChecksTheDioramaAndTheModifiers() throws {
        let store = CoreFixtures.store()
        #expect(throws: GameStore.CaseError.unknown("nope")) { try store.play(caseID: "nope", resume: false) }
        if !DioramaCatalog.hasDiorama("kestrel-violin") {
            #expect(throws: GameStore.CaseError.noDiorama("kestrel-violin")) {
                try store.play(caseID: "kestrel-violin", resume: false)
            }
        }
        #expect(throws: GameStore.CaseError.modifiersLocked(Self.halley)) {
            try store.play(caseID: Self.halley, resume: false, modifiers: .alone)
        }
        #expect(throws: GameStore.CaseError.noSave) { try store.continueLastGame() }
        try store.play(caseID: Self.halley, resume: true)
        #expect(store.phase == .briefing)
        #expect(store.caseFile?.id == Self.halley)
        #expect(store.progress.lastPlayed == Self.halley)
    }

    @Test func cabinetBrowseAndTitle() throws {
        let store = CoreFixtures.store()
        store.openCabinet()
        #expect(store.phase == .cabinet)
        #expect(store.browsingCaseID == Self.halley)
        #expect(store.sceneInput.phase == .cabinet)
        store.browse(caseID: "wren-chart")
        #expect(store.browsingCaseID == "wren-chart")
        store.browse(caseID: "nope")
        #expect(store.browsingCaseID == "wren-chart")
        store.handleSceneTap(.caseModel("ghost-orchid"))
        #expect(store.browsingCaseID == "ghost-orchid")
        store.backToTitle()
        #expect(store.phase == .title)
    }

    // MARK: Saving and resuming

    @Test func saveAndExitThenContinue() async throws {
        let saves = FileSaveStore(directory: CoreFixtures.directory())
        defer { try? FileManager.default.removeItem(at: saves.directory) }
        let store = CoreFixtures.store(saves: saves)
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        let file = try #require(store.caseFile)
        store.take(file.evidence[1].id)
        store.select(file.suspects[0].id)
        store.draft = "Where were you after the toast?"
        store.send()
        await store.activeTurn?.value
        store.open(container: "coat-rack")
        store.saveAndExit()
        #expect(store.phase == .cabinet)
        #expect(store.browsingCaseID == Self.halley)
        #expect(store.caseFile == nil)
        let summary = try #require(store.continueSummary)
        #expect(summary.caseID == Self.halley && summary.questionsUsed == 1 && summary.title == file.title)
        await store.flushSaves()

        let again = CoreFixtures.store(saves: saves)
        #expect(again.hasSave(Self.halley))
        #expect(again.continueSummary?.questionsUsed == 1)
        try again.continueLastGame()
        await again.mindsReady?.value
        #expect(again.phase == .investigation)
        #expect(again.hasTaken(file.evidence[1].id))
        #expect(again.questionsLeft(for: file.suspects[0].id) == file.questionsPerSuspect - 1)
        #expect(again.opened == ["coat-rack"])
        #expect(again.transcript(for: file.suspects[0].id).count == 2)
    }

    @Test func startingFreshReplacesTheSave() async throws {
        let saves = MemorySaveStore()
        let store = CoreFixtures.store(saves: saves)
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        store.take(try #require(store.caseFile?.evidence[1].id))
        store.backToTitle()
        await store.flushSaves()
        #expect(store.hasSave(Self.halley))
        try store.play(caseID: Self.halley, resume: false)
        #expect(store.notebook.count == store.caseFile?.evidence.filter(\.availableAtStart).count)
        await store.flushSaves()
        #expect(!store.hasSave(Self.halley))
        #expect(saves.loadGame(caseID: Self.halley, revision: 1) == nil)
    }

    @Test func anOutdatedSaveIsReportedOnce() async throws {
        let saves = MemorySaveStore()
        saves.setRawGame(Data("{\"schema\": 1}".utf8), caseID: Self.halley)
        let store = CoreFixtures.store(saves: saves)
        #expect(store.saveStatus(Self.halley) == .discarded)
        #expect(!store.hasSave(Self.halley))
        try store.play(caseID: Self.halley, resume: true)
        #expect(store.phase == .briefing)
        #expect(store.saveStatus(Self.halley) == .none)
    }

    @Test func aFailedWriteShowsANoticeAndTheNextOneClearsIt() async throws {
        let saves = MemorySaveStore()
        let store = CoreFixtures.store(saves: saves)
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        saves.failsWrites = true
        store.take(try #require(store.caseFile?.evidence[1].id))
        await settle(store) { $0.saveNotice != nil }
        #expect(store.saveNotice == GameStore.saveFailedNotice)
        #expect(store.hasTaken(try #require(store.caseFile?.evidence[1].id)), "play goes on in memory")
        saves.failsWrites = false
        store.take(try #require(store.caseFile?.evidence[2].id))
        await settle(store) { $0.saveNotice == nil }
        #expect(store.saveNotice == nil)
        #expect(saves.loadGame(caseID: Self.halley, revision: 1)?.state.notebook.count == store.notebook.count)
    }

    // MARK: Results

    @Test func solvingRecordsTheResultAndUnlocks() async throws {
        let saves = MemorySaveStore()
        let store = CoreFixtures.store(saves: saves)
        try store.play(caseID: Self.halley, resume: false)
        let accusation = try await playToAccusation(store)
        await store.accuse(accusation)
        await store.flushSaves()
        let result = try #require(store.lastResult)
        #expect(result.stars == 3 && result.outcome == .solved)
        #expect(store.progress.best[Self.halley] == result)
        #expect(store.isUnlocked("kestrel-violin"))
        #expect(saves.loadProgress().best[Self.halley] == result)
        #expect(!store.hasSave(Self.halley))
        #expect(!store.pendingWrongVerdict)
        #expect(store.lastScore?.stars == 3)
        if !DioramaCatalog.hasDiorama("kestrel-violin") {
            #expect(throws: GameStore.CaseError.noDiorama("kestrel-violin")) { try store.playNextCase() }
        }
    }

    @Test func wrongCulpritHoldsThenReopens() async throws {
        let saves = MemorySaveStore()
        let store = CoreFixtures.store(saves: saves)
        try store.play(caseID: Self.halley, resume: false)
        let accusation = try await playToAccusation(store)
        await store.accuse(wrong(accusation))
        await store.revealTask?.value
        #expect(store.pendingWrongVerdict)
        #expect(store.phase == .verdict)
        #expect(store.revealBeat == .accused && store.isRevealComplete)
        #expect(store.sceneInput.revealStopsAfterAccused)
        #expect(store.sceneSnapshot.culprit == nil)
        #expect(store.lastResult == nil)
        // A save of the game before the verdict, already counted as reopened.
        await store.flushSaves()
        let saved = try #require(saves.loadGame(caseID: Self.halley, revision: 1))
        #expect(saved.state.verdict == nil && saved.record.reopened && saved.phase == .investigation)

        store.reopenCase()
        #expect(store.phase == .investigation)
        #expect(store.state?.verdict == nil)
        #expect(store.record.reopened)
        #expect(!store.pendingWrongVerdict)
        await store.accuse(accusation)
        let result = try #require(store.lastResult)
        #expect(result.outcome == .solved && result.stars == 2 && result.reopened)
    }

    @Test func wrongCulpritThenShowSolution() async throws {
        let store = CoreFixtures.store()
        try store.play(caseID: Self.halley, resume: false)
        let accusation = try await playToAccusation(store)
        await store.accuse(wrong(accusation))
        store.showSolution()
        #expect(!store.pendingWrongVerdict)
        await store.revealTask?.value
        #expect(store.revealBeat == .restored)
        #expect(store.sceneSnapshot.culprit == SuspectID(rawValue: "vance"))
        let result = try #require(store.lastResult)
        #expect(result.stars == 0 && result.outcome == .wrongCulprit)
        #expect(store.record.sawSolutionAfterWrongCulprit)
        #expect(!store.isUnlocked("kestrel-violin"))
        store.reopenCase()                         // too late
        #expect(store.phase == .verdict)
    }

    @Test func modifiersOnAClosedCase() async throws {
        let store = CoreFixtures.store()
        try store.play(caseID: Self.halley, resume: false)
        await store.accuse(try await playToAccusation(store))
        #expect(store.progress.isClosed(Self.halley))

        try store.play(caseID: Self.halley, resume: false, modifiers: [.oneShot, .shortLeash, .alone, .noTell])
        #expect(store.caseFile?.questionsPerSuspect == 7)
        #expect(!store.tellsEnabled)
        #expect(!store.hintsAllowed)
        store.beginInvestigation()
        #expect(store.takeHint(.nudge) == nil)
        let accusation = try await playToAccusation(store)
        await store.accuse(wrong(accusation))
        #expect(!store.pendingWrongVerdict, "One Shot: no reopening")
        #expect(store.lastResult?.stars == 0)
        #expect(store.lastResult?.modifiers == [.oneShot, .shortLeash, .alone, .noTell])
        #expect(store.progress.best[Self.halley]?.stars == 3, "the better result stays")
        #expect((store.progress.seals[Self.halley] ?? []).isEmpty)
    }

    @Test func resetProgressClearsEverything() async throws {
        let saves = MemorySaveStore()
        let store = CoreFixtures.store(saves: saves)
        try store.play(caseID: Self.halley, resume: false)
        await store.accuse(try await playToAccusation(store))
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        store.take(try #require(store.caseFile?.evidence[1].id))
        store.settings.hints = false
        store.resetProgress()
        await store.flushSaves()
        #expect(store.phase == .title)
        #expect(store.caseFile == nil)
        #expect(store.progress == ProgressState())
        #expect(saves.loadProgress() == ProgressState())
        #expect(saves.loadGame(caseID: Self.halley, revision: 1) == nil)
        #expect(store.continueSummary == nil)
        #expect(!store.settings.hints, "settings are kept")
    }

    // MARK: Wings and containers

    @Test func wingsAndContainersFollowTheLayout() throws {
        let store = CoreFixtures.store()
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        let box = SceneLayout.Box(center: .zero, size: .one)
        var layout = SceneLayout(bounds: box, rooms: [:], suspects: [:], suspectRoom: [:], evidence: [:],
                                 evidenceRoom: [:], hidingPlace: box, prizeHome: box)
        layout.wings = [WingID("main"), WingID("service")]
        layout.roomWing = [RoomID("pantry"): WingID("service")]
        layout.containers = ["bureau": box]
        layout.containerRoom = ["bureau": RoomID("pantry")]
        store.sceneLayout = layout
        store.switchWing(WingID("attic"))
        #expect(store.activeWing == nil)
        store.handleSceneTap(.wing(WingID("main")))
        #expect(store.activeWing == WingID("main"))
        #expect(store.sceneSnapshot.wing == WingID("main"))
        store.open(container: "nothing")
        #expect(store.opened.isEmpty)
        store.handleSceneTap(.container("bureau"))
        #expect(store.opened == ["bureau"])
        #expect(store.activeWing == WingID("service"), "the container's room brings its wing forward")
        #expect(store.sceneSnapshot.opened == ["bureau"])
    }

    // MARK: Events

    @Test func everyEventIsEmittedOncePerCause() async throws {
        let store = CoreFixtures.store()
        let feature = RecordingFeature()
        store.register(feature)
        store.register(feature)                      // registering twice keeps one
        try store.play(caseID: Self.halley, resume: false)
        #expect(feature.count("caseStarted") == 1)
        #expect(feature.count("phaseChanged") == 1)
        #expect(feature.restoredWith == [nil], "a fresh case restores every feature to nothing")
        store.beginInvestigation()
        let file = try #require(store.caseFile)
        let item = file.evidence[1].id
        store.take(item)
        store.take(item)
        #expect(feature.count("evidenceTaken") == 1)
        let suspect = file.suspects[0].id
        store.select(suspect)
        store.draft = "Where were you after the toast?"
        store.send()
        await store.activeTurn?.value
        #expect(feature.count("willAsk") == 1 && feature.count("didReply") == 1)
        let reply = try #require(store.transcript(for: suspect).last { $0.reply?.isPinnable == true })
        store.pin(messageID: reply.id)
        store.pin(messageID: reply.id)
        #expect(feature.count("statementPinned") == 1)
        #expect(store.takeHint(.nudge) == 1)
        #expect(feature.count("hintTaken") == 1)
        store.open(container: "drawer")
        store.open(container: "drawer")
        #expect(feature.count("containerOpened") == 1)

        store.sceneDidBecomeInactive()
        store.sceneDidBecomeInactive()
        store.sceneDidBecomeActive()
        store.sceneDidBecomeActive()
        store.handleMemoryWarning()
        #expect(feature.count("suspended") == 1 && feature.count("resumed") == 1 && feature.count("memoryWarning") == 1)

        feature.reset()
        let accusation = try await playToAccusation(store)
        await store.accuse(wrong(accusation))
        #expect(feature.count("accusationSubmitted") == 1 && feature.count("verdictReached") == 1)
        #expect(feature.count("caseClosed") == 0, "a pending wrong verdict has not closed the case")
        store.reopenCase()
        await store.accuse(accusation)
        #expect(feature.count("accusationSubmitted") == 2 && feature.count("verdictReached") == 2)
        #expect(feature.count("caseClosed") == 1)
        // verdict -> investigation -> verdict
        #expect(feature.count("phaseChanged") == 3)

        feature.reset()
        store.saveAndExit()
        #expect(throws: GameStore.CaseError.noSave) { try store.continueLastGame() }
        #expect(feature.count("caseResumed") == 0, "a closed case has no save to continue")
    }

    @Test func resumingRestoresFeatureBlobsAndAnnouncesIt() async throws {
        let saves = MemorySaveStore()
        let store = CoreFixtures.store(saves: saves)
        let feature = RecordingFeature()
        store.register(feature)
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        store.take(try #require(store.caseFile?.evidence[1].id))
        store.backToTitle()
        await store.flushSaves()

        let again = CoreFixtures.store(saves: saves)
        let heard = RecordingFeature()
        again.register(heard)
        try again.play(caseID: Self.halley, resume: true)
        #expect(heard.count("caseResumed") == 1 && heard.count("caseStarted") == 0)
        #expect(heard.tally.takes == 1, "the blob came back")
    }

    @Test func theStoreNamesNoFeatureConformance() throws {
        let store = CoreFixtures.store()
        #expect(store.participants.count >= store.features.all.count)
        let keys = store.participants.map { type(of: $0).saveKey }
        #expect(Set(keys).count == keys.count)
    }

    // MARK: Lifecycle

    @Test func backgroundingDuringAStreamRefundsAndSaves() async throws {
        let saves = MemorySaveStore()
        let store = CoreFixtures.store(saves: saves, wordDelay: .milliseconds(40))
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        let suspect = try #require(store.caseFile?.suspects[0].id)
        store.select(suspect)
        let question = "Where were you after the toast?"
        store.draft = question
        store.send()
        for _ in 0..<200 where !store.isStreaming { try await Task.sleep(for: .milliseconds(5)) }
        #expect(store.isStreaming)
        store.sceneDidBecomeInactive()
        #expect(store.isSuspended)
        #expect(!store.isAnswering)
        #expect(store.draft == question)
        #expect(store.transcript(for: suspect).isEmpty)
        #expect(store.questionsLeft(for: suspect) == store.questionsPerSuspect)
        #expect(!store.canSendMove)
        await store.flushSaves()
        let saved = try #require(saves.loadGame(caseID: Self.halley, revision: 1))
        #expect(saved.state.transcripts[suspect]?.isEmpty == true)
        store.sceneDidBecomeActive()
        #expect(store.canSendMove)
    }

    @Test func memoryWarningKeepsOnlyTheSelectedSession() throws {
        let store = CoreFixtures.store()
        try store.play(caseID: Self.halley, resume: false)
        store.beginInvestigation()
        let suspects = try #require(store.caseFile?.suspects.map(\.id))
        for suspect in suspects { store.select(suspect) }
        #expect(store.interrogators.count == suspects.count)
        store.handleMemoryWarning()
        #expect(Array(store.interrogators.keys) == [suspects.last!])
    }

    @Test func aLateModelIsAdoptedBetweenCases() throws {
        let store = CoreFixtures.store()
        try store.play(caseID: Self.halley, resume: false)
        var applied = 0
        store.adoptProvider(ScriptedAIProvider(reason: .modelDownloading)) { _ in applied += 1 }
        #expect(store.hasPendingProvider)
        #expect(store.mode == .scripted(.forced), "not mid-case")
        store.backToTitle()
        #expect(!store.hasPendingProvider)
        #expect(store.mode == .scripted(.modelDownloading))
        #expect(applied == 1)
        store.adoptProvider(ScriptedAIProvider(reason: .forced))
        #expect(store.mode == .scripted(.forced), "no case open: at once")
    }
}
