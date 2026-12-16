import SwiftUI

/// The case text (primary) beside the starting evidence (secondary).
struct BriefingView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        NavigationStack {
            AdaptiveArrangement {
                VStack(alignment: .leading, spacing: 16) {
                    FileLabel("Briefing")
                    Text(store.caseFile?.title ?? "")
                        .caseTitleStyle(.largeTitle)
                    Text(store.caseFile?.briefing ?? "")
                        .font(.body)
                        .lineSpacing(3)
                    suspectsBlock
                }
            } secondary: {
                VStack(alignment: .leading, spacing: 12) {
                    FileLabel("Evidence on file")
                    ForEach(startingEvidence) { evidence in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(evidence.title).font(.headline)
                            Text(evidence.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .cardStyle()
                        .accessibilityElement(children: .combine)
                    }
                    Button(action: store.beginInvestigation) {
                        Label(isResuming ? "Back to the Investigation" : "Begin Investigation",
                              systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 8)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Briefing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isResuming {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: store.restart) {
                            Label("Close Case", systemImage: "xmark")
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: store.beginInvestigation) {
                        Label(isResuming ? "Resume" : "Begin", systemImage: "magnifyingglass")
                    }
                }
                .visibilityPriority(.high)
            }
        }
    }

    private var isResuming: Bool {
        guard let state = store.state else { return false }
        return state.transcripts.values.contains { !$0.isEmpty }
            || store.notebook.count > startingEvidence.count
    }

    private var startingEvidence: [Evidence] {
        store.caseFile?.evidence.filter(\.availableAtStart) ?? []
    }

    private var suspectsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            FileLabel("Persons of interest")
            ForEach(store.suspects) { suspect in
                VStack(alignment: .leading, spacing: 2) {
                    Text(suspect.name).font(.headline)
                    Text(suspect.role).font(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 8)
    }
}
