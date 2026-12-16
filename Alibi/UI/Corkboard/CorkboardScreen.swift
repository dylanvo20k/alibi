import SwiftUI

/// Full-screen deduction board: the 3D corkboard with a header and a reading strip for the touched card.
struct CorkboardScreen: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let desk: CorkboardDesk

    var body: some View {
        let cards = store.corkCards()
        VStack(spacing: 0) {
            header
            ZStack(alignment: .top) {
                GeometryReader { proxy in
                    CorkboardStageView(snapshot: desk.snapshot(cards: cards, notebook: store.notebook),
                                       reduceMotion: reduceMotion) { gesture in
                        desk.handle(gesture, store: store)
                    }
                    .onAppear { desk.aspect = aspect(proxy.size) }
                    .onChange(of: proxy.size) { _, size in desk.aspect = aspect(size) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Corkboard with \(cards.count) cards")
                if cards.isEmpty {
                    ContentUnavailableView("Nothing pinned yet",
                                           systemImage: "pin",
                                           description: Text("Take evidence and pin statements; they go up here."))
                        .padding(.top, 60)
                }
                if let message = desk.message {
                    MessageBanner(message: message) { desk.dismissMessage() }
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .id(message.title + message.text)
                }
            }
            readingStrip(cards)
        }
        .background(Theme.night)
        .animation(reduceMotion ? nil : .snappy, value: desk.message)
        #if DEBUG
        .task {
            if CorkboardDemo.isRequested { await CorkboardDemo.run(desk, store: store) }
        }
        #endif
    }

    private func aspect(_ size: CGSize) -> Float {
        Float(size.width / max(size.height, 1))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Label("Close", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 1) {
                FileLabel("Deduction board")
                Text(store.caseFile?.title ?? "Corkboard")
                    .font(.headline)
                    .lineLimit(1)
            }
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("\(store.corkContradictionCount)")
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(store.corkContradictionCount > 0 ? Theme.alarm : .secondary)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(store.corkContradictionCount) contradictions recorded")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.panel)
    }

    @ViewBuilder private func readingStrip(_ cards: [CorkCard]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let id = desk.focused, let card = cards.first(where: { $0.id == id }) {
                HStack(alignment: .firstTextBaseline) {
                    FileLabel(card.kind == .evidence ? "Exhibit" : "Statement")
                    Text(card.title).font(.subheadline.weight(.semibold))
                    Spacer()
                    if desk.selected == id {
                        Label("String in hand", systemImage: "scribble")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
                ScrollView {
                    Text(card.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 88)
            } else {
                Text(hint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel)
    }

    private var hint: String {
        "Drag cards to arrange them. Tap one card, then another, to tie red string between them. "
            + "Tie two statements that can't both be true and the string lights up."
    }
}

private struct MessageBanner: View {
    let message: CorkboardDesk.Message
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 3) {
                Text(message.title).font(.headline).foregroundStyle(color)
                Text(message.text).font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Label("Dismiss", systemImage: "xmark.circle.fill")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: 560)
        .background(Theme.panel.opacity(0.96), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(color.opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch message.tone {
        case .contradiction: Theme.alarm
        case .cleared: .secondary
        case .note, .info: Theme.accent
        }
    }

    private var symbol: String {
        switch message.tone {
        case .contradiction: "exclamationmark.triangle.fill"
        case .cleared: "minus.circle"
        case .note: "scribble"
        case .info: "info.circle"
        }
    }
}

/// The notebook's way into the board. Replaces the list compare when the feature is on, except under
/// VoiceOver, where the list compare stays (the board is a spatial, touch-first view).
struct CorkboardEntryButton: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var open = false

    @MainActor private static var openedAtLaunch = false

    private var subtitle: String {
        let cards = store.corkCards().count
        let found = store.corkContradictionCount
        if cards < 2 { return "Pin statements and take evidence to lay out your case." }
        return found == 0 ? "\(cards) cards. Tie string between statements that clash."
            : "\(cards) cards, \(found) contradiction\(found == 1 ? "" : "s") found."
    }

    static func replacesCompare(voiceOver: Bool) -> Bool { CorkboardFeature.isEnabled && !voiceOver }

    var body: some View {
        Button {
            store.clearFinding()
            open = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "pin.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.alarm)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Corkboard").font(.headline).foregroundStyle(.primary)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open the corkboard")
        .disabled(store.caseFile == nil)
        .fullScreenCover(isPresented: $open) {
            if let id = store.caseFile?.id {
                CorkboardScreen(desk: CorkboardDesk.shared(for: id))
                    .environment(store)
                    .preferredColorScheme(.dark)
            }
        }
        .task {
            if CorkboardFeature.opensAtLaunch, !Self.openedAtLaunch, store.phase == .investigation {
                Self.openedAtLaunch = true
                try? await Task.sleep(for: .milliseconds(600))
                open = true
            }
        }
    }
}
