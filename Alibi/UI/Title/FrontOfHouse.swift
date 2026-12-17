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

    static let sideMargin: CGFloat = 12

    var body: some View {
        Group {
            if beside { besideLayout } else { bottomLayout }
        }
        .onChange(of: desk.screen == .title) { _, isTitle in
            if !isTitle { topHeight = 0 }
        }
        .animation(reduceMotion ? nil : .snappy, value: desk.screen)
    }

    private var bottomLayout: some View {
        VStack(spacing: 0) {
            if desk.screen == .title {
                Wordmark()
                    .padding(.top, 28)
                    .padding(.horizontal, 24)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height + 28 } action: { topHeight = $0 }
                    .transition(.opacity)
            }
            Spacer(minLength: 24)
            ViewThatFits(in: .vertical) {
                card.fixedSize(horizontal: false, vertical: true)
                ScrollView { card }
            }
            .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.06)))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomHeight = $0 }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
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
