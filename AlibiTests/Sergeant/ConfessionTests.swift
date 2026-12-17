// AlibiTests/Sergeant/ConfessionTests.swift
// SF8 The Confession: the brief, the scripted voice, the guard, the sentence gate and the feature model.
import Foundation
import Testing
@testable import Alibi

private enum C {
    static func verdict(_ outcome: Outcome) -> Verdict {
        Verdict(rules: RulesResult(outcome: outcome, satisfied: []), motive: .established, means: .partial,
                opportunity: .unsupported, summary: "s", irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }

    static func closed(_ caseFile: CaseFile, _ outcome: Outcome) -> GameState {
        var state = GameState(caseFile: caseFile)
        state.close(with: verdict(outcome))
        return state
    }

    static func halleyBrief(_ outcome: Outcome = .solved) throws -> (CaseFile, ConfessionBrief) {
        let caseFile = try EngineFixtures.shippedHalley()
        return (caseFile, try #require(ConfessionBrief(caseFile: caseFile, state: closed(caseFile, outcome))))
    }

    static func collect(_ stream: AsyncThrowingStream<ConfessionEvent, Error>) async throws -> [ConfessionEvent] {
        var events: [ConfessionEvent] = []
        for try await event in stream { events.append(event) }
        return events
    }
}

/// A voice that never finishes on its own.
private struct SilentVoice: Confessing {
    func confess(_ brief: ConfessionBrief) -> AsyncThrowingStream<ConfessionEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                try? await Task.sleep(for: .seconds(60))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

@Suite("Confession brief")
struct ConfessionBriefTests {
    @Test func noBriefBeforeAVerdictOrAfterAWrongAccusation() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        #expect(ConfessionBrief(caseFile: caseFile, state: GameState(caseFile: caseFile)) == nil)
        #expect(ConfessionBrief(caseFile: caseFile, state: C.closed(caseFile, .wrongCulprit)) == nil)
    }

    @Test func aProvenCaseConfessesWithTheNarrative() throws {
        let (caseFile, brief) = try C.halleyBrief(.solved)
        #expect(brief.proven)
        #expect(brief.culprit == caseFile.solution.culprit)
        #expect(brief.authored == caseFile.solution.confession)
        #expect(brief.narrative == caseFile.solution.narrative)
    }

    @Test func aWeakCaseGivesTheNonConfessionAndNoNarrative() throws {
        let (caseFile, brief) = try C.halleyBrief(.rightCulpritWeakCase)
        #expect(!brief.proven)
        #expect(brief.authored == caseFile.solution.nonConfession)
        #expect(brief.narrative.isEmpty && brief.motive.isEmpty && brief.method.isEmpty)
        let prompt = LiveConfession.prompt(for: brief) + LiveConfession.instructions(for: brief)
        #expect(!prompt.contains(caseFile.solution.narrative))
        #expect(!prompt.contains(caseFile.solution.method))
    }

    @Test func noLineAuthoredMeansNoBrief() throws {
        var caseFile = try EngineFixtures.shippedHalley()
        caseFile.solution.confession = "  "
        #expect(ConfessionBrief(caseFile: caseFile, state: C.closed(caseFile, .solved)) == nil)
    }

    @Test(arguments: SergeantCases.ids)
    func everyAuthoredLinePassesTheGuardAndTheCaps(_ id: String) throws {
        let caseFile = try SergeantCases.load(id)
        for outcome in [Outcome.solved, .rightCulpritWeakCase] {
            let brief = try #require(ConfessionBrief(caseFile: caseFile, state: C.closed(caseFile, outcome)), "\(id)")
            let guardian = ConfessionGuard(brief: brief, caseFile: caseFile)
            for sentence in ConfessionText.sentences(brief.authored) {
                #expect(guardian.accepts(sentence), "\(id) \(outcome): \(sentence)")
            }
            #expect(ConfessionText.wordCount(brief.authored) <= ConfessionText.maxWords, "\(id) \(outcome)")
        }
    }
}

@Suite("Confession guard and gate")
struct ConfessionGuardTests {
    @Test func guardRejectsWhatTheBriefDoesNotHold() throws {
        let (caseFile, brief) = try C.halleyBrief()
        let guardian = ConfessionGuard(brief: brief, caseFile: caseFile)
        #expect(guardian.accepts("Very well, I took the key and opened the case myself."))
        #expect(!guardian.accepts("It was nearly 10:45 when I came back."))             // a time not in the brief
        #expect(!guardian.accepts("I stole it, and I would do it again."))                 // a banned word
        #expect(!guardian.accepts("Dr. Vance regrets nothing."))                           // speaks of herself by name
        #expect(!guardian.accepts("I'm sorry, but I can't help with that."))               // a refusal
        #expect(!guardian.accepts(String(repeating: "word ", count: 41)))                  // too long
        let outsider = try #require(caseFile.evidence.first { !brief.groundText.localizedCaseInsensitiveContains($0.title) })
        #expect(!guardian.accepts("I hid it behind the \(outsider.title)."), "\(outsider.title)")
    }

    @Test func gateReleasesCompleteSentencesOnly() throws {
        let (caseFile, brief) = try C.halleyBrief()
        var gate = ConfessionGate(guardian: ConfessionGuard(brief: brief, caseFile: caseFile))
        #expect(gate.feed("Very well.").isEmpty)
        #expect(gate.feed("Very well. I borrowed") == [.partial("Very well.")])
        #expect(gate.feed("Very well. I borrowed the key. It is") == [.partial("Very well. I borrowed the key.")])
        #expect(gate.released == ["Very well.", "I borrowed the key."])
        #expect(gate.finish() == [.partial("Very well. I borrowed the key. It is")])
        #expect(gate.line == ConfessionLine(text: "Very well. I borrowed the key. It is", origin: .model))
    }

    @Test func gateStopsAtABadSentenceAndKeepsTheGoodOnes() throws {
        let (caseFile, brief) = try C.halleyBrief()
        var gate = ConfessionGate(guardian: ConfessionGuard(brief: brief, caseFile: caseFile))
        _ = gate.feed("Very well. I borrowed the key. I stole it at 10:45. And then")
        #expect(gate.isClosed)
        _ = gate.finish()
        #expect(gate.line?.text == "Very well. I borrowed the key.")
    }

    @Test func gateGivesNothingWhenTheFirstSentenceFails() throws {
        let (caseFile, brief) = try C.halleyBrief()
        var gate = ConfessionGate(guardian: ConfessionGuard(brief: brief, caseFile: caseFile))
        _ = gate.feed("At 10:45 I stole it. Then")
        _ = gate.finish()
        #expect(gate.line == nil)
    }

    @Test func gateCapsTheSentences() throws {
        let (caseFile, brief) = try C.halleyBrief()
        var gate = ConfessionGate(guardian: ConfessionGuard(brief: brief, caseFile: caseFile))
        _ = gate.feed("Very well. I did it. I am sorry. I would do it again.")
        _ = gate.finish()
        #expect(gate.released.count == ConfessionText.maxSentences)
    }

    @Test func completedSentencesWaitForTheNextToBegin() {
        #expect(ConfessionText.completed(in: "One. Two").done == ["One."])
        #expect(ConfessionText.completed(in: "One.").done.isEmpty)
        #expect(ConfessionText.sentences("One. Two? Three!") == ["One.", "Two?", "Three!"])
    }
}

@Suite("Scripted confession")
struct ScriptedConfessionTests {
    @Test func speaksTheAuthoredLineOneSentenceAtATime() async throws {
        let (_, brief) = try C.halleyBrief()
        let events = try await C.collect(ScriptedConfession(beat: .zero).confess(brief))
        let sentences = ConfessionText.sentences(brief.authored)
        let partials = events.compactMap { if case .partial(let text) = $0 { text } else { nil } }
        #expect(partials.count == sentences.count)
        #expect(partials.last == sentences.joined(separator: " "))
        guard case .final(let line) = try #require(events.last) else { Issue.record("No final line"); return }
        #expect(line.origin == .authored)
        #expect(line.text == sentences.joined(separator: " "))
    }

    @Test func voiceFollowsTheMode() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        #expect(MonologueFeature.makeConfessor(mode: .scripted(.forced), caseFile: caseFile) is ScriptedConfession)
        #expect(MonologueFeature.makeConfessor(mode: .live, caseFile: caseFile) is LiveConfession)
    }
}

@Suite("Confession model")
@MainActor
struct ConfessionModelTests {
    private func closedCase(accusingCulprit: Bool = true) async throws -> GameStore {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository(),
                              revealBeatDuration: .zero)
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        let caseFile = try #require(store.caseFile)
        let evidence = try #require(caseFile.evidence.first).id
        store.take(evidence)
        let entry = try #require(store.notebook.first { $0.content == .evidence(evidence) })
        let culprit = caseFile.solution.culprit
        let accused = accusingCulprit ? culprit : try #require(caseFile.suspects.first { $0.id != culprit }).id
        await store.accuse(Accusation(culprit: accused, cited: [entry], theory: ""))
        await store.revealTask?.value
        return store
    }

    @Test func speaksOncePerVerdictAndKeepsTheLine() async throws {
        let store = try await closedCase()
        let model = ConfessionModel(makeVoice: { _, _ in ScriptedConfession(beat: .zero) })
        #expect(ConfessionModel.applies(to: store))
        #expect(model.holdsTheStage(in: store))
        model.begin(for: store)
        #expect(model.isSpeaking)
        #expect(store.generations.isBackgroundBusy)
        await model.activeSpeech?.value
        let line = try #require(model.line)
        #expect(line.text == ConfessionText.sentences(try #require(model.brief).authored).joined(separator: " "))
        #expect(!model.isSpeaking)
        #expect(!model.holdsTheStage(in: store))
        #expect(!store.generations.isBackgroundBusy)
        model.begin(for: store)              // the section appears again
        #expect(!model.isSpeaking)
        #expect(model.line == line)
    }

    @Test func aWrongAccusationHasNoConfessionAndHoldsNothing() async throws {
        let store = try await closedCase(accusingCulprit: false)
        let model = ConfessionModel(makeVoice: { _, _ in ScriptedConfession(beat: .zero) })
        #expect(!ConfessionModel.applies(to: store))
        #expect(!model.holdsTheStage(in: store))
        model.begin(for: store)
        #expect(model.line == nil && !model.isSpeaking)
    }

    @Test func tappingShowsTheRestAndAPreemptionStops() async throws {
        let store = try await closedCase()
        let model = ConfessionModel(makeVoice: { _, _ in SilentVoice() })
        model.begin(for: store)
        #expect(model.isSpeaking)
        model.finishNow()
        #expect(!model.isSpeaking)
        #expect(model.line?.text == model.brief?.authored)
        #expect(!store.generations.isBackgroundBusy)

        model.reset()
        model.begin(for: store)
        #expect(model.isSpeaking)
        store.generations.preemptBackground()
        await model.activeSpeech?.value
        #expect(!model.isSpeaking)
        #expect(model.line == nil)
    }

    @Test func aNewCaseForgetsTheConfession() async throws {
        let store = try await closedCase()
        let model = ConfessionModel(makeVoice: { _, _ in ScriptedConfession(beat: .zero) })
        model.begin(for: store)
        await model.activeSpeech?.value
        #expect(model.line != nil)
        let caseFile = try #require(store.caseFile)
        model.handle(.caseStarted(caseFile), store: store)
        #expect(model.line == nil && model.brief == nil && model.key == nil)
    }

    @Test func aBusyLaneStillConfessesWithTheAuthoredLine() async throws {
        let store = try await closedCase()
        let claim = store.generations.beginBackground(foregroundBusy: false, preempt: {})
        let model = ConfessionModel(makeVoice: { _, _ in SilentVoice() }, busyVoice: ScriptedConfession(beat: .zero))
        model.begin(for: store)
        #expect(model.isSpeaking)
        await model.activeSpeech?.value
        #expect(model.line?.origin == .authored)
        if let claim { store.generations.end(claim) }
    }
}
