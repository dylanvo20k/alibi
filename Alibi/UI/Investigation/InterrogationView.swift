import SwiftUI

/// The conversation with one suspect. Composer pinned to the bottom with `safeAreaInset`.
struct InterrogationView: View {
    @Environment(GameStore.self) private var store
    @ScaledMetric(relativeTo: .body) private var maxWidth = Theme.bubbleMaxWidth
    var suspect: SuspectID

    private let bottomID = "bottom"

    var body: some View {
        let transcript = store.transcript(for: suspect)
        let profile = store.suspect(suspect)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    header(profile)
                    ForEach(transcript) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                    if store.answeringSuspect == suspect, let move = store.pendingMove {
                        PendingQuestion(move: move, maxWidth: maxWidth)
                        StreamingBubble(name: profile?.name ?? "", text: store.streamingText ?? "", maxWidth: maxWidth)
                    }
                    Color.clear.frame(height: 1).id(bottomID)
                }
                .padding()
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: transcript.count) { scrollToBottom(proxy) }
            .onChange(of: store.streamingText) { scrollToBottom(proxy) }
            .onChange(of: transcript.last?.id) { _, _ in announceLastReply(transcript.last) }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if store.pressure.isEnabled { PressureMeter(suspect: suspect) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ComposerView(suspect: suspect)
        }
        .navigationTitle(profile?.name ?? "")
        .navigationSubtitle(profile?.role ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func header(_ profile: Suspect?) -> some View {
        if let profile {
            VStack(alignment: .leading, spacing: 6) {
                FileLabel("Interview")
                Text(profile.name).caseTitleStyle(.title2)
                Text(profile.role).font(.subheadline).foregroundStyle(.secondary)
                Text("Ask about where they were, what they saw, or anyone else at the gala.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            .padding(.bottom, 8)
            .accessibilityElement(children: .combine)
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(bottomID, anchor: .bottom) }
    }

    /// Streaming text is not read piece by piece; the finished reply is announced once.
    private func announceLastReply(_ message: ChatMessage?) {
        guard let message, case .suspect(let who) = message.author else { return }
        AccessibilityNotification.Announcement("\(store.name(of: who)) said: \(message.text)").post()
    }
}

private struct PendingQuestion: View {
    @Environment(GameStore.self) private var store
    var move: PlayerMove
    var maxWidth: CGFloat

    var body: some View {
        BubbleShell(isPlayer: true, maxWidth: maxWidth) {
            switch move {
            case .question(let text):
                Text(text)
            case .present(let proof, _, let comment):
                VStack(alignment: .trailing, spacing: 4) {
                    Label("Presented \(store.presentedTitle(proof))", systemImage: "hand.raised")
                        .font(.footnote.weight(.semibold))
                    if let comment { Text(comment) }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StreamingBubble: View {
    var name: String
    var text: String
    var maxWidth: CGFloat

    var body: some View {
        BubbleShell(isPlayer: false, maxWidth: maxWidth) {
            if text.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("\(name) is thinking…").foregroundStyle(.secondary)
                }
            } else {
                Text(text)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) is answering")
    }
}
