import Foundation
import Testing
@testable import Alibi

private func run(outcome: Outcome = .solved, questions: Int = 8, broken: Int = 3, total: Int = 8, compares: Int = 0,
                 evidenceAfter: Double? = 40, grades: Support = .established) -> CaseRunRecord {
    CaseRunRecord(caseID: "halley-lens", outcome: outcome, questionsAsked: questions, deceptionsTotal: total,
                  deceptionsBroken: broken, comparesUsed: compares, evidenceTotal: 5, allEvidenceAfter: evidenceAfter,
                  motive: grades, means: grades, opportunity: grades)
}

@Suite("Achievement rules")
struct AchievementRulesTests {
    @Test func aCleanFastSolveEarnsMost() {
        let earned = AchievementRules.earned(by: run())
        #expect(earned == [.caseClosed, .unaided, .economical, .swiftEye, .airtight])
    }

    @Test func breakingEveryDeceptionEarnsLiarsUndoneEvenWithoutASolve() {
        #expect(AchievementRules.earned(by: run(outcome: .wrongCulprit, broken: 8)).contains(.liarsUndone))
        #expect(!AchievementRules.earned(by: run(broken: 7)).contains(.liarsUndone))
        #expect(!AchievementRules.earned(by: run(broken: 0, total: 0)).contains(.liarsUndone))
    }

    @Test func aWrongCulpritEarnsNoSolveTrophies() {
        let earned = AchievementRules.earned(by: run(outcome: .wrongCulprit))
        #expect(earned == [.swiftEye])
        #expect(AchievementRules.leaderboardScore(for: run(outcome: .rightCulpritWeakCase)) == nil)
        #expect(AchievementRules.leaderboardScore(for: run(questions: 9)) == 9)
    }

    @Test func questionLimitIsInclusive() {
        let limit = AchievementRules.economicalQuestionLimit
        #expect(AchievementRules.earned(by: run(questions: limit)).contains(.economical))
        #expect(!AchievementRules.earned(by: run(questions: limit + 1)).contains(.economical))
    }

    @Test func hintsAreComparesOrTheEvidenceNudge() {
        #expect(!AchievementRules.earned(by: run(compares: 1)).contains(.unaided))
        #expect(!AchievementRules.earned(by: run(evidenceAfter: 121)).contains(.unaided))
        #expect(!AchievementRules.earned(by: run(evidenceAfter: nil)).contains(.unaided))
        #expect(AchievementRules.earned(by: run(evidenceAfter: 120)).contains(.unaided))
    }

    @Test func swiftEyeIsSixtySeconds() {
        #expect(AchievementRules.earned(by: run(evidenceAfter: 60)).contains(.swiftEye))
        #expect(!AchievementRules.earned(by: run(evidenceAfter: 60.5)).contains(.swiftEye))
    }

    @Test func airtightNeedsAllThreeEstablished() {
        #expect(!AchievementRules.earned(by: run(grades: .partial)).contains(.airtight))
    }

    @Test func progressReportsPartialLies() {
        let progress = AchievementRules.progress(of: run(broken: 4, total: 8))
        #expect(progress[.liarsUndone] == 50)
        #expect(progress[.caseClosed] == 100)
    }
}

@Suite("Run tracker")
struct RunTrackerTests {
    func verdict(_ outcome: Outcome) -> Verdict {
        Verdict(rules: RulesResult(outcome: outcome, satisfied: []), motive: .established, means: .established,
                opportunity: .partial, summary: "s", irrelevantItems: [], solutionNarrative: "n", origin: .scripted)
    }

    func reply(breaking memories: [String] = [], counts: Bool = true) -> SuspectReply {
        SuspectReply(text: "r", claims: [], brokeMemories: memories.map(MemoryID.init(rawValue:)), origin: .scripted,
                     countsAgainstLimit: counts, isPinnable: false)
    }

    @Test func recordsQuestionsLiesAndTiming() throws {
        let file = try EngineFixtures.shippedHalley()
        var state = GameState(caseFile: file)
        var tracker = RunTracker()
        tracker.begin(caseID: file.id)
        tracker.investigationStarted(at: 100)
        tracker.investigationStarted(at: 150)          // a second start (after reviewing the briefing) is ignored
        tracker.evidenceChanged(found: 3, total: 5, at: 120)
        tracker.evidenceChanged(found: 5, total: 5, at: 145)
        tracker.evidenceChanged(found: 5, total: 5, at: 400)
        tracker.compareUsed()

        let vance = SuspectID(rawValue: "vance"), bell = SuspectID(rawValue: "bell")
        _ = state.recordPlayerMove(.question("q"), to: vance)
        state.recordReply(reply(), from: vance)
        _ = state.recordPlayerMove(.question("q"), to: vance)
        state.recordReply(reply(breaking: ["vance-whereabouts", "vance-toast"]), from: vance)
        _ = state.recordPlayerMove(.question("q"), to: bell)
        state.recordReply(reply(counts: false), from: bell)  // refunded
        state.close(with: verdict(.solved))

        let finished = tracker.finish(caseFile: file, state: state)
        let record = try #require(finished)
        #expect(record.questionsAsked == 2)
        #expect(record.deceptionsTotal == 8)
        #expect(record.deceptionsBroken == 1)             // vance-toast is truthful, so it does not count
        #expect(record.allEvidenceAfter == 45)
        #expect(record.comparesUsed == 1)
        #expect(record.outcome == .solved)
        #expect(tracker.finish(caseFile: file, state: state) == nil)
    }

    @Test func needsAVerdictAndTheSameCase() throws {
        let file = try EngineFixtures.shippedHalley()
        var tracker = RunTracker()
        tracker.begin(caseID: "other")
        var state = GameState(caseFile: file)
        #expect(tracker.finish(caseFile: file, state: state) == nil)
        tracker.begin(caseID: file.id)
        #expect(tracker.finish(caseFile: file, state: state) == nil)
        state.close(with: verdict(.wrongCulprit))
        let finished = tracker.finish(caseFile: file, state: state)
        let record = try #require(finished)
        #expect(record.allEvidenceAfter == nil)
    }
}

@Suite("Trophy ledger")
struct TrophyLedgerTests {
    @Test func recordsNewTrophiesOnceAndKeepsTheBest() {
        var ledger = TrophyLedger()
        let first = ledger.record(run(questions: 10, evidenceAfter: 90), at: 1)
        #expect(first.newlyEarned == [.caseClosed, .unaided, .economical, .airtight])
        #expect(first.newBest == 10 && first.previousBest == nil)
        #expect(ledger.pendingScores["halley-lens"] == 10)

        let second = ledger.record(run(questions: 14, evidenceAfter: 30), at: 2)
        #expect(second.newlyEarned == [.swiftEye])
        #expect(second.newBest == nil)
        #expect(ledger.bestQuestions["halley-lens"] == 10)

        let third = ledger.record(run(questions: 6), at: 3)
        #expect(third.newlyEarned.isEmpty)
        #expect(third.newBest == 6 && third.previousBest == 10)
        #expect(ledger.casesSolved == 3)
        #expect(ledger.earnedDate(.caseClosed) == Date(timeIntervalSince1970: 1))
    }

    @Test func acknowledgingClearsPending() {
        var ledger = TrophyLedger()
        _ = ledger.record(run(), at: 1)
        ledger.acknowledge(achievements: [.caseClosed])
        #expect(!ledger.pendingAchievements.contains(.caseClosed))
        #expect(ledger.pendingAchievements.contains(.swiftEye))
        ledger.acknowledgeScore(caseID: "halley-lens", score: 99)
        #expect(ledger.pendingScores["halley-lens"] == 8)
        ledger.acknowledgeScore(caseID: "halley-lens", score: 8)
        #expect(ledger.pendingScores.isEmpty)
    }

    @Test func persistsThroughDefaults() throws {
        let suite = "alibi.tests.ledger.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var ledger = TrophyLedger()
        _ = ledger.record(run(), at: 5)
        ledger.save(to: defaults)
        #expect(TrophyLedger.load(from: defaults) == ledger)
        defaults.set(Data("junk".utf8), forKey: TrophyLedger.defaultsKey)
        #expect(TrophyLedger.load(from: defaults) == TrophyLedger())
    }
}

@Suite("Game Center feature")
struct GameCenterFeatureTests {
    @Test func flagDefaultsOn() {
        #expect(GameCenterFeature.isEnabled(["app"]))
        #expect(GameCenterFeature.isEnabled(["app", "-AlibiFeaturegamecenter", "YES"]))
        #expect(!GameCenterFeature.isEnabled(["app", "-AlibiFeaturegamecenter", "NO"]))
        #expect(!GameCenterFeature.isEnabled(["app", "-AlibiFeaturegamecenter", "0"]))
    }

    @Test func identifiers() {
        #expect(Achievement.swiftEye.gameCenterID == "com.dylanvo20k.alibi.achievement.swiftEye")
        #expect(GameCenterFeature.leaderboardID(caseID: "halley-lens") == "com.dylanvo20k.alibi.fewest.halley_lens")
        #expect(Set(Achievement.shelfOrder) == Set(Achievement.allCases))
    }

    @Test func seedingIsDebugOnly() {
        #expect(GameCenterFeature.seededTrophies(["app", "-AlibiTrophies", "all"]).count == Achievement.allCases.count)
        #expect(GameCenterFeature.seededTrophies(["app", "-AlibiTrophies", "swiftEye,bogus"]) == [.swiftEye])
        #expect(GameCenterFeature.seededTrophies(["app"]).isEmpty)
    }
}

@Suite("Trophy shelf")
struct TrophyShelfTests {
    @Test func installsOneNodePerTrophyInsideTheBudget() throws {
        let file = try EngineFixtures.shippedHalley()
        let plain = SceneBuilder.halleyLens(caseFile: file)
        let decorated = TrophyShelf.installed(in: plain, slots: TrophyCabinet.slots)
        var names: [String] = []
        MeshMath.walk(decorated.root) { node, _ in names.append(node.name) }
        for slot in TrophyCabinet.slots { #expect(names.filter { $0 == TrophyShelf.nodeName(slot.key) }.count == 1) }
        #expect(names.contains("trophyShelf"))
        #expect(decorated.layout == plain.layout)
        let s = decorated.stats
        #expect(s.nodes <= 350 && s.drawnMeshes <= 150 && s.triangles <= 60_000 && s.materials <= 16)
    }

    @Test func everyStyleDrawsBrass() {
        for style in TrophyShelf.Style.allCases {
            let parts = TrophyShelf.trophy(style)
            #expect(parts.materials.contains(Palette.brass), "\(style)")
            guard let b = parts.bounds else { Issue.record("\(style) is empty"); continue }
            #expect(b.size.y <= TrophyShelf.trophyHeight + 0.01, "\(style) height \(b.size.y)")
            // Neighbours stand `spacing` apart; each trophy keeps clear of the next one's handles.
            let limit = TrophyShelf.spacing * 0.6
            #expect(b.size.x <= limit && b.size.z <= limit, "\(style) footprint \(b.size)")
            #expect(abs(b.center.y - b.size.y / 2) < 0.01, "\(style) stands on its base")
        }
    }

    @Test func shelfStaysOnThePlinth() {
        let box = TrophyShelf.bounds(slotCount: TrophyCabinet.slots.count)
        #expect(box.center.x + box.size.x / 2 <= 6.5)
        #expect(box.center.x - box.size.x / 2 >= 2.4)       // clear of the title's brass rules
        #expect(TrophyShelf.trophyBaseY + TrophyShelf.trophyHeight < 0)
    }
}

@MainActor
@Suite("Trophy cabinet")
struct TrophyCabinetTests {
    @Test func autoplayedSolveEarnsTrophies() async throws {
        let suite = "alibi.tests.cabinet.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var clock = 1_000.0
        let cabinet = TrophyCabinet(defaults: defaults, now: { clock }, seeded: [])
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)

        try await ShellAutoplay.run(store, through: .briefing)
        cabinet.caseOpened(try #require(store.caseFile?.id))
        try await ShellAutoplay.run(store, through: .overview)
        cabinet.investigationStarted()
        clock += 30
        try await ShellAutoplay.run(store, through: .searchAll)
        cabinet.evidenceChanged(found: store.evidenceProgress.found, total: store.evidenceProgress.total)
        try await ShellAutoplay.run(store, through: .verdict)
        cabinet.verdictReached(caseFile: try #require(store.caseFile), state: try #require(store.state))

        let run = try #require(cabinet.lastRun)
        #expect(run.outcome == .solved)
        #expect(run.allEvidenceAfter == 30)
        let earned = cabinet.ledger.earnedSet
        #expect(earned.isSuperset(of: [.caseClosed, .unaided, .economical, .swiftEye]))
        #expect(cabinet.celebration?.newBest == run.questionsAsked)
        #expect(TrophyLedger.load(from: defaults).earnedSet == earned)
    }
}
