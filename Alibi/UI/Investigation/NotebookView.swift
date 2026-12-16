import SwiftUI

/// Evidence, pinned statements and confirmed contradictions. In regular width it sits beside the chat,
/// so the player can read a statement on the left and present it on the right.
struct NotebookView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    /// Called after an entry is presented (the compact sheet uses it to dismiss itself).
    var onPresented: (() -> Void)?

    @State private var comparing = false
    @State private var picked: [UUID] = []

    var body: some View {
        List {
            if CorkboardEntryButton.replacesCompare(voiceOver: voiceOver) {
                Section { CorkboardEntryButton() }
                    .listRowBackground(Theme.cardBackground)
            }
            if let finding = store.lastFinding {
                Section {
                    FindingCard(finding: finding)
                }
                .listRowBackground(Theme.cardBackground)
            }
            Section("Evidence") {
                ForEach(entries(.evidence)) { entry in
                    row(entry)
                }
            }
            .listRowBackground(Theme.cardBackground)
            Section {
                ForEach(entries(.statement)) { entry in
                    if comparing {
                        Button { toggle(entry.id) } label: {
                            HStack {
                                Image(systemName: picked.contains(entry.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(Theme.accent)
                                    .font(.title3)
                                EntryRow(entry: entry)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(picked.contains(entry.id) ? .isSelected : [])
                    } else {
                        row(entry)
                    }
                }
                compareControls
            } header: {
                Text("Statements")
            } footer: {
                if entries(.statement).isEmpty {
                    Text("Touch and hold a suspect's reply to pin it here.")
                } else if comparing {
                    Text("Choose two statements to check whether they conflict.")
                }
            }
            .listRowBackground(Theme.cardBackground)
            let notes = entries(.contradiction)
            if !notes.isEmpty {
                Section("Contradictions") {
                    ForEach(notes) { entry in
                        EntryRow(entry: entry, lineLimit: nil)
                    }
                }
                .listRowBackground(Theme.cardBackground)
            }
        }
        .animation(.default, value: comparing)
    }

    @ViewBuilder private func row(_ entry: NotebookEntry) -> some View {
        let target = store.suspect(store.selectedSuspect)
        EntryRow(entry: entry, lineLimit: nil)
            .contextMenu {
                if let target, store.canSendMove {
                    Button { present(entry) } label: {
                        Label("Present to \(target.name)", systemImage: "hand.raised")
                    }
                }
            }
            .accessibilityActions {
                if let target, store.canSendMove {
                    Button("Present to \(target.name)") { present(entry) }
                }
            }
    }

    @ViewBuilder private var compareControls: some View {
        if store.isJudging && comparing {
            HStack(spacing: 8) {
                ProgressView()
                Text("Comparing…").foregroundStyle(.secondary)
            }
        } else if comparing {
            HStack {
                Button("Cancel") { endComparing() }
                    .buttonStyle(.bordered)
                Spacer()
                Button {
                    runCompare()
                } label: {
                    Label("Compare", systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(.borderedProminent)
                .disabled(picked.count != 2)
            }
        } else if CorkboardEntryButton.replacesCompare(voiceOver: voiceOver) {
            EmptyView()
        } else if entries(.statement).count >= 2 {
            Button {
                store.clearFinding()
                comparing = true
            } label: {
                Label("Check for a Contradiction", systemImage: "arrow.left.arrow.right")
            }
            .disabled(store.isAnswering || store.isJudging || store.state?.verdict != nil)
        }
    }

    private enum Kind { case evidence, statement, contradiction }

    private func entries(_ kind: Kind) -> [NotebookEntry] {
        store.notebook.filter {
            switch ($0.content, kind) {
            case (.evidence, .evidence), (.statement, .statement), (.contradiction, .contradiction): true
            default: false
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

    private func runCompare() {
        guard picked.count == 2, let a = store.entry(id: picked[0]), let b = store.entry(id: picked[1]) else { return }
        Task {
            await store.compare(a, b)
            endComparing()
        }
    }

    private func endComparing() {
        comparing = false
        picked = []
    }

    private func present(_ entry: NotebookEntry) {
        store.present(entry)
        onPresented?()
    }
}

private struct FindingCard: View {
    @Environment(GameStore.self) private var store
    var finding: ContradictionFinding

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(headline, systemImage: symbol)
                    .font(.headline)
                    .foregroundStyle(finding.relation == .contradict ? Theme.accent : .primary)
                Spacer()
                Button {
                    store.clearFinding()
                } label: {
                    Label("Dismiss", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text(finding.explanation)
                .font(.subheadline)
        }
        .accessibilityElement(children: .contain)
    }

    private var headline: String {
        switch finding.relation {
        case .contradict: "These statements conflict"
        case .consistent: "These statements agree"
        case .unrelated: "No clear connection"
        }
    }

    private var symbol: String {
        switch finding.relation {
        case .contradict: "exclamationmark.triangle.fill"
        case .consistent: "checkmark.seal"
        case .unrelated: "minus.circle"
        }
    }
}
