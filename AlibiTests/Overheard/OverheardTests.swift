// AlibiTests/Overheard/OverheardTests.swift
// Overheard conversations: room adjacency, the planner's timing and topic choice, what each speaker may
// say, the two-session dialogue under ClaimGuard, and the store flow from cue to notebook.
import Foundation
import Testing
@testable import Alibi

private enum H {
    static let vance = SuspectID(rawValue: "vance")
    static let park = SuspectID(rawValue: "park")
    static let bell = SuspectID(rawValue: "bell")
    static let vanceBell = SuspectPair(vance, bell)
    static let parkBell = SuspectPair(park, bell)

    static func caseFile() throws -> CaseFile { try EngineFixtures.halley() }

    /// A transcript with `n` counted replies, each serving `claims`.
    static func transcript(replies n: Int, from suspect: SuspectID, claims: [ClaimID] = []) -> [ChatMessage] {
        (0..<n).flatMap { _ in [
            ChatMessage(id: UUID(), author: .player, text: "Where were you?", reply: nil, presented: nil),
            ChatMessage(id: UUID(), author: .suspect(suspect), text: "…",
                        reply: SuspectReply(text: "…", claims: claims, brokeMemories: [], origin: .scripted,
                                            countsAgainstLimit: true, isPinnable: true),
                        presented: nil),
        ] }
    }

    static func planner(_ caseFile: CaseFile) -> OverheardPlanner {
        OverheardPlanner(caseFile: caseFile, pairs: [vanceBell, parkBell])
    }
}

@Suite struct RoomAdjacencyTests {
    @Test func shippedDioramaPairsNeighbours() throws {
        let caseFile = try H.caseFile()
        let layout = SceneBuilder.halleyLens(caseFile: caseFile).layout
        let pairs = RoomAdjacency.neighbouringSuspects(in: layout, order: caseFile.suspects.map(\.id))
        // Dome Room sits over the reception hall, and the key nook is beside it; the dome and the
        // key nook only meet at a corner.
        #expect(Set(pairs) == [H.vanceBell, H.parkBell])
        let rooms = RoomAdjacency.adjacentRooms(in: layout)
        #expect(rooms.contains([.domeRoom, .reception]))
        #expect(rooms.contains([.reception, .keyNook]))
        #expect(!rooms.contains([.domeRoom, .keyNook]))
    }

    @Test func touchingNeedsOneThinGapAndAFace() {
        let a = SceneLayout.Box(center: [0, 0, 0], size: [2, 2, 2])
        #expect(RoomAdjacency.touches(a, .init(center: [2.2, 0, 0], size: [2, 2, 2])))
        #expect(!RoomAdjacency.touches(a, .init(center: [3.5, 0, 0], size: [2, 2, 2])))   // a corridor apart
        #expect(!RoomAdjacency.touches(a, .init(center: [2.2, 2.2, 0], size: [2, 2, 2]))) // diagonal
    }

    @Test func pairIsUnordered() {
        #expect(SuspectPair(H.bell, H.vance) == SuspectPair(H.vance, H.bell))
        #expect(SuspectPair(H.bell, H.vance).other(than: H.bell) == H.vance)
    }
}

@Suite struct OverheardPlannerTests {
    @Test func nothingToHearAtTheStart() throws {
        let caseFile = try H.caseFile()
        let state = GameState(caseFile: caseFile)
        #expect(H.planner(caseFile).nextCue(transcripts: state.transcripts, history: []) == nil)
    }

    @Test func questioningParkLetsVanceAndBellTalk() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        let one = [H.park: H.transcript(replies: 1, from: H.park)]
        #expect(planner.nextCue(transcripts: one, history: []) == nil)
        let two = [H.park: H.transcript(replies: 2, from: H.park)]
        let cue = try #require(planner.nextCue(transcripts: two, history: []))
        #expect(cue.pair == H.vanceBell)
    }

    @Test func questioningBellKeepsEveryPairApart() throws {
        let caseFile = try H.caseFile()
        let transcripts = [H.bell: H.transcript(replies: 5, from: H.bell)]
        #expect(H.planner(caseFile).nextCue(transcripts: transcripts, history: []) == nil)
    }

    @Test func refundedRepliesDoNotCount() throws {
        let caseFile = try H.caseFile()
        var messages = H.transcript(replies: 2, from: H.park)
        for i in messages.indices { messages[i].reply?.countsAgainstLimit = false }
        #expect(H.planner(caseFile).nextCue(transcripts: [H.park: messages], history: []) == nil)
    }

    @Test func freshTopicsComeFirst() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        let shared = planner.sharedTopics(H.vanceBell)
        #expect(shared.first == TopicID(rawValue: "whereabouts"))
        // The player already heard both whereabouts stories: the next shared topic is chosen.
        let heard: Set<MemoryID> = [MemoryID(rawValue: "vance-whereabouts"), MemoryID(rawValue: "bell-whereabouts")]
        let cue = try #require(planner.cue(for: H.vanceBell, excluding: [], heard: heard))
        #expect(cue.topic == shared[1])
    }

    @Test func openerIsWhoeverHasSomethingNew() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        let heard: Set<MemoryID> = [MemoryID(rawValue: "bell-whereabouts")]
        let others = Set(planner.sharedTopics(H.parkBell).filter { $0 != TopicID(rawValue: "whereabouts") })
        let cue = try #require(planner.cue(for: H.parkBell, excluding: others, heard: heard))
        #expect(cue.topic == TopicID(rawValue: "whereabouts"))
        #expect(cue.opener == H.park)
    }

    @Test func speakersGetOnlyTheirOwnCurrentClaims() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        let cue = OverheardCue(pair: H.parkBell, topic: TopicID(rawValue: "stairs"), opener: H.park)
        let plan = planner.plan(for: cue, disclosed: [])
        #expect(plan.beats.map(\.speaker) == [H.park, H.bell, H.park])
        #expect(plan.beats[0].claims.map(\.id) == [ClaimID(rawValue: "park-stairs/truth")])
        #expect(plan.beats[1].claims.map(\.id) == [ClaimID(rawValue: "bell-stairs/cover")])
        #expect(plan.beats[2].claims.isEmpty)
        #expect(OverheardPlanner.closers.contains(plan.beats[2].fallback))
        for beat in plan.beats {
            #expect(beat.claims.allSatisfy { $0.suspect == beat.speaker })
        }
        #expect(plan.topicLabel == "The stairs and corridors")
    }

    @Test func admissionsAppearOnlyOnceDrawnOut() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        let cue = OverheardCue(pair: H.vanceBell, topic: TopicID(rawValue: "whereabouts"), opener: H.vance)
        let before = planner.plan(for: cue, disclosed: [])
        #expect(before.beats[0].claims.map(\.kind) == [.cover])
        let after = planner.plan(for: cue, disclosed: [MemoryID(rawValue: "vance-whereabouts")])
        #expect(after.beats[0].claims.map(\.kind) == [.admission])
        #expect(after.beats[1].claims.map(\.kind) == [.cover])
    }

    @Test func noPlanEverHoldsTheSolutionUnearned() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        let admissions = Set(caseFile.allClaims.filter { $0.kind == .admission }.map(\.id))
        for pair in planner.pairs {
            for topic in planner.sharedTopics(pair) {
                for opener in pair.members {
                    let plan = planner.plan(for: OverheardCue(pair: pair, topic: topic, opener: opener), disclosed: [])
                    let ids = plan.beats.flatMap(\.claims).map(\.id)
                    #expect(ids.allSatisfy { !admissions.contains($0) })
                    let text = plan.beats.map(\.fallback).joined(separator: " ")
                    #expect(!text.contains(caseFile.solution.narrative))
                }
            }
        }
    }

    @Test func pairsWaitTheirTurnAndRunOutOfConversations() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        var transcripts = [H.park: H.transcript(replies: 2, from: H.park)]
        let first = try #require(planner.nextCue(transcripts: transcripts, history: []))
        let record = OverheardRecord(plan: planner.plan(for: first, disclosed: []),
                                     repliesAtStart: OverheardPlanner.replyCounts(transcripts))
        #expect(planner.nextCue(transcripts: transcripts, history: [record]) == nil)

        transcripts[H.park] = H.transcript(replies: 4, from: H.park)
        let second = try #require(planner.nextCue(transcripts: transcripts, history: [record]))
        #expect(second.pair == H.vanceBell)
        #expect(second.topic != first.topic)
        let record2 = OverheardRecord(plan: planner.plan(for: second, disclosed: []),
                                      repliesAtStart: OverheardPlanner.replyCounts(transcripts))

        transcripts[H.park] = H.transcript(replies: 8, from: H.park)
        #expect(planner.nextCue(transcripts: transcripts, history: [record, record2]) == nil)
    }

    @Test func aPairWithSomeoneUnderQuestioningStaysQuiet() throws {
        let caseFile = try H.caseFile()
        let transcripts = [H.vance: H.transcript(replies: 2, from: H.vance)]
        #expect(H.planner(caseFile).nextCue(transcripts: transcripts, history: [])?.pair == H.parkBell)
        #expect(H.planner(caseFile).nextCue(transcripts: transcripts, history: [], busy: H.park) == nil)
        #expect(H.planner(caseFile).nextCue(transcripts: transcripts, history: [], busy: H.vance)?.pair == H.parkBell)
    }

    @Test func longestLeftAloneGoesFirst() throws {
        let caseFile = try H.caseFile()
        let planner = H.planner(caseFile)
        let transcripts = [H.park: H.transcript(replies: 2, from: H.park),
                           H.vance: H.transcript(replies: 3, from: H.vance)]
        // vance-bell: 2 away (park); park-bell: 3 away (vance).
        #expect(planner.nextCue(transcripts: transcripts, history: [])?.pair == H.parkBell)
    }

    @Test func plannerDropsUnknownAndDuplicatePairs() throws {
        let caseFile = try H.caseFile()
        let ghost = SuspectPair(H.park, SuspectID(rawValue: "ghost"))
        let planner = OverheardPlanner(caseFile: caseFile, pairs: [H.parkBell, SuspectPair(H.bell, H.park), ghost])
        #expect(planner.pairs == [H.parkBell])
    }
}

@Suite struct OverheardDialogueTests {
    private func plan(_ caseFile: CaseFile) -> OverheardPlan {
        H.planner(caseFile).plan(for: OverheardCue(pair: H.parkBell, topic: TopicID(rawValue: "stairs"), opener: H.park),
                                 disclosed: [])
    }

    private func run(_ dialogue: OverheardDialogue, _ plan: OverheardPlan) async throws -> [OverheardLine] {
        var lines: [OverheardLine] = []
        for try await event in dialogue.perform(plan) {
            if case .line(_, let line) = event { lines.append(line) }
        }
        return lines
    }

    @Test func twoSessionsTakeTurns() async throws {
        let caseFile = try H.caseFile()
        let parkScript = FakeSessionScript([.reply("I saw Mr. Bell on the east stairs around 8:55."),
                                            .reply("Just saying what I saw.")])
        let bellScript = FakeSessionScript([.reply("Nonsense, Theo. I never went near the stairs.")])
        let dialogue = OverheardDialogue(caseFile: caseFile, makeSession: { instructions in
            let isPark = instructions.contains("Stay in character as Theo Park")
            let script = isPark ? parkScript : bellScript
            script.built(instructions)
            return FakeSessionDriver(script: script)
        }, classify: { _ in .other })
        let lines = try await run(dialogue, plan(caseFile))
        #expect(lines.map(\.speaker) == [H.park, H.bell, H.park])
        #expect(lines.allSatisfy { $0.origin == .model })
        #expect(lines[0].claims == [ClaimID(rawValue: "park-stairs/truth")])
        #expect(lines[1].claims == [ClaimID(rawValue: "bell-stairs/cover")])
        // One session per speaker, kept across their lines.
        #expect(parkScript.instructions.count == 1)
        #expect(bellScript.instructions.count == 1)
        // Bell's session hears Park's line and its own claim, never Park's memory itself.
        let bellPrompt = try #require(bellScript.prompts.first)
        #expect(bellPrompt.contains("Theo: I saw Mr. Bell on the east stairs"))
        #expect(bellPrompt.contains("I never went near the stairs tonight. Why would I?"))
        #expect(!bellPrompt.contains("Around 8:55 I saw"))
        // Instructions carry no memories at all.
        for memory in caseFile.suspects.flatMap(\.memories) {
            for claim in memory.allClaims(of: H.bell) {
                #expect(!(bellScript.instructions.first ?? "").contains(claim.text))
            }
        }
    }

    @Test func fabricationIsRegeneratedThenReplacedByTheEngineLine() async throws {
        let caseFile = try H.caseFile()
        let plan = plan(caseFile)
        // Park invents a time and a person twice on his first line.
        let parkScript = FakeSessionScript([.reply("Dr. Vance was in the archive at 9:40."),
                                            .reply("Dr. Vance had the key at 9:40."),
                                            .reply("Fair enough.")])
        let bellScript = FakeSessionScript([.reply("Never went near them.")])
        let dialogue = OverheardDialogue(caseFile: caseFile, makeSession: { instructions in
            FakeSessionDriver(script: instructions.contains("Stay in character as Theo Park") ? parkScript : bellScript)
        }, classify: { _ in .other })
        let lines = try await run(dialogue, plan)
        #expect(lines[0].text == plan.beats[0].fallback)
        #expect(lines[0].origin == .fallback(.guardFailed))
        #expect(parkScript.discards == 2)
        #expect(lines[1].origin == .model)
    }

    @Test func modelErrorsFallBackToTheEngineLine() async throws {
        struct Boom: Error {}
        let caseFile = try H.caseFile()
        let plan = plan(caseFile)
        let dialogue = OverheardDialogue(caseFile: caseFile, makeSession: { _ in
            FakeSessionDriver(script: FakeSessionScript([.fail(Boom()), .fail(Boom())]))
        }, classify: { _ in .guardrail })
        let lines = try await run(dialogue, plan)
        #expect(lines.map(\.text) == plan.beats.map(\.fallback))
        #expect(lines.allSatisfy { $0.origin == .fallback(.guardrail) })
    }

    @Test func promptsFollowTheVocabularyRules() throws {
        let caseFile = try H.caseFile()
        let park = try #require(caseFile.suspects.first { $0.id == H.park })
        let bell = try #require(caseFile.suspects.first { $0.id == H.bell })
        let builder = OverheardPromptBuilder(speaker: park, listener: bell, setting: caseFile.setting)
        let text = builder.instructions() + builder.linePrompt(claims: [], topicLabel: "The sale", partnerLine: nil)
        for word in ["murder", "crime", "interrogate", " lie ", "deceive"] {
            #expect(!text.lowercased().contains(word))
        }
        #expect(text.contains("Bring up the sale with Marcus."))
    }

    @Test func scriptedReadsTheEngineLines() async throws {
        let caseFile = try H.caseFile()
        let plan = plan(caseFile)
        var lines: [OverheardLine] = []
        var partials = 0
        for try await event in ScriptedOverheard(wordDelay: .zero, linePause: .zero).perform(plan) {
            switch event {
            case .partial: partials += 1
            case .line(_, let line): lines.append(line)
            }
        }
        #expect(lines.map(\.text) == plan.beats.map(\.fallback))
        #expect(lines.allSatisfy { $0.origin == .scripted })
        #expect(partials > lines.count)
    }
}

@Suite struct OverheardStagingTests {
    @Test func speakerTalksAndPartnerListens() {
        var snapshot = SceneSnapshot()
        snapshot.focus = .suspect(H.vance)
        snapshot.lighting = .interrogation(H.vance)
        snapshot.suspects = [H.vance: SuspectVisual(isSelected: true), H.park: SuspectVisual(), H.bell: SuspectVisual()]
        let staged = OverheardStaging.stage(snapshot, cue: .init(speaker: H.park, listener: H.bell, words: 4, room: .keyNook))
        #expect(staged.focus == .room(.keyNook))
        #expect(staged.lighting == .gala)
        #expect(staged.suspects[H.park]?.activity == .talking)
        #expect(staged.suspects[H.park]?.talkPulse == 4)
        #expect(staged.suspects[H.bell]?.activity == .listening)
        #expect(staged.suspects[H.vance]?.isSelected == false)
        let thinking = OverheardStaging.stage(snapshot, cue: .init(speaker: H.park, listener: H.bell, words: 0, room: nil))
        #expect(thinking.suspects[H.park]?.activity == .thinking)
        #expect(thinking.focus == .overview)
    }
}

@Suite struct OverheardFeatureTests {
    @Test func flagDefaultsOnAndCanBeTurnedOff() {
        #expect(OverheardFeature.isEnabled([]))
        #expect(OverheardFeature.isEnabled(["-AlibiFeatureoverheard", "YES"]))
        #expect(!OverheardFeature.isEnabled(["-AlibiFeatureoverheard", "NO"]))
        #expect(!OverheardFeature.isEnabled(["-AlibiFeatureoverheard", "0"]))
    }

    @Test func noteAddsAStatementOnce() throws {
        let caseFile = try H.caseFile()
        var state = GameState(caseFile: caseFile)
        let statement = Statement(id: UUID(), suspect: H.park, text: "I saw him.", claims: [ClaimID(rawValue: "park-stairs/truth")])
        #expect(state.note(statement) != nil)
        #expect(state.note(statement) == nil)
        let entry = try #require(state.notebook.last)
        #expect(state.proof(for: entry) == [.claim(ClaimID(rawValue: "park-stairs/truth"))])
    }
}

@MainActor @Suite struct OverheardStoreTests {
    private func makeStore() throws -> (GameStore, OverheardDesk) {
        let caseFile = try H.caseFile()
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        let desk = OverheardDesk { _ in ScriptedOverheard(wordDelay: .zero, linePause: .zero) }
        store.overheard = desk
        store.sceneLayout = SceneBuilder.halleyLens(caseFile: caseFile).layout
        store.start(caseFile)
        store.beginInvestigation()
        return (store, desk)
    }

    private func ask(_ store: GameStore, _ suspect: SuspectID, _ question: String) async {
        store.select(suspect)
        store.draft = question
        store.send()
        await store.activeTurn?.value
    }

    @Test func leaveThemAloneListenAndNote() async throws {
        let (store, desk) = try makeStore()
        #expect(desk.cue(in: store) == nil)
        await ask(store, H.park, "Where were you after the toast?")
        await ask(store, H.park, "Tell me about the toast.")
        let cue = try #require(desk.cue(in: store))
        #expect(cue.pair == H.vanceBell)

        desk.listen(in: store)
        #expect(desk.isPresented)
        #expect(desk.isListening)
        await desk.task?.value
        #expect(!desk.isListening)
        let record = try #require(desk.latest)
        #expect(record.lines.count == record.plan.beats.count)
        #expect(record.plan.cue.topic == TopicID(rawValue: "whereabouts"))
        #expect(record.lines.first.map { desk.newLeads.contains($0.id) } == true)

        let line = try #require(record.lines.first { !$0.claims.isEmpty })
        let before = store.notebook.count
        desk.note(line, in: store)
        #expect(store.notebook.count == before + 1)
        #expect(desk.isNoted(line, in: store))
        #expect(!desk.canNote(line, in: store))
        // A closing reaction carries no claims and cannot be noted.
        let closer = try #require(record.lines.last)
        #expect(!desk.canNote(closer, in: store))
        // The same pair waits for the detective to leave them alone again.
        #expect(desk.cue(in: store) == nil)
    }

    @Test func overheardStatementBreaksAStory() async throws {
        let (store, desk) = try makeStore()
        // Hear Park's and Bell's other shared stories first, so their conversation turns to the stairs.
        for suspect in [H.bell, H.park] {
            await ask(store, suspect, "Where were you during the toast, and what about the key?")
            await ask(store, suspect, "Tell me about the sale.")
        }
        // Then question Vance three times, leaving Park and Bell alone longer than Vance and Bell.
        await ask(store, H.vance, "Tell me about the toast.")
        await ask(store, H.vance, "And the lens?")
        await ask(store, H.vance, "Tell me about the sale.")
        let cue = try #require(desk.cue(in: store))
        #expect(cue.pair == H.parkBell)
        #expect(cue.topic == TopicID(rawValue: "stairs"))
        desk.listen(in: store)
        await desk.task?.value
        let record = try #require(desk.latest)
        let lead = try #require(record.lines.first { $0.claims.contains(ClaimID(rawValue: "park-stairs/truth")) })
        desk.note(lead, in: store)
        let entry = try #require(store.notebook.last)
        store.select(H.bell)
        store.present(entry)
        await store.activeTurn?.value
        #expect(store.transcript(for: H.bell).last?.reply?.brokeMemories.isEmpty == false)
    }

    @Test func sceneActsOutTheConversation() async throws {
        let (store, desk) = try makeStore()
        await ask(store, H.park, "Where were you?")
        await ask(store, H.park, "The toast?")
        desk.listen(in: store)
        // Before the first line lands the opener is on stage.
        #expect(store.stagedSceneSnapshot == store.sceneSnapshot || desk.isListening)
        await desk.task?.value
        #expect(store.stagedSceneSnapshot == store.sceneSnapshot)
    }

    @Test func dismissingStopsAndRestartClears() async throws {
        let (store, desk) = try makeStore()
        await ask(store, H.park, "Where were you?")
        await ask(store, H.park, "The toast?")
        desk.listen(in: store)
        desk.isPresented = false
        #expect(!desk.isListening)
        store.restart()
        #expect(desk.history.isEmpty)
        #expect(desk.cue(in: store) == nil)
    }

    @Test func noConversationWhileASuspectAnswers() async throws {
        let (store, desk) = try makeStore()
        await ask(store, H.park, "Where were you?")
        await ask(store, H.park, "The toast?")
        store.select(H.park)
        store.draft = "And the sale?"
        store.send()
        desk.listen(in: store)
        #expect(!desk.isListening)
        await store.activeTurn?.value
    }

    @Test func aQuestionStopsTheConversationAndFreesTheLane() async throws {
        let (store, desk) = try makeStore()
        await ask(store, H.park, "Where were you?")
        await ask(store, H.park, "The toast?")
        desk.listen(in: store)
        #expect(desk.isListening)
        #expect(store.generations.isBackgroundBusy)
        store.select(H.vance)
        store.draft = "Where were you?"
        store.send()
        #expect(store.isAnswering)
        #expect(!desk.isListening)
        #expect(!store.generations.isBackgroundBusy)
        await store.activeTurn?.value
        await desk.task?.value
        #expect(!desk.isListening)
        #expect(!store.generations.isBackgroundBusy)
    }
}
