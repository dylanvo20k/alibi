import Foundation
import FoundationModels
import Testing
@testable import Alibi

// MARK: - Fixture

enum LiveTestFixture {
    static let toast = TopicID(rawValue: "toast")
    static let whereabouts = TopicID(rawValue: "whereabouts")
    static let tillLog = EvidenceID(rawValue: "till-log")

    static let ada = Suspect(
        id: SuspectID(rawValue: "ada"),
        name: "Ada Quill",
        role: "Curator",
        persona: Persona(voice: "Crisp and formal.", demeanor: "Composed.", openers: ["Well, "]),
        memories: [
            Memory(id: MemoryID(rawValue: "ada-toast"), topic: toast, about: nil,
                   policy: .truthful(text: "I gave the toast in the Dome Room at 8:30.")),
            Memory(id: MemoryID(rawValue: "ada-where"), topic: whereabouts, about: nil,
                   policy: .lie(cover: "After the toast I went to the gift shop until 9:15.",
                                admission: "Fine, I stayed in the Dome Room after the toast.",
                                brokenBy: [.evidence(tillLog)])),
        ],
        fallbackLines: FallbackLines(dontKnow: "I couldn't say.", deflect: "Let's keep to the evening.", noEffect: "That means nothing to me.")
    )

    static let ben = Suspect(
        id: SuspectID(rawValue: "ben"),
        name: "Ben Stone",
        role: "Caretaker",
        persona: Persona(voice: "Plain-spoken.", demeanor: "Friendly.", openers: ["Look, "]),
        memories: [
            Memory(id: MemoryID(rawValue: "ben-toast"), topic: toast, about: nil,
                   policy: .truthful(text: "I stood at the back for the toast.")),
        ],
        fallbackLines: FallbackLines(dontKnow: "No idea.", deflect: "Rather not.", noEffect: "Nope.")
    )

    static let caseFile = CaseFile(
        id: "fixture",
        title: "Fixture",
        briefing: "A lens went missing.",
        setting: "An observatory gala from 7 to 10 pm. The toast was given in the Dome Room. At 9:15 the lens was gone.",
        topics: [
            Topic(id: toast, label: "The toast", keywords: ["toast"]),
            Topic(id: whereabouts, label: "Whereabouts", keywords: ["where"]),
        ],
        facts: [
            Fact(id: FactID(rawValue: "f1"), minute: 90, place: "Dome Room", text: "Ada gives the toast beside the lens.", topics: [toast]),
            Fact(id: FactID(rawValue: "f2"), minute: 95, place: "Archive", text: "Ada carries the lens to the archive.", topics: [whereabouts]),
        ],
        suspects: [ada, ben],
        evidence: [Evidence(id: tillLog, title: "Till log", detail: "The shop closed at 8:20.", availableAtStart: true)],
        contradictions: [AuthoredContradiction(a: ClaimID(rawValue: "ada-where/cover"), b: ClaimID(rawValue: "ben-toast/truth"),
                                               explanation: "Authored explanation.")],
        solution: Solution(culprit: ada.id, motive: "Ada wanted to stop the sale.", method: "Ada used the key.",
                           narrative: "Ada hid the lens in the archive.",
                           requiredProof: [ProofGroup(id: .opportunity, anyOf: [.claim(ClaimID(rawValue: "ada-where/admission"))])],
                           groupsNeededToSolve: 1),
        questionsPerSuspect: 10
    )
}

// MARK: - Fake session

final class FakeSessionScript: @unchecked Sendable {
    enum Step {
        case reply(String, input: Int = 100, output: Int = 20)
        case fail(any Error)
        case hang
        /// Never streams any text; ignores cancellation, like a stalled model call.
        case stall
    }

    private let lock = NSLock()
    private var steps: [Step]
    private(set) var prompts: [String] = []
    private(set) var instructions: [String] = []
    private(set) var discards = 0
    private(set) var prewarms = 0
    private(set) var started = false

    init(_ steps: [Step]) { self.steps = steps }

    func next(prompt: String) -> Step {
        lock.withLock {
            prompts.append(prompt)
            started = true
            return steps.isEmpty ? .reply("Fine.") : steps.removeFirst()
        }
    }
    func built(_ text: String) { lock.withLock { instructions.append(text) } }
    func discarded() { lock.withLock { discards += 1 } }
    func prewarmed() { lock.withLock { prewarms += 1 } }
    var isStarted: Bool { lock.withLock { started } }
}

final class FakeSessionDriver: SessionDriving, @unchecked Sendable {
    let script: FakeSessionScript
    init(script: FakeSessionScript) { self.script = script }

    func prewarm(promptPrefix: String) { script.prewarmed() }

    func respond(to prompt: String, onPartial: @escaping @Sendable (String) -> Void) async throws -> SessionTurnOutput {
        switch script.next(prompt: prompt) {
        case .reply(let text, let input, let output):
            onPartial(String(text.prefix(5)))
            onPartial(text)
            return SessionTurnOutput(text: text, inputTokens: input, outputTokens: output)
        case .fail(let error):
            throw error
        case .hang:
            onPartial("…")
            try await Task.sleep(for: .seconds(30))
            return SessionTurnOutput(text: "late", inputTokens: 1, outputTokens: 1)
        case .stall:
            let end = ContinuousClock.now.advanced(by: .seconds(5))
            while ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(20)) }
            return SessionTurnOutput(text: "late", inputTokens: 1, outputTokens: 1)
        }
    }

    func discardLastTurn() { script.discarded() }
    func transcriptTokenCount() async -> Int? { nil }
    func baselineTokenCount() async -> Int? { 50 }
}

struct DummyTool: Tool {
    let name = "dummy"
    let description = "Unused."
    @Generable struct Arguments { var query: String }
    func call(arguments: Arguments) async throws -> String { "" }
}

struct MarkerJudge: Judging {
    func prewarm() async {}
    func verdict(for accusation: Accusation, rules: RulesResult) async -> Verdict {
        Verdict(rules: rules, motive: .unsupported, means: .unsupported, opportunity: .unsupported,
                summary: "FALLBACK", irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }
    func compare(_ a: Statement, _ b: Statement) async -> ContradictionFinding {
        ContradictionFinding(relation: .unrelated, explanation: "FALLBACK", isAuthored: false)
    }
}

struct FakeJudgeDriver: JudgeDriving {
    var assessment: JudgeAssessmentValues?
    var comparison: ContradictionValues?
    func prewarmVerdict(instructions: String) async {}
    func assess(instructions: String, prompt: String) async throws -> JudgeAssessmentValues {
        guard let assessment else { throw GeneratedContent.ParsingError(rawContent: "", debugDescription: "bad") }
        return assessment
    }
    func compare(instructions: String, prompt: String) async throws -> ContradictionValues {
        guard let comparison else { throw LanguageModelError.guardrailViolation(.init(debugDescription: "x")) }
        return comparison
    }
}

// MARK: - Tests

struct LiveInterrogatorErrorTests {
    typealias F = LiveTestFixture

    static let guardrail = LanguageModelError.guardrailViolation(.init(debugDescription: "test"))
    static let refusal = LanguageModelError.refusal(.init(explanation: "no", debugDescription: "test"))
    static let overflow = LanguageModelError.contextSizeExceeded(.init(contextSize: 4096, tokenCount: 5000, debugDescription: "test"))
    static let rateLimited = LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: "test"))
    static let timeout = LanguageModelError.timeout(.init(debugDescription: "test"))
    static let locale = LanguageModelError.unsupportedLanguageOrLocale(.init(languageCode: Locale.LanguageCode("fr"), debugDescription: "test"))
    static let assets = SystemLanguageModel.Error.assetsUnavailable(.init(debugDescription: "test"))

    struct Harness {
        let script: FakeSessionScript
        let mind: SuspectMind
        let interrogator: LiveInterrogator
    }

    static func make(_ steps: [FakeSessionScript.Step], suspect: Suspect = F.ada, contextSize: Int = 4096, resetFraction: Double = 0.7,
                     deadline: ReplyDeadline = .standard, beatDeadline: ReplyDeadline = .beat) -> Harness {
        let script = FakeSessionScript(steps)
        let mind = SuspectMind(suspect: suspect, caseFile: F.caseFile)
        let interrogator = LiveInterrogator(
            suspect: suspect, mind: mind, caseFile: F.caseFile, contextSize: contextSize,
            resetFraction: resetFraction, retryDelay: .zero, deadline: deadline, beatDeadline: beatDeadline,
            classify: TurnFailure.classify,
            makeSession: { instructions in
                script.built(instructions)
                return FakeSessionDriver(script: script)
            })
        return Harness(script: script, mind: mind, interrogator: interrogator)
    }

    /// Collects a turn. Returns the partials and the final reply (nil if none arrived).
    static func run(_ i: LiveInterrogator, _ move: PlayerMove) async throws -> (partials: [String], reply: SuspectReply?) {
        var partials: [String] = []
        var reply: SuspectReply?
        for try await event in i.ask(move) {
            switch event {
            case .partial(let text): partials.append(text)
            case .final(let r): reply = r
            }
        }
        return (partials, reply)
    }

    static func ask(_ i: LiveInterrogator, _ q: String) async throws -> SuspectReply {
        try #require(try await run(i, .question(q)).reply)
    }

    // MARK: Classification

    @Test func classifierMapsEveryErrorInTheTable() {
        #expect(TurnFailure.classify(Self.guardrail) == .guardrail)
        #expect(TurnFailure.classify(Self.refusal) == .refusal)
        #expect(TurnFailure.classify(Self.overflow) == .contextOverflow)
        #expect(TurnFailure.classify(Self.rateLimited) == .transient)
        #expect(TurnFailure.classify(Self.timeout) == .transient)
        #expect(TurnFailure.classify(LanguageModelSession.Error.concurrentRequests) == .transient)
        #expect(TurnFailure.classify(LanguageModelSession.Error.transcriptMutationWhileResponding) == .other)
        #expect(TurnFailure.classify(Self.locale) == .unavailable)
        #expect(TurnFailure.classify(Self.assets) == .unavailable)
        #expect(TurnFailure.classify(LanguageModelSession.ToolCallError(tool: DummyTool(), underlyingError: CancellationError())) == .other)
        #expect(TurnFailure.classify(GeneratedContent.ParsingError(rawContent: "", debugDescription: "x")) == .other)
        #expect(TurnFailure.classify(CancellationError()) == .cancelled)
        #expect(TurnFailure.classify(URLError(.unknown)) == .other)
    }

    // MARK: Happy path

    @Test func modelReplyCarriesServedClaims() async throws {
        let h = Self.make([.reply("I gave the toast in the Dome Room at 8:30.")])
        let (partials, reply) = try await Self.run(h.interrogator, .question("Tell me about the toast."))
        let r = try #require(reply)
        #expect(r.origin == .model)
        #expect(r.claims == [ClaimID(rawValue: "ada-toast/truth")])
        #expect(r.countsAgainstLimit && r.isPinnable)
        #expect(partials.last == "I gave the toast in the Dome Room at 8:30.")
        #expect(h.script.prompts.first?.contains("- I gave the toast in the Dome Room at 8:30.") == true)
    }

    @Test func prewarmBuildsOneSession() async {
        let h = Self.make([])
        await h.interrogator.prewarm()
        await h.interrogator.prewarm()
        #expect(h.script.instructions.count == 1)
        #expect(h.script.prewarms == 2)
    }

    // MARK: Guardrail and refusal

    @Test func guardrailYieldsRefundedDeflectAndHintOnThird() async throws {
        let h = Self.make([.fail(Self.guardrail), .fail(Self.refusal), .fail(Self.guardrail), .fail(Self.guardrail)])
        let first = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(first.text == F.ada.fallbackLines.deflect)
        #expect(first.origin == .fallback(.guardrail))
        #expect(!first.countsAgainstLimit && !first.isPinnable && first.claims.isEmpty)
        let second = try await Self.ask(h.interrogator, "Hm?")
        #expect(second.origin == .fallback(.refusal))
        let third = try await Self.ask(h.interrogator, "Hm?")
        #expect(third.text.contains(LiveTuning.blockedHint))
        let fourth = try await Self.ask(h.interrogator, "Hm?")
        #expect(!fourth.text.contains(LiveTuning.blockedHint))
    }

    @Test func successfulTurnResetsBlockCounter() async throws {
        let h = Self.make([.fail(Self.guardrail), .fail(Self.guardrail), .reply("Sure."), .fail(Self.guardrail)])
        for _ in 0..<3 { _ = try await Self.ask(h.interrogator, "Hm?") }
        let r = try await Self.ask(h.interrogator, "Hm?")
        #expect(!r.text.contains(LiveTuning.blockedHint))
    }

    /// Decision D44: the admission is the authored text and counts, whatever became of the beat before it.
    @Test func brokenPresentationSurvivesGuardrailWithAdmission() async throws {
        let h = Self.make([.fail(Self.guardrail)])
        let (_, reply) = try await Self.run(h.interrogator, .present(.evidence(F.tillLog), title: "Till log", comment: nil))
        let r = try #require(reply)
        #expect(r.text == "Fine, I stayed in the Dome Room after the toast.")
        #expect(r.claims == [ClaimID(rawValue: "ada-where/admission")])
        #expect(r.brokeMemories == [MemoryID(rawValue: "ada-where")])
        #expect(r.isPinnable && r.countsAgainstLimit)
        #expect(r.origin == .fallback(.guardrail))
    }

    /// A broken story asks the model for a beat only: the prompt holds neither the admission nor what was shown.
    @Test func presentationPromptAsksForABeatOnly() async throws {
        let h = Self.make([.reply("Well, well.")])
        let (_, reply) = try await Self.run(h.interrogator, .present(.evidence(F.tillLog), title: "Till log", comment: "Explain."))
        #expect(reply?.origin == .model)
        #expect(reply?.text == "Well, well. Fine, I stayed in the Dome Room after the toast.")
        #expect(reply?.brokeMemories == [MemoryID(rawValue: "ada-where")])
        let prompt = try #require(h.script.prompts.first)
        #expect(prompt.contains(SuspectPromptBuilder.beatLine))
        #expect(!prompt.contains("Dome Room") && !prompt.contains("Till log") && !prompt.contains("Explain."))
    }

    // MARK: Context overflow

    @Test func contextOverflowResetsWithRecapAndRetries() async throws {
        let h = Self.make([.reply("I gave the toast in the Dome Room at 8:30."), .fail(Self.overflow), .reply("Still the Dome Room at 8:30.")])
        _ = try await Self.ask(h.interrogator, "Tell me about the toast.")
        let r = try await Self.ask(h.interrogator, "And the toast again?")
        #expect(r.origin == .model)
        #expect(h.script.instructions.count == 2)
        let recap = try #require(h.script.instructions.last)
        #expect(recap.contains("Earlier in this conversation you told the detective:"))
        #expect(recap.contains("I gave the toast in the Dome Room at 8:30."))
        #expect(recap.contains("Detective: Tell me about the toast."))
        #expect(await h.interrogator.ledgerSnapshot.resetCount == 1)
    }

    @Test func contextOverflowTwiceFallsBack() async throws {
        let h = Self.make([.fail(Self.overflow), .fail(Self.overflow)])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .fallback(.contextOverflow))
        #expect(r.text == F.ada.fallbackLines.dontKnow)
        #expect(!r.countsAgainstLimit)
    }

    // MARK: Transient

    @Test func transientErrorRetriesOnce() async throws {
        let h = Self.make([.fail(Self.rateLimited), .reply("I gave the toast in the Dome Room at 8:30.")])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .model)
        #expect(h.script.prompts.count == 2)
    }

    @Test func transientTwiceIsBusy() async throws {
        let h = Self.make([.fail(Self.timeout), .fail(LanguageModelSession.Error.concurrentRequests)])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .fallback(.busy))
        #expect(!r.countsAgainstLimit && !r.isPinnable)
    }

    // MARK: Unavailable

    @Test(arguments: [0, 1])
    func unavailableSwitchesToDegradedMode(which: Int) async throws {
        let error: any Error = which == 0 ? Self.assets : Self.locale
        let h = Self.make([.fail(error)])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .fallback(.unavailable))
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(r.claims == [ClaimID(rawValue: "ada-toast/truth")])
        #expect(r.isPinnable && r.countsAgainstLimit)
        #expect(await h.interrogator.isDegraded)

        let later = try await Self.ask(h.interrogator, "What about the weather?")
        #expect(later.text == F.ada.fallbackLines.dontKnow)
        #expect(later.origin == .fallback(.unavailable))
        #expect(h.script.prompts.count == 1)
    }

    // MARK: Other

    /// An error with no class costs the session and is retried once on a fresh one (see
    /// `LiveSessionRecoveryTests`); when the retry fails the same way the turn falls back, refunded.
    @Test func toolAndParsingErrorsFallBack() async throws {
        let errors: [any Error] = [
            LanguageModelSession.ToolCallError(tool: DummyTool(), underlyingError: CancellationError()),
            GeneratedContent.ParsingError(rawContent: "", debugDescription: "x"),
        ]
        for error in errors {
            let h = Self.make([.fail(error), .fail(error)])
            let r = try await Self.ask(h.interrogator, "Hm?")
            #expect(r.origin == .fallback(.other))
            #expect(r.text == F.ada.fallbackLines.deflect)
            #expect(!r.countsAgainstLimit && !r.isPinnable)
            #expect(h.script.prompts.count == 2)
        }
    }

    // MARK: ClaimGuard

    @Test func guardFailureRegeneratesOnce() async throws {
        let h = Self.make([.reply("Ben Stone was in the Archive at 8:45."), .reply("I gave the toast at 8:30.")])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .model)
        #expect(r.text == "I gave the toast at 8:30.")
        #expect(h.script.discards == 1)
        #expect(h.script.prompts.last?.contains(SuspectPromptBuilder.strictLine) == true)
    }

    @Test func guardFailureTwiceSubstitutesClaimsVerbatim() async throws {
        let h = Self.make([.reply("Ben Stone did it."), .reply("It was 8:45 in the Archive.")])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .fallback(.guardFailed))
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(r.claims == [ClaimID(rawValue: "ada-toast/truth")])
        #expect(r.isPinnable && r.countsAgainstLimit)
        #expect(h.script.discards == 2)
    }

    // MARK: Prompt echo

    /// A reply that carries the prompt's "Detective:" line in the middle is not shown: one more try with the
    /// strict prompt, and that try's reply stands when it is clean.
    @Test func aReplyThatLeaksTheDetectivesLineIsRegeneratedOnce() async throws {
        let question = "Tell me about the toast."
        let h = Self.make([.reply("I gave the toast in the Dome Room at 8:30. Detective: \(question)"),
                           .reply("I gave the toast in the Dome Room at 8:30.")])
        let (partials, reply) = try await Self.run(h.interrogator, .question(question))
        let r = try #require(reply)
        #expect(r.origin == .model)
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(!r.text.contains("Detective"))
        #expect(partials.last == r.text)
        #expect(h.script.discards == 1)
        #expect(h.script.prompts.count == 2)
        #expect(h.script.prompts.last?.contains(SuspectPromptBuilder.strictLine) == true)
    }

    /// Leaked twice: the engine's words, whole. The clean head of the leaked reply is not kept.
    @Test func aReplyThatLeaksTwiceGivesTheEnginesWords() async throws {
        let question = "Tell me about the toast you gave tonight."
        #expect(question.count >= PromptEcho.minimumQuoteLength + 8)
        let h = Self.make([.reply("I gave the toast at 8:30, and a fine one it was.\nDetective: \(question)"),
                           .reply("A fine toast it was. \(question) I gave it at 8:30.")])
        let r = try await Self.ask(h.interrogator, question)
        #expect(r.origin == .fallback(.guardFailed))
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(r.claims == [ClaimID(rawValue: "ada-toast/truth")])
        #expect(r.isPinnable && r.countsAgainstLimit)
        #expect(h.script.discards == 2)
    }

    /// An admission that leaks the presentation's line is replaced at once, like any admission that trips a guard.
    @Test func anAdmissionThatLeaksThePresentationLineIsReplacedAtOnce() async throws {
        let h = Self.make([.reply("Fine, I stayed in the Dome Room after the toast. Detective: Take a look at this: Till log.")])
        let (_, reply) = try await Self.run(h.interrogator, .present(.evidence(F.tillLog), title: "Till log", comment: nil))
        let r = try #require(reply)
        #expect(r.text == "Fine, I stayed in the Dome Room after the toast.")
        #expect(r.origin == .fallback(.guardFailed))
        #expect(h.script.prompts.count == 1)
    }

    /// Honest speech that names the detective before a colon is the model's reply, untouched.
    @Test func speakingToTheDetectiveIsNotALeak() async throws {
        let h = Self.make([.reply("I'll tell you what I told the detective: I gave the toast in the Dome Room at 8:30.")])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .model)
        #expect(h.script.discards == 0)
    }

    @Test func echoingThePlayersOwnTermsIsNotFabrication() async throws {
        let h = Self.make([.reply("I don't know anything about Ben Stone.")])
        let r = try await Self.ask(h.interrogator, "What about Ben Stone?")
        #expect(r.origin == .model)
    }

    // MARK: Cancellation

    @Test func cancellationEmitsNoFinalAndLeavesInterrogatorUsable() async throws {
        let h = Self.make([.hang, .reply("I gave the toast in the Dome Room at 8:30.")])
        let stream = h.interrogator.ask(.question("Tell me about the toast."))
        let consumer = Task { () -> Int in
            var finals = 0
            do {
                for try await event in stream { if case .final = event { finals += 1 } }
            } catch {}
            return finals
        }
        while !h.script.isStarted { try await Task.sleep(for: .milliseconds(5)) }
        consumer.cancel()
        #expect(await consumer.value == 0)

        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .model)
        #expect(r.claims == [ClaimID(rawValue: "ada-toast/truth")])
    }

    // MARK: Deadline (QA-5)

    static let shortDeadline = ReplyDeadline(firstToken: .milliseconds(200), total: .milliseconds(600))

    @Test(.timeLimit(.minutes(1)))
    func stalledFirstTokenFallsBackRefundedAndFreshSessionFollows() async throws {
        let h = Self.make([.stall, .reply("I gave the toast in the Dome Room at 8:30.")], deadline: Self.shortDeadline)
        let start = ContinuousClock.now
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(ContinuousClock.now - start < .seconds(3))
        #expect(r.origin == .fallback(.busy))
        #expect(r.text == F.ada.fallbackLines.deflect)
        #expect(!r.countsAgainstLimit && !r.isPinnable && r.claims.isEmpty)

        let next = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(next.origin == .model)
        #expect(h.script.instructions.count == 2)
    }

    @Test(.timeLimit(.minutes(1)))
    func slowStreamHitsTheTotalCap() async throws {
        let h = Self.make([.hang], deadline: Self.shortDeadline)
        let start = ContinuousClock.now
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(ContinuousClock.now - start < .seconds(3))
        #expect(r.origin == .fallback(.busy))
        #expect(!r.countsAgainstLimit)
    }

    @Test(.timeLimit(.minutes(1)))
    func timedOutPresentationKeepsTheAdmission() async throws {
        let h = Self.make([.stall], deadline: Self.shortDeadline, beatDeadline: Self.shortDeadline)
        let start = ContinuousClock.now
        let (_, reply) = try await Self.run(h.interrogator, .present(.evidence(F.tillLog), title: "Till log", comment: nil))
        #expect(ContinuousClock.now - start < .seconds(3))
        let r = try #require(reply)
        #expect(r.text == "Fine, I stayed in the Dome Room after the toast.")
        #expect(r.brokeMemories == [MemoryID(rawValue: "ada-where")])
        #expect(r.origin == .fallback(.busy))
        #expect(r.countsAgainstLimit && r.isPinnable)
    }

    // MARK: Story guard (QA-6, QA-7)

    @Test func driftingAdmissionIsReplacedVerbatimWithoutRetry() async throws {
        let h = Self.make([.reply("Something swift happened, something clever.")])
        let (_, reply) = try await Self.run(h.interrogator, .present(.evidence(F.tillLog), title: "Till log", comment: nil))
        let r = try #require(reply)
        #expect(r.text == "Fine, I stayed in the Dome Room after the toast.")
        #expect(r.origin == .fallback(.guardFailed))
        #expect(r.isPinnable)
        #expect(h.script.prompts.count == 1)
        #expect(h.script.prompts.first?.contains(SuspectPromptBuilder.beatLine) == true)
    }

    @Test func confessionWithNothingServedRegeneratesThenDeflects() async throws {
        let h = Self.make([.reply("I was the one, and it went just as I'd planned."), .reply("Someone else must have taken it.")])
        let r = try await Self.ask(h.interrogator, "Who did it?")
        #expect(r.origin == .fallback(.guardFailed))
        #expect(r.text == F.ada.fallbackLines.dontKnow)
        #expect(h.script.discards == 2)
    }

    @Test func contradictingTheServedCoverRegenerates() async throws {
        let h = Self.make([.reply("I remained in the Dome Room throughout the evening."),
                           .reply("After the toast I went to the gift shop until 9:15.")])
        let r = try await Self.ask(h.interrogator, "Where were you after the toast?")
        #expect(r.origin == .model)
        #expect(r.text == "After the toast I went to the gift shop until 9:15.")
    }

    @Test func markdownHardBreaksBecomeOneParagraph() async throws {
        let h = Self.make([.reply("I gave the toast.  \nIn the Dome Room at 8:30.\n")])
        let r = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.text == "I gave the toast. In the Dome Room at 8:30.")
    }

    // MARK: Ledger

    @Test func lowResetFractionTriggersRecapRebuild() async throws {
        let h = Self.make([.reply("I gave the toast in the Dome Room at 8:30.", input: 300, output: 20), .reply("Yes.")],
                          contextSize: 4096, resetFraction: 0.05)
        _ = try await Self.ask(h.interrogator, "Tell me about the toast.")
        #expect(await h.interrogator.ledgerSnapshot.shouldReset)
        _ = try await Self.ask(h.interrogator, "Anything else?")
        #expect(h.script.instructions.count == 2)
        #expect(h.script.instructions[1].contains("The last exchange was:"))
        let ledger = await h.interrogator.ledgerSnapshot
        #expect(ledger.resetCount == 1)
    }

    // MARK: Judge

    static let accusation = Accusation(
        culprit: F.ada.id,
        cited: [NotebookEntry(id: UUID(), content: .evidence(F.tillLog))],
        theory: "She hid it.")

    @Test func judgeFallsBackOnFailure() async {
        let judge = LiveJudge(caseFile: F.caseFile, fallback: MarkerJudge(), driver: FakeJudgeDriver())
        let rules = RulesResult(outcome: .rightCulpritWeakCase, satisfied: [])
        #expect(await judge.verdict(for: Self.accusation, rules: rules).summary == "FALLBACK")
        let a = Statement(id: UUID(), suspect: F.ada.id, text: "x", claims: [])
        #expect(await judge.compare(a, a).explanation == "FALLBACK")
    }

    @Test func judgeClampsGradesToRules() async {
        let values = JudgeAssessmentValues(reasoning: "r", opportunity: .established, means: .established, motive: .unsupported,
                                           irrelevantItems: ["till log", "Made up item"], summary: "Good work.")
        let judge = LiveJudge(caseFile: F.caseFile, fallback: MarkerJudge(), driver: FakeJudgeDriver(assessment: values))
        let v = await judge.verdict(for: Self.accusation, rules: RulesResult(outcome: .rightCulpritWeakCase, satisfied: [.motive]))
        #expect(v.origin == .model)
        #expect(v.opportunity == .partial)
        #expect(v.means == .partial)
        #expect(v.motive == .established)
        #expect(v.irrelevantItems == ["Till log"])
        #expect(v.summary == "Good work.")
        #expect(v.solutionNarrative == F.caseFile.solution.narrative)
        #expect(v.rules.outcome == .rightCulpritWeakCase)
    }

    @Test func authoredContradictionOverridesModelRelation() async {
        let model = ContradictionValues(reasoning: "r", relation: .consistent, confidence: 5, explanation: "They agree.")
        let judge = LiveJudge(caseFile: F.caseFile, fallback: MarkerJudge(), driver: FakeJudgeDriver(comparison: model))
        let a = Statement(id: UUID(), suspect: F.ada.id, text: "Gift shop.", claims: [ClaimID(rawValue: "ada-where/cover")])
        let b = Statement(id: UUID(), suspect: F.ben.id, text: "Back of the room.", claims: [ClaimID(rawValue: "ben-toast/truth")])
        let f = await judge.compare(a, b)
        #expect(f.relation == .contradict && f.isAuthored)
        #expect(f.explanation == "Authored explanation.")
    }

    @Test func lowConfidenceUnauthoredContradictionIsDowngraded() async {
        let model = ContradictionValues(reasoning: "r", relation: .contradict, confidence: 2, explanation: "Maybe.")
        let judge = LiveJudge(caseFile: F.caseFile, fallback: MarkerJudge(), driver: FakeJudgeDriver(comparison: model))
        let a = Statement(id: UUID(), suspect: F.ada.id, text: "One.", claims: [])
        let f = await judge.compare(a, a)
        #expect(f.relation == .unrelated && !f.isAuthored)
    }

    // MARK: Optional live run (ALIBI_LIVE_TESTS=1 and model available)

    static var liveEnabled: Bool {
        ProcessInfo.processInfo.environment["ALIBI_LIVE_TESTS"] == "1" && SystemLanguageModel.default.isAvailable
    }

    @Test(.enabled(if: liveEnabled), .timeLimit(.minutes(10)))
    func liveTenQuestionsPerSuspectWithReset() async throws {
        let caseFile = try SuspectPromptBuilderTests.shippedCase()
        let model = SystemLanguageModel(useCase: .general, guardrails: .default)
        let questions = ["Where were you after the toast?", "Tell me about the toast.", "What do you know about the lens?",
                         "Who opened the display case?", "Were you in the gift shop?", "Who has the master key?",
                         "What about the sale?", "Did you see anyone on the stairs?", "What's in the archive?", "Did you use the coat check?"]
        for suspect in caseFile.suspects {
            let mind = SuspectMind(suspect: suspect, caseFile: caseFile)
            let i = LiveInterrogator(suspect: suspect, mind: mind, caseFile: caseFile, contextSize: model.contextSize,
                                     resetFraction: 0.05, classify: TurnFailure.classify,
                                     makeSession: { LiveSessionDriver(model: model, instructions: $0, tools: []) })
            await i.prewarm()
            for q in questions {
                let r = try await Self.ask(i, q)
                #expect(!r.text.isEmpty)
            }
            #expect(await i.ledgerSnapshot.resetCount >= 1)
        }
    }
}
