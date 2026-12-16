import SwiftUI

/// Pick two notebook items and connect them. The engine decides whether they form a deduction.
struct DeductionCraftSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [UUID] = []
    @State private var connecting = false

    var body: some View {
        NavigationStack {
            List {
                if store.deductionState.lastOutcome != nil {
                    Section { feedback }
                        .listRowBackground(Theme.cardBackground)
                }
                Section {
                    ForEach(store.craftableEntries) { entry in
                        let order = picked.firstIndex(of: entry.id)
                        Button { toggle(entry.id) } label: {
                            HStack(alignment: .top, spacing: 10) {
                                PickBadge(order: order)
                                EntryRow(entry: entry)
                            }
                            .contentShape(Rectangle())
                        }
                        .tint(.primary)
                        .accessibilityAddTraits(order != nil ? .isSelected : [])
                    }
                } header: {
                    Text("Your notebook")
                } footer: {
                    Text("Choose two items. \(picked.count) of 2 chosen.")
                }
                .listRowBackground(Theme.cardBackground)
            }
            .safeAreaInset(edge: .bottom) { connectBar }
            .navigationTitle("Connect Clues")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Done", systemImage: "xmark") }
                }
            }
            .nightPanelBackground()
            .animation(.snappy, value: store.deductionState.lastOutcome)
            .animation(.snappy, value: picked)
        }
    }

    private var canConnect: Bool { picked.count == 2 && !connecting && store.canCraft }

    private var connectBar: some View {
        Button(action: connect) {
            HStack(spacing: 8) {
                if connecting { ProgressView().tint(Theme.onAccent) }
                Text(connecting ? "Thinking it through…" : "Connect")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(canConnect || connecting ? Theme.onAccent : Color.secondary)
            .background(canConnect || connecting ? Theme.accent : Theme.raised, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!canConnect)
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Theme.panel)
    }

    @ViewBuilder private var feedback: some View {
        if let outcome = store.deductionState.lastOutcome {
            switch outcome {
            case .formed(let authored, _):
                if let formed = store.deductions.first(where: { $0.deduction == authored.id }) {
                    VStack(alignment: .leading, spacing: 8) {
                        FileLabel("New deduction")
                        DeductionCard(deduction: formed)
                    }
                }
            case .alreadyKnown(let authored):
                FeedbackLine(symbol: "checkmark.seal", color: .secondary,
                             text: "You already worked that out: \(authored.title.lowercased()).")
            case .nothing(let warm):
                FeedbackLine(symbol: warm ? "flame" : "minus.circle", color: warm ? Theme.accent : .secondary,
                             text: warm ? "Not quite. One of these points somewhere; try pairing it with something else."
                                        : "These two don't connect.")
            case .invalid:
                FeedbackLine(symbol: "minus.circle", color: .secondary, text: "Choose two different items.")
            }
        }
    }

    private func toggle(_ id: UUID) {
        if let index = picked.firstIndex(of: id) {
            picked.remove(at: index)
        } else {
            if picked.count == 2 { picked.removeFirst() }
            picked.append(id)
        }
    }

    private func connect() {
        guard picked.count == 2, let a = store.entry(id: picked[0]), let b = store.entry(id: picked[1]) else { return }
        connecting = true
        Task {
            let outcome = await store.craft(a, b)
            connecting = false
            if case .formed = outcome { picked = [] }
        }
    }
}

private struct PickBadge: View {
    var order: Int?

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(order == nil ? Color.secondary : Theme.accent, lineWidth: 1.5)
                .background(Circle().fill(order == nil ? Color.clear : Theme.accent))
            if let order {
                Text("\(order + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.onAccent)
            }
        }
        .frame(width: 22, height: 22)
        .padding(.top, 2)
        .accessibilityHidden(true)
    }
}

private struct FeedbackLine: View {
    var symbol: String
    var color: Color
    var text: String

    var body: some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }
}
