// AlibiTests/UI/TutorialCoachTests.swift
// The tutorial built into case 1 (PLAN-GAME 1.6): steps in order, the tell once, texts from the case.
import Foundation
import Testing
@testable import Alibi

@Suite struct TutorialCoachTests {
    private func step(_ facts: TutorialFacts, _ caseFile: CaseFile, enabled: Bool = true) -> TutorialStep? {
        TutorialCoach.step(facts: facts, caseFile: caseFile, enabled: enabled)
    }

    @Test func stepsFollowThePlanTable() throws {
        let halley = try UIFixtures.halley()
        var facts = TutorialFacts()
        #expect(step(facts, halley) == .lookAround)
        facts.examined = true
        #expect(step(facts, halley) == .take)
        facts.taken = 1
        #expect(step(facts, halley) == .findRest)
        facts.taken = 2
        #expect(step(facts, halley) == .findRest)
        facts.taken = 3
        #expect(step(facts, halley) == .meetSuspect, "findRest ends at three, not at every item")
        facts.selectedSuspect = true
        #expect(step(facts, halley) == .ask)
        facts.replies = 1
        #expect(step(facts, halley) == .present)
        facts.brokeStory = true
        #expect(step(facts, halley) == .pin)
        facts.pins = 1
        #expect(step(facts, halley) == .accuse)
        facts.accusationOpened = true
        #expect(step(facts, halley) == nil)
    }

    @Test func takingWithoutExaminingSkipsAhead() throws {
        var facts = TutorialFacts()
        facts.taken = 1
        #expect(try step(facts, UIFixtures.halley()) == .findRest)
    }

    @Test func theTellShowsOnceUntilTheNextReply() throws {
        let halley = try UIFixtures.halley()
        var facts = TutorialFacts(examined: true, taken: 3, selectedSuspect: true, replies: 2, sawNervous: true)
        #expect(step(facts, halley) == .tell)
        facts.tellShownAt = 2
        #expect(step(facts, halley) == .tell)
        facts.replies = 3
        #expect(step(facts, halley) == .present)
        // Never before the first reply, and never once a story broke.
        #expect(step(TutorialFacts(examined: true, taken: 3, sawNervous: true), halley) == .meetSuspect)
        #expect(step(TutorialFacts(examined: true, taken: 3, selectedSuspect: true, replies: 1, sawNervous: true,
                                   brokeStory: true), halley) == .pin)
    }

    @Test func nothingShowsWhenOffOrNotATutorial() throws {
        let halley = try UIFixtures.halley()
        #expect(step(TutorialFacts(), halley, enabled: false) == nil)
        #expect(try step(TutorialFacts(), CaseRepository().loadCase(id: "kestrel-violin")) == nil)
        #expect(TutorialCoach.step(facts: TutorialFacts(), caseFile: nil, enabled: true) == nil)
    }

    @Test func linesComeFromTheCase() throws {
        let halley = try UIFixtures.halley()
        let facts = TutorialFacts(examined: true, taken: 1)
        #expect(TutorialCoach.line(for: .lookAround, caseFile: halley, facts: facts) == "Tap the display case to look closer.")
        #expect(TutorialCoach.line(for: .findRest, caseFile: halley, facts: facts) == "Four more things are waiting to be found.")
        #expect(TutorialCoach.line(for: .findRest, caseFile: halley, facts: TutorialFacts(taken: 4))
                == "One more thing is waiting to be found.")
        for step in TutorialStep.allCases {
            let line = TutorialCoach.line(for: step, caseFile: halley, facts: facts)
            #expect(!line.isEmpty)
            #expect(line.count <= 80, "Coach lines stay one line: \(line)")
        }
    }

    @Test func suggestionsAreTwoQuestionsFromTheTopics() throws {
        let halley = try UIFixtures.halley()
        let suggestions = TutorialCoach.suggestions(for: .ask, caseFile: halley)
        #expect(suggestions.map(\.text) == ["Where were you this evening?", "What can you tell me about the 8:30 toast?"])
        #expect(TutorialCoach.suggestions(for: .take, caseFile: halley).isEmpty)
    }

    @Test func targetsPointAtTheNextThingToDo() throws {
        let halley = try UIFixtures.halley()
        let first = try #require(halley.evidence.first?.id)
        let none: (EvidenceID) -> Bool = { _ in false }
        #expect(TutorialCoach.target(for: .lookAround, caseFile: halley, facts: TutorialFacts(), hasTaken: none) == .evidence(first))
        let second = halley.evidence[1].id
        #expect(TutorialCoach.target(for: .findRest, caseFile: halley, facts: TutorialFacts(),
                                     hasTaken: { $0 == first }) == .evidence(second))
        #expect(TutorialCoach.target(for: .meetSuspect, caseFile: halley, facts: TutorialFacts(), hasTaken: none)
                == .suspect(halley.suspects[0].id))
        #expect(TutorialCoach.target(for: .accuse, caseFile: halley, facts: TutorialFacts(), hasTaken: none) == nil)
    }

    @Test func articles() {
        #expect(TutorialCoach.article("Display case") == "the display case")
        #expect(TutorialCoach.article("The 8:30 toast") == "the 8:30 toast")
        #expect(TutorialCoach.article("A torn ticket") == "a torn ticket")
        #expect(TutorialCoach.article("Conductor's punch card") == "Conductor's punch card")
    }

    @Test func factsOnlyGrow() {
        var facts = TutorialFacts(taken: 3, replies: 2)
        facts.merge(TutorialFacts(examined: true, taken: 1, tellShownAt: 2))
        #expect(facts.taken == 3)
        #expect(facts.replies == 2)
        #expect(facts.examined)
        #expect(facts.tellShownAt == 2)
    }
}
