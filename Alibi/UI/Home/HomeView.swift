import SwiftUI

struct HomeView: View {
    @Environment(GameStore.self) private var store
    @State private var cases: [CaseFile] = []
    @State private var loadError: String?

    var body: some View {
        NavigationStack {
            AdaptiveArrangement {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Every suspect has a story. Question them, catch the lies, and name who did it.")
                        .font(.title3)
                    if case .scripted(let reason) = store.mode {
                        ModeNoticeView(reason: reason)
                    }
                }
            } secondary: {
                VStack(alignment: .leading, spacing: 16) {
                    FileLabel("Open cases")
                    if cases.isEmpty {
                        ContentUnavailableView("No cases found", systemImage: "folder",
                                               description: Text("The case files couldn't be loaded."))
                    }
                    ForEach(cases) { file in
                        CaseCard(caseFile: file) { start(file.id) }
                    }
                }
            }
            .navigationTitle("Alibi")
            .background(Color(uiColor: .systemGroupedBackground))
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
    var onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FileLabel("Case file")
            Text(caseFile.title)
                .caseTitleStyle(.title2)
            Text(firstSentence(of: caseFile.briefing))
                .font(.body)
                .foregroundStyle(.secondary)
            Text("\(caseFile.suspects.count) suspects · \(caseFile.questionsPerSuspect) questions each")
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
            Button(action: onStart) {
                Label("Open Case", systemImage: "folder.badge.person.crop")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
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
