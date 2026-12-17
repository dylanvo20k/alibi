import SwiftUI

/// The way to play without touching the scene: pick someone to question, or search a room's items.
/// VoiceOver users and anyone who dislikes tapping small figures can finish the game from here.
struct PeopleTab: View {
    @Environment(GameStore.self) private var store
    @State private var expanded: Set<RoomID> = []

    var body: some View {
        List {
            Section {
                ForEach(store.suspects) { suspect in
                    Button { store.select(suspect.id) } label: {
                        SuspectRow(suspect: suspect)
                    }
                    .tint(.primary)
                    .accessibilityAddTraits(store.selectedSuspect == suspect.id ? .isSelected : [])
                }
            } header: {
                Text("People")
            } footer: {
                Text("You have \(store.questionsPerSuspect) questions for each suspect. Showing them what you found can change a story.")
            }
            .listRowBackground(Theme.cardBackground)

            Section {
                if store.sceneLayout == nil {
                    ForEach(store.caseFile?.evidence ?? []) { item in
                        EvidenceSearchRow(evidence: item)
                    }
                }
                ForEach(rooms, id: \.self) { room in
                    DisclosureGroup(isExpanded: binding(for: room)) {
                        ForEach(items(in: room)) { item in
                            EvidenceSearchRow(evidence: item)
                        }
                    } label: {
                        Button { store.focusRoom(room) } label: {
                            Text(room.displayName).font(.headline)
                        }
                        .tint(.primary)
                        .accessibilityHint("Shows this room in the scene.")
                    }
                }
            } header: {
                Text("Search the rooms")
            } footer: {
                let progress = store.evidenceProgress
                Text("\(progress.found) of \(progress.total) clues in your notebook.")
            }
            .listRowBackground(Theme.cardBackground)
        }
        .nightPanelBackground()
    }

    private var rooms: [RoomID] {
        guard let layout = store.sceneLayout else { return [] }
        return layout.orderedRooms.filter { room in layout.evidenceRoom.values.contains(room) }
    }

    private func items(in room: RoomID) -> [Evidence] {
        let evidence = store.caseFile?.evidence ?? []
        guard let layout = store.sceneLayout else { return evidence }
        return evidence.filter { layout.evidenceRoom[$0.id] == room }
    }

    private func binding(for room: RoomID) -> Binding<Bool> {
        Binding(get: { expanded.contains(room) },
                set: { if $0 { expanded.insert(room) } else { expanded.remove(room) } })
    }
}

private struct EvidenceSearchRow: View {
    @Environment(GameStore.self) private var store
    var evidence: Evidence

    var body: some View {
        let taken = store.hasTaken(evidence.id)
        Button { store.examine(evidence.id) } label: {
            HStack {
                Label(evidence.title, systemImage: taken ? "checkmark.circle.fill" : "magnifyingglass")
                Spacer()
                Text(taken ? "Taken" : "Examine")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(.primary)
        .accessibilityValue(taken ? "In your notebook" : "Not taken")
    }
}

private struct SuspectRow: View {
    @Environment(GameStore.self) private var store
    var suspect: Suspect

    var body: some View {
        let left = store.questionsLeft(for: suspect.id)
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(suspect.name).font(.headline)
                Text(suspect.role).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if store.answeringSuspect == suspect.id {
                ProgressView()
                    .accessibilityLabel("Answering")
            } else {
                Text("\(left) left")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(left == 0 ? Theme.alarm : .secondary)
            }
            if store.selectedSuspect == suspect.id {
                Image(systemName: "checkmark")
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(left) questions left")
    }
}
