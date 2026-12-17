// UI/Cases/CaseSelectView.swift
// The case select's 2D pager (PLAN-GAME 1.1): one card per case in campaign order, kept as the accessible path
// and the full fallback for the 3D cabinet. The card is information; the action sits under the pager, in reach,
// and acts on the card in view. For VoiceOver the pager is one adjustable element.
import SwiftUI

struct CaseSelectView: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Floating over the scene on a narrow display: tighter spacing.
    var floating: Bool
    @State private var position = ScrollPosition(idType: String.self)

    var body: some View {
        let cards = desk.cards
        let current = desk.browsedCard
        VStack(alignment: .leading, spacing: floating ? 12 : 16) {
            header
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
                if let current { action(for: current) }
            }
            if let notice = desk.notice {
                Text(notice).font(.footnote).foregroundStyle(Theme.alarm)
            }
            ColdCaseDrawer(compact: floating)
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

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Button(action: desk.backToTitle) {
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
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if desk.totalStars > 0 {
                StarTally(stars: desk.totalStars, of: desk.maximumStars)
            }
        }
    }

    private func pager(_ cards: [CaseCard]) -> some View {
        let reduceMotion = reduceMotion
        return ScrollView(.horizontal) {
            // Not lazy (five cards at most): the fixed vertical size makes every card as tall as the tallest.
            HStack(alignment: .top, spacing: 12) {
                ForEach(cards) { card in
                    CaseCardView(card: card, compact: floating)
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

    @ViewBuilder private func action(for card: CaseCard) -> some View {
        if let title = card.actionTitle {
            Button { desk.open(card) } label: {
                Label(title, systemImage: card.status == .resume ? "play.fill" : "folder.badge.person.crop")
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

    private func position(of card: CaseCard?, in cards: [CaseCard]) -> String {
        guard let card, let index = cards.firstIndex(where: { $0.id == card.id }) else { return "" }
        return "\(index + 1) of \(cards.count)"
    }
}

/// One case card: number and stars, title, place, tagline, difficulty, counts and seals.
struct CaseCardView: View {
    var card: CaseCard
    var compact: Bool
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
                Text(card.facts)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
        .padding(compact ? 16 : 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.accent.opacity(card.isLocked ? 0.08 : 0.25)))
        .opacity(card.isLocked ? 0.7 : 1)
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
