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

/// The lines that stay visible at the sheet's peek: who you are talking to and what they last said. With
/// nobody selected it is the case's title and what to do next; the evidence count stays on the scene's chip.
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
                if let trailing {
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Text(trailing)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let guidance {
                GuidanceLine(variants: guidance)
            } else {
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if let id = store.selectedSuspect { return store.name(of: id) }
        return store.caseFile?.title ?? "Case"
    }

    /// Questions left with the selected suspect. Nothing otherwise: the scene's chip counts the evidence.
    private var trailing: String? {
        store.selectedSuspect.map { "\(store.questionsLeft(for: $0)) left" }
    }

    /// With nobody selected: what to do next, longest wording first.
    private var guidance: [String]? {
        guard store.selectedSuspect == nil else { return nil }
        let progress = store.evidenceProgress
        return PanelGuidance.variants(found: progress.found, total: progress.total)
    }

    private var line: String {
        guard let id = store.selectedSuspect else { return "" }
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

/// What the collapsed panel says while nobody is selected. Each list runs from the full sentence to its
/// shortest form; the panel shows the first that fits on its one line, so the line is never cut short.
enum PanelGuidance {
    static let searching = [
        "Tap a figure to question them, or anything that glints to examine it.",
        "Tap a figure to question them, or a glint to examine it.",
        "Tap a figure, or anything that glints.",
        "Tap a figure or a glint.",
    ]
    static let allFound = ["Every clue found. Now question them.", "Every clue found."]

    static func variants(found: Int, total: Int) -> [String] {
        total > 0 && found == total ? allFound : searching
    }
}

/// One line of guidance: the first wording that fits the width. Only the last may shrink, and only when even
/// it is too wide (the largest text sizes on the narrowest panel).
private struct GuidanceLine: View {
    var variants: [String]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(variants.dropLast(), id: \.self) { text in
                Text(text).lineLimit(1).fixedSize()
            }
            Text(variants.last ?? "")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        // VoiceOver always hears the full sentence.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(variants.first ?? "")
    }
}
