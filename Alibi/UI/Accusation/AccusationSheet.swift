import SwiftUI

/// Name a culprit, cite 1 to 4 notebook items, optionally state a theory.
struct AccusationSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var cited: [UUID] = []
    @State private var theory = ""

    /// Shared with the scene: tapping a figure in the lineup picks it too.
    private var culprit: SuspectID? { store.accusationCulprit }
    private var range: ClosedRange<Int> { GameStore.citeRange }
    private var isValid: Bool { culprit != nil && range.contains(cited.count) }

    var body: some View {
        NavigationStack {
            Form {
                if store.evidenceProgress.found < store.evidenceProgress.total {
                    Section {
                        Label("You have not searched everywhere.", systemImage: "magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Theme.cardBackground)
                }
                Section {
                    ForEach(store.suspects) { suspect in
                        Button { store.accusationCulprit = suspect.id } label: {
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
                } footer: {
                    Text("You can also tap a figure in the lineup.")
                }
                .listRowBackground(Theme.cardBackground)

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
                    ForEach(store.deductions) { deduction in
                        let isOn = cited.contains(deduction.id)
                        Button { toggle(deduction.id) } label: {
                            HStack(alignment: .top) {
                                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isOn ? Theme.accent : .secondary)
                                    .font(.title3)
                                    .accessibilityHidden(true)
                                DeductionCard(deduction: deduction, lineLimit: 3)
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
                .listRowBackground(Theme.cardBackground)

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
                .listRowBackground(Theme.cardBackground)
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
            .nightPanelBackground()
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
        let entries = cited.compactMap { store.entry(id: $0) ?? store.deductionCitation(id: $0) }
        let accusation = Accusation(culprit: culprit, cited: entries,
                                    theory: theory.trimmingCharacters(in: .whitespacesAndNewlines))
        dismiss()
        Task { await store.accuse(accusation) }
    }
}
