// UI/Title/FrontOfHouse.swift
// What shows while no case is open: the title or the case select. Compact width floats it over the scene
// (wordmark at the top, the menu at the bottom where a thumb reaches); regular width puts it in the panel.
import SwiftUI

/// Regular width: the panel half beside the scene.
struct FrontOfHousePanel: View {
    @Environment(FrontDesk.self) private var desk
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                switch desk.screen {
                case .title:
                    Wordmark()
                    TitleMenu()
                        .frame(maxWidth: 420)
                case .cases:
                    // A short panel (the Duo's stacked split) uses the tighter card so the action stays in view.
                    CaseSelectView(floating: height < 560)
                }
            }
            .padding(height < 560 ? 16 : 24)
            .frame(maxWidth: .infinity, minHeight: height, alignment: desk.screen == .title ? .center : .top)
            .transition(.opacity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.panel)
    }
}

/// Compact width: over the scene. Reports the heights it covers so the stage frames what stays visible.
/// In compact height (a phone on its side) it sits at the trailing side instead and reports its width.
struct FloatingFrontOfHouse: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var bottomHeight: CGFloat
    @Binding var topHeight: CGFloat
    @Binding var width: CGFloat
    var beside: Bool = false

    /// The case select's one-row cold-case drawer: whether the player has opened its past days.
    @State private var pastDaysOpen = false

    static let sideMargin: CGFloat = 12
    static let bottomMargin: CGFloat = 8

    var body: some View {
        Group {
            if beside { besideLayout } else { bottomLayout }
        }
        .onChange(of: desk.screen == .title) { _, isTitle in
            if !isTitle { topHeight = 0 }
            pastDaysOpen = false
        }
        .animation(reduceMotion ? nil : .snappy, value: desk.screen)
    }

    private var bottomLayout: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                if desk.screen == .title {
                    Wordmark()
                        .padding(.top, 28)
                        .padding(.horizontal, 24)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height + 28 } action: { topHeight = $0 }
                        .transition(.opacity)
                }
                Spacer(minLength: 24)
                Group {
                    switch desk.screen {
                    case .title:
                        ViewThatFits(in: .vertical) {
                            card.fixedSize(horizontal: false, vertical: true)
                            ScrollView { card }
                        }
                    case .cases:
                        HeightCap(limit: casesHeightLimit(proxy)) { casesCard }
                    }
                }
                .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 28))
                .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.06)))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomHeight = $0 }
                .padding(.horizontal, 12)
                .padding(.bottom, Self.bottomMargin)
            }
        }
    }

    /// The case select over the scene, in the first form that leaves the diorama its share of the screen
    /// (decision D21): the full card and drawer; else a tighter card with the drawer as one row; else that
    /// card scrolling. Once the player opens the past days, the row form is kept and may grow.
    @ViewBuilder private var casesCard: some View {
        ViewThatFits(in: .vertical) {
            if !pastDaysOpen {
                CaseSelectView(floating: true)
                    .padding(20)
                    .fixedSize(horizontal: false, vertical: true)
            }
            CaseSelectView(floating: true, collapsedDrawer: $pastDaysOpen)
                .padding(16)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                CaseSelectView(floating: true, collapsedDrawer: $pastDaysOpen)
                    .padding(16)
            }
        }
    }

    /// How tall the case select may be. With the past days opened by hand, as tall as the screen allows.
    private func casesHeightLimit(_ proxy: GeometryProxy) -> CGFloat {
        let insets = proxy.safeAreaInsets
        if pastDaysOpen { return max(proxy.size.height - 24 - Self.bottomMargin, 0) }
        return CaseSelectFit.cardBudget(safeHeight: proxy.size.height, topInset: insets.top, bottomInset: insets.bottom,
                                        bottomMargin: Self.bottomMargin)
    }

    private var besideLayout: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    if desk.screen == .title {
                        Wordmark().padding(.top, 20)
                    }
                    card
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.white.opacity(0.06)))
            .frame(width: min(380, proxy.size.width * 0.46))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .padding(.vertical, 8)
            .padding(.trailing, Self.sideMargin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        }
    }

    @ViewBuilder private var card: some View {
        switch desk.screen {
        case .title:
            TitleMenu().padding(20)
        case .cases:
            CaseSelectView(floating: true).padding(20)
        }
    }
}

/// Offers its one child at most `limit` of height and takes the size the child settles on, so a card that
/// needs less than the limit is no taller than its content.
private struct HeightCap: Layout {
    var limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(capped(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }

    private func capped(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width, height: min(proposal.height ?? limit, limit))
    }
}

/// The rule that keeps the staged diorama in view on the case select (decision D21).
enum CaseSelectFit {
    /// The share of the screen's height that stays clear between the top safe area and the card.
    static let clearFraction: CGFloat = 0.28

    /// The tallest the floating card may be so that `clearFraction` of the screen stays clear above it.
    /// `safeHeight` is the height inside the safe area; the insets rebuild the screen's own height.
    static func cardBudget(safeHeight: CGFloat, topInset: CGFloat, bottomInset: CGFloat,
                           bottomMargin: CGFloat) -> CGFloat {
        let screen = safeHeight + topInset + bottomInset
        return max(safeHeight - bottomMargin - (screen * clearFraction).rounded(.up), 0)
    }

    /// The share of the screen left clear above a card of `cardHeight`, measured from the top safe area.
    static func clearShare(cardHeight: CGFloat, safeHeight: CGFloat, topInset: CGFloat, bottomInset: CGFloat,
                           bottomMargin: CGFloat) -> CGFloat {
        let screen = safeHeight + topInset + bottomInset
        guard screen > 0 else { return 0 }
        return max(safeHeight - bottomMargin - cardHeight, 0) / screen
    }
}
