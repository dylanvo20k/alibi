// AlibiTests/LiveActivity/CaseActivityTests.swift
// The Live Activity's pure parts: the state it shows, when it starts and ends, and its deep link.
import Foundation
import Testing
@testable import Alibi

@MainActor
struct CaseActivityStateTests {
    private func makeStore() -> GameStore {
        GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                  repository: CaseRepository(), revealBeatDuration: .zero)
    }

    @Test func freshCaseShowsNothingDoneAndTheFullBudget() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let state = CaseActivityState.make(caseFile: caseFile, state: GameState(caseFile: caseFile))
        #expect(state.status == .investigating)
        #expect(state.suspectsQuestioned == 0)
        #expect(state.suspectCount == caseFile.suspects.count)
        #expect(state.evidenceFound == 0)
        #expect(state.evidenceTotal == caseFile.evidence.count)
        #expect(state.questionsTotal == caseFile.questionsPerSuspect * caseFile.suspects.count)
        #expect(state.questionsLeft == state.questionsTotal)
        #expect(state.questionsSpentFraction == 0)
        #expect(state.lastLine == nil && state.lastSpeaker == nil)
    }

    @Test func countsRepliesEvidenceAndTheLastSpeaker() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        var game = GameState(caseFile: caseFile)
        let first = caseFile.suspects[0].id
        _ = game.collect(caseFile.evidence[0].id)
        _ = game.collect(caseFile.evidence[0].id)
        _ = game.recordPlayerMove(.question("Where were you?"), to: first)
        game.recordReply(SuspectReply(text: "In the back office, counting the till. All evening, I swear it.",
                                      claims: [], brokeMemories: [MemoryID(rawValue: "m1")], origin: .scripted,
                                      countsAgainstLimit: true, isPinnable: false), from: first)
        let state = CaseActivityState.make(caseFile: caseFile, state: game, accusing: true, lastSpeaker: first)
        #expect(state.status == .accusing)
        #expect(state.suspectsQuestioned == 1)
        #expect(state.evidenceFound == 1)
        #expect(state.liesBroken == 1)
        #expect(state.questionsLeft == state.questionsTotal - 1)
        #expect(state.lastSpeaker == caseFile.suspects[0].name)
        #expect(state.lastSpeakerID == first.rawValue)
        #expect(state.lastLine?.hasPrefix("In the back office") == true)
    }

    @Test func aPlayedCaseEndsSolved() async throws {
        let store = makeStore()
        try await ShellAutoplay.run(store, through: .verdict)
        let caseFile = try #require(store.caseFile), game = try #require(store.state)
        let state = CaseActivityState.make(caseFile: caseFile, state: game)
        #expect(state.status == .solved)
        #expect(state.status.isClosed)
        #expect(state.evidenceFound == state.evidenceTotal)
        #expect(state.suspectsQuestioned == caseFile.suspects.count)
        #expect(state.questionsLeft < state.questionsTotal)
    }

    @Test func clipCutsAtAWordAndFlattensLines() {
        #expect(CaseActivityState.clip("short") == "short")
        #expect(CaseActivityState.clip("one\ntwo") == "one two")
        let clipped = CaseActivityState.clip("alpha beta gamma delta", limit: 13)
        #expect(clipped == "alpha beta\u{2026}")
        #expect(CaseActivityState.clip(String(repeating: "x", count: 20), limit: 5) == "xxxxx\u{2026}")
    }

    @Test func newSpeakerPrefersTheHintThenCaseOrder() {
        let a = SuspectID(rawValue: "a"), b = SuspectID(rawValue: "b")
        #expect(CaseActivityState.newSpeaker(before: [:], after: [a: 0, b: 0], order: [a, b]) == nil)
        #expect(CaseActivityState.newSpeaker(before: [a: 1], after: [a: 1, b: 1], order: [a, b]) == b)
        #expect(CaseActivityState.newSpeaker(before: [:], after: [a: 1, b: 1], order: [a, b], hint: b) == b)
        #expect(CaseActivityState.newSpeaker(before: [:], after: [a: 1, b: 1], order: [a, b]) == a)
    }

    @Test func stateStaysUnderTheSystemPayloadCap() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        var state = CaseActivityState.make(caseFile: caseFile, state: GameState(caseFile: caseFile))
        state.lastSpeaker = String(repeating: "N", count: 60)
        state.lastLine = CaseActivityState.clip(String(repeating: "word ", count: 400))
        #expect(try JSONEncoder().encode(state).count < 4096)
    }
}

struct CaseActivityPlannerTests {
    typealias P = CaseActivityPlanner

    private func state(_ status: CaseActivityStatus = .investigating, left: Int = 30) -> CaseActivityState {
        CaseActivityState(status: status, suspectsQuestioned: 0, suspectCount: 3, evidenceFound: 0, evidenceTotal: 5,
                          questionsLeft: left, questionsTotal: 30, contradictions: 0, liesBroken: 0)
    }

    @Test func startsOnlyWhenAllowedAndOpen() {
        #expect(P.actions(running: nil, desired: nil).isEmpty)
        #expect(P.actions(running: nil, desired: .init(caseID: "c", caseTitle: "T", state: state(), mayStart: false)).isEmpty)
        #expect(P.actions(running: nil, desired: .init(caseID: "c", caseTitle: "T", state: state(), mayStart: true))
                == [.start(caseID: "c", caseTitle: "T", state: state())])
        #expect(P.actions(running: nil, desired: .init(caseID: "c", caseTitle: "T", state: state(.solved), mayStart: true))
                .isEmpty)
    }

    @Test func updatesOnlyOnChange() {
        let running = P.Running(caseID: "c", state: state())
        #expect(P.actions(running: running, desired: .init(caseID: "c", caseTitle: "T", state: state(), mayStart: false))
                .isEmpty)
        #expect(P.actions(running: running, desired: .init(caseID: "c", caseTitle: "T", state: state(left: 29), mayStart: false))
                == [.update(state(left: 29))])
    }

    @Test func endsWithTheVerdictOrAtOnceWhenLeaving() {
        let running = P.Running(caseID: "c", state: state())
        #expect(P.actions(running: running, desired: .init(caseID: "c", caseTitle: "T", state: state(.wrongSuspect), mayStart: false))
                == [.end(final: state(.wrongSuspect), immediately: false)])
        #expect(P.actions(running: running, desired: nil) == [.end(final: nil, immediately: true)])
    }

    @Test func aDifferentCaseReplacesTheActivity() {
        let running = P.Running(caseID: "old", state: state())
        #expect(P.actions(running: running, desired: .init(caseID: "new", caseTitle: "N", state: state(), mayStart: true))
                == [.end(final: nil, immediately: true), .start(caseID: "new", caseTitle: "N", state: state())])
    }
}

struct CaseActivityLinkTests {
    @Test func roundTrips() {
        for link in [CaseActivityLink(caseID: "halley-lens"),
                     CaseActivityLink(caseID: "halley-lens", suspectID: "vance"),
                     CaseActivityLink(caseID: "a case/with slash", suspectID: "o'neil")] {
            #expect(CaseActivityLink(url: link.url) == link)
        }
        #expect(CaseActivityLink(caseID: "halley-lens", suspectID: "vance").url.absoluteString
                == "alibi://case/halley-lens/suspect/vance")
    }

    @Test func rejectsOtherURLs() {
        for text in ["https://case/halley-lens", "alibi://suspect/vance", "alibi://case", "alibi://case/x/y",
                     "alibi://case/x/suspect/"] {
            #expect(CaseActivityLink(url: URL(string: text)!) == nil, "\(text)")
        }
    }

    @Test func routes() {
        let link = CaseActivityLink(caseID: "halley-lens", suspectID: "vance")
        #expect(CaseActivityRoute.resolve(link, openCaseID: "halley-lens", isClosed: false, knownCaseIDs: [])
                == .resume(suspect: SuspectID(rawValue: "vance")))
        #expect(CaseActivityRoute.resolve(link, openCaseID: "halley-lens", isClosed: true, knownCaseIDs: []) == .ignore)
        #expect(CaseActivityRoute.resolve(link, openCaseID: nil, isClosed: false, knownCaseIDs: ["halley-lens"])
                == .open(caseID: "halley-lens"))
        #expect(CaseActivityRoute.resolve(link, openCaseID: nil, isClosed: false, knownCaseIDs: []) == .ignore)
    }

    @Test func featureFlagDefaultsOn() throws {
        let defaults = try #require(UserDefaults(suiteName: "CaseActivityLinkTests"))
        defaults.removePersistentDomain(forName: "CaseActivityLinkTests")
        #expect(LiveActivityFeature.isEnabled(defaults))
        defaults.set(false, forKey: LiveActivityFeature.defaultsKey)
        #expect(!LiveActivityFeature.isEnabled(defaults))
    }
}

@MainActor
struct CaseActivityDeepLinkTests {
    @Test func linkOpensTheCaseAndTheSuspect() async throws {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        #expect(store.openCaseActivityLink(CaseActivityLink(caseID: "halley-lens").url))
        #expect(store.phase == .briefing)
        #expect(store.openCaseActivityLink(CaseActivityLink(caseID: "halley-lens", suspectID: "vance").url))
        #expect(store.phase == .investigation)
        #expect(store.selectedSuspect == SuspectID(rawValue: "vance"))
        #expect(!store.openCaseActivityLink(URL(string: "https://example.com")!))
    }
}
