// AlibiTests/LiveSessionRecoveryTests.swift
// A model session that failed is replaced, never reused: the suspect interrogator, the overheard dialogue
// and the visitor's aside, each driven through `SessionDriving` with sessions that fail in their own ways.
import Foundation
import Testing
@testable import Alibi

/// An error the failure classifier has no class for.
struct UnclassifiedFailure: Error, CustomStringConvertible {
    var description: String { "the session broke" }
}

/// Builds sessions that each behave in their own way, by the order they are built in, and remembers what
/// every one of them was asked.
final class SessionFarm: @unchecked Sendable {
    enum Behaviour: Sendable {
        /// Answers every prompt with this text.
        case answers(String)
        /// Throws this error on every prompt.
        case alwaysThrows(any Error & Sendable = UnclassifiedFailure())
        /// Answers this many prompts, then throws on every later one.
        case answersThenThrows(Int, String)
    }

    private let lock = NSLock()
    private let behaviour: @Sendable (Int) -> Behaviour
    private var built: [String] = []
    private var asked: [Int] = []
    private var prewarmed: [Int] = []

    /// `behaviour` is given the session's number, counting from 0.
    init(_ behaviour: @escaping @Sendable (Int) -> Behaviour) {
        self.behaviour = behaviour
    }

    /// The instructions of every session built so far.
    var instructions: [String] { lock.withLock { built } }
    /// How many prompts each session received.
    var prompts: [Int] { lock.withLock { asked } }
    /// How many times each session was prewarmed.
    var prewarms: [Int] { lock.withLock { prewarmed } }

    func make(_ instructions: String) -> any SessionDriving {
        let index = lock.withLock {
            built.append(instructions)
            asked.append(0)
            prewarmed.append(0)
            return built.count - 1
        }
        return FarmedSession(farm: self, index: index, behaviour: behaviour(index))
    }

    fileprivate func asked(_ index: Int) -> Int {
        lock.withLock {
            asked[index] += 1
            return asked[index]
        }
    }

    fileprivate func prewarmed(_ index: Int) { lock.withLock { prewarmed[index] += 1 } }
}

private final class FarmedSession: SessionDriving, @unchecked Sendable {
    let farm: SessionFarm
    let index: Int
    let behaviour: SessionFarm.Behaviour

    init(farm: SessionFarm, index: Int, behaviour: SessionFarm.Behaviour) {
        self.farm = farm
        self.index = index
        self.behaviour = behaviour
    }

    func prewarm(promptPrefix: String) { farm.prewarmed(index) }

    func respond(to prompt: String, onPartial: @escaping @Sendable (String) -> Void) async throws -> SessionTurnOutput {
        let call = farm.asked(index)
        let text: String
        switch behaviour {
        case .answers(let reply): text = reply
        case .alwaysThrows(let error): throw error
        case .answersThenThrows(let good, let reply):
            guard call <= good else { throw UnclassifiedFailure() }
            text = reply
        }
        onPartial(text)
        return SessionTurnOutput(text: text, inputTokens: 100, outputTokens: 20)
    }

    func discardLastTurn() {}
    func transcriptTokenCount() async -> Int? { nil }
    func baselineTokenCount() async -> Int? { 50 }
}

// MARK: - The suspect interrogator

struct LiveSessionRecoveryTests {
    typealias F = LiveTestFixture
    typealias T = LiveInterrogatorErrorTests

    static let toast = "I gave the toast in the Dome Room at 8:30."
    static let toastClaim = ClaimID(rawValue: "ada-toast/truth")

    static func interrogator(_ farm: SessionFarm, classify: @escaping FailureClassifier = TurnFailure.classify)
        -> LiveInterrogator {
        LiveInterrogator(suspect: F.ada, mind: SuspectMind(suspect: F.ada, caseFile: F.caseFile), caseFile: F.caseFile,
                         contextSize: 4096, retryDelay: .zero, classify: classify, makeSession: { farm.make($0) })
    }

    @Test func theClassifierHasNoClassForIt() {
        #expect(TurnFailure.classify(UnclassifiedFailure()) == .other)
    }

    /// The session throws once and would then work: the turn is answered all the same, by a fresh session.
    @Test func anUnclassifiedErrorIsRetriedOnceOnAFreshSession() async throws {
        let h = T.make([.fail(UnclassifiedFailure()), .reply(Self.toast)])
        let reply = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(reply.origin == .model)
        #expect(reply.text == Self.toast)
        #expect(reply.claims == [Self.toastClaim])
        #expect(reply.countsAgainstLimit && reply.isPinnable)
        #expect(h.script.prompts.count == 2)
        #expect(h.script.instructions.count == 2, "the retry runs on a session of its own")
        #expect(await h.interrogator.sessionBuilds == 2)
        #expect(await !h.interrogator.isDegraded)
    }

    /// The error caught with the real model: the framework's own error domain with a code its Swift error
    /// type has no case for, wrapping a failure of the safety check's backend. It arrived as a plain
    /// `NSError`, about ten seconds into a session's first use, and that session then failed at once on
    /// every call while a fresh session answered.
    static let seenLive = NSError(
        domain: "FoundationModels.LanguageModelError", code: -1,
        userInfo: [NSLocalizedDescriptionKey: "The operation couldn\u{2019}t be completed. (com.apple.SensitiveContentAnalysisML error 15.)"])

    @Test func theErrorSeenLiveHasNoClassAndIsRetriedOnAFreshSession() async throws {
        #expect(TurnFailure.classify(Self.seenLive) == .other)
        let line = LiveDiagnostics.errorLine(who: "hale", attempt: 1, error: Self.seenLive)
        #expect(line.contains("type=NSError"))
        #expect(line.contains("FoundationModels.LanguageModelError") && line.contains("SensitiveContentAnalysisML error 15"))

        let farm = SessionFarm { $0 == 0 ? .alwaysThrows(Self.seenLive) : .answers(Self.toast) }
        let i = Self.interrogator(farm)
        for _ in 0..<2 {
            let reply = try await T.ask(i, "Tell me about the toast.")
            #expect(reply.origin == .model)
            #expect(reply.claims == [Self.toastClaim])
        }
        #expect(farm.prompts == [1, 2])
    }

    /// The first session throws whenever it is asked; fresh ones work. It is asked exactly once.
    @Test func aBrokenSessionIsNeverAskedAgain() async throws {
        let farm = SessionFarm { $0 == 0 ? .alwaysThrows() : .answers(Self.toast) }
        let i = Self.interrogator(farm)
        for _ in 0..<3 {
            let reply = try await T.ask(i, "Tell me about the toast.")
            #expect(reply.origin == .model)
            #expect(reply.claims == [Self.toastClaim])
        }
        #expect(farm.prompts == [1, 3], "the broken session got one prompt, its replacement the rest")
        #expect(await !i.isDegraded)
    }

    /// A session that breaks mid-case is replaced by one that knows what the suspect already said.
    @Test func theReplacementIsBuiltFromTheRecap() async throws {
        let farm = SessionFarm { $0 == 0 ? .answersThenThrows(1, Self.toast) : .answers("Still the Dome Room at 8:30.") }
        let i = Self.interrogator(farm)
        #expect(try await T.ask(i, "Tell me about the toast.").origin == .model)
        let second = try await T.ask(i, "And the toast again?")
        #expect(second.origin == .model)
        #expect(second.text == "Still the Dome Room at 8:30.")
        #expect(farm.instructions.count == 2)
        let recap = try #require(farm.instructions.last)
        #expect(recap.contains("Earlier in this conversation you told the detective:"))
        #expect(recap.contains(Self.toast))
        #expect(recap.contains("Detective: Tell me about the toast."))
        #expect(await i.ledgerSnapshot.resetCount == 1)
        #expect(farm.prompts == [2, 1])
    }

    /// Every session throws. The first such turn is refunded with the suspect's own line; from the second on
    /// the suspect answers in the engine's words, so a plain question still serves the authored claim.
    @Test func whenEverySessionFailsTheSuspectStillTellsTheirStory() async throws {
        let farm = SessionFarm { _ in .alwaysThrows() }
        let i = Self.interrogator(farm)

        let first = try await T.ask(i, "Tell me about the toast.")
        #expect(first.origin == .fallback(.other))
        #expect(first.text == F.ada.fallbackLines.deflect)
        #expect(!first.countsAgainstLimit && !first.isPinnable && first.claims.isEmpty)
        #expect(farm.prompts == [1, 1], "one try on the session, one on a fresh one")
        #expect(await !i.isDegraded)

        let second = try await T.ask(i, "Tell me about the toast.")
        #expect(second.origin == .fallback(.unavailable))
        #expect(second.text == Self.toast)
        #expect(second.claims == [Self.toastClaim])
        #expect(second.countsAgainstLimit && second.isPinnable)
        #expect(farm.prompts == [1, 1, 1, 1], "the second turn starts on a fresh session and retries on another")
        #expect(await i.isDegraded)

        // From here on the model is not asked: no more sessions, no more waiting.
        let third = try await T.ask(i, "Where did you go next?")
        #expect(third.origin == .fallback(.unavailable))
        #expect(third.text == "After the toast I went to the gift shop until 9:15.")
        #expect(third.claims == [ClaimID(rawValue: "ada-where/cover")])
        let (_, broke) = try await T.run(i, .present(.evidence(F.tillLog), title: "Till log", comment: nil))
        #expect(broke?.text == "Fine, I stayed in the Dome Room after the toast.")
        #expect(broke?.brokeMemories == [MemoryID(rawValue: "ada-where")])
        #expect(broke?.isPinnable == true)
        #expect(farm.prompts == [1, 1, 1, 1])
        await i.prewarm()
        #expect(farm.instructions.count == 4)
    }

    /// A presentation that breaks a story is admitted in the authored words even when every session fails
    /// (decision D44). Only the beat was asked of the model, once: nothing is retried, the reply counts, and
    /// the failed beat is not a failed turn.
    @Test func aBrokenStoryIsAdmittedEvenWhenEverySessionFails() async throws {
        let farm = SessionFarm { _ in .alwaysThrows() }
        let i = Self.interrogator(farm)
        let (_, reply) = try await T.run(i, .present(.evidence(F.tillLog), title: "Till log", comment: nil))
        let r = try #require(reply)
        #expect(r.origin == .fallback(.other))
        #expect(r.text == "Fine, I stayed in the Dome Room after the toast.")
        #expect(r.claims == [ClaimID(rawValue: "ada-where/admission")])
        #expect(r.brokeMemories == [MemoryID(rawValue: "ada-where")])
        #expect(r.isPinnable && r.countsAgainstLimit)
        await i.prewarm()
        #expect(farm.prompts == [1, 0], "the beat was asked once; the replacement session has not been asked")
        #expect(await !i.isDegraded)
    }

    /// One failed turn is forgiven once the model answers again: the count starts over.
    @Test func anAnswerClearsTheFailedTurn() async throws {
        // Sessions 0 and 1 fail (turn 1), session 2 answers once and then breaks (turns 2 and 3), session 3
        // fails (turn 3's retry), session 4 answers (turn 4).
        let farm = SessionFarm { index in
            switch index {
            case 2: .answersThenThrows(1, Self.toast)
            case 4: .answers(Self.toast)
            default: .alwaysThrows()
            }
        }
        let i = Self.interrogator(farm)
        #expect(try await T.ask(i, "Tell me about the toast.").origin == .fallback(.other))
        #expect(try await T.ask(i, "Tell me about the toast.").origin == .model)
        let third = try await T.ask(i, "Tell me about the toast.")
        #expect(third.origin == .fallback(.other), "a failed turn after an answer is the first of its run again")
        #expect(await !i.isDegraded)
        #expect(try await T.ask(i, "Tell me about the toast.").origin == .model)
        #expect(farm.prompts == [1, 1, 2, 1, 1])
    }

    /// After a failed turn the next one does not start on a session without the recap, also when the
    /// suspect is prewarmed in between (the player opening their card again).
    @Test func prewarmAfterAFailedTurnBuildsTheReplacementOnce() async throws {
        let farm = SessionFarm { $0 < 2 ? .alwaysThrows() : .answers(Self.toast) }
        let i = Self.interrogator(farm)
        #expect(try await T.ask(i, "Tell me about the toast.").origin == .fallback(.other))
        await i.prewarm()
        #expect(farm.instructions.count == 3)
        #expect(farm.prewarms == [0, 0, 1])
        #expect(try await T.ask(i, "Tell me about the toast.").origin == .model)
        #expect(farm.instructions.count == 3, "the prewarmed session is the one that answers")
        #expect(farm.prompts == [1, 1, 1])
    }

    /// Busy twice in one turn: the question is refunded as before, and the session is not kept.
    @Test func aSessionThatStaysBusyIsReplacedForTheNextTurn() async throws {
        let h = T.make([.fail(T.timeout), .fail(T.rateLimited), .reply(Self.toast)])
        let busy = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(busy.origin == .fallback(.busy))
        #expect(!busy.countsAgainstLimit)
        #expect(h.script.instructions.count == 1)
        let next = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(next.origin == .model)
        #expect(h.script.instructions.count == 2)
    }

    // MARK: Console lines

    @Test func theConsoleLineNamesTheErrorBehindAFallback() {
        let line = LiveDiagnostics.errorLine(who: "hale", attempt: 1, error: UnclassifiedFailure())
        #expect(line.hasPrefix("ALIBI_LIVE error who=hale attempt=1 type="))
        #expect(line.contains("UnclassifiedFailure"))
        #expect(line.contains("description=the session broke"))
        #expect(!line.contains("\n"))
    }

    @Test func theConsoleLineNamesTheGuardThatTripped() {
        #expect(LiveDiagnostics.guardLine(who: "park", tripped: .claimGuard, action: .regenerate, detail: ["8:45", "archive"])
                == "ALIBI_LIVE guard who=park tripped=claim-guard action=regenerate detail=8:45; archive")
        #expect(LiveDiagnostics.guardLine(who: "park", tripped: .storyGuard, action: .replaced, detail: ["event: took\nit"])
                == "ALIBI_LIVE guard who=park tripped=story-guard action=replaced detail=event: took it")
        #expect(LiveDiagnostics.guardLine(who: "park", tripped: .promptEcho, action: .replaced, detail: [])
                == "ALIBI_LIVE guard who=park tripped=prompt-echo action=replaced detail=")
        #expect(LiveDiagnostics.degradedLine(who: "park", reason: "2 turns") == "ALIBI_LIVE degraded who=park reason=2 turns")
    }
}

// MARK: - Overheard conversations

@Suite struct OverheardSessionRecoveryTests {
    static let park = SuspectID(rawValue: "park")
    static let bell = SuspectID(rawValue: "bell")
    static let parkLine = "I saw Mr. Bell on the east stairs around 8:55."
    static let bellLine = "Nonsense, Theo. I never went near the stairs."

    /// Park opens, Bell answers, Park closes: Park's session is used for two lines.
    static func plan(_ caseFile: CaseFile) -> OverheardPlan {
        let pair = SuspectPair(park, bell)
        return OverheardPlanner(caseFile: caseFile, pairs: [pair])
            .plan(for: OverheardCue(pair: pair, topic: TopicID(rawValue: "stairs"), opener: park), disclosed: [])
    }

    static func run(_ dialogue: OverheardDialogue, _ plan: OverheardPlan) async throws -> [OverheardLine] {
        var lines: [OverheardLine] = []
        for try await event in dialogue.perform(plan) {
            if case .line(_, let line) = event { lines.append(line) }
        }
        return lines
    }

    /// One farm per speaker, told apart by the persona in the instructions.
    static func dialogue(_ caseFile: CaseFile, park: SessionFarm, bell: SessionFarm,
                         classify: @escaping FailureClassifier = TurnFailure.classify) -> OverheardDialogue {
        OverheardDialogue(caseFile: caseFile, makeSession: { instructions in
            (instructions.contains("Stay in character as Theo Park") ? park : bell).make(instructions)
        }, classify: classify)
    }

    @Test func aSpeakersBrokenSessionIsReplacedWithinTheLine() async throws {
        let caseFile = try EngineFixtures.halley()
        let plan = Self.plan(caseFile)
        #expect(plan.beats.map(\.speaker) == [Self.park, Self.bell, Self.park])
        let park = SessionFarm { $0 == 0 ? .alwaysThrows() : .answers(Self.parkLine) }
        let bell = SessionFarm { _ in .answers(Self.bellLine) }
        let lines = try await Self.run(Self.dialogue(caseFile, park: park, bell: bell), plan)
        #expect(lines.map(\.origin) == [.model, .model, .model])
        #expect(lines[0].text == Self.parkLine)
        #expect(park.prompts == [1, 2], "the broken session is asked once; its replacement speaks both lines")
        #expect(bell.prompts == [1])
    }

    @Test func aSpeakerWhoseSessionsAllFailGetsAFreshOneForTheNextLine() async throws {
        let caseFile = try EngineFixtures.halley()
        let plan = Self.plan(caseFile)
        // Park's first two sessions fail (his opening line); the third works (his closing line).
        let park = SessionFarm { $0 < 2 ? .alwaysThrows() : .answers("Just saying what I saw.") }
        let bell = SessionFarm { _ in .answers(Self.bellLine) }
        let lines = try await Self.run(Self.dialogue(caseFile, park: park, bell: bell), plan)
        #expect(lines[0].origin == .fallback(.other))
        #expect(lines[0].text == plan.beats[0].fallback)
        #expect(lines[1].origin == .model)
        #expect(lines[2].origin == .model)
        #expect(park.prompts == [1, 1, 1])
    }

    @Test func aBusySessionIsNotKeptForTheSpeakersNextLine() async throws {
        let caseFile = try EngineFixtures.halley()
        let plan = Self.plan(caseFile)
        let park = SessionFarm { $0 == 0 ? .alwaysThrows() : .answers("Just saying what I saw.") }
        let bell = SessionFarm { _ in .answers(Self.bellLine) }
        let lines = try await Self.run(Self.dialogue(caseFile, park: park, bell: bell, classify: { _ in .transient }), plan)
        #expect(lines.map(\.origin) == [.fallback(.busy), .model, .model])
        #expect(park.prompts == [1, 1])
    }

    @Test func aGuardrailLeavesTheSessionInPlace() async throws {
        let caseFile = try EngineFixtures.halley()
        let plan = Self.plan(caseFile)
        let park = SessionFarm { _ in .alwaysThrows() }
        let bell = SessionFarm { _ in .answers(Self.bellLine) }
        let lines = try await Self.run(Self.dialogue(caseFile, park: park, bell: bell, classify: { _ in .guardrail }), plan)
        #expect(lines.map(\.origin) == [.fallback(.guardrail), .model, .fallback(.guardrail)])
        #expect(park.prompts == [2], "a guardrail says something about the line, not the session")
    }
}

// MARK: - The visitor's aside

@Suite struct AsideSessionRecoveryTests {
    static func run(_ farm: SessionFarm) async throws -> SuspectReply {
        let dialogue = AsideDialogue(caseFile: try EngineFixtures.halley(), makeSession: { farm.make($0) },
                                     classify: TurnFailure.classify, deadline: .seconds(5))
        var final: SuspectReply?
        for try await event in dialogue.aside(try VisitorAsideTests.request()) {
            if case .final(let reply) = event { final = reply }
        }
        return try #require(final)
    }

    @Test func anUnclassifiedErrorIsRetriedOnAFreshSession() async throws {
        let farm = SessionFarm { $0 == 0 ? .alwaysThrows() : .answers("I saw you on the east stairs at 8:55, Marcus.") }
        let reply = try await Self.run(farm)
        #expect(reply.origin == .model)
        #expect(reply.text == "I saw you on the east stairs at 8:55, Marcus.")
        #expect(farm.prompts == [1, 1])
    }

    @Test func twoBrokenSessionsGiveTheAuthoredLine() async throws {
        let farm = SessionFarm { _ in .alwaysThrows() }
        let reply = try await Self.run(farm)
        #expect(reply.origin == .fallback(.other))
        #expect(reply.text == AsideComposer.fallback(for: try VisitorAsideTests.request()))
        #expect(farm.prompts == [1, 1], "one retry, no more")
    }
}
