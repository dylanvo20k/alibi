// AlibiTests/UI/FrontOfHouseFitTests.swift
// The visual rules of decision D21 that can be checked without a screen: the case select leaves the diorama
// its share of the display, the card's facts and the paper's dateline break only at their separators, the
// collapsed panel's guidance has a wording for every width, and About says who plays the suspects.
import Foundation
import SwiftUI
import Testing
@testable import Alibi

/// A display the case select floats on: the height inside the safe area and the insets around it, as the
/// simulators report them.
struct FitDisplay: CustomStringConvertible, Sendable {
    var name: String
    var safeHeight: CGFloat
    var top: CGFloat
    var bottom: CGFloat
    /// Width of the floating card: the display less the side margins and what the display's own furniture
    /// takes (the outer display's camera housing).
    var cardWidth: CGFloat
    var screen: CGFloat { safeHeight + top + bottom }
    var description: String { name }

    static let duoOuter = FitDisplay(name: "Duo outer", safeHeight: 644, top: 0, bottom: 34, cardWidth: 358)
    static let phone17e = FitDisplay(name: "17e", safeHeight: 763, top: 47, bottom: 34, cardWidth: 366)
    static let proMax = FitDisplay(name: "16 Pro Max", safeHeight: 860, top: 62, bottom: 34, cardWidth: 416)
}

@MainActor @Suite struct FrontOfHouseFitTests {
    typealias Display = FitDisplay

    private func height(of view: some View, width: CGFloat, size: DynamicTypeSize = .large) throws -> CGFloat {
        let renderer = ImageRenderer(content: view
            .frame(width: width)
            .environment(\.dynamicTypeSize, size)
            .environment(\.colorScheme, .dark))
        renderer.scale = 1
        return try #require(renderer.uiImage, "rendered nothing").size.height
    }

    // MARK: The diorama's share

    @Test(arguments: [FitDisplay.duoOuter, .phone17e, .proMax])
    func theCardBudgetLeavesTheDioramaItsShare(_ display: Display) {
        let budget = CaseSelectFit.cardBudget(safeHeight: display.safeHeight, topInset: display.top,
                                              bottomInset: display.bottom, bottomMargin: 8)
        // A card exactly as tall as the budget leaves 28% of the screen clear under the top safe area.
        let share = CaseSelectFit.clearShare(cardHeight: budget, safeHeight: display.safeHeight, topInset: display.top,
                                             bottomInset: display.bottom, bottomMargin: 8)
        #expect(share >= CaseSelectFit.clearFraction, "\(display): \(share)")
        #expect(share < CaseSelectFit.clearFraction + 0.005, "\(display): the budget gives away more than it must")
        // One point more and the rule is broken.
        #expect(CaseSelectFit.clearShare(cardHeight: budget + 2, safeHeight: display.safeHeight, topInset: display.top,
                                         bottomInset: display.bottom, bottomMargin: 8) < CaseSelectFit.clearFraction)
        // The stage frames the diorama in what the card leaves: the card never counts for more than the rest.
        #expect((budget + display.bottom + 8) / display.screen <= 1 - CaseSelectFit.clearFraction)
    }

    @Test func aDisplayWithNoRoomGetsNoNegativeBudget() {
        #expect(CaseSelectFit.cardBudget(safeHeight: 100, topInset: 50, bottomInset: 50, bottomMargin: 8) >= 0)
        #expect(CaseSelectFit.clearShare(cardHeight: 500, safeHeight: 100, topInset: 0, bottomInset: 0, bottomMargin: 8) == 0)
        #expect(CaseSelectFit.clearShare(cardHeight: 0, safeHeight: 0, topInset: 0, bottomInset: 0, bottomMargin: 8) == 0)
    }

    /// The tight case select (every case closed, its tallest state) fits its budget on the two short displays
    /// with the one-row drawer under it. The pager cannot be laid out off screen, so the test adds up what
    /// surrounds the tallest card: the header (a 44 pt control), the page dots (6), the action (a large
    /// control, 50) and the drawer's row (52), four 10 pt gaps and 16 pt of padding top and bottom. On the
    /// outer display's and the 17e's simulators the whole card measures 420 pt, which is this sum.
    @Test(arguments: [FitDisplay.duoOuter, .phone17e])
    func theTightCaseSelectFitsWithTheDrawerRow(_ display: Display) throws {
        let cases = try UIFixtures.campaign()
        var progress = ProgressState()
        for file in cases { progress.record(UIFixtures.result(file.id, stars: 3)) }
        let cards = CaseCards.make(cases: cases, progress: progress, hasSave: { _ in false })
        let budget = CaseSelectFit.cardBudget(safeHeight: display.safeHeight, topInset: display.top,
                                              bottomInset: display.bottom, bottomMargin: 8)
        let padding: CGFloat = 16, gap: CGFloat = 10
        let around: CGFloat = 44 + 6 + 50 + 52 + gap * 4 + padding * 2
        let tallest = try cards.map { card in
            try height(of: CaseCardView(card: card, compact: true, tight: true), width: display.cardWidth - padding * 2)
        }.max() ?? 0
        #expect(tallest > 120, "\(display): the cards rendered \(tallest) pt")
        #expect(tallest + around <= budget, "\(display): \(tallest + around) of \(budget)")
        let share = CaseSelectFit.clearShare(cardHeight: tallest + around, safeHeight: display.safeHeight,
                                             topInset: display.top, bottomInset: display.bottom, bottomMargin: 8)
        #expect(share >= CaseSelectFit.clearFraction, "\(display): \(share) of the screen stays clear")
    }

    // MARK: The largest text sizes (decision D27)

    static let accessibilitySizes: [DynamicTypeSize] = [.accessibility1, .accessibility2, .accessibility3,
                                                        .accessibility4, .accessibility5]

    @Test func theActionComesFirstOnlyAtAccessibilitySizes() {
        #expect(CaseSelectFit.clearFraction == 0.28)
        #expect(CaseSelectFit.accessibilityClearFraction == 0.15)
        for size in DynamicTypeSize.allCases {
            // Nothing changes at ordinary sizes: the same share for the diorama, the same scrolling form.
            #expect(CaseSelectFit.clearFraction(for: size) == (size.isAccessibilitySize ? 0.15 : 0.28), "\(size)")
            #expect(CaseSelectFit.pinsAction(size) == size.isAccessibilitySize, "\(size)")
        }
        #expect(!CaseSelectFit.pinsAction(.xxxLarge) && CaseSelectFit.pinsAction(.accessibility1))
    }

    @Test(arguments: [FitDisplay.duoOuter, .phone17e, .proMax])
    func atAccessibilitySizesTheBudgetLeavesFifteenPercent(_ display: Display) {
        let ordinary = CaseSelectFit.cardBudget(safeHeight: display.safeHeight, topInset: display.top,
                                                bottomInset: display.bottom, bottomMargin: 8)
        let large = CaseSelectFit.cardBudget(safeHeight: display.safeHeight, topInset: display.top,
                                             bottomInset: display.bottom, bottomMargin: 8,
                                             clearFraction: CaseSelectFit.clearFraction(for: .accessibility3))
        #expect(ordinary == CaseSelectFit.cardBudget(safeHeight: display.safeHeight, topInset: display.top,
                                                     bottomInset: display.bottom, bottomMargin: 8,
                                                     clearFraction: CaseSelectFit.clearFraction(for: .large)))
        // The card gains exactly the 13% of the screen the diorama gives up (to the rounding of each).
        #expect(abs((large - ordinary) - display.screen * 0.13) <= 1, "\(display): \(large - ordinary)")
        let share = CaseSelectFit.clearShare(cardHeight: large, safeHeight: display.safeHeight, topInset: display.top,
                                             bottomInset: display.bottom, bottomMargin: 8)
        #expect(share >= 0.15 && share < 0.155, "\(display): \(share)")
    }

    /// The header (Back and the title; the star tally scrolls with the card) and the action are what stays
    /// put around the scrolling card. On every display and at every accessibility size they fit the card's
    /// budget with the scrolling part's least height to spare, for every kind of action: Open Case, Play
    /// Again, Resume and the line that says what unlocks the case.
    @Test(arguments: [FitDisplay.duoOuter, .phone17e, .proMax])
    func thePinnedActionLeavesTheCardRoomToScroll(_ display: Display) throws {
        let cases = try UIFixtures.campaign()
        var progress = ProgressState()
        progress.record(UIFixtures.result(cases[0].id, stars: 3))
        let cards = CaseCards.make(cases: cases, progress: progress, hasSave: { $0 == cases[1].id })
        // Closed (Play Again), a save (Resume), locked (the lock line); a fresh campaign gives Open Case.
        let fresh = try #require(CaseCards.make(cases: cases, progress: ProgressState(), hasSave: { _ in false }).first)
        let actions = [fresh] + cards
        #expect(Set(actions.compactMap(\.actionTitle)) == ["Open Case", "Play Again", "Resume"])
        #expect(actions.contains { $0.lockLine != nil })

        let padding: CGFloat = 16, gap: CGFloat = 10
        let inner = display.cardWidth - padding * 2
        for size in Self.accessibilitySizes {
            let budget = CaseSelectFit.cardBudget(safeHeight: display.safeHeight, topInset: display.top,
                                                  bottomInset: display.bottom, bottomMargin: 8,
                                                  clearFraction: CaseSelectFit.clearFraction(for: size))
            let header = try height(of: CaseSelectHeader(stars: 0, maximum: 15, back: {}), width: inner, size: size)
            #expect(header >= 44, "\(display) \(size): the header rendered \(header) pt")
            // With the tally the header is taller at these sizes on the narrow displays: that is why it scrolls.
            #expect(try height(of: CaseSelectHeader(stars: 15, maximum: 15, back: {}), width: inner, size: size) >= header)
            for card in actions {
                let action = try height(of: CaseActionView(card: card, open: {}), width: inner, size: size)
                #expect(action >= 44, "\(display) \(size) \(card.id): the action is a full tap target")
                let pinned = padding * 2 + header + gap + gap + action
                #expect(pinned + CaseSelectFit.minimumScrollingHeight <= budget,
                        "\(display) \(size) \(card.id): \(pinned) pinned of \(budget)")
            }
        }
    }

    @Test func theMoreCueShowsExactlyWhileSomethingIsBelow() {
        // 600 pt of content in a 300 pt window.
        #expect(MoreCue.hiddenBelow(contentHeight: 600, visibleBottom: 300) == 300)
        #expect(MoreCue.isShown(hiddenBelow: 300))
        // Scrolled to the end, or content that fits: nothing below, no cue (a bounce past the end included).
        #expect(MoreCue.hiddenBelow(contentHeight: 600, visibleBottom: 600) == 0)
        #expect(MoreCue.hiddenBelow(contentHeight: 600, visibleBottom: 640) == 0)
        #expect(MoreCue.hiddenBelow(contentHeight: 200, visibleBottom: 300) == 0)
        #expect(!MoreCue.isShown(hiddenBelow: 0))
        #expect(!MoreCue.isShown(hiddenBelow: 0.5), "a rounding remainder is not a line of text")
        #expect(MoreCue.isShown(hiddenBelow: 2), "any part of a line cut off at rest shows the cue")
        // The button scrolls on by what was visible above the fade, and stops at the end.
        #expect(MoreCue.nextOffset(from: 0, visibleHeight: 300, hiddenBelow: 300) == 300 - MoreCue.fadeHeight)
        #expect(MoreCue.nextOffset(from: 256, visibleHeight: 300, hiddenBelow: 44) == 300)
        #expect(MoreCue.nextOffset(from: 0, visibleHeight: 60, hiddenBelow: 500) == MoreCue.fadeHeight,
                "a very short window still moves on")
    }

    // MARK: The title's wordmark

    /// The stage frames the title's diorama under what the wordmark covers. That is the wordmark and the
    /// space above it, once: the padding is inside the measured view and is not added again.
    @Test(arguments: [DynamicTypeSize.large, .accessibility3])
    func theWordmarkCoversItsOwnHeightOnce(_ size: DynamicTypeSize) throws {
        for display in [FitDisplay.duoOuter, .phone17e, .proMax] {
            let width = display.cardWidth + 24
            let bare = try height(of: Wordmark(), width: width - 48, size: size)
            let block = try height(of: FloatingFrontOfHouse.titleWordmark, width: width, size: size)
            #expect(bare > 60, "\(display): the wordmark rendered \(bare) pt")
            #expect(abs(block - (bare + FloatingFrontOfHouse.wordmarkTopPadding)) <= 1, "\(display): \(block) for \(bare)")
            let cover = FloatingFrontOfHouse.wordmarkCover(measured: CGSize(width: width, height: block))
            #expect(abs(cover - (bare + FloatingFrontOfHouse.wordmarkTopPadding)) <= 1,
                    "\(display): covers \(cover) pt, the wordmark is \(bare) pt under \(FloatingFrontOfHouse.wordmarkTopPadding) pt")
        }
    }

    // MARK: The card's facts

    @Test func factsBreakOnlyBetweenFacts() throws {
        let card = try #require(CaseCards.make(cases: try UIFixtures.campaign(), progress: ProgressState(),
                                               hasSave: { _ in false }).first)
        #expect(card.factList == ["3 suspects", "5 clues", "10 questions each"])
        #expect(card.facts == "3 suspects · 5 clues · 10 questions each")
        let lines = CaseCard.factLines(card.factList)
        #expect(lines == [
            ["3 suspects · 5 clues · 10 questions each"],
            ["3 suspects · 5 clues", "10 questions each"],
            ["3 suspects", "5 clues · 10 questions each"],
            ["3 suspects", "5 clues", "10 questions each"],
        ])
        for arrangement in lines {
            // Every fact is whole on one line, in order, and no line starts or ends with a separator.
            #expect(arrangement.joined(separator: CaseCard.factSeparator) == card.facts)
            for line in arrangement {
                #expect(!line.hasPrefix("·") && !line.hasSuffix("·") && line == line.trimmingCharacters(in: .whitespaces))
            }
        }
        #expect(CaseCard.factLines(["one"]) == [["one"]])
        #expect(CaseCard.factLines(["one", "two"]) == [["one · two"], ["one", "two"]])
        #expect(CaseCard.factLines([]) == [[]])
    }

    @Test func factsTakeTheFewestLinesThatFit() throws {
        let facts = ["5 suspects", "12 clues", "7 questions each"]
        let one = try height(of: CardFacts(facts: facts), width: 400)
        let narrow = try height(of: CardFacts(facts: facts), width: 200)
        let narrowest = try height(of: CardFacts(facts: facts), width: 130)
        #expect(one < narrow && narrow < narrowest, "one line \(one), two \(narrow), three \(narrowest)")
        #expect(narrow < one * 2.4 && narrowest < one * 3.6)
        // The widths of the two short displays' cards: one line each, as on the 16 Pro Max.
        #expect(try height(of: CardFacts(facts: facts), width: 356 - 32 - 28) <= one)
        #expect(try height(of: CardFacts(facts: facts), width: 366 - 32 - 28) <= one)
    }

    // MARK: The paper's dateline

    @Test func theDatelineBreaksAtItsSeparator() throws {
        #expect(Dateline.parts(of: "Pinecrest Observatory · Friday, December 18, 2026")
                == ["Pinecrest Observatory", "Friday, December 18, 2026"])
        #expect(Dateline.parts(of: "The Aurora Limited, Halvard Pass · Saturday, December 19, 2026")
                == ["The Aurora Limited, Halvard Pass", "Saturday, December 19, 2026"])
        #expect(Dateline.parts(of: "Friday, December 18, 2026") == ["Friday, December 18, 2026"])

        let text = "Pinecrest Observatory · Friday, December 18, 2026"
        let wide = try height(of: Dateline(text: text), width: 520)
        let column = try height(of: Dateline(text: text), width: 290)
        let narrow = try height(of: Dateline(text: text), width: 150)
        // One line where it fits; otherwise exactly two (place, date), however narrow: the date never breaks.
        #expect(column > wide * 1.5 && column < wide * 2.5, "one line \(wide), a narrow column \(column)")
        #expect(narrow <= column, "narrower still it shrinks, it does not break again")
        #expect(try height(of: Dateline(text: "Friday, December 18, 2026"), width: 120) <= wide)
    }

    // MARK: The collapsed panel

    @Test func guidanceRunsFromTheFullSentenceToTheShortest() {
        for variants in [PanelGuidance.searching, PanelGuidance.allFound] {
            #expect(variants.count >= 2)
            #expect(zip(variants, variants.dropFirst()).allSatisfy { $0.count > $1.count }, "longest first: \(variants)")
            #expect(variants.allSatisfy { $0.hasSuffix(".") })
        }
        #expect(PanelGuidance.searching.first == "Tap a figure to question them, or anything that glints to examine it.")
        // The shortest wording fits the narrowest panel (the outer display's sheet, about 300 pt of text).
        #expect((PanelGuidance.searching.last?.count ?? 99) <= 26)
        #expect(PanelGuidance.variants(found: 0, total: 5) == PanelGuidance.searching)
        #expect(PanelGuidance.variants(found: 4, total: 5) == PanelGuidance.searching)
        #expect(PanelGuidance.variants(found: 5, total: 5) == PanelGuidance.allFound)
        #expect(PanelGuidance.variants(found: 0, total: 0) == PanelGuidance.searching)
    }

    // MARK: Settings

    @Test func aboutSaysWhoPlaysTheSuspects() {
        #expect(SettingsCopy.privacyLine(mode: .live) == SettingsCopy.privacyLine)
        #expect(SettingsCopy.privacyLine(mode: .live).contains("on-device model"))
        let forced = SettingsCopy.privacyLine(mode: .scripted(.forced))
        #expect(forced == "Suspects follow a fixed script in this build. Nothing you type leaves this iPhone.")
        #expect(!forced.contains("performed by the on-device model"))
        // The same sentence the title shows, for every reason a run is scripted.
        for reason in [ScriptedReason.deviceNotEligible, .intelligenceOff, .modelDownloading, .unsupportedLanguage, .forced] {
            let line = SettingsCopy.privacyLine(mode: .scripted(reason))
            #expect(line.hasPrefix(ModeNoticeView(reason: reason).message))
            #expect(line.hasSuffix(SettingsCopy.privacyPromise))
            #expect(!line.contains("performed by"))
        }
    }

    // MARK: The verdict's peek

    @Test func theVerdictCopyCoversEveryOutcome() {
        for outcome in [Outcome.solved, .rightCulpritWeakCase, .wrongCulprit] {
            #expect(!VerdictCopy.stamp(outcome).isEmpty && !VerdictCopy.headline(outcome).isEmpty)
        }
        #expect(VerdictCopy.stamp(.solved) == "Case closed")
    }
}
