import SwiftUI

struct SuspectListView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        List(selection: selection) {
            Section {
                ForEach(store.suspects) { suspect in
                    NavigationLink(value: suspect.id) {
                        SuspectRow(suspect: suspect)
                    }
                }
            } footer: {
                Text("You have \(store.questionsPerSuspect) questions for each suspect. Presenting evidence can change a story.")
            }
        }
    }

    private var selection: Binding<SuspectID?> {
        Binding(
            get: { store.selectedSuspect },
            set: { new in
                if let new { store.select(new) } else { store.selectedSuspect = nil }
            })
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
                    .foregroundStyle(left == 0 ? Theme.accent : .secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(left) questions left")
    }
}
