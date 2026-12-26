// AlibiTests/AdmissionBeatTests.swift
// Decision D44: when a story breaks, the admission is the case's own text, exactly. The model may put one
// short beat of reaction before it and nothing after. The rules of a beat, and the admission turn driven
// through `SessionDriving` with fake sessions: a good beat, each kind of bad one, a slow one, a failing one.
import Foundation
import Testing
@testable import Alibi

/// Streams its text a word at a time, the way the model does, and notes how far it got.
final class WordStreamingSession: SessionDriving, @unchecked Sendable {
    private let text: String
    private let pause: Duration
    private let lock = NSLock()
    private var sent: [String] = []

    init(_ text: String, pause: Duration = .milliseconds(5)) {
        self.text = text
        self.pause = pause
    }

    /// Every cumulative text handed to the caller so far.
    var streamed: [String] { lock.withLock { sent } }

    func prewarm(promptPrefix: String) {}

    func respond(to prompt: String, onPartial: @escaping @Sendable (String) -> Void) async throws -> SessionTurnOutput {
        var soFar = ""
        for word in text.split(separator: " ") {
            try await Task.sleep(for: pause)
            soFar += (soFar.isEmpty ? "" : " ") + word
            lock.withLock { sent.append(soFar) }
            onPartial(soFar)
        }
        return SessionTurnOutput(text: soFar, inputTokens: 100, outputTokens: 20)
    }

    func discardLastTurn() {}
    func transcriptTokenCount() async -> Int? { nil }
    func baselineTokenCount() async -> Int? { 50 }
}

// MARK: - The rules of a beat

struct AdmissionBeatRuleTests {
    static let entities = SuspectPromptBuilder.caseEntities(in: LiveTestFixture.caseFile)

    static let caseWords = AdmissionBeat.vocabulary(of: LiveTestFixture.caseFile)

    static func problems(_ text: String, complete: Bool = true) -> [String]? {
        AdmissionBeat.problems(in: text, caseEntities: entities, caseWords: caseWords, complete: complete)
    }

    @Test(arguments: [
        "Well, well.", "Ah.", "So that is how it is.", "Oh, bother.", "Very well, Detective.", "Must you?",
        "Hm", "Oh... fine.", "Indeed.", "\"Well, well.\"", "\u{201C}Ah.\u{201D}",
        "Oh dear, oh dear, oh dear, oh dear, oh dear, oh dear.",
    ])
    func aShortReactionIsABeat(_ text: String) {
        #expect(Self.problems(text) == nil, "\(text): \(Self.problems(text) ?? [])")
    }

    @Test(arguments: [
        ("It is 9 already.", "digit"),
        ("Half past nine already.", "names: 9:30"),
        ("Ask Ben about that.", "names: ben"),
        ("The Dome Room again.", "names: dome room"),
        ("That till log again.", "names: till log"),
        ("Never mind that.", "negation: never"),
        ("That is not fair.", "negation: not"),
        ("You can't mean that.", "negation: can't"),
        ("You can\u{2019}t mean that.", "negation: can't"),
        ("No one asks you.", "negation: no one"),
        ("Nobody asks you.", "negation: nobody"),
        ("Nothing to say to that.", "negation: nothing"),
        ("Ah, this is wrong.", "negation: wrong"),
        ("Good heavens, impossible.", "negation: impossible"),
        ("I see.", "first person: i"),
        ("I'm only passing through.", "first person: i'm"),
        ("We're finished here.", "first person: we're"),
        ("Well. So be it.", "more than one sentence"),
        ("Oh! Really?", "more than one sentence"),
        ("Oh dear, oh dear, oh dear, oh dear, oh dear, oh dear, oh dear.", "more than 12 words"),
        ("The door stood open already.", "past tense: stood"),
        ("Something swift happened, something clever.", "past tense: happened"),
        ("So you found it.", "past tense: found"),
        ("Guilty as you say.", "owning up: guilty"),
        ("You have me there.", "owning up: have me"),
        ("Someone else must know.", "owning up: someone else must"),
        ("Blast the setup, again!", "owning up: setup"),
        ("Oh, this betrayal.", "owning up: betrayal"),
        ("*sighs* Well.", "markup"),
        ("(a long pause) Well.", "markup"),
        ("Detective: Take a look at this.", "echoes the prompt"),
        ("What you remember is enough.", "echoes the prompt"),
        ("", "empty"),
        ("\u{2026}", "empty"),
    ])
    func anythingElseIsNoBeat(_ text: String, problem: String) {
        let found = Self.problems(text) ?? []
        #expect(found.contains(problem), "\(text): \(found)")
    }

    /// A beat reacts; it does not describe. Any word of the case's own text gives it away, in any form, while
    /// the everyday words the case also uses stay free.
    @Test func aWordOfTheCaseIsNoBeat() {
        for word in ["lens", "gala", "observatory", "toast", "shop", "caretaker", "curator"] {
            #expect(Self.caseWords.contains(AdmissionBeat.stem(word)), "\(word)")
        }
        #expect(Self.problems("Oh, the lens.") == ["case word: lens"])
        #expect(Self.problems("Such a gala.") == ["case word: gala"])
        #expect(Self.problems("Toasts, always toasts.")?.contains("case word: toasts") == true)
        #expect(Self.problems("A caretaker's lot.")?.contains("case word: caretaker's") == true)
        // "After the toast I went to the gift shop until 9:15." is in the case; "after" is an everyday word.
        #expect(!Self.caseWords.contains("after"))
        #expect(Self.problems("After all that.") == nil)
        #expect(Self.problems("Good heavens, what a mess.") == nil)
        #expect(AdmissionBeat.stem("painted") == "paint" && AdmissionBeat.stem("paints") == "paint")
        #expect(AdmissionBeat.stem("painting") == "paint" && AdmissionBeat.stem("glass") == "glass")
        // On the shipped case: the model's own tries at a beat that described the scene.
        let halley = try? EngineFixtures.halley()
        let words = halley.map(AdmissionBeat.vocabulary(of:)) ?? []
        let entities = halley.map(SuspectPromptBuilder.caseEntities(in:)) ?? []
        for text in ["A gap where the case should be.", "Blasted case, what a mess!", "Something off, the glass there."] {
            #expect(AdmissionBeat.problems(in: text, caseEntities: entities, caseWords: words) != nil, "\(text)")
        }
        #expect(AdmissionBeat.problems(in: "Good heavens, disgraceful.", caseEntities: entities, caseWords: words) == nil)
    }

    /// The brief's own words for what a beat may not hold, one by one.
    @Test func everyNegationInTheRuleIsCaught() {
        for word in ["never", "not", "no one", "nobody", "nothing"] {
            #expect(Self.problems("Well, \(word) then.") != nil, "\(word)")
        }
        #expect(Self.problems("Well, that isn't so.") != nil)
        #expect(Self.problems("Well, that isn\u{2019}t so.") != nil)
    }

    @Test func aFirstPersonClaimOfDoingSeeingOrBeingIsCaught() {
        for claim in ["I went up.", "I saw it.", "I was there.", "I stay here.", "I'd say so.", "We go on."] {
            #expect(Self.problems(claim) != nil, "\(claim)")
        }
    }

    /// While the beat streams its last word may be half a word: "Not" may yet be "Notice".
    @Test func anUnfinishedWordIsNotJudgedYet() {
        #expect(Self.problems("Not", complete: false) == nil)
        #expect(Self.problems("Notice", complete: false) == nil)
        #expect(Self.problems("Notice that", complete: false) == nil)
        #expect(Self.problems("Not", complete: true) == ["negation: not"])
        #expect(Self.problems("Not fair", complete: false) == ["negation: not"])
        #expect(Self.problems("Ben", complete: false) == nil)
        #expect(Self.problems("Ben is", complete: false) == ["names: ben"])
        #expect(Self.problems("", complete: false) == nil)
        // A second sentence is one from its first letter on.
        #expect(Self.problems("Well. S", complete: false) == ["more than one sentence"])
    }

    @Test func aBeatIsPolishedAndTheAdmissionFollowsItUntouched() {
        #expect(AdmissionBeat.polished("  Well, well ") == "Well, well.")
        #expect(AdmissionBeat.polished("\"Ah.\"") == "Ah.")
        #expect(AdmissionBeat.polished("Must you?") == "Must you?")
        #expect(AdmissionBeat.polished("Oh\u{2014}") == "Oh\u{2014}")
        let admission = "Fine, I stayed in the Dome Room after the toast."
        #expect(AdmissionBeat.reply(beat: "Ah.", admission: admission) == "Ah. " + admission)
        #expect(AdmissionBeat.reply(beat: nil, admission: admission) == admission)
        #expect(AdmissionBeat.reply(beat: "", admission: admission) == admission)
    }

    @Test func sentencesAreCountedFromTheirFirstLetter() {
        #expect(AdmissionBeat.sentences(in: "Well, well.") == 1)
        #expect(AdmissionBeat.sentences(in: "Oh\u{2014}") == 1)
        #expect(AdmissionBeat.sentences(in: "Ah. So.") == 2)
        #expect(AdmissionBeat.sentences(in: "What?! Really.") == 2)
        #expect(AdmissionBeat.sentences(in: "Hm... fine.") == 1)
        #expect(AdmissionBeat.sentences(in: "...") == 0)
    }

    @Test func theConsoleLineSaysWhetherThereWasABeat() {
        let classify: FailureClassifier = { _ in .guardrail }
        #expect(LiveDiagnostics.admissionLine(who: "hale", beat: .spoken("Ah."), classify: classify)
                == "ALIBI_LIVE admission who=hale beat=spoken")
        #expect(LiveDiagnostics.admissionLine(who: "hale", beat: .rejected(["digit", "first person: i"], said: "I left at 9"),
                                              classify: classify)
                == "ALIBI_LIVE admission who=hale beat=none why=rules(digit; first person: i) said=I left at 9")
        #expect(LiveDiagnostics.admissionLine(who: "hale", beat: .slow, classify: classify)
                == "ALIBI_LIVE admission who=hale beat=none why=slow")
        #expect(LiveDiagnostics.admissionLine(who: "hale", beat: .failed(UnclassifiedFailure()), classify: classify)
                == "ALIBI_LIVE admission who=hale beat=none why=error(guardrail)")
        #expect(LiveDiagnostics.admissionLine(who: "hale(overheard)", beat: nil, classify: classify)
                == "ALIBI_LIVE admission who=hale(overheard) beat=none why=degraded")
    }
}

// MARK: - The admission turn

struct AdmissionTurnTests {
    typealias F = LiveTestFixture
    typealias T = LiveInterrogatorErrorTests

    static let admission = "Fine, I stayed in the Dome Room after the toast."
    static let admissionClaim = ClaimID(rawValue: "ada-where/admission")
    static let memory = MemoryID(rawValue: "ada-where")
    static let tillLog = PlayerMove.present(.evidence(F.tillLog), title: "Till log", comment: nil)
    static let short = ReplyDeadline(firstToken: .milliseconds(200), total: .milliseconds(600))

    static func interrogator(beatDeadline: ReplyDeadline = .beat, classify: @escaping FailureClassifier = TurnFailure.classify,
                             makeSession: @escaping SessionFactory) -> LiveInterrogator {
        LiveInterrogator(suspect: F.ada, mind: SuspectMind(suspect: F.ada, caseFile: F.caseFile), caseFile: F.caseFile,
                         contextSize: 4096, retryDelay: .zero, beatDeadline: beatDeadline, classify: classify,
                         makeSession: makeSession)
    }

    static func expectAdmission(_ r: SuspectReply) {
        #expect(r.claims == [admissionClaim])
        #expect(r.brokeMemories == [memory])
        #expect(r.isPinnable && r.countsAgainstLimit)
    }

    // MARK: A good beat

    @Test func aGoodBeatComesFirstAndTheAuthoredAdmissionAfterIt() async throws {
        let h = T.make([.reply("Well, well.")])
        let (partials, reply) = try await T.run(h.interrogator, Self.tillLog)
        let r = try #require(reply)
        #expect(r.text == "Well, well. " + Self.admission)
        #expect(r.origin == .model)
        Self.expectAdmission(r)
        // The beat streams first, then the whole reply; nothing follows the admission.
        #expect(partials.first.map { "Well, well.".hasPrefix($0) } == true)
        #expect(partials.contains("Well, well."))
        #expect(partials.last == r.text)
        #expect(r.text.hasSuffix(Self.admission))
        #expect(h.script.prompts.count == 1, "the model is asked once, for the beat")
    }

    @Test func theBeatIsClosedWithAFullStop() async throws {
        let h = T.make([.reply("Oh dear")])
        let r = try #require(try await T.run(h.interrogator, Self.tillLog).reply)
        #expect(r.text == "Oh dear. " + Self.admission)
        #expect(r.origin == .model)
    }

    /// A confrontation is a presentation of a statement: the same rule.
    @Test func aConfrontationThatBreaksAStoryIsAdmittedTheSameWay() async throws {
        let caseFile = try EngineFixtures.halley()
        let suspect = try #require(caseFile.suspects.first { suspect in
            suspect.memories.contains { memory in
                if case .lie(_, _, let brokenBy) = memory.policy { brokenBy.contains { if case .claim = $0 { true } else { false } } } else { false }
            }
        })
        var proof: Proof?
        for memory in suspect.memories {
            if case .lie(_, _, let brokenBy) = memory.policy,
               let claim = brokenBy.first(where: { if case .claim = $0 { true } else { false } }) {
                proof = claim
                break
            }
        }
        let script = FakeSessionScript([.reply("So.")])
        let i = LiveInterrogator(suspect: suspect, mind: SuspectMind(suspect: suspect, caseFile: caseFile), caseFile: caseFile,
                                 contextSize: 4096, retryDelay: .zero, classify: TurnFailure.classify,
                                 makeSession: { _ in FakeSessionDriver(script: script) })
        let move = PlayerMove.present(try #require(proof), title: "A statement", comment: "Explain that.")
        let r = try #require(try await T.run(i, move).reply)
        #expect(!r.brokeMemories.isEmpty)
        // Every admission the statement drew out, in the case's own words, after the beat.
        let authored = r.claims.compactMap { id in caseFile.allClaims.first { $0.id == id } }
        #expect(authored.count == r.claims.count && authored.allSatisfy { $0.kind == .admission })
        #expect(r.text == "So. " + authored.map(\.text).joined(separator: " "))
        #expect(r.origin == .model)
        #expect(r.isPinnable && r.countsAgainstLimit)
    }

    // MARK: Bad beats

    @Test(arguments: [
        "At 9:15, as it happens.",                        // a digit and a time
        "Ask Ben Stone about that.",                      // a case entity
        "Never. That is not so.",                         // negation, two sentences
        "I didn't touch it, but I saw it there.",         // the sentence that took an admission back
        "I was in the gift shop the whole time.",         // a first-person claim
        "Well. So. There it is, then.",                   // more than one sentence
        "Oh dear, oh dear, oh dear, oh dear, oh dear, oh dear, oh dear.",   // more than twelve words
        "Something swift happened, something clever.",    // an event
        "Fine, I stayed in the Dome Room after the toast.",                 // the admission itself, said by the model
        "Fine, I stayed in the Dome Room after the toast. Detective: Take a look at this: Till log.",
        "*sighs*",
        "",
    ])
    func aBadBeatLeavesTheAdmissionAlone(_ beat: String) async throws {
        let h = T.make([.reply(beat)])
        let (partials, reply) = try await T.run(h.interrogator, Self.tillLog)
        let r = try #require(reply)
        #expect(r.text == Self.admission, "nothing of the model's text is kept")
        #expect(r.origin == .fallback(.guardFailed))
        Self.expectAdmission(r)
        #expect(partials.last == Self.admission)
        #expect(h.script.prompts.count == 1, "a beat is asked for once and never regenerated")
        #expect(await !h.interrogator.isDegraded)
    }

    /// The generation is stopped at the first word that breaks a rule, and nothing from there on is shown.
    @Test(.timeLimit(.minutes(1)))
    func aBeatThatGoesWrongIsStoppedWhereItDoes() async throws {
        let session = WordStreamingSession("Well now I saw the whole thing from the gift shop door and then went home")
        let i = Self.interrogator { _ in session }
        let (partials, reply) = try await T.run(i, Self.tillLog)
        let r = try #require(reply)
        #expect(r.text == Self.admission)
        #expect(r.origin == .fallback(.guardFailed))
        #expect(partials.allSatisfy { $0 == Self.admission || "Well now I".hasPrefix($0) }, "\(partials)")
        try await Task.sleep(for: .milliseconds(100))
        #expect(session.streamed.count < 8, "the session was stopped, not heard out: \(session.streamed.count) words")
    }

    // MARK: A slow beat

    /// No first text in time: the admission appears at once, counted, and the stalled session is not kept.
    @Test(.timeLimit(.minutes(1)))
    func aSlowBeatIsNotWaitedFor() async throws {
        let h = T.make([.stall, .reply("I gave the toast in the Dome Room at 8:30.")], beatDeadline: Self.short)
        let start = ContinuousClock.now
        let r = try #require(try await T.run(h.interrogator, Self.tillLog).reply)
        #expect(ContinuousClock.now - start < .seconds(2))
        #expect(r.text == Self.admission)
        #expect(r.origin == .fallback(.busy))
        Self.expectAdmission(r)

        let next = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(next.origin == .model)
        #expect(h.script.instructions.count == 2, "the next question is asked of a fresh session")
    }

    /// The first text came, the rest did not: the whole beat has its own limit.
    @Test(.timeLimit(.minutes(1)))
    func aBeatThatStartsAndNeverEndsIsCutOff() async throws {
        let h = T.make([.hang], beatDeadline: Self.short)
        let start = ContinuousClock.now
        let r = try #require(try await T.run(h.interrogator, Self.tillLog).reply)
        #expect(ContinuousClock.now - start < .seconds(3))
        #expect(r.text == Self.admission)
        #expect(r.origin == .fallback(.busy))
        Self.expectAdmission(r)
    }

    @Test func theBeatHasThreeSecondsForItsFirstWord() {
        #expect(ReplyDeadline.beat.firstToken == .seconds(3))
        #expect(LiveTuning.beatMaximumWords == 12)
    }

    // MARK: An error on the beat

    @Test(arguments: [
        (0, FallbackReason.guardrail), (1, .refusal), (2, .contextOverflow), (3, .busy), (4, .busy), (5, .other), (6, .unavailable),
    ])
    func anErrorOnTheBeatLeavesTheAdmissionAlone(which: Int, reason: FallbackReason) async throws {
        let errors: [any Error] = [T.guardrail, T.refusal, T.overflow, T.rateLimited, T.timeout, UnclassifiedFailure(), T.assets]
        let h = T.make([.fail(errors[which])])
        let r = try #require(try await T.run(h.interrogator, Self.tillLog).reply)
        #expect(r.text == Self.admission)
        #expect(r.origin == .fallback(reason))
        Self.expectAdmission(r)
        #expect(h.script.prompts.count == 1, "no retry: the admission does not wait for a second attempt")
        #expect(await h.interrogator.isDegraded == (reason == .unavailable))
    }

    /// D32 counts turns that failed on two sessions. A failed beat is not one of them: it neither adds to
    /// the count nor clears it.
    @Test func aFailedBeatDoesNotDisturbTheCountOfFailedTurns() async throws {
        let farm = SessionFarm { _ in .alwaysThrows() }
        let i = LiveSessionRecoveryTests.interrogator(farm)

        let first = try await T.ask(i, "Tell me about the toast.")
        #expect(first.origin == .fallback(.other), "one failed turn")

        let broke = try #require(try await T.run(i, Self.tillLog).reply)
        #expect(broke.text == Self.admission)
        #expect(broke.origin == .fallback(.other))
        Self.expectAdmission(broke)
        #expect(await !i.isDegraded, "the failed beat was not counted as a second failed turn")

        let third = try await T.ask(i, "Tell me about the toast.")
        #expect(third.origin == .fallback(.unavailable), "the second failed turn: the first was not forgotten")
        #expect(third.text == LiveSessionRecoveryTests.toast)
        #expect(await i.isDegraded)
    }

    /// A beat the model did speak is an answer from the model, so it clears the count like any other.
    @Test func aSpokenBeatClearsTheCountOfFailedTurns() async throws {
        let farm = SessionFarm { index in index == 2 ? .answers("Well, well.") : .alwaysThrows() }
        let i = LiveSessionRecoveryTests.interrogator(farm)

        let first = try await T.ask(i, "Tell me about the toast.")
        #expect(first.origin == .fallback(.other))
        let broke = try #require(try await T.run(i, Self.tillLog).reply)
        #expect(broke.text == "Well, well. " + Self.admission)
        #expect(broke.origin == .model)

        let third = try await T.ask(i, "Tell me about the toast.")
        #expect(third.origin == .fallback(.other), "a first failed turn again, refunded")
        #expect(await !i.isDegraded)
    }

    /// A suspect who already speaks the engine's words admits in them too, and the model is not asked.
    @Test func aDegradedSuspectAdmitsWithoutABeat() async throws {
        let h = T.make([.fail(T.assets)])
        _ = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(await h.interrogator.isDegraded)
        let r = try #require(try await T.run(h.interrogator, Self.tillLog).reply)
        #expect(r.text == Self.admission)
        #expect(r.origin == .fallback(.unavailable))
        Self.expectAdmission(r)
        #expect(h.script.prompts.count == 1)
    }

    // MARK: After the admission

    /// The session that told the broken story is not asked again. Its replacement starts from the recap,
    /// which holds the admission in the authored words.
    @Test func theNextQuestionGoesToASessionThatKnowsTheAdmission() async throws {
        let farm = SessionFarm { index in
            index == 0 ? .answers("Well, well.") : .answers("I gave the toast in the Dome Room at 8:30.")
        }
        let i = LiveSessionRecoveryTests.interrogator(farm)
        _ = try await T.run(i, Self.tillLog)
        // The next turn waits for the replacement, which is built and prewarmed once the reply is out.
        let next = try await T.ask(i, "Tell me about the toast.")
        #expect(farm.instructions.count == 2)
        #expect(farm.prewarms == [0, 1])
        let recap = farm.instructions[1]
        #expect(recap.contains("Earlier in this conversation you told the detective:"))
        #expect(recap.contains("- " + Self.admission))
        #expect(!recap.contains("gift shop"), "the story that broke is not in it")
        // The admission is there once, as something told. It is not quoted again as the last exchange:
        // measured live, a fresh session said such a quotation back to whatever was asked next.
        #expect(!recap.contains("The last exchange was:"))
        #expect(!recap.contains("Well, well."))
        #expect(next.origin == .model)
        #expect(farm.prompts == [1, 1])
    }

    /// Choosing the suspect again while the replacement is being made does not make a second one.
    @Test func prewarmWaitsForTheReplacement() async throws {
        let farm = SessionFarm { _ in .answers("Well, well.") }
        let i = LiveSessionRecoveryTests.interrogator(farm)
        _ = try await T.run(i, Self.tillLog)
        await i.prewarm()
        await i.prewarm()
        #expect(farm.instructions.count == 2)
        #expect(await i.sessionBuilds == 2)
    }

    @Test func noEffectPresentationsAreStillTheModels() async throws {
        let h = T.make([.reply("That means nothing to me, Detective.")])
        let move = PlayerMove.present(.claim(ClaimID(rawValue: "ben-toast/truth")), title: "Ben's statement", comment: nil)
        let r = try #require(try await T.run(h.interrogator, move).reply)
        #expect(r.origin == .model)
        #expect(r.text == "That means nothing to me, Detective.")
        #expect(r.brokeMemories.isEmpty)
        #expect(h.script.prompts.first?.contains("This does not change anything for you.") == true)
    }
}

// MARK: - An overheard line that is an admission

struct OverheardAdmissionTests {
    static let vance = SuspectID(rawValue: "vance")
    static let bell = SuspectID(rawValue: "bell")

    /// Vance opens with her whereabouts, already drawn out by the detective: her line is an admission.
    static func plan(_ caseFile: CaseFile) -> OverheardPlan {
        let pair = SuspectPair(vance, bell)
        return OverheardPlanner(caseFile: caseFile, pairs: [pair])
            .plan(for: OverheardCue(pair: pair, topic: TopicID(rawValue: "whereabouts"), opener: vance),
                  disclosed: [MemoryID(rawValue: "vance-whereabouts")])
    }

    static func run(_ dialogue: OverheardDialogue, _ plan: OverheardPlan) async throws -> (lines: [OverheardLine], partials: [[String]]) {
        var lines: [OverheardLine] = []
        var partials: [[String]] = Array(repeating: [], count: plan.beats.count)
        for try await event in dialogue.perform(plan) {
            switch event {
            case .line(_, let line): lines.append(line)
            case .partial(let beat, let text): partials[beat].append(text)
            }
        }
        return (lines, partials)
    }

    static func dialogue(_ caseFile: CaseFile, vance: FakeSessionScript, bell: FakeSessionScript,
                         classify: @escaping FailureClassifier = TurnFailure.classify) -> OverheardDialogue {
        OverheardDialogue(caseFile: caseFile, makeSession: { instructions in
            let script = instructions.contains("Stay in character as Dr. Imogen Vance") ? vance : bell
            script.built(instructions)
            return FakeSessionDriver(script: script)
        }, classify: classify)
    }

    @Test func theLineIsTheAuthoredAdmissionAfterABeat() async throws {
        let caseFile = try EngineFixtures.halley()
        let plan = Self.plan(caseFile)
        #expect(plan.beats[0].claims.map(\.kind) == [.admission])
        let vance = FakeSessionScript([.reply("Listen, Marcus."), .reply("Quite.")])
        let bell = FakeSessionScript([.reply("Is that so?")])
        let (lines, partials) = try await Self.run(Self.dialogue(caseFile, vance: vance, bell: bell), plan)
        // "Marcus" is a name in the case: no beat, so the line is the authored text alone.
        #expect(lines[0].text == plan.beats[0].fallback)
        #expect(lines[0].origin == .fallback(.guardFailed))
        #expect(lines[0].claims == plan.beats[0].claims.map(\.id))
        #expect(partials[0].last == plan.beats[0].fallback)
        // The lines that are not admissions are still the model's.
        #expect(lines[1].origin == .model && lines[1].text == "Is that so?")
        let prompt = try #require(vance.prompts.first)
        #expect(prompt.contains(SuspectPromptBuilder.beatLine))
        #expect(!prompt.contains(plan.beats[0].fallback), "the admission is not given to the model to retell")
    }

    @Test func aGoodBeatComesBeforeTheAuthoredLine() async throws {
        let caseFile = try EngineFixtures.halley()
        let plan = Self.plan(caseFile)
        let vance = FakeSessionScript([.reply("Oh, very well."), .reply("Quite.")])
        let bell = FakeSessionScript([.reply("Is that so?")])
        let (lines, partials) = try await Self.run(Self.dialogue(caseFile, vance: vance, bell: bell), plan)
        #expect(lines[0].text == "Oh, very well. " + plan.beats[0].fallback)
        #expect(lines[0].origin == .model)
        #expect(partials[0].contains("Oh, very well."))
        #expect(partials[0].last == lines[0].text)
        #expect(vance.prompts.count == 2 && vance.instructions.count == 1, "the speaker keeps the session for her next line")
    }

    @Test func anErrorOnTheBeatLeavesTheAuthoredLine() async throws {
        let caseFile = try EngineFixtures.halley()
        let plan = Self.plan(caseFile)
        let vance = FakeSessionScript([.fail(UnclassifiedFailure()), .reply("Quite.")])
        let bell = FakeSessionScript([.reply("Is that so?")])
        let (lines, _) = try await Self.run(Self.dialogue(caseFile, vance: vance, bell: bell), plan)
        #expect(lines[0].text == plan.beats[0].fallback)
        #expect(lines[0].origin == .fallback(.other))
        #expect(vance.prompts.count == 2, "no second attempt at the beat; the next prompt is her closing line")
        #expect(vance.instructions.count == 2, "which is asked of a fresh session")
        #expect(lines.count == 3)
    }

    @Test func theBeatPromptFollowsTheVocabularyRules() throws {
        let caseFile = try EngineFixtures.halley()
        let vance = try #require(caseFile.suspects.first { $0.id == Self.vance })
        let bell = try #require(caseFile.suspects.first { $0.id == Self.bell })
        let builder = OverheardPromptBuilder(speaker: vance, listener: bell, setting: caseFile.setting)
        let opening = builder.beatPrompt(partnerLine: nil)
        let answering = builder.beatPrompt(partnerLine: "I saw you on the stairs.")
        #expect(opening.hasPrefix(LiveTuning.promptPrefix) && opening.hasSuffix("Get Marcus's attention."))
        #expect(answering.hasSuffix("Marcus: I saw you on the stairs."))
        for word in ["murder", "crime", "interrogate", " lie ", "deceive", "secret"] {
            #expect(!(opening + answering).lowercased().contains(word))
        }
        for memory in caseFile.suspects.flatMap(\.memories) {
            for claim in memory.allClaims(of: Self.vance) { #expect(!opening.contains(claim.text)) }
        }
    }
}
