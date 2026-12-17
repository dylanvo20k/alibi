import SwiftUI

/// One line of the conversation. Suspect replies can be pinned to the notebook.
struct MessageBubble: View {
    @Environment(GameStore.self) private var store
    @ScaledMetric(relativeTo: .body) private var maxWidth = Theme.bubbleMaxWidth
    var message: ChatMessage

    var body: some View {
        switch message.author {
        case .player:
            BubbleShell(isPlayer: true, maxWidth: maxWidth) {
                VStack(alignment: .trailing, spacing: 4) {
                    if let proof = message.presented {
                        Label("Presented \(store.presentedTitle(proof))", systemImage: "hand.raised")
                            .font(.footnote.weight(.semibold))
                    }
                    // A presentation without a comment carries its title as text; don't repeat it.
                    if !isBareTitle {
                        Text(message.text)
                    }
                    ToneTag(message: message)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(playerLabel)
        case .suspect(let who):
            let pinned = store.isPinned(message)
            let canPin = store.canPin(message)
            BubbleShell(isPlayer: false, maxWidth: maxWidth) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(message.text)
                    if pinned {
                        Label("Pinned", systemImage: "pin.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .contextMenu {
                if canPin {
                    Button { store.pin(messageID: message.id) } label: {
                        Label("Pin to Notebook", systemImage: "pin")
                    }
                }
                Button { UIPasteboard.general.string = message.text } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(store.name(of: who)) said: \(message.text)")
            .accessibilityValue(pinned ? "Pinned" : "")
            .accessibilityActions {
                if canPin {
                    Button("Pin to Notebook") { store.pin(messageID: message.id) }
                }
            }
        }
    }

    /// GameState uses the move's title as the text when there is no comment; don't repeat it.
    private var isBareTitle: Bool {
        guard let proof = message.presented else { return false }
        return message.text == store.presentedTitle(proof) || message.text == "a contradiction"
    }

    private var playerLabel: String {
        if let proof = message.presented {
            isBareTitle ? "You presented \(store.presentedTitle(proof))."
                        : "You presented \(store.presentedTitle(proof)). \(message.text)"
        } else {
            "You asked: \(message.text)"
        }
    }
}

/// The bubble surface and alignment shared by finished, pending and streaming messages.
struct BubbleShell<Content: View>: View {
    var isPlayer: Bool
    var maxWidth: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        HStack {
            if isPlayer { Spacer(minLength: 40) }
            content
                .font(.body)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(isPlayer ? Color.white : Color.primary)
                .background(isPlayer ? Theme.playerBubble : Theme.suspectBubble,
                            in: RoundedRectangle(cornerRadius: 18))
                .frame(maxWidth: maxWidth, alignment: isPlayer ? .trailing : .leading)
            if !isPlayer { Spacer(minLength: 40) }
        }
    }
}
