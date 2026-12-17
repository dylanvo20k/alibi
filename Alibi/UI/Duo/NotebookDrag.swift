// UI/Duo/NotebookDrag.swift
// Notebook row: drag the card onto a figure to present it (SF6). On the Duo half open, the card crosses
// the fold from the desk to the stage. The tap path (context menu, Present button, accessibility action)
// stays. Owned by DEV. UI slot (PLAN-GAME 8.2): `NotebookView` applies it to every row.
import SwiftUI

struct NotebookDrag: ViewModifier {
    @Environment(GameStore.self) private var store
    var entry: NotebookEntry

    func body(content: Content) -> some View {
        if isPresentable {
            let device = store.features.device
            let title = store.title(for: entry)
            content
                // The payload is the card's text, so a card dropped in another app reads sensibly; the game
                // knows which entry is in flight from the drag session, not from the text.
                .draggable(title) {
                    NotebookDragCard(title: title, kind: kind)
                }
                .onDragSessionUpdated { session in
                    switch session.phase {
                    case .initial, .active: device.beginDrag(entry.id)
                    case .ended, .dataTransferCompleted: device.endDrag()
                    default: break
                    }
                }
                .accessibilityHint("Drag onto a suspect in the scene to show it to them.")
        } else {
            content
        }
    }

    private var isPresentable: Bool {
        guard let state = store.state, state.verdict == nil else { return false }
        return !state.proof(for: entry).isEmpty
    }

    private var kind: NotebookDragCard.Kind {
        switch entry.content {
        case .evidence: .evidence
        case .statement: .statement
        case .contradiction: .contradiction
        }
    }
}

/// The card under the finger while dragging: a small file card in the notebook's colours.
struct NotebookDragCard: View {
    enum Kind { case evidence, statement, contradiction }
    var title: String
    var kind: Kind

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                FileLabel(label)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
            }
        }
        .padding(12)
        .frame(width: 240, alignment: .leading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent.opacity(0.6), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    private var symbol: String {
        switch kind {
        case .evidence: "magnifyingglass"
        case .statement: "quote.opening"
        case .contradiction: "arrow.left.arrow.right"
        }
    }

    private var label: String {
        switch kind {
        case .evidence: "Exhibit"
        case .statement: "Statement"
        case .contradiction: "Contradiction"
        }
    }
}
