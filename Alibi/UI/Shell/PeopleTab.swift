import SwiftUI

/// The way to play without touching the scene: pick someone to question, or search a room's items.
/// VoiceOver users and anyone who dislikes tapping small figures can finish the game from here.
struct PeopleTab: View {
    @Environment(GameStore.self) private var store
    @State private var expanded: Set<RoomID> = []

    var body: some View {
        ScrollViewReader { proxy in
            list
                #if DEBUG
                // `-AlibiPeopleScroll <room>`: brings that room's row into view, for screenshots of the list.
                .task {
                    guard let room = UserDefaults.standard.string(forKey: "AlibiPeopleScroll") else { return }
                    try? await Task.sleep(for: .milliseconds(900))
                    proxy.scrollTo(RoomID(room), anchor: .center)
                }
                #endif
        }
    }

    private var list: some View {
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

            ForEach(RoomGroups.make(layout: store.sceneLayout), id: \.self) { group in
                Section {
                    if store.sceneLayout == nil {
                        ForEach(store.caseFile?.evidence ?? []) { item in
                            EvidenceSearchRow(evidence: item)
                        }
                    }
                    let dark = store.features.darkRooms.dark(in: store)
                    ForEach(group.rooms.filter { hasEvidence($0) || dark.contains($0) }, id: \.self) { room in
                        if dark.contains(room) {
                            DarkRoomRow(room: room)
                        } else {
                            roomRow(room)
                        }
                    }
                } header: {
                    Text(group.wing.map { "Search the \($0.displayName(in: store.sceneLayout))" } ?? "Search the rooms")
                } footer: {
                    if group == RoomGroups.make(layout: store.sceneLayout).last {
                        let progress = store.evidenceProgress
                        Text("\(progress.found) of \(progress.total) clues in your notebook.")
                    }
                }
                .listRowBackground(Theme.cardBackground)
            }
        }
        .nightPanelBackground()
    }

    private func hasEvidence(_ room: RoomID) -> Bool {
        store.sceneLayout?.evidenceRoom.values.contains(room) ?? false
    }

    private func roomRow(_ room: RoomID) -> some View {
        let items = items(in: room)
        let taken = items.filter { store.hasTaken($0.id) }.count
        return DisclosureGroup(isExpanded: binding(for: room)) {
            ForEach(items) { item in
                EvidenceSearchRow(evidence: item)
            }
        } label: {
            Button { store.focusRoom(room) } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text(room.displayName(in: store.sceneLayout)).font(.headline)
                    Spacer(minLength: 8)
                    Text("\(taken) of \(items.count) taken")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(taken == items.count ? Theme.confirm : .secondary)
                }
            }
            .tint(.primary)
            .accessibilityHint("Shows this room in the scene.")
        }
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

/// The Rooms list's sections: one per wing when the diorama has more than one, else one for every room.
struct RoomGroups: Hashable {
    var wing: WingID?
    var rooms: [RoomID]

    static func make(layout: SceneLayout?) -> [RoomGroups] {
        guard let layout else { return [RoomGroups(wing: nil, rooms: [])] }
        let rooms = layout.orderedRooms
        guard layout.wings.count > 1 else { return [RoomGroups(wing: nil, rooms: rooms)] }
        var groups = layout.wings.map { wing in RoomGroups(wing: wing, rooms: rooms.filter { layout.roomWing[$0] == wing }) }
        let loose = rooms.filter { layout.roomWing[$0] == nil }
        if !loose.isEmpty { groups.append(RoomGroups(wing: nil, rooms: loose)) }
        return groups.filter { !$0.rooms.isEmpty }
    }
}
