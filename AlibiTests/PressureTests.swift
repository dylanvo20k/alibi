// AlibiTests/PressureTests.swift
// Pressure and rapport (Features/Pressure): tone reading, the ledger, voices, posture, and that the
// engine's disclosure is the same whatever the tone.
import Foundation
import Testing
@testable import Alibi

struct ToneHeuristicTests {
    @Test(arguments: [
        ("Where were you during the toast?", QuestionTone.neutral),
        ("Who had the master key tonight?", .neutral),
        ("Were you hurt when the shouting started?", .neutral),
        ("Thank you, that helps. Could you tell me about the toast, please?", .friendly),
        ("Take your time. What did you see?", .friendly),
        ("You're lying. You took the lens, didn't you?", .accusatory),
        ("I don't believe you. That's very convenient.", .accusatory),
        ("WHERE WERE YOU?! ANSWER ME!!", .accusatory),
        ("Tell me the truth or I'll have you arrested.", .threatening),
        ("Last chance. You'd better start talking.", .threatening),
        ("Please, I'm warning you, this is your last chance.", .threatening),
    ])
    func reads(_ text: String, _ expected: QuestionTone) {
        #expect(HeuristicToneClassifier.tone(of: text) == expected)
    }

    @Test func accusationOutweighsPoliteness() {
        #expect(HeuristicToneClassifier.tone(of: "Please, stop lying to me.") == .accusatory)
    }

    @Test func curlyApostrophes() {
        #expect(HeuristicToneClassifier.tone(of: "You\u{2019}re lying.") == .accusatory)
    }
}

struct PressureFlagTests {
    @Test func defaultsOn() {
        #expect(PressureFeature.isEnabled([]))
        #expect(PressureFeature.isEnabled(["-AlibiFeaturepressure"]))
        #expect(PressureFeature.isEnabled(["-AlibiFeaturepressure", "YES"]))
    }

    @Test func turnsOff() {
        #expect(!PressureFeature.isEnabled(["-AlibiFeaturepressure", "NO"]))
        #expect(!PressureFeature.isEnabled(["-AlibiFeaturepressure", "0"]))
    }
}

struct PressureLedgerTests {
    let ada = SuspectID(rawValue: "ada")
    let bob = SuspectID(rawValue: "bob")

    @Test func startsSteady() {
        let ledger = PressureLedger()
        #expect(ledger.temper(for: ada) == Temper())
        #expect(ledger.stance(for: ada) == .steady)
    }

    @Test func threatsCornerQuickly() {
        var ledger = PressureLedger()
        ledger.record(.threatening, for: ada)
        #expect(ledger.stance(for: ada) == .guarded)
        ledger.record(.threatening, for: ada)
        #expect(ledger.stance(for: ada) == .cornered)
        #expect(ledger.stance(for: bob) == .steady, "Tempers are per suspect")
    }

    @Test func accusationsBuildUp() {
        var ledger = PressureLedger()
        ledger.record(.accusatory, for: ada)
        #expect(ledger.stance(for: ada) == .steady)
        ledger.record(.accusatory, for: ada)
        #expect(ledger.stance(for: ada) == .guarded)
        ledger.record(.accusatory, for: ada)
        ledger.record(.accusatory, for: ada)
        #expect(ledger.stance(for: ada) == .cornered)
        #expect(ledger.temper(for: ada).lastTone == .accusatory)
    }

    @Test func kindnessBuildsRapportAndCoolsPressure() {
        var ledger = PressureLedger()
        ledger.record(.accusatory, for: ada)
        ledger.record(.accusatory, for: ada)
        #expect(ledger.stance(for: ada) == .guarded)
        ledger.record(.friendly, for: ada)
        #expect(ledger.stance(for: ada) == .steady)
        ledger.record(.friendly, for: ada)
        ledger.record(.friendly, for: ada)
        ledger.record(.friendly, for: ada)
        #expect(ledger.stance(for: ada) == .chatty)
    }

    @Test func pressureOutranksRapport() {
        var ledger = PressureLedger()
        for _ in 0..<6 { ledger.record(.friendly, for: ada) }
        #expect(ledger.stance(for: ada) == .chatty)
        ledger.record(.threatening, for: ada)
        #expect(ledger.stance(for: ada) == .guarded)
    }

    @Test func valuesStayInRange() {
        var ledger = PressureLedger()
        for _ in 0..<10 { ledger.record(.threatening, for: ada) }
        #expect(ledger.temper(for: ada).pressure == 100)
        #expect(ledger.temper(for: ada).rapport == 0)
        for _ in 0..<20 { ledger.record(.friendly, for: ada) }
        #expect(ledger.temper(for: ada).pressure == 0)
        #expect(ledger.temper(for: ada).rapport == 100)
    }

    @Test func brokenStoriesSting() {
        var held = PressureLedger()
        held.recordPresentation(broke: false, comment: nil, for: ada)
        var broken = PressureLedger()
        broken.recordPresentation(broke: true, comment: nil, for: ada)
        #expect(held.temper(for: ada).pressure == PressureTuning.presentation)
        #expect(broken.temper(for: ada).pressure == PressureTuning.presentation + PressureTuning.brokenStory)
        #expect(held.temper(for: ada).lastTone == nil)
    }

    @Test func projectionDoesNotMutate() {
        var ledger = PressureLedger()
        ledger.record(.accusatory, for: ada)
        let projected = ledger.projected(.question("Liar!"), tone: .accusatory, for: ada)
        #expect(projected.stance == .guarded)
        #expect(ledger.stance(for: ada) == .steady)
        let shown = ledger.projected(.present(.evidence(EvidenceID(rawValue: "x")), title: "X", comment: nil),
                                     tone: nil, for: ada)
        #expect(shown.pressure == ledger.temper(for: ada).pressure + PressureTuning.presentation)
    }
}

struct PressureVoiceTests {
    let body = "I was in the Dome Room at 8:30."

    @Test func steadyIsUnchanged() {
        for index in 0..<5 {
            #expect(PressureVoice.scriptedAnswer(stance: .steady, opener: "Look...", body: body, index: index)
                    == ScriptedReplyComposer.join(opener: "Look...", body: body))
            #expect(PressureVoice.scriptedEmpty(stance: .steady, line: "No idea.", index: index) == "No idea.")
        }
        #expect(PressureVoice.directive(for: .steady) == nil)
    }

    @Test(arguments: PressureStance.allCases)
    func everyVoiceKeepsTheFacts(_ stance: PressureStance) {
        for index in 0..<8 {
            let opener = PressureVoice.usesOpener(stance) ? "Well," : nil
            let text = PressureVoice.scriptedAnswer(stance: stance, opener: opener, body: body, index: index)
            #expect(text.localizedCaseInsensitiveContains(body), "\(stance) dropped the claim: \(text)")
            #expect(PressureVoice.scriptedEmpty(stance: stance, line: "No idea.", index: index).contains("No idea."))
        }
    }

    @Test func terseVoicesAreShorterThanChattyOnes() {
        let chatty = PressureVoice.scriptedAnswer(stance: .chatty, opener: "Well,", body: body, index: 0)
        let guarded = PressureVoice.scriptedAnswer(stance: .guarded, opener: nil, body: body, index: 0)
        #expect(guarded.count < chatty.count)
        #expect(!PressureVoice.usesOpener(.guarded))
        #expect(!PressureVoice.usesOpener(.cornered))
    }

    @Test func directivesAvoidForbiddenVocabulary() {
        for stance in PressureStance.allCases {
            guard let line = PressureVoice.directive(for: stance)?.lowercased() else { continue }
            for word in ["murder", "crime", "lie", "interrogat", " ai"] {
                #expect(!line.contains(word), "\(stance) directive uses \(word)")
            }
        }
    }
}

struct PressurePromptTests {
    @Test func directiveSitsBeforeTheDetectiveLine() throws {
        let caseFile = try EngineFixtures.halley()
        let builder = SuspectPromptBuilder(suspect: caseFile.suspects[0], caseFile: caseFile)
        let plain = builder.questionPrompt("Where were you?", claims: [])
        #expect(plain == builder.questionPrompt("Where were you?", claims: [], stance: .steady))
        let pressed = builder.questionPrompt("Where were you?", claims: [], stance: .cornered)
        let directive = try #require(PressureVoice.directive(for: .cornered))
        let lines = pressed.components(separatedBy: "\n")
        let at = try #require(lines.firstIndex(of: directive))
        #expect(lines.last == "Detective: Where were you?")
        #expect(at < lines.count - 1)
        let shown = builder.presentationPrompt(title: "Till log", comment: nil, result: .noEffect, stance: .chatty)
        #expect(shown.contains(try #require(PressureVoice.directive(for: .chatty))))
    }
}

struct PressurePostureTests {
    let ada = SuspectID(rawValue: "ada")
    let bob = SuspectID(rawValue: "bob")

    @Test func replacesOnlyCalm() {
        var snapshot = SceneSnapshot()
        snapshot.suspects[ada] = SuspectVisual(mood: .calm)
        snapshot.suspects[bob] = SuspectVisual(mood: .caught)
        let out = PressurePosture.apply([ada: .cornered, bob: .cornered], to: snapshot)
        #expect(out.suspects[ada]?.mood == .nervous)
        #expect(out.suspects[bob]?.mood == .caught)
        let guarded = PressurePosture.apply([ada: .guarded], to: snapshot)
        #expect(guarded.suspects[ada]?.mood == .evasive)
        let chatty = PressurePosture.apply([ada: .chatty], to: snapshot)
        #expect(chatty.suspects[ada]?.mood == .calm)
    }

    /// The adaptive score reads moods from the snapshot, so pressure also tightens the music.
    @Test func pressureRaisesScoreIntensity() {
        var snapshot = SceneSnapshot()
        snapshot.suspects[ada] = SuspectVisual(mood: .calm)
        func intensity(_ stance: PressureStance) -> Float {
            var frame = AudioFrame()
            frame.questionsPerSuspect = 10
            frame.moods = PressurePosture.apply([ada: stance], to: snapshot).suspects.mapValues(\.mood)
            return AudioCueMapper.intensity(for: ada, in: frame)
        }
        #expect(intensity(.chatty) == intensity(.steady))
        #expect(intensity(.guarded) > intensity(.steady))
        #expect(intensity(.cornered) > intensity(.guarded))
    }
}

/// The engine owns disclosure: the same move serves the same claims in every voice.
struct PressureDisclosureTests {
    @Test(arguments: PressureStance.allCases)
    func sameClaimsInEveryStance(_ stance: PressureStance) async throws {
        let caseFile = try EngineFixtures.halley()
        let suspect = caseFile.suspects[0]
        let provider = ScriptedAIProvider(reason: .forced, wordDelay: .zero)

        func answer(_ stance: PressureStance?) async throws -> SuspectReply {
            let mind = SuspectMind(suspect: suspect, caseFile: caseFile)
            let interrogator = provider.makeInterrogator(for: suspect, mind: mind, in: caseFile)
            if let stance { await (interrogator as? any StanceReceiving)?.setStance(stance) }
            var final: SuspectReply?
            for try await event in interrogator.ask(.question("Where were you during the toast?")) {
                if case .final(let reply) = event { final = reply }
            }
            return try #require(final)
        }

        let baseline = try await answer(nil)
        let voiced = try await answer(stance)
        #expect(voiced.claims == baseline.claims)
        #expect(!voiced.claims.isEmpty)
        #expect(voiced.isPinnable == baseline.isPinnable)
        if stance == .steady { #expect(voiced.text == baseline.text) }
        for id in voiced.claims {
            let memory = try #require(suspect.memories.first { id.rawValue.hasPrefix($0.id.rawValue + "/") })
            let text: String = switch memory.policy {
            case .truthful(let t): t
            case .lie(let cover, _, _): cover
            case .withhold(let deflection, _, _): deflection
            }
            #expect(voiced.text.localizedCaseInsensitiveContains(text), "\(stance) reply lost the claim text")
        }
    }
}

@MainActor
struct PressureStoreTests {
    func makeStore(enabled: Bool = true) throws -> (GameStore, SuspectID) {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        let caseFile = try EngineFixtures.halley()
        store.start(caseFile)
        store.beginInvestigation()
        let suspect = caseFile.suspects[0].id
        store.select(suspect)
        return (store, suspect)
    }

    func ask(_ store: GameStore, _ text: String) async {
        store.draft = text
        store.send()
        await store.activeTurn?.value
    }

    @Test func accusationsCornerTheSuspect() async throws {
        let (store, suspect) = try makeStore()
        try #require(store.pressure.isEnabled)
        await ask(store, "You're lying about the toast, admit it.")
        #expect(store.pressure.lastTone(for: suspect) == .accusatory)
        #expect(store.pressure.temper(for: suspect).pressure > 0)
        await ask(store, "Liar. You took the lens, or I'll have you arrested.")
        #expect(store.pressure.stance(for: suspect) == .guarded)
        await ask(store, "Last chance. You'd better start talking about the toast.")
        #expect(store.pressure.stance(for: suspect) == .cornered)
        #expect(store.pressure.pending == nil)
        // Posture follows during the investigation.
        let mood = store.sceneSnapshot.suspects[suspect]?.mood
        #expect(mood == .nervous || mood == .caught)
    }

    @Test func restartClearsTempers() async throws {
        let (store, suspect) = try makeStore()
        await ask(store, "Liar. You took the lens, or I'll have you arrested.")
        #expect(store.pressure.temper(for: suspect).turns == 1)
        store.restart()
        #expect(store.pressure.temper(for: suspect) == Temper())
    }

    @Test func disabledTrackerStaysSteady() async throws {
        let tracker = PressureTracker(classifier: HeuristicToneClassifier(), isEnabled: false)
        let suspect = SuspectID(rawValue: "vance")
        let reading = await tracker.read(.question("Liar!"), for: suspect)
        #expect(reading == nil)
        #expect(tracker.stance(for: suspect) == .steady)
        #expect(tracker.stances.isEmpty)
    }
}

struct LiveToneLatencyTests {
    @Test func timeLimitIsUnderASecond() {
        #expect(LiveToneClassifier.defaultTimeLimit < .seconds(1))
        #expect(LiveToneClassifier().timeLimit == LiveToneClassifier.defaultTimeLimit)
    }

    /// A tone the keywords already hear is returned straight away, without asking the model.
    @Test(arguments: [
        ("You're lying. You took the lens, didn't you?", QuestionTone.accusatory),
        ("Tell me the truth or I'll have you arrested.", .threatening),
        ("Thank you, that helps.", .friendly),
    ])
    func keywordToneSkipsTheModel(_ text: String, _ expected: QuestionTone) async {
        let start = ContinuousClock.now
        let tone = await LiveToneClassifier(timeLimit: .seconds(30)).classify(text)
        #expect(tone == expected)
        #expect(ContinuousClock.now - start < .seconds(5))
    }
}
