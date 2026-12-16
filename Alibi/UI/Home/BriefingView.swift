import SwiftUI

/// The case text and the three persons of interest, over the camera's flight into the Dome Room.
/// Evidence is no longer listed here: every item is found in the scene.
struct BriefingCard: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            FileLabel("Briefing")
            Text(store.caseFile?.title ?? "")
                .caseTitleStyle(.title)
                .accessibilityAddTraits(.isHeader)
            Text(store.caseFile?.briefing ?? "")
                .font(.body)
                .lineSpacing(3)
            VStack(alignment: .leading, spacing: 8) {
                FileLabel("Persons of interest")
                ForEach(store.suspects) { suspect in
                    SuspectChip(suspect: suspect)
                }
            }
            Text(FlashlightFeature.isEnabled
                 ? "The lights are down. Drag a finger over the rooms to sweep your flashlight; \(store.caseFile?.evidence.count ?? 0) clues sparkle once the beam rests on them. Tap one, then take it for your notebook."
                 : "Search the observatory for \(store.caseFile?.evidence.count ?? 0) clues. Tap anything that glints in brass, then take it for your notebook.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button(action: store.beginInvestigation) {
                Label(isResuming ? "Back to the Investigation" : "Begin Investigation",
                      systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.lamp)
            .controlSize(.large)
        }
    }

    /// True once the player has done anything, so the card reads as a review.
    var isResuming: Bool { Self.isResuming(store) }

    static func isResuming(_ store: GameStore) -> Bool {
        guard let state = store.state else { return false }
        let atStart = store.caseFile?.evidence.filter(\.availableAtStart).count ?? 0
        return state.transcripts.values.contains { !$0.isEmpty } || state.notebook.count > atStart
    }
}

private struct SuspectChip: View {
    var suspect: Suspect

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.crop.circle")
                .font(.title2)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(suspect.name).font(.headline)
                Text(suspect.role).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
