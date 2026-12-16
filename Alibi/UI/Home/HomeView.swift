import SwiftUI

/// The title card over the night exterior: the game's promise, the case to open, the mode notice.
/// In regular width it fills the panel half; in compact width it floats at the bottom of the scene.
struct HomeCard: View {
    @Environment(GameStore.self) private var store
    /// Floating over the scene on a narrow display: shorter copy, the mode notice as one line.
    var compact = false
    @State private var cases: [CaseFile] = []
    @State private var loadError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Alibi")
                    .caseTitleStyle(.largeTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(compact ? "Search the scene, catch the lies, name who did it."
                             : "Every suspect has a story. Search the scene, question them, catch the lies, and name who did it.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if cases.isEmpty {
                ContentUnavailableView("No cases found", systemImage: "folder",
                                       description: Text("The case files couldn't be loaded."))
            }
            if DailyCaseFeature.isEnabled() {
                DailyCaseCard(compact: compact)
            }
            ForEach(cases) { file in
                CaseCard(caseFile: file, compact: compact) { start(file.id) }
            }
            if case .scripted(let reason) = store.mode {
                if compact {
                    Label(ModeNoticeView(reason: reason).message, systemImage: "text.book.closed")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ModeNoticeView(reason: reason)
                }
            }
        }
        .task { cases = store.availableCases() }
        .alert("Couldn't open the case", isPresented: Binding(
            get: { loadError != nil }, set: { if !$0 { loadError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(loadError ?? "")
        }
    }

    private func start(_ id: String) {
        do { try store.startCase(id: id) } catch { loadError = error.localizedDescription }
    }
}

private struct CaseCard: View {
    var caseFile: CaseFile
    var compact: Bool
    var onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FileLabel("Case file")
            Text(caseFile.title)
                .caseTitleStyle(.title2)
            if !compact {
                Text(firstSentence(of: caseFile.briefing))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text("\(caseFile.suspects.count) suspects · \(caseFile.evidence.count) clues to find · \(caseFile.questionsPerSuspect) questions each")
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
            Button(action: onStart) {
                Label("Open Case", systemImage: "folder.badge.person.crop")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.lamp)
            .controlSize(.large)
            .padding(.top, 4)
        }
        .cardStyle()
    }

    private func firstSentence(of text: String) -> String {
        guard let end = text.firstIndex(where: { ".!?".contains($0) }) else { return text }
        return String(text[...end])
    }
}
