import SwiftUI

/// Present button, question field and Send. Disabled while a reply streams or the judge is working.
struct ComposerView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @FocusState private var focused: Bool
    @State private var showPicker = false
    var suspect: SuspectID

    var body: some View {
        @Bindable var store = store
        let left = store.questionsLeft(for: suspect)
        let name = store.name(of: suspect)
        let canAsk = store.state?.canAsk(suspect) ?? false
        let enabled = store.canSendMove && store.selectedSuspect == suspect
        let blank = store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    status(left: left, name: name, canAsk: canAsk)
                    if VoiceFeature.isEnabled { VoiceStatusLine() }
                }
                Spacer(minLength: 0)
                if VoiceFeature.isEnabled { VoiceRepliesToggle() }
            }
            HStack(alignment: .bottom, spacing: 10) {
                presentButton(enabled: enabled)
                TextField(canAsk ? "Ask a question" : "No questions left",
                          text: $store.draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focused)
                    .submitLabel(.send)
                    .onSubmit(store.send)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 20))
                    .disabled(!canAsk || store.state?.verdict != nil)
                    .accessibilityHint("Up to \(GameStore.draftLimit) characters.")
                if VoiceFeature.isEnabled { VoiceMicButton(suspect: suspect) }
                Button(action: store.send) {
                    Label("Send", systemImage: "arrow.up.circle.fill")
                        .labelStyle(.iconOnly)
                        .font(.title)
                }
                .disabled(!enabled || blank)
                .accessibilityLabel("Send question")
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
        .sheet(isPresented: $showPicker) {
            PresentPicker { entry in
                showPicker = false
                store.present(entry)
            }
            .presentationDetents([.medium, .large])
            .environment(store)
        }
    }

    @ViewBuilder private func status(left: Int, name: String, canAsk: Bool) -> some View {
        if store.deflectionStreak[suspect, default: 0] >= 3 {
            Label("Try asking about where someone was, what they saw, or a piece of evidence.",
                  systemImage: "lightbulb")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        if store.isAnswering && store.answeringSuspect == suspect {
            Text("\(name) is answering…")
                .font(.footnote).foregroundStyle(.secondary)
        } else if !canAsk {
            Text("Out of questions for \(name). Question someone else, or make your accusation.")
                .font(.footnote).foregroundStyle(Theme.accent)
        } else {
            Text("\(left) of \(store.questionsPerSuspect) questions left")
                .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    /// A `Menu` in regular width (the notebook is also visible beside the chat), a sheet in compact width.
    @ViewBuilder private func presentButton(enabled: Bool) -> some View {
        let label = Label("Present", systemImage: "hand.raised")
            .labelStyle(.iconOnly)
            .font(.title2)
        if sizeClass == .regular {
            Menu {
                Section("Present to \(store.name(of: suspect))") {
                    ForEach(store.notebook) { entry in
                        Button { store.present(entry) } label: {
                            Label(store.title(for: entry), systemImage: store.systemImage(for: entry))
                        }
                    }
                }
            } label: { label }
                .disabled(!enabled || store.notebook.isEmpty)
                .accessibilityLabel("Present from notebook")
        } else {
            Button { showPicker = true } label: { label }
                .disabled(!enabled || store.notebook.isEmpty)
                .accessibilityLabel("Present from notebook")
        }
    }
}

/// Compact-width picker for presenting a notebook entry.
private struct PresentPicker: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onPick: (NotebookEntry) -> Void

    var body: some View {
        NavigationStack {
            List(store.notebook) { entry in
                Button { onPick(entry) } label: {
                    EntryRow(entry: entry)
                }
                .tint(.primary)
            }
            .navigationTitle("Present to \(store.name(of: store.selectedSuspect ?? SuspectID(rawValue: "")))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Cancel", systemImage: "xmark") }
                }
            }
        }
    }
}
