// AlibiTests/UI/CaseCardsTests.swift
// The case select's cards: order, lock lines, resume, stars, seals and counts (PLAN-GAME 1.1, 1.3).
import Foundation
import Testing
@testable import Alibi

@Suite struct CaseCardsTests {
    @Test func cardsFollowCampaignOrderWhateverTheInputOrder() throws {
        let cases = try UIFixtures.campaign()
        let cards = CaseCards.make(cases: cases.reversed(), progress: ProgressState(), hasSave: { _ in false })
        #expect(cards.map(\.id) == UIFixtures.campaignIDs)
        #expect(cards.map(\.number) == [1, 2, 3, 4, 5, 6])
    }

    @Test func onlyTheFirstCaseIsOpenAtTheStart() throws {
        let cards = CaseCards.make(cases: try UIFixtures.campaign(), progress: ProgressState(), hasSave: { _ in false })
        #expect(cards[0].status == .open)
        #expect(cards[0].actionTitle == "Open Case")
        #expect(cards[1].status == .locked("Close The Halley Lens to unlock"))
        #expect(cards[1].actionTitle == nil)
        #expect(cards[1].lockLine == "Close The Halley Lens to unlock")
        #expect(cards[4].status == .locked("Close The Ghost Orchid to unlock"))
        #expect(cards[5].status == .locked("Close The Wren Chart to unlock"))
        #expect(cards.dropFirst().allSatisfy { $0.isLocked })
    }

    @Test func oneStarUnlocksTheNextCaseAndClosesThisOne() throws {
        var progress = ProgressState()
        progress.record(UIFixtures.result("halley-lens", stars: 1, outcome: .rightCulpritWeakCase))
        let cards = CaseCards.make(cases: try UIFixtures.campaign(), progress: progress, hasSave: { _ in false })
        #expect(cards[0].status == .closed(stars: 1))
        #expect(cards[0].bestStars == 1)
        #expect(cards[0].actionTitle == "Play Again")
        #expect(cards[1].status == .open)
        #expect(cards[2].isLocked)
    }

    @Test func aWrongCulpritKeepsTheNextCaseLocked() throws {
        var progress = ProgressState()
        progress.record(UIFixtures.result("halley-lens", stars: 0, outcome: .wrongCulprit))
        let cards = CaseCards.make(cases: try UIFixtures.campaign(), progress: progress, hasSave: { _ in false })
        #expect(cards[0].status == .open)
        #expect(cards[0].bestStars == 0)
        #expect(cards[1].isLocked)
    }

    @Test func aSavedGameResumes() throws {
        var progress = ProgressState()
        progress.record(UIFixtures.result("halley-lens", stars: 3))
        let cards = CaseCards.make(cases: try UIFixtures.campaign(), progress: progress,
                                   hasSave: { $0 == "kestrel-violin" || $0 == "prompt-book" })
        #expect(cards[1].status == .resume)
        #expect(cards[1].actionTitle == "Resume")
        // A save never opens a locked case.
        #expect(cards[2].isLocked)
        #expect(CaseCards.suggested(in: cards)?.id == "kestrel-violin")
    }

    @Test func suggestedCardIsTheFirstOpenOneWithoutASave() throws {
        var progress = ProgressState()
        progress.record(UIFixtures.result("halley-lens", stars: 2))
        let cards = CaseCards.make(cases: try UIFixtures.campaign(), progress: progress, hasSave: { _ in false })
        #expect(CaseCards.suggested(in: cards)?.id == "kestrel-violin")
        #expect(CaseCards.suggested(in: []) == nil)
    }

    @Test func sealsAreNamedInAFixedOrder() throws {
        var progress = ProgressState()
        progress.record(UIFixtures.result("halley-lens", stars: 3, modifiers: [.alone, .noTell]))
        let card = try #require(try CaseCards.make(cases: UIFixtures.campaign(), progress: progress,
                                               hasSave: { _ in false }).first)
        #expect(card.seals == ["No Tell", "Alone"])
        #expect(CaseCards.sealNames([.noTell, .shortLeash, .oneShot, .alone]) == ["No Tell", "Short Leash", "One Shot", "Alone"])
        #expect(card.accessibilityDescription.contains("Seals: No Tell, Alone"))
    }

    @Test func countsComeFromTheCase() throws {
        let kestrel = try CaseRepository().loadCase(id: "kestrel-violin")
        let card = try #require(CaseCards.make(cases: [kestrel], progress: ProgressState(), hasSave: { _ in false }).first)
        #expect(card.suspects == kestrel.suspects.count)
        #expect(card.clues == kestrel.evidence.count)
        #expect(card.questionsPerSuspect == kestrel.questionsPerSuspect)
        #expect(card.location == kestrel.meta.location)
        #expect(card.facts == "\(kestrel.suspects.count) suspects · \(kestrel.evidence.count) clues · \(kestrel.questionsPerSuspect) questions each")
        #expect((1...5).contains(card.difficulty))
    }

    @Test func accessibilityDescriptionReadsAsOneSentence() throws {
        let cards = CaseCards.make(cases: try UIFixtures.campaign(), progress: ProgressState(), hasSave: { _ in false })
        #expect(cards[0].accessibilityDescription
                == "Case 1, The Halley Lens. Pinecrest Observatory. Difficulty 1 of 5. 3 suspects, 5 clues. Open.")
        #expect(cards[1].accessibilityDescription.hasSuffix("Locked. Close The Halley Lens to unlock."))
    }

    @Test func preparingCardsCannotBeOpened() throws {
        let card = CaseCards.preparing(try CaseRepository().loadCase(id: "wren-chart"))
        #expect(card.status == .preparing)
        #expect(!card.isPlayable)
        #expect(card.lockLine == "Diorama in preparation")
        #expect(card.number == 5)
    }
}
