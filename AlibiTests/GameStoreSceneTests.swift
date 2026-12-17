// AlibiTests/GameStoreSceneTests.swift
// GameStore's scene surface: examine and take, taps, stepping back, the lineup and the reveal.
// Owned by workstream G.
import Foundation
import Testing
@testable import Alibi

fileprivate enum SceneFixture {
    static let ada = SuspectID(rawValue: "ada")
    static let bob = SuspectID(rawValue: "bob")
    static let till = EvidenceID(rawValue: "till")
    static let note = EvidenceID(rawValue: "note")

    static let caseFile = CaseFile(
        id: "scene-fixture",
        title: "The Scene Fixture",
        briefing: "Something went missing.",
        setting: "A small party in a house.",
        topics: [Topic(id: TopicID(rawValue: "where"), label: "Whereabouts", keywords: ["where"])],
        facts: [],
        suspects: [
            Suspect(id: ada, name: "Ada Lane", role: "Host",
                    persona: Persona(voice: "Brisk.", demeanor: "Guarded.", openers: []),
                    memories: [
                        Memory(id: MemoryID(rawValue: "ada-where"), topic: TopicID(rawValue: "where"), about: nil,
                               policy: .lie(cover: "I was in the shop.", admission: "I was in the study.",
                                            brokenBy: [.evidence(till)])),
                    ],
                    fallbackLines: FallbackLines(dontKnow: "No idea.", deflect: "Ask me something else.", noEffect: "So?")),
            Suspect(id: bob, name: "Bob Reed", role: "Guest",
                    persona: Persona(voice: "Slow.", demeanor: "Calm.", openers: []),
                    memories: [
                        Memory(id: MemoryID(rawValue: "bob-where"), topic: TopicID(rawValue: "where"), about: nil,
                               policy: .truthful(text: "I was in the garden.")),
                    ],
                    fallbackLines: FallbackLines(dontKnow: "No idea.", deflect: "Ask me something else.", noEffect: "So?")),
        ],
        evidence: [
            Evidence(id: till, title: "Till log", detail: "The shop closed early.", availableAtStart: false),
            Evidence(id: note, title: "A note", detail: "Meet me at nine.", availableAtStart: false),
        ],
        contradictions: [],
        solution: Solution(
            culprit: ada, motive: "The sale.", method: "Walked in.", narrative: "Ada did it.",
            requiredProof: [
                ProofGroup(id: .opportunity, anyOf: [.claim(ClaimID(rawValue: "ada-where/admission"))]),
                ProofGroup(id: .means, anyOf: [.evidence(till)]),
                ProofGroup(id: .motive, anyOf: [.evidence(note)]),
            ],
            groupsNeededToSolve: 2),
        questionsPerSuspect: 3)

    static let layout: SceneLayout = {
        let unit = SceneLayout.Box(center: .zero, size: [1, 1, 1])
        return SceneLayout(
            bounds: unit,
            rooms: Dictionary(uniqueKeysWithValues: RoomID.halleyLens.map { ($0, unit) }),
            suspects: [ada: unit, bob: unit],
            suspectRoom: [ada: .domeRoom, bob: .reception],
            evidence: [till: unit, note: unit],
            evidenceRoom: [till: .giftShop, note: .archive],
            hidingPlace: unit, prizeHome: unit, briefingRoom: .domeRoom)
    }()
}

/// Answers through the real `SuspectMind`, streaming word by word.
private struct WordInterrogator: Interrogating {
    let suspect: Suspect
    let mind: SuspectMind
    func prewarm() async {}

    func ask(_ move: PlayerMove) -> AsyncThrowingStream<InterrogationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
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
                continuation.yield(.final(SuspectReply(text: text, claims: claims, brokeMemories: broke,
                                                       origin: .scripted, countsAgainstLimit: true,
                                                       isPinnable: !claims.isEmpty)))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private struct PassJudge: Judging {
    func prewarm() async {}
    func verdict(for accusation: Accusation, rules: RulesResult) async -> Verdict {
        Verdict(rules: rules, motive: .partial, means: .partial, opportunity: .partial, summary: "s",
                irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }
    func compare(_ a: Statement, _ b: Statement) async -> ContradictionFinding {
        ContradictionFinding(relation: .unrelated, explanation: "", isAuthored: false)
    }
}

private struct SceneProvider: AIProvider {
    var mode: AIMode { .scripted(.forced) }
    func makeInterrogator(for suspect: Suspect, mind: SuspectMind, in caseFile: CaseFile) -> any Interrogating {
        WordInterrogator(suspect: suspect, mind: mind)
    }
    func makeJudge(for caseFile: CaseFile) -> any Judging { PassJudge() }
}

@MainActor
@Suite("GameStore scene")
struct GameStoreSceneTests {
    fileprivate typealias F = SceneFixture

    func makeStore() -> GameStore {
        let store = GameStore(provider: SceneProvider(), repository: CaseRepository(), revealBeatDuration: .zero)
        store.sceneLayout = F.layout
        store.start(F.caseFile)
        store.beginInvestigation()
        return store
    }

    func entry(_ store: GameStore, _ id: EvidenceID) -> NotebookEntry? {
        store.notebook.first { $0.content == .evidence(id) }
    }

    @Test func evidenceStartsUnfound() {
        let store = makeStore()
        #expect(store.notebook.isEmpty)
        #expect(store.evidenceProgress == (0, 2))
        #expect(store.sceneSnapshot.focus == .overview)
        #expect(store.sceneSnapshot.evidence[F.till] == .undiscovered)
    }

    @Test func tappingEvidenceExaminesWithoutCollecting() {
        let store = makeStore()
        store.handleSceneTap(.evidence(F.till))
        #expect(store.examining == F.till)
        #expect(store.focusedRoom == .giftShop)
        #expect(store.notebook.isEmpty)
        #expect(store.sceneSnapshot.focus == .evidence(F.till))
        #expect(store.sceneSnapshot.evidence[F.till] == .examining)

        store.take(F.till)
        #expect(store.hasTaken(F.till))
        #expect(store.evidenceProgress == (1, 2))
        store.take(F.till)
        #expect(store.notebook.count == 1)

        store.dismissExamine()
        #expect(store.examining == nil)
        #expect(store.sceneSnapshot.focus == .room(.giftShop))
        #expect(store.sceneSnapshot.evidence[F.till] == .collected)
    }

    @Test func unknownEvidenceAndClosedGamesAreIgnored() async {
        let store = makeStore()
        store.examine(EvidenceID(rawValue: "nope"))
        store.take(EvidenceID(rawValue: "nope"))
        #expect(store.examining == nil)
        #expect(store.notebook.isEmpty)

        let briefing = GameStore(provider: SceneProvider(), repository: CaseRepository())
        briefing.start(F.caseFile)
        briefing.handleSceneTap(.evidence(F.till))
        briefing.take(F.till)
        #expect(briefing.examining == nil)
        #expect(briefing.notebook.isEmpty)
    }

    @Test func tappingFiguresAndRooms() {
        let store = makeStore()
        store.handleSceneTap(.suspect(F.ada))
        #expect(store.selectedSuspect == F.ada)
        #expect(store.focusedRoom == .domeRoom)
        #expect(store.boardTab == .talk)
        #expect(store.sceneSnapshot.focus == .suspect(F.ada))

        store.handleSceneTap(.evidence(F.note))      // a prop clears the suspect
        #expect(store.selectedSuspect == nil)
        #expect(store.examining == F.note)

        store.handleSceneTap(.suspect(F.bob))        // a figure clears the prop
        #expect(store.examining == nil)
        #expect(store.selectedSuspect == F.bob)

        store.handleSceneTap(.room(.giftShop))
        #expect(store.selectedSuspect == nil)
        #expect(store.focusedRoom == .giftShop)
        #expect(store.sceneSnapshot.focus == .room(.giftShop))
        store.handleSceneTap(.room(.giftShop))       // the same room again: nothing changes
        #expect(store.focusedRoom == .giftShop)
    }

    @Test func backgroundStepsBackOneLevel() {
        let store = makeStore()
        store.handleSceneTap(.evidence(F.till))
        #expect(store.canStepBack)
        store.handleSceneTap(.background)
        #expect(store.examining == nil)
        #expect(store.focusedRoom == .giftShop)
        store.handleSceneTap(.background)
        #expect(store.focusedRoom == nil)
        #expect(!store.canStepBack)
        store.handleSceneTap(.background)            // at overview: nothing to do
        #expect(store.sceneSnapshot.focus == .overview)

        store.select(F.bob)
        store.stepBack()
        #expect(store.selectedSuspect == nil)
        #expect(store.focusedRoom == .reception)
        store.stepBack()
        #expect(store.focusedRoom == nil)
    }

    @Test func presentingNeedsTheItemTaken() async throws {
        let store = makeStore()
        store.select(F.ada)
        #expect(entry(store, F.till) == nil)         // nothing to present yet
        store.examine(F.till)
        store.take(F.till)
        store.dismissExamine()
        store.select(F.ada)
        store.present(try #require(entry(store, F.till)))
        #expect(store.sceneSnapshot.presented?.evidence == F.till)
        await store.activeTurn?.value
        #expect(store.transcript(for: F.ada).last?.reply?.brokeMemories == [MemoryID(rawValue: "ada-where")])
        #expect(store.sceneSnapshot.suspects[F.ada]?.mood == .caught)
        #expect(store.sceneSnapshot.presented == nil)
    }

    @Test func examiningMidStreamLetsTheReplyLand() async throws {
        let store = makeStore()
        store.select(F.bob)
        store.draft = "Where were you?"
        store.send()
        store.handleSceneTap(.evidence(F.note))
        await store.activeTurn?.value
        #expect(store.transcript(for: F.bob).count == 2)
    }

    @Test func lineupTapPicksTheCulprit() {
        let store = makeStore()
        store.select(F.bob)
        store.accusationOpen = true
        #expect(store.sceneSnapshot.focus == .lineup)
        store.handleSceneTap(.suspect(F.ada))
        #expect(store.accusationCulprit == F.ada)
        #expect(store.selectedSuspect == F.bob)      // not selected for questioning
        store.handleSceneTap(.evidence(F.till))
        #expect(store.examining == nil)
        #expect(store.sceneSnapshot.accused == F.ada)

        store.accusationOpen = false                 // closed without accusing
        #expect(store.accusationCulprit == nil)
        #expect(store.sceneSnapshot.focus == .suspect(F.bob))
    }

    @Test func accusingPlaysTheReveal() async throws {
        let store = makeStore()
        store.take(F.till)
        store.accusationOpen = true
        store.accusationCulprit = F.ada
        let cited = [try #require(entry(store, F.till))]
        store.accusationOpen = false
        await store.accuse(Accusation(culprit: F.ada, cited: cited, theory: ""))
        #expect(store.phase == .verdict)
        #expect(store.accusationCulprit == F.ada)
        #expect(store.revealBeat == .accused)
        #expect(!store.isRevealComplete)
        #expect(store.sceneSnapshot.focus == .reveal(.accused))
        await store.revealTask?.value
        #expect(store.revealBeat == .restored)
        #expect(store.isRevealComplete)
        #expect(store.sceneSnapshot.culprit == F.ada)
        #expect(store.sceneSnapshot.prize == .onDisplay)
        store.take(F.note)                           // the game is closed
        #expect(!store.hasTaken(F.note))
    }

    @Test func skippingTheReveal() async throws {
        let store = GameStore(provider: SceneProvider(), repository: CaseRepository(),
                              revealBeatDuration: .seconds(60))
        store.start(F.caseFile)
        store.beginInvestigation()
        store.take(F.till)
        await store.accuse(Accusation(culprit: F.bob, cited: [try #require(entry(store, F.till))], theory: ""))
        #expect(store.revealBeat == .accused)
        store.handleSceneTap(.background)            // any tap skips; a wrong culprit holds at beat 1 (D4)
        #expect(store.revealBeat == .accused)
        #expect(store.isRevealComplete)
        #expect(store.sceneSnapshot.focus == .reveal(.accused))
        #expect(store.sceneSnapshot.culprit == nil)
        #expect(store.sceneSnapshot.lighting == .reveal(.wrongCulprit))
        store.showSolution()
        #expect(store.revealBeat == .hidingPlace)
        store.handleSceneTap(.background)
        #expect(store.revealBeat == .restored)
        #expect(store.sceneSnapshot.culprit == F.ada)

        store.restart()
        #expect(store.revealBeat == nil)
        #expect(!store.isRevealComplete)
        #expect(store.accusationCulprit == nil)
        #expect(store.sceneInput.phase == .title)
        #expect(store.sceneSnapshot.focus == .title)
    }

    @Test func restartAndStartClearSceneState() {
        let store = makeStore()
        store.examine(F.till)
        store.accusationOpen = true
        store.start(F.caseFile)
        #expect(store.examining == nil)
        #expect(store.focusedRoom == nil)
        #expect(!store.accusationOpen)
        #expect(store.phase == .briefing)
        #expect(store.sceneSnapshot.focus == .room(.domeRoom))
    }

    @Test func sceneInputMirrorsTheStore() {
        let store = makeStore()
        store.select(F.ada)
        let input = store.sceneInput
        #expect(input.phase == .investigation)
        #expect(input.caseFile?.id == F.caseFile.id)
        #expect(input.selectedSuspect == F.ada)
        #expect(input.focusedRoom == .domeRoom)
        #expect(input.talkPulse == 0)
        #expect(!input.isStreaming)
    }
}

/// The shipped case, won through the store's scene and panel calls only (PLAN-3D 7.4 acceptance).
@MainActor
@Suite("Scene playthrough")
struct ScenePlaythroughTests {
    func makeStore() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                  repository: CaseRepository(), revealBeatDuration: .zero)
    }

    @Test func tapsAloneSolveTheCase() async throws {
        let store = makeStore()
        try await ShellAutoplay.run(store, through: .searchAll)
        #expect(store.evidenceProgress == (5, 5))
        #expect(store.sceneSnapshot.focus == .overview)
        #expect(store.sceneSnapshot.evidence.values.allSatisfy { $0 == .collected })

        try await ShellAutoplay.run(store, through: .lineup)
        #expect(store.sceneSnapshot.focus == .lineup)
        #expect(store.accusationCulprit == SuspectID(rawValue: "vance"))

        try await ShellAutoplay.run(store, through: .verdict)
        #expect(store.phase == .verdict)
        #expect(store.state?.verdict?.rules.outcome == .solved)
        #expect(store.isRevealComplete)
        #expect(store.sceneSnapshot.culprit == SuspectID(rawValue: "vance"))
        #expect(store.sceneSnapshot.prize == .onDisplay)
    }

    @Test func eachStepIsReachable() async throws {
        for step in ShellAutoplay.Step.allCases {
            let store = makeStore()
            try await ShellAutoplay.run(store, through: step)
        }
        #expect(ShellAutoplay.requestedStep(["app", "-AlibiAutoplay", "3"]) == .examine)
        #expect(ShellAutoplay.requestedStep(["app", "-AlibiAutoplay", "lineup"]) == .lineup)
        #expect(ShellAutoplay.requestedStep(["app"]) == nil)
    }

    @Test func thePeoplePathNeedsNoScene() async throws {
        // Everything through the panel: People tab rows, the examine card's Take, notebook presents.
        let store = makeStore()
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        for item in store.caseFile?.evidence ?? [] {
            store.examine(item.id)
            store.take(item.id)
        }
        store.dismissExamine()
        #expect(store.evidenceProgress == (5, 5))
        let vance = SuspectID(rawValue: "vance")
        store.select(vance)
        let till = try #require(store.notebook.first { $0.content == .evidence(EvidenceID(rawValue: "till-log")) })
        store.present(till)
        await store.activeTurn?.value
        #expect(store.sceneSnapshot.suspects[vance]?.mood == .caught)
    }
}

@Suite("Stage coverage")
struct StageCoverageTests {
    @Test func sheetAndInsetsBecomeEdgeFractions() {
        let c = StageCoverage.compute(size: CGSize(width: 400, height: 800), topInset: 80, bottomPanel: 400)
        #expect(c.top == 0.1)
        #expect(c.bottom == 0.5)
        #expect(c.leading == 0 && c.trailing == 0)
    }

    @Test func occlusionsGoToTheNearestEdge() {
        let size = CGSize(width: 400, height: 800)
        let housing = CGRect(x: 360, y: 40, width: 40, height: 120)         // right-edge camera housing
        let c = StageCoverage.compute(size: size, occlusions: [housing])
        #expect(c.trailing == 0.1)
        #expect(c.top == 0 && c.bottom == 0 && c.leading == 0)
        let strip = CGRect(x: 0, y: 0, width: 400, height: 60)
        #expect(StageCoverage.compute(size: size, occlusions: [strip]).top == 0.075)
    }

    @Test func degenerateInputsAreSafe() {
        #expect(StageCoverage.compute(size: .zero, bottomPanel: 100) == StageCoverage())
        let c = StageCoverage.compute(size: CGSize(width: 100, height: 100), bottomPanel: 500,
                                      occlusions: [CGRect(x: 500, y: 500, width: 10, height: 10)])
        #expect(c.bottom == 1)
        #expect(c.trailing == 0)
    }
}
