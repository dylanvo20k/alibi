import SwiftUI

/// All the text of the investigation in one panel: Talk, Notebook and People. The other side of the fold
/// in regular width; a bottom sheet in compact width, whose 96 pt peek shows just the header.
struct CasePanel: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 0) {
            PanelHeader()
                .padding(.horizontal)
                .padding(.top, 14)
                .padding(.bottom, 10)
            Picker("Case panel", selection: $store.boardTab) {
                Text("Talk").tag(GameStore.BoardTab.talk)
                Text("Notebook (\(store.notebook.count))").tag(GameStore.BoardTab.notebook)
                Text("People").tag(GameStore.BoardTab.people)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.bottom, 8)
            Divider()
            // minHeight 0 and clipping let the tab content shrink below its insets (pressure meter, composer)
            // at the 96 pt peek, so the header and tabs stay in view instead of being pushed off the top.
            content
                .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
                .clipped()
        }
        .background(Theme.panel)
    }

    @ViewBuilder private var content: some View {
        switch store.boardTab {
        case .talk:
            if let suspect = store.selectedSuspect {
                InterrogationView(suspect: suspect)
                    .id(suspect)
            } else {
                ContentUnavailableView {
                    Label("Choose someone to question", systemImage: "person.2")
                } description: {
                    Text("Tap a figure in the scene, or pick a name under People.")
                } actions: {
                    Button("Show People") { store.boardTab = .people }
                        .buttonStyle(.bordered)
                }
            }
        case .notebook:
            NotebookView()
                .nightPanelBackground()
        case .people:
            PeopleTab()
        }
    }
}

/// The lines that stay visible at the sheet's peek: who you are talking to and what they last said.
private struct PanelHeader: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // At accessibility sizes the count moves under the title, so the title gets the full width.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !typeSize.isAccessibilitySize { Spacer() }
                Text(trailing)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(line)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if let id = store.selectedSuspect { return store.name(of: id) }
        return store.caseFile?.title ?? "Case"
    }

    private var trailing: String {
        if let id = store.selectedSuspect { return "\(store.questionsLeft(for: id)) left" }
        let progress = store.evidenceProgress
        return "Evidence \(progress.found)/\(progress.total)"
    }

    private var line: String {
        guard let id = store.selectedSuspect else {
            let progress = store.evidenceProgress
            if progress.total > 0, progress.found == progress.total {
                return "Every clue found. Now question them."
            }
            return "Tap a figure to question them, or anything that glints to examine it."
        }
        if store.answeringSuspect == id {
            let text = store.streamingText ?? ""
            return text.isEmpty ? "\(store.name(of: id)) is thinking…" : text
        }
        if let last = store.transcript(for: id).last(where: { $0.author != .player }) {
            return last.text
        }
        return store.suspect(id)?.role ?? ""
    }
}
