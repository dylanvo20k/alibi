// AlibiTests/UI/TutorialDirectorTests.swift
// The coach step's highlight in the scene, and the meta model that feeds it (PLAN-GAME 1.6).
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite struct TutorialDirectorTests {
    private func input(_ phase: SceneInput.Phase, highlight: SceneTarget?) throws -> SceneInput {
        var input = SceneInput(phase: phase, caseFile: try UIFixtures.halley(), state: nil, selectedSuspect: nil,
                               answeringSuspect: nil, isStreaming: false, talkPulse: 0, pendingMove: nil,
                               isJudging: false, examining: nil, focusedRoom: nil, accusationOpen: false,
                               accusationCulprit: nil, revealBeat: nil)
        input.features.tutorial.highlight = highlight
        return input
    }

    private var layout: SceneLayout? {
        get throws { DioramaCatalog.blueprint(for: try UIFixtures.halley())?.layout }
    }

    @Test func highlightsOnlyInTheInvestigation() throws {
        let target = SceneTarget.evidence(EvidenceID(rawValue: "display-case"))
        for phase in [SceneInput.Phase.title, .cabinet, .briefing, .verdict] {
            let snapshot = SceneDirector.snapshot(from: try input(phase, highlight: target), layout: try layout)
            #expect(snapshot.highlight == nil)
        }
        let snapshot = SceneDirector.snapshot(from: try input(.investigation, highlight: target), layout: try layout)
        #expect(snapshot.highlight == target)
    }

    @Test func dropsTargetsTheDioramaDoesNotHave() throws {
        var snapshot = SceneSnapshot()
        let missing = SceneTarget.evidence(EvidenceID(rawValue: "no-such-thing"))
        TutorialDirector.direct(try input(.investigation, highlight: missing), layout: try layout, into: &snapshot)
        #expect(snapshot.highlight == nil)
        TutorialDirector.direct(try input(.investigation, highlight: missing), layout: nil, into: &snapshot)
        #expect(snapshot.highlight == missing, "Without a layout the target is trusted")
    }

    @Test func noHighlightOverTheLineupOrOnWhatIsAlreadyOpen() throws {
        let target = SceneTarget.evidence(EvidenceID(rawValue: "display-case"))
        var lineup = try input(.investigation, highlight: target)
        lineup.accusationOpen = true
        #expect(try SceneDirector.snapshot(from: lineup, layout: layout).highlight == nil)
        var examining = try input(.investigation, highlight: target)
        examining.examining = EvidenceID(rawValue: "display-case")
        #expect(try SceneDirector.snapshot(from: examining, layout: layout).highlight == nil)
    }

    @Test func metaModelLatchesAndHighlights() async throws {
        let store = UIFixtures.store()
        store.sceneLayout = try layout
        let meta = store.features.meta
        try store.startCase(id: "halley-lens")
        meta.observe(store)
        #expect(meta.step(caseFile: store.caseFile) == .lookAround)
        #expect(!meta.investigationBegun)

        store.beginInvestigation()
        meta.observe(store)
        #expect(meta.investigationBegun)
        #expect(store.sceneSnapshot.highlight == .evidence(EvidenceID(rawValue: "display-case")))

        store.examine(EvidenceID(rawValue: "display-case"))
        meta.observe(store)
        #expect(meta.step(caseFile: store.caseFile) == .take)
        store.take(EvidenceID(rawValue: "display-case"))
        store.dismissExamine()
        meta.observe(store)
        #expect(meta.step(caseFile: store.caseFile) == .findRest)
        #expect(meta.facts.examined, "Examining is latched after the close-up closes")

        meta.skipTips()
        #expect(meta.step(caseFile: store.caseFile) == nil)
        #expect(store.sceneSnapshot.highlight == nil)
    }

    @Test func hintsOffHidesTheTutorialAndTheTell() throws {
        let store = UIFixtures.store()
        let meta = store.features.meta
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        store.settings.hints = false
        meta.configure(hints: false, tutorialCompleted: false)
        #expect(meta.step(caseFile: store.caseFile) == nil)
        #expect(store.sceneInput.tellsEnabled == false)
        store.settings.hints = true
        meta.configure(hints: true, tutorialCompleted: true)
        #expect(meta.step(caseFile: store.caseFile) == nil)
        #expect(store.sceneInput.tellsEnabled == true)
    }

    @Test func openingTheAccusationFinishesTheTutorial() throws {
        let store = UIFixtures.store()
        let meta = store.features.meta
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        #expect(meta.observe(store) == false)
        store.accusationOpen = true
        #expect(meta.observe(store) == true)
        #expect(meta.step(caseFile: store.caseFile) == nil)
    }

    @Test func aNewCaseStartsFresh() throws {
        let store = UIFixtures.store()
        let meta = store.features.meta
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        meta.skipTips()
        meta.observe(store)
        store.restart()
        meta.observe(store)
        try store.startCase(id: "halley-lens")
        meta.observe(store)
        #expect(!meta.skipped)
        #expect(!meta.investigationBegun)
    }

    @Test func saveBlobRoundTrips() throws {
        let store = UIFixtures.store()
        let meta = store.features.meta
        try store.startCase(id: "halley-lens")
        store.beginInvestigation()
        store.take(EvidenceID(rawValue: "display-case"))
        meta.observe(store)
        meta.skipTips()
        let data = try #require(meta.encode())
        let other = MetaModel()
        other.restore(from: data)
        #expect(other.facts == meta.facts)
        #expect(other.skipped)
        #expect(other.investigationBegun)
        #expect(other.caseID == "halley-lens")
        other.restore(from: Data("junk".utf8))
        #expect(other.caseID == nil)
        #expect(other.facts == TutorialFacts())
    }
}

@Suite struct RevealCaptionTests {
    @Test func hidingRoomComesFromTheLayout() throws {
        let layout = try #require(try DioramaCatalog.blueprint(for: UIFixtures.halley())?.layout)
        let room = try #require(RevealPanel.hidingRoom(in: layout))
        #expect(layout.rooms[room] != nil)
        var named = layout
        named.hidingRoom = layout.orderedRooms.last
        #expect(RevealPanel.hidingRoom(in: named) == layout.orderedRooms.last)
        #expect(RevealPanel.hidingRoom(in: nil) == nil)
    }
}
