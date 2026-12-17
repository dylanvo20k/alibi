import SwiftUI

/// The case text and the persons of interest, over the camera's flight into the briefing room.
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
            Text(Self.searchLine(store.caseFile))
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

    /// True once the investigation has begun, so the card reads as a review (QA-12).
    var isResuming: Bool { Self.isResuming(store) }

    static func isResuming(_ store: GameStore) -> Bool {
        guard let state = store.state else { return false }
        if store.features.meta.investigationBegun, store.features.meta.caseID == store.caseFile?.id { return true }
        let atStart = store.caseFile?.evidence.filter(\.availableAtStart).count ?? 0
        return state.transcripts.values.contains { !$0.isEmpty } || state.notebook.count > atStart
    }

    /// "Search Pinecrest Observatory for 5 clues. Tap anything that glints, then take it for your notebook."
    nonisolated static func searchLine(_ caseFile: CaseFile?) -> String {
        let clues = caseFile?.evidence.count ?? 0
        var place = caseFile?.meta.location ?? ""
        if place.isEmpty { place = "the scene" }
        if place.hasPrefix("The ") { place = "the " + place.dropFirst(4) }
        let count = clues == 1 ? "1 clue" : "\(clues) clues"
        return "Search \(place) for \(count). Tap anything that glints, then take it for your notebook."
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
