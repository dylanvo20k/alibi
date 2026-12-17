// UI/Title/TitleView.swift
// The title screen over the diorama's moonlit title shot (PLAN-GAME 1.1): the wordmark, Continue when a game
// is saved, Cases, Settings, and the stars earned so far.
import SwiftUI

/// The wordmark: "Alibi" in the serif face, with the line under it.
struct Wordmark: View {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 72

    var body: some View {
        VStack(spacing: 6) {
            Text("Alibi")
                .font(.system(size: size, weight: .semibold, design: .serif))
                .tracking(1.5)
                .foregroundStyle(.primary)
                .shadow(color: Theme.accent.opacity(0.35), radius: 18)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                Rule()
                Text("Every suspect has a story")
                    .font(.caption.monospaced().weight(.semibold))
                    .tracking(1.6)
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    // A decorative line: it grows with the text size, but not past the first accessibility size.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                Rule()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private struct Rule: View {
        var body: some View {
            Rectangle()
                .fill(Theme.accent.opacity(0.5))
                .frame(width: 22, height: 1)
                .accessibilityHidden(true)
        }
    }
}

/// Continue, Cases, Settings and the star tally.
struct TitleMenu: View {
    @Environment(FrontDesk.self) private var desk
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(spacing: 12) {
            if let saved = desk.campaign.savedCase {
                Button(action: desk.continueLastGame) {
                    MenuLabel(title: "Continue", subtitle: saved.line, systemImage: "play.fill")
                }
                .buttonStyle(.lamp)
                .controlSize(.large)
                Button(action: desk.openCases) {
                    MenuLabel(title: "Cases", systemImage: "books.vertical")
                }
                .buttonStyle(.quietLamp)
            } else {
                Button(action: desk.openCases) {
                    MenuLabel(title: "Cases", systemImage: "books.vertical")
                }
                .buttonStyle(.lamp)
                .controlSize(.large)
            }
            Button { desk.isSettingsOpen = true } label: {
                MenuLabel(title: "Settings", systemImage: "gearshape")
            }
            .buttonStyle(.quietLamp)

            if desk.totalStars > 0 {
                StarTally(stars: desk.totalStars, of: desk.maximumStars)
                    .padding(.top, 4)
            }
            if let notice = desk.notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(Theme.alarm)
                    .multilineTextAlignment(.center)
            }
            if case .scripted(let reason) = store.mode {
                Label(ModeNoticeView(reason: reason).message, systemImage: "text.book.closed")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 4)
            }
        }
        .tint(Theme.accent)
    }
}

/// A menu button's label: a title, an optional second line, full width.
struct MenuLabel: View {
    var title: String
    var subtitle: String?
    var systemImage: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .frame(width: 26)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .opacity(0.8)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 30)
        .accessibilityElement(children: .combine)
    }
}

/// "★ 4 of 15 stars".
struct StarTally: View {
    var stars: Int
    var of: Int

    var body: some View {
        Label {
            Text("\(stars) of \(of) stars")
                .font(.subheadline.monospacedDigit().weight(.medium))
        } icon: {
            Image(systemName: "star.fill").foregroundStyle(Theme.accent)
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(stars) of \(of) stars earned")
    }
}

/// A row of 0...3 stars.
struct StarRow: View {
    var stars: Int
    var font: Font = .subheadline
    /// Stars past this count are drawn but not yet lit (the results card fills them one by one).
    var lit: Int?

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<CaseScore.maxStars, id: \.self) { index in
                let on = index < min(stars, lit ?? stars)
                Image(systemName: on ? "star.fill" : "star")
                    .foregroundStyle(on ? Theme.accent : Color.secondary.opacity(0.7))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .font(font)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stars) of \(CaseScore.maxStars) stars")
    }
}
