import Foundation
import simd
import Testing
@testable import Alibi

@Suite struct TellEngineTests {
    static let vance = SuspectID(rawValue: "vance")
    static let seeds: [UUID] = (0..<2000).map { i in
        UUID(uuid: (UInt8(i & 0xff), UInt8(i >> 8), 7, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13))
    }

    static func reply(_ claims: [String], broke: [String] = [], origin: ReplyOrigin = .scripted) -> SuspectReply {
        SuspectReply(text: "Well.", claims: claims.map { ClaimID(rawValue: $0) },
                     brokeMemories: broke.map { MemoryID(rawValue: $0) }, origin: origin,
                     countsAgainstLimit: true, isPinnable: true)
    }

    static func fireRate(_ reply: SuspectReply, profile: TellProfile, pressure: Double = 0) -> Double {
        let fired = seeds.filter {
            TellEngine.reading(for: reply, profile: profile, pressure: pressure, seed: $0).kind != nil
        }
        return Double(fired.count) / Double(seeds.count)
    }

    @Test func rollsAreDeterministicAndInRange() {
        for seed in Self.seeds.prefix(200) {
            let a = TellEngine.roll(seed, "fire")
            #expect(a == TellEngine.roll(seed, "fire"))
            #expect(a >= 0 && a < 1)
            #expect(a != TellEngine.roll(seed, "kind"))
        }
        let mean = Self.seeds.map { TellEngine.roll($0, "fire") }.reduce(0, +) / Double(Self.seeds.count)
        #expect(abs(mean - 0.5) < 0.05)
    }

    @Test func coverStoriesShowAboutAsOftenAsAuthored() {
        let profile = TellProfile.profile(for: Self.vance)
        let rate = Self.fireRate(Self.reply(["vance-whereabouts/cover"]), profile: profile)
        #expect(abs(rate - profile.onCover) < 0.06)
    }

    @Test func dodgesShowAboutAsOftenAsAuthored() {
        let profile = TellProfile.profile(for: SuspectID(rawValue: "park"))
        let rate = Self.fireRate(Self.reply(["park-keys/deflection"]), profile: profile)
        #expect(abs(rate - profile.onDeflection) < 0.06)
    }

    @Test func truthfulAnswersOnlyRaiseFalseAlarms() {
        let profile = TellProfile.profile(for: Self.vance)
        let truth = Self.fireRate(Self.reply(["vance-toast/truth"]), profile: profile)
        #expect(abs(truth - profile.falseAlarm) < 0.05)
        // No claims at all (small talk, a fallback) reads like the truth.
        let none = Self.fireRate(Self.reply([], origin: .fallback(.guardrail)), profile: profile)
        #expect(abs(none - profile.falseAlarm) < 0.05)
        for seed in Self.seeds.prefix(300) {
            let reading = TellEngine.reading(for: Self.reply(["vance-toast/truth"]), profile: profile, pressure: 0,
                                             seed: seed)
            #expect(!reading.isGenuine)
        }
    }

    @Test func aBrokenStoryNeverShowsATell() {
        let profile = TellProfile.profile(for: Self.vance)
        let rate = Self.fireRate(Self.reply(["vance-whereabouts/admission"], broke: ["vance-whereabouts"]),
                                 profile: profile)
        #expect(rate == 0)
    }

    @Test func pressureRaisesBothKindsOfTell() {
        let profile = TellProfile.profile(for: Self.vance)
        let calmTruth = Self.fireRate(Self.reply(["vance-toast/truth"]), profile: profile, pressure: 0)
        let pressedTruth = Self.fireRate(Self.reply(["vance-toast/truth"]), profile: profile, pressure: 1)
        #expect(pressedTruth > calmTruth + 0.1)
        let calmCover = Self.fireRate(Self.reply(["vance-keys/cover"]), profile: profile, pressure: 0)
        let pressedCover = Self.fireRate(Self.reply(["vance-keys/cover"]), profile: profile, pressure: 1)
        #expect(pressedCover > calmCover)
        #expect(pressedCover <= TellProfile.ceiling + 0.03)
    }

    @Test func theSignatureMeansMoreOnGenuineTells() {
        let profile = TellProfile.profile(for: Self.vance)
        func signatureShare(_ reply: SuspectReply) -> Double {
            let kinds = Self.seeds.compactMap {
                TellEngine.reading(for: reply, profile: profile, pressure: 1, seed: $0).kind
            }
            return Double(kinds.filter { $0 == profile.signature }.count) / Double(max(kinds.count, 1))
        }
        let genuine = signatureShare(Self.reply(["vance-whereabouts/cover"]))
        let false_ = signatureShare(Self.reply(["vance-toast/truth"]))
        #expect(abs(genuine - profile.signatureShare) < 0.06)
        #expect(genuine > false_ + 0.2)
    }

    @Test func everyKindCanAppearAndDelaysStayInRange() {
        let profile = TellProfile.profile(for: SuspectID(rawValue: "park"))
        var kinds = Set<MicroTellKind>()
        for seed in Self.seeds {
            let reading = TellEngine.reading(for: Self.reply(["park-keys/deflection"]), profile: profile,
                                             pressure: 0.5, seed: seed)
            guard let kind = reading.kind else { continue }
            kinds.insert(kind)
            #expect(TellEngine.delayRange.contains(reading.delay))
            #expect(reading.isGenuine)
        }
        #expect(kinds == Set(MicroTellKind.allCases))
    }

    @Test func authoredProfilesAreSane() {
        for id in ["vance", "park", "bell", "someone"] {
            let p = TellProfile.profile(for: SuspectID(rawValue: id))
            #expect(p.onCover > p.falseAlarm, "\(id)")
            #expect(p.onDeflection > p.falseAlarm, "\(id)")
            #expect(p.signatureShare > p.falseSignatureShare, "\(id)")
            for x in [p.onCover, p.onDeflection, p.falseAlarm, p.signatureShare, p.falseSignatureShare] {
                #expect((0...1).contains(x))
            }
        }
        // Each of the cast leans on a different tell.
        let signatures = Set(["vance", "park", "bell"].map { TellProfile.profile(for: SuspectID(rawValue: $0)).signature })
        #expect(signatures.count == 3)
    }

    @Test func pressureGrowsWithQuestionsAndPresentations() {
        #expect(TellEngine.pressure(questionsLeft: 10, questionsPerSuspect: 10, transcript: []) == 0)
        #expect(TellEngine.pressure(questionsLeft: 5, questionsPerSuspect: 10, transcript: []) == 0.5)
        #expect(TellEngine.pressure(questionsLeft: 0, questionsPerSuspect: 10, transcript: []) == 1)
        #expect(TellEngine.pressure(questionsLeft: 3, questionsPerSuspect: 0, transcript: []) == 0)
        let shown = ChatMessage(id: UUID(), author: .player, text: "Look", reply: nil,
                                presented: .evidence(EvidenceID(rawValue: "till-log")))
        #expect(TellEngine.pressure(questionsLeft: 5, questionsPerSuspect: 10, transcript: [shown]) > 0.5)
    }

    @Test func claimIDsParse() throws {
        let id = ClaimID(rawValue: "vance-whereabouts/cover")
        #expect(TellEngine.kind(of: id) == .cover)
        #expect(TellEngine.memoryID(of: id) == MemoryID(rawValue: "vance-whereabouts"))
        #expect(TellEngine.kind(of: ClaimID(rawValue: "nonsense")) == nil)
        let caseFile = try EngineFixtures.shippedHalley()
        let topics = TellEngine.topics(of: Self.reply(["vance-whereabouts/cover", "vance-gift-shop/cover",
                                                       "vance-whereabouts/truth"]), in: caseFile)
        #expect(topics == [TopicID(rawValue: "whereabouts"), TopicID(rawValue: "gift-shop")])
    }
}

@Suite struct TellLedgerTests {
    static let vance = SuspectID(rawValue: "vance")

    static func message(_ claims: [String] = [], broke: [String] = []) -> ChatMessage {
        ChatMessage(id: UUID(), author: .suspect(vance), text: "Hm.",
                    reply: TellEngineTests.reply(claims, broke: broke), presented: nil)
    }

    static func tell(on message: ChatMessage, topics: [String], kind: MicroTellKind = .eyeDart) -> NotedTell {
        NotedTell(id: message.id, suspect: vance, kind: kind, topics: topics.map { TopicID(rawValue: $0) },
                  isGenuine: true)
    }

    @Test func tapsAreJudgedAgainstTheTell() {
        let window = TellWindow(suspect: Self.vance, messageID: UUID(),
                                reading: TellReading(kind: .handFidget, delay: 0.8, isGenuine: true), topics: [])
        var ledger = TellLedger()
        #expect(window.judgeTap(elapsed: 0.2, ledger: ledger) == .tooEarly)
        #expect(window.judgeTap(elapsed: 0.75, ledger: ledger) == .noted(.handFidget))
        #expect(window.judgeTap(elapsed: 2.5, ledger: ledger) == .noted(.handFidget))
        ledger.note(NotedTell(id: window.messageID, suspect: Self.vance, kind: .handFidget, topics: [], isGenuine: true))
        #expect(window.judgeTap(elapsed: 1, ledger: ledger) == .alreadyNoted)

        let still = TellWindow(suspect: Self.vance, messageID: UUID(), reading: .still, topics: [])
        #expect(still.judgeTap(elapsed: 1, ledger: TellLedger()) == .nothingSeen)
        #expect(still.hold == TellWindow.stillHold)
        #expect(window.hold > 0.8 + MicroExpression.duration)
    }

    @Test func aReplyIsNotedOnceAndStaleTellsDrop() {
        let m = Self.message(["vance-whereabouts/cover"])
        var ledger = TellLedger()
        let first = ledger.note(Self.tell(on: m, topics: ["whereabouts"]))
        let second = ledger.note(Self.tell(on: m, topics: ["whereabouts"], kind: .postureShift))
        #expect(first)
        #expect(!second)
        #expect(ledger.current(in: [Self.vance: [m]]).count == 1)
        // After a restart the transcript is new: old tells no longer belong to the game.
        #expect(ledger.current(in: [Self.vance: [Self.message()]]).isEmpty)
    }

    @Test func aTellIsConfirmedWhenALaterReplyBreaksThatTopic() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let cover = Self.message(["vance-whereabouts/cover"])
        let other = Self.message(["vance-gift-shop/admission"], broke: ["vance-gift-shop"])
        let broke = Self.message(["vance-whereabouts/admission"], broke: ["vance-whereabouts"])
        let tell = Self.tell(on: cover, topics: ["whereabouts"])
        #expect(!TellLedger.isConfirmed(tell, transcript: [cover], caseFile: caseFile))
        #expect(!TellLedger.isConfirmed(tell, transcript: [cover, other], caseFile: caseFile))
        #expect(TellLedger.isConfirmed(tell, transcript: [cover, other, broke], caseFile: caseFile))
        // A break before the tell does not count.
        #expect(!TellLedger.isConfirmed(tell, transcript: [broke, cover], caseFile: caseFile))
    }

    @Test func twoOpenTellsRattleASuspect() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let a = Self.message(["vance-whereabouts/cover"])
        let b = Self.message(["vance-keys/cover"])
        var ledger = TellLedger()
        ledger.note(Self.tell(on: a, topics: ["whereabouts"]))
        var transcripts: [SuspectID: [ChatMessage]] = [Self.vance: [a, b]]
        #expect(ledger.rattled(transcripts: transcripts, caseFile: caseFile).isEmpty)
        ledger.note(Self.tell(on: b, topics: ["keys"]))
        #expect(ledger.rattled(transcripts: transcripts, caseFile: caseFile) == [Self.vance])
        // Breaking one of the stories explains that tell: back under the threshold.
        transcripts[Self.vance]?.append(Self.message(["vance-keys/admission"], broke: ["vance-keys"]))
        #expect(ledger.rattled(transcripts: transcripts, caseFile: caseFile).isEmpty)
        #expect(ledger.openTells(for: Self.vance, transcripts: transcripts, caseFile: caseFile).map(\.id) == [a.id])
    }

    @Test func rattledMakesOnlyCalmFiguresNervous() {
        let park = SuspectID(rawValue: "park"), bell = SuspectID(rawValue: "bell")
        var snapshot = SceneSnapshot()
        snapshot.suspects[Self.vance] = SuspectVisual(mood: .calm)
        snapshot.suspects[park] = SuspectVisual(mood: .evasive)
        snapshot.suspects[bell] = SuspectVisual(mood: .calm)
        let out = TellLedger.adjust(snapshot, rattled: [Self.vance, park])
        #expect(out.suspects[Self.vance]?.mood == .nervous)
        #expect(out.suspects[park]?.mood == .evasive)
        #expect(out.suspects[bell]?.mood == .calm)
        #expect(TellLedger.adjust(snapshot, rattled: []) == snapshot)
    }
}

@Suite struct MicroExpressionTests {
    static let suspects = ["vance", "park", "bell"].map { SuspectID(rawValue: $0) }

    @Test(arguments: suspects)
    func everyTellMovesSeveralJointsAndRestsAtTheEnds(_ suspect: SuspectID) {
        let rig = FigureRig.rig(for: suspect)
        for kind in MicroTellKind.allCases {
            #expect(MicroExpression.pose(kind, at: -0.1, rig: rig).joints.isEmpty)
            #expect(MicroExpression.pose(kind, at: MicroExpression.duration, rig: rig).joints.isEmpty)
            let peak = MicroExpression.pose(kind, at: 0.4, rig: rig)
            let moved = peak.joints.values.filter {
                simd_length($0.offset) > 0.008 || abs($0.euler).max() > 0.04 || abs($0.scale - 1).max() > 0.02
            }
            #expect(moved.count >= 2, "\(suspect.rawValue) \(kind)")
            // Small enough to stay a micro-expression: hands move at most about half a metre.
            for joint in peak.joints.values {
                #expect(simd_length(joint.offset) < 0.6)
                #expect(abs(joint.euler).max() < 0.6)
            }
        }
    }

    @Test func kindsLookDifferent() {
        let rig = FigureRig.rig(for: SuspectID(rawValue: "vance"))
        let poses = MicroTellKind.allCases.map { MicroExpression.pose($0, at: 0.4, rig: rig) }
        for i in poses.indices {
            for j in poses.indices where i < j {
                #expect(Set(poses[i].joints.keys) != Set(poses[j].joints.keys) || poses[i] != poses[j])
            }
        }
        #expect(MicroExpression.pose(.eyeDart, at: 0.4, rig: rig)[.eyeL].offset.x != 0)
        #expect(MicroExpression.pose(.handFidget, at: 0.4, rig: rig)[rig.freeHand].offset.y > 0.1)
        #expect(MicroExpression.pose(.postureShift, at: 0.3, rig: rig)[.root].offset != .zero)
    }

    @Test func envelopeRisesHoldsAndFalls() {
        #expect(MicroExpression.envelope(0) == 0)
        #expect(MicroExpression.envelope(0.5) == 1)
        #expect(MicroExpression.envelope(MicroExpression.duration - 0.01) < 0.05)
        #expect(MicroExpression.envelope(5) == 0)
    }

    @Test func cuesWaitTheirDelayAndPlayOnceUnlessLooping() {
        let cue = MicroTellCue(kind: .eyeDart, delay: 0.5, token: 1)
        #expect(MicroExpression.localTime(elapsed: 0.2, cue: cue) == nil)
        #expect(MicroExpression.localTime(elapsed: 0.7, cue: cue) == 0.7 - 0.5)
        #expect(MicroExpression.localTime(elapsed: 0.5 + MicroExpression.duration + 0.1, cue: cue) == nil)
        var loop = cue
        loop.loops = true
        let period = MicroExpression.duration + MicroExpression.loopGap
        #expect(MicroExpression.localTime(elapsed: 0.5 + period + 0.2, cue: loop) != nil)
        #expect(MicroExpression.localTime(elapsed: 0.5 + MicroExpression.duration + 0.1, cue: loop) == nil)
    }

    @Test func theCloseUpIsTighterThanTheSuspectShot() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let layout = SceneBuilder.halleyLens(caseFile: caseFile).layout
        for id in Self.suspects {
            let wide = ShotPlanner.shot(for: .suspect(id), layout: layout, aspect: 0.46, covered: .init(bottom: 0.45))
            let close = try #require(MicroExpression.closeUpShot(for: id, layout: layout, aspect: 0.46,
                                                                  covered: .init(bottom: 0.45)))
            #expect(close.distance < wide.distance * 0.8, "\(id.rawValue)")
            // The face is in view: the head centre projects inside the uncovered area.
            let figure = try #require(layout.suspects[id])
            let head = SIMD3<Float>(figure.center.x, figure.center.y + figure.size.y / 2 - 0.25, figure.center.z)
            let p = try #require(ShotPlanner.project(head, shot: close, aspect: 0.46))
            #expect(abs(p.x) < 1 && p.y < 1 && p.y > -1 + 2 * 0.45, "\(id.rawValue) \(p)")
        }
        #expect(MicroExpression.closeUpShot(for: SuspectID(rawValue: "nobody"), layout: layout, aspect: 1,
                                            covered: .init()) == nil)
    }
}

@MainActor
@Suite struct BodyLanguageDeskTests {
    final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 1000) }

    @Test func aReplyOpensAWindowAndATapIsJudged() async throws {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        let clock = Clock()
        let desk = BodyLanguageDesk(now: { clock.now }, loops: true)
        let vance = SuspectID(rawValue: "vance")
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        desk.adopt(store.state)
        store.select(vance)
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.stage == .off)

        store.draft = "Where were you after the toast?"
        store.send()
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.watching == vance)
        #expect(desk.stage.closeUp == vance)
        #expect(desk.stage.cue == nil)
        #expect(desk.noteTell() == nil)

        await store.activeTurn?.value
        desk.sync(store.bodyLanguageSignal, store: store)
        let window = try #require(desk.window)
        let reply = try #require(store.transcript(for: vance).last)
        #expect(window.messageID == reply.id)
        #expect(desk.stage.closeUp == vance)
        #expect(desk.stage.cue?.kind == window.reading.kind)

        clock.now += 3
        let result = desk.noteTell()
        if let kind = window.reading.kind {
            #expect(result == .noted(kind))
            #expect(desk.ledger.current(in: store.state?.transcripts ?? [:]).count == 1)
            #expect(desk.noteTell() == .alreadyNoted)
        } else {
            #expect(result == .nothingSeen)
        }

        // The next question ends this reply's window and goes back to watching.
        store.draft = "And the keys?"
        store.send()
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.window == nil)
        #expect(desk.watching == vance)
        await store.activeTurn?.value
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.window?.messageID == store.transcript(for: vance).last?.id)

        // Stepping away ends the hold; old replies are not read again.
        store.stepBack()
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.window == nil)
        #expect(desk.stage == .off)
        store.select(vance)
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.window == nil)
    }

    @Test func leavingTheInvestigationClearsTheStage() async throws {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        let desk = BodyLanguageDesk(loops: true)
        let bell = SuspectID(rawValue: "bell")
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        store.select(bell)
        store.draft = "Where were you?"
        store.send()
        desk.sync(store.bodyLanguageSignal, store: store)
        await store.activeTurn?.value
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.window != nil)
        store.restart()
        desk.sync(store.bodyLanguageSignal, store: store)
        #expect(desk.stage == .off)
    }
}
