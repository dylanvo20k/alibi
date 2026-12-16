import SwiftUI

/// Name a culprit, cite 1 to 4 notebook items, optionally state a theory.
struct AccusationSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var culprit: SuspectID?
    @State private var cited: [UUID] = []
    @State private var theory = ""

    private var range: ClosedRange<Int> { GameStore.citeRange }
    private var isValid: Bool { culprit != nil && range.contains(cited.count) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(store.suspects) { suspect in
                        Button { culprit = suspect.id } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(suspect.name).font(.headline)
                                    Text(suspect.role).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if culprit == suspect.id {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                        .font(.headline)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .tint(.primary)
                        .accessibilityAddTraits(culprit == suspect.id ? .isSelected : [])
                    }
                } header: {
                    Text("Who took it?")
                }

                Section {
                    ForEach(store.notebook) { entry in
                        let isOn = cited.contains(entry.id)
                        Button { toggle(entry.id) } label: {
                            HStack(alignment: .top) {
                                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isOn ? Theme.accent : .secondary)
                                    .font(.title3)
                                    .accessibilityHidden(true)
                                EntryRow(entry: entry)
                            }
                            .contentShape(Rectangle())
                        }
                        .tint(.primary)
                        .disabled(!isOn && cited.count >= range.upperBound)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                } header: {
                    Text("Your proof")
                } footer: {
                    Text("Cite \(range.lowerBound) to \(range.upperBound) items. \(cited.count) selected. Show motive, means and opportunity.")
                }

                Section {
                    TextField("How did they do it? (optional)", text: $theory, axis: .vertical)
                        .lineLimit(2...5)
                        .onChange(of: theory) { _, new in
                            if new.count > GameStore.theoryLimit { theory = String(new.prefix(GameStore.theoryLimit)) }
                        }
                } header: {
                    Text("Your theory")
                } footer: {
                    Text("\(theory.count) of \(GameStore.theoryLimit) characters")
                }
            }
            .navigationTitle("Accuse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Cancel", systemImage: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submit) { Label("Accuse", systemImage: "checkmark") }
                        .disabled(!isValid)
                }
            }
            .interactiveDismissDisabled(!cited.isEmpty || culprit != nil)
        }
        .onAppear(perform: store.prewarmJudge)
    }

    private func toggle(_ id: UUID) {
        if let index = cited.firstIndex(of: id) {
            cited.remove(at: index)
        } else if cited.count < range.upperBound {
            cited.append(id)
        }
    }

    private func submit() {
        guard let culprit, isValid else { return }
        let entries = cited.compactMap(store.entry(id:))
        let accusation = Accusation(culprit: culprit, cited: entries,
                                    theory: theory.trimmingCharacters(in: .whitespacesAndNewlines))
        dismiss()
        Task { await store.accuse(accusation) }
    }
}
