import SwiftUI

/// Present button, question field and Send. Disabled while a reply streams or the judge is working.
struct ComposerView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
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
            status(left: left, name: name, canAsk: canAsk)
            HStack(alignment: .bottom, spacing: 10) {
                presentButton(enabled: enabled)
                VoiceButton()
                let placeholder = canAsk ? "Ask a question" : "No questions left"
                QuestionField(text: $store.draft, placeholder: placeholder, limit: GameStore.draftLimit,
                              isEnabled: canAsk && store.state?.verdict == nil, onSend: store.send)
                    .background(alignment: .topLeading) {
                        if store.draft.isEmpty {
                            Text(placeholder)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .accessibilityHidden(true)
                                .padding(.horizontal, QuestionField.inset.left)
                                .padding(.vertical, QuestionField.inset.top)
                        }
                    }
                    // The text view carries the field's padding itself, so all of the field takes a tap.
                    .background(Color(uiColor: .tertiarySystemFill))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                Button {
                    store.send()
                    // Put the keyboard away so the reply and the suspect are in view.
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                } label: {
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
