import SwiftUI

/// Name a culprit, cite 1 to 4 notebook items, optionally state a theory.
struct AccusationSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// Shared with the scene: tapping a figure in the lineup picks it too.
    private var culprit: SuspectID? { store.accusationCulprit }
    /// Kept in the store so a re-hosted sheet (fold, rotation) keeps them.
    private var cited: [UUID] { store.accusationCited }
    private var range: ClosedRange<Int> { GameStore.citeRange }
    private var isValid: Bool { culprit != nil && range.contains(cited.count) }

    var body: some View {
        @Bindable var store = store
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
                    // In compact height the sheet covers the whole screen, so there is no lineup to tap.
                    if verticalSizeClass != .compact {
                        Text("You can also tap a figure in the lineup.")
                    }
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
                } header: {
                    Text("Your proof")
                } footer: {
                    Text("Cite \(range.lowerBound) to \(range.upperBound) items. \(cited.count) selected. Show motive, means and opportunity.")
                }
                .listRowBackground(Theme.cardBackground)

                Section {
                    TextField("How did they do it? (optional)", text: $store.accusationTheory, axis: .vertical)
                        .lineLimit(2...5)
                        .onChange(of: store.accusationTheory) { _, new in
                            if new.count > GameStore.theoryLimit { store.accusationTheory = String(new.prefix(GameStore.theoryLimit)) }
                        }
                } header: {
                    Text("Your theory")
                } footer: {
                    Text("\(store.accusationTheory.count) of \(GameStore.theoryLimit) characters")
                }
                .listRowBackground(Theme.cardBackground)
            }
            .navigationTitle("Accuse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { store.accusationOpen = false } label: { Label("Cancel", systemImage: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submit) { Label("Accuse", systemImage: "checkmark") }
                        .disabled(!isValid)
                }
            }
            // Closed only by Cancel or Accuse: a system dismissal is a re-host, not the player's choice.
            .interactiveDismissDisabled()
            .nightPanelBackground()
        }
        .onAppear(perform: store.prewarmJudge)
    }

    private func toggle(_ id: UUID) {
        if let index = cited.firstIndex(of: id) {
            store.accusationCited.remove(at: index)
        } else if cited.count < range.upperBound {
            store.accusationCited.append(id)
        }
    }

    private func submit() {
        guard let culprit, isValid else { return }
        let entries = cited.compactMap(store.entry(id:))
        let accusation = Accusation(culprit: culprit, cited: entries,
                                    theory: store.accusationTheory.trimmingCharacters(in: .whitespacesAndNewlines))
        store.accusationOpen = false
        Task { await store.accuse(accusation) }
    }
}
