// UI/Cases/CaseSelectView.swift
// The case select's 2D pager (PLAN-GAME 1.1): one card per case in campaign order, kept as the accessible path
// and the full fallback for the 3D cabinet. The card is information; the action sits under the pager, in reach,
// and acts on the card in view. For VoiceOver the pager is one adjustable element.
//
// At the largest text sizes the card can be taller than the display. There the action comes first (decision
// D27): the header and the action stay put and the card scrolls between them, with a cue while more of it is
// below.
import SwiftUI

struct CaseSelectView: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Floating over the scene on a narrow display: tighter spacing.
    var floating: Bool
    /// Set where the display is too short for the full card and the diorama both (decision D21): the card is
    /// set tighter still and the cold-case drawer is one row. The flag is whether its past days are open.
    var collapsedDrawer: Binding<Bool>?
    /// For a card too tall for its place (the largest text sizes, decision D27): the header and the action
    /// stay where they are and everything between them scrolls, so the action is always in view.
    var pinsAction = false
    @State private var position = ScrollPosition(idType: String.self)

    private var tight: Bool { collapsedDrawer != nil }
    private var spacing: CGFloat { tight ? 10 : floating ? 12 : 16 }

    var body: some View {
        let cards = desk.cards
        let current = desk.browsedCard
        VStack(alignment: .leading, spacing: spacing) {
            // Pinned, the header is Back and the title alone: the star tally scrolls with the card, so the
            // card keeps as much of the height as it can.
            header(tally: !pinsAction)
            if pinsAction {
                // The drawer scrolls with the card; the action sits under both, where it cannot be scrolled away.
                ScrollWithMoreCue {
                    VStack(alignment: .leading, spacing: spacing) {
                        if desk.totalStars > 0 {
                            StarTally(stars: desk.totalStars, of: desk.maximumStars)
                        }
                        browser(cards, current: current)
                        notice
                        ColdCaseDrawer(compact: floating, pastDaysOpen: collapsedDrawer)
                    }
                }
                .frame(minHeight: CaseSelectFit.minimumScrollingHeight)
                if !cards.isEmpty, let current { action(for: current) }
            } else {
                browser(cards, current: current)
                if !cards.isEmpty, let current { action(for: current) }
                notice
                ColdCaseDrawer(compact: floating, pastDaysOpen: collapsedDrawer)
            }
        }
        .onAppear {
            if desk.browsedCaseID == nil { desk.browsedCaseID = desk.browsedCard?.id }
            if let id = desk.browsedCaseID { position.scrollTo(id: id) }
        }
        // The pager and the desk stay in step both ways: a swipe browses, and browsing (the adjustable action,
        // a debug launch) scrolls.
        .onChange(of: position.viewID(type: String.self)) { _, id in
            if let id, id != desk.browsedCaseID { desk.browsedCaseID = id }
        }
        .onChange(of: desk.browsedCaseID) { _, id in
            if let id, id != position.viewID(type: String.self) {
                withAnimation(reduceMotion ? nil : .snappy) { position.scrollTo(id: id) }
            }
        }
    }

    /// The pager and its page dots, or the note that stands in when there are no cases.
    @ViewBuilder private func browser(_ cards: [CaseCard], current: CaseCard?) -> some View {
        if cards.isEmpty {
            ContentUnavailableView("No cases found", systemImage: "folder",
                                   description: Text("The case files couldn't be loaded."))
        } else {
            pager(cards)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(current?.accessibilityDescription ?? "")
                .accessibilityValue(position(of: current, in: cards))
                .accessibilityHint("Swipe up or down to change case.")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: desk.browse(by: 1)
                    case .decrement: desk.browse(by: -1)
                    @unknown default: break
                    }
                }
            if cards.count > 1 {
                PageDots(count: cards.count, index: cards.firstIndex { $0.id == current?.id } ?? 0)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private var notice: some View {
        if let notice = desk.notice {
            Text(notice).font(.footnote).foregroundStyle(Theme.alarm)
        }
    }

    private func header(tally: Bool) -> some View {
        CaseSelectHeader(stars: tally ? desk.totalStars : 0, maximum: desk.maximumStars, back: desk.backToTitle)
    }

    private func pager(_ cards: [CaseCard]) -> some View {
        let reduceMotion = reduceMotion
        return ScrollView(.horizontal) {
            // Not lazy (one card per campaign case, eight at most): the fixed vertical size makes every card
            // as tall as the tallest.
            HStack(alignment: .top, spacing: 12) {
                ForEach(cards) { card in
                    CaseCardView(card: card, compact: floating, tight: tight)
                        .containerRelativeFrame(.horizontal)
                        .id(card.id)
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .opacity(phase.isIdentity ? 1 : 0.55)
                                .scaleEffect(reduceMotion || phase.isIdentity ? 1 : 0.96)
                        }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition($position)
        .scrollIndicators(.hidden)
    }

    private func action(for card: CaseCard) -> some View {
        CaseActionView(card: card) { desk.open(card) }
    }

    private func position(of card: CaseCard?, in cards: [CaseCard]) -> String {
        guard let card, let index = cards.firstIndex(where: { $0.id == card.id }) else { return "" }
        return "\(index + 1) of \(cards.count)"
    }
}

/// Back, the title and the star tally on one line; where that does not fit (the largest text sizes), the
/// tally goes under the title so neither is squeezed. With no stars there is no tally.
struct CaseSelectHeader: View {
    var stars: Int
    var maximum: Int
    var back: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                backAndTitle
                Spacer(minLength: 8)
                if stars > 0 {
                    StarTally(stars: stars, of: maximum).fixedSize()
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    backAndTitle
                    Spacer(minLength: 0)
                }
                if stars > 0 {
                    StarTally(stars: stars, of: maximum)
                }
            }
        }
    }

    @ViewBuilder private var backAndTitle: some View {
        Button(action: back) {
            Label("Title", systemImage: "chevron.backward")
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Back to the title")
        .padding(.leading, -12)
        Text("Cases")
            .caseTitleStyle(.title2)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }
}

/// What the card in view offers: Open Case, Play Again or Resume as a button, or the line that says what
/// unlocks it.
struct CaseActionView: View {
    var card: CaseCard
    var open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let title = card.actionTitle {
            Button(action: open) {
                // At the accessibility sizes the words alone, as the menu buttons do: with the icon beside
                // them "Open Case" breaks over two lines and takes that height from the card.
                Label(title, systemImage: card.status == .resume ? "play.fill" : "folder.badge.person.crop")
                    .labelStyle(TitleFirstLabelStyle(titleOnly: typeSize.isAccessibilitySize))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.lamp)
            .controlSize(.large)
            .accessibilityLabel("\(title): \(card.title)")
        } else if let line = card.lockLine {
            Label(line, systemImage: "lock.fill")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Theme.cardBackground.opacity(0.6), in: Capsule())
                .accessibilityElement(children: .combine)
        }
    }
}

/// The default label, or its title alone.
private struct TitleFirstLabelStyle: LabelStyle {
    var titleOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if titleOnly {
            configuration.title
        } else {
            Label(configuration)
        }
    }
}

/// A vertical scroll view for content that may be taller than its place. While more is below, the bottom edge
/// fades out and a "More" button sits over it, so a card cut off at rest never looks like the whole card; the
/// button scrolls on by most of a screen. At the end both are gone.
struct ScrollWithMoreCue<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hiddenBelow: CGFloat = 0
    @State private var visibleHeight: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)

    private var hasMore: Bool { MoreCue.isShown(hiddenBelow: hiddenBelow) }

    var body: some View {
        ScrollView(.vertical) { content }
            .scrollPosition($position)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(onAppear: true)
            .onScrollGeometryChange(for: [CGFloat].self) { geometry in
                [MoreCue.hiddenBelow(contentHeight: geometry.contentSize.height, visibleBottom: geometry.visibleRect.maxY),
                 geometry.visibleRect.height, geometry.contentOffset.y]
            } action: { _, now in
                hiddenBelow = now[0]
                visibleHeight = now[1]
                offset = now[2]
            }
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(hasMore ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: MoreCue.fadeHeight)
                }
            }
            .overlay(alignment: .bottom) {
                if hasMore {
                    Button {
                        let next = MoreCue.nextOffset(from: offset, visibleHeight: visibleHeight, hiddenBelow: hiddenBelow)
                        withAnimation(reduceMotion ? nil : .snappy) { position.scrollTo(y: next) }
                    } label: {
                        Label("More", systemImage: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Theme.accent, in: Capsule())
                            .foregroundStyle(Theme.panel)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Scroll down for the rest")
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: hasMore)
    }
}

/// The arithmetic of `ScrollWithMoreCue`, kept apart so it can be tested without a screen.
enum MoreCue {
    /// Height of the fade over the bottom edge while more is below.
    static let fadeHeight: CGFloat = 44
    /// Less than this hidden is a rounding matter, not a line of text.
    static let tolerance: CGFloat = 1

    /// How much of the content lies under the bottom edge of the visible part.
    static func hiddenBelow(contentHeight: CGFloat, visibleBottom: CGFloat) -> CGFloat {
        max(contentHeight - visibleBottom, 0)
    }

    static func isShown(hiddenBelow: CGFloat) -> Bool { hiddenBelow > tolerance }

    /// Where the "More" button scrolls to: on by the visible height less the fade (what was under the fade
    /// comes to the top), and never past the end.
    static func nextOffset(from offset: CGFloat, visibleHeight: CGFloat, hiddenBelow: CGFloat) -> CGFloat {
        offset + min(max(visibleHeight - fadeHeight, fadeHeight), hiddenBelow)
    }
}

/// One case card: number and stars, title, place, tagline, difficulty, counts and seals.
struct CaseCardView: View {
    var card: CaseCard
    var compact: Bool
    /// On the shortest displays: a little less padding.
    var tight = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            HStack(alignment: .firstTextBaseline) {
                FileLabel(card.caseLabel)
                Spacer()
                if let best = card.bestStars {
                    StarRow(stars: best, font: .footnote)
                } else if card.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Text(card.title)
                .caseTitleStyle(.title2)
                .fixedSize(horizontal: false, vertical: true)
            Label(card.location, systemImage: "mappin.and.ellipse")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !card.tagline.isEmpty {
                Text(card.tagline)
                    .font(.callout)
                    .lineLimit(compact && !typeSize.isAccessibilitySize ? 2 : nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Difficulty")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    DifficultyPips(level: card.difficulty)
                }
                .accessibilityElement(children: .combine)
                CardFacts(facts: card.factList)
            }
            if !card.seals.isEmpty {
                HStack(spacing: 6) {
                    ForEach(card.seals, id: \.self) { seal in
                        Text(seal)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .foregroundStyle(Theme.accent)
                            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.6)))
                    }
                }
            }
        }
        .padding(tight ? 14 : compact ? 16 : 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.accent.opacity(card.isLocked ? 0.08 : 0.25)))
        .opacity(card.isLocked ? 0.7 : 1)
    }
}

/// "3 suspects · 7 clues · 9 questions each": on one line where it fits (a size smaller before it would
/// break), otherwise on the fewest lines, broken only at a separator and never inside a fact (decision D21).
struct CardFacts: View {
    var facts: [String]

    var body: some View {
        let arrangements = CaseCard.factLines(facts)
        ViewThatFits(in: .horizontal) {
            if let whole = arrangements.first?.first, arrangements.first?.count == 1 {
                line(whole).font(.caption.monospaced())
                line(whole).font(.caption2.monospaced())
            }
            ForEach(Array(arrangements.dropFirst().dropLast().enumerated()), id: \.offset) { _, lines in
                stack(lines, fixed: true)
            }
            // One fact per line. Only here may a fact wrap, at the largest text sizes on a narrow card.
            stack(arrangements.last ?? facts, fixed: false)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(facts.joined(separator: ", "))
    }

    private func line(_ text: String) -> some View {
        Text(text).lineLimit(1).fixedSize()
    }

    private func stack(_ lines: [String], fixed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(lines, id: \.self) { text in
                if fixed {
                    line(text)
                } else {
                    Text(text).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.caption.monospaced())
    }
}

/// Five pips, `level` of them lit.
struct DifficultyPips: View {
    var level: Int
    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 6

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...5, id: \.self) { index in
                Circle()
                    .fill(index <= level ? Theme.accent : Color.secondary.opacity(0.35))
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Difficulty \(level) of 5")
    }
}

private struct PageDots: View {
    var count: Int
    var index: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { page in
                Capsule()
                    .fill(page == index ? Theme.accent : Color.secondary.opacity(0.4))
                    .frame(width: page == index ? 16 : 6, height: 6)
            }
        }
    }
}
