import SwiftUI

/// The main game screen: case board beside the interrogation.
///
/// `NavigationSplitView` is the container the HIG names for iPhone Duo: two columns sized around the
/// fold on the inner display, one collapsed stack on the outer display. All state lives in `GameStore`,
/// so folding or unfolding mid-conversation keeps the suspect, draft and transcript.
struct InvestigationView: View {
    @Environment(GameStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showAccusation = false
    @State private var showNotebook = false
    @State private var confirmRestart = false

    var body: some View {
        NavigationSplitView {
            CaseBoardView()
                .navigationTitle(store.caseFile?.title ?? "Case")
                .toolbar {
                    if sizeClass == .compact {
                        accuseItem
                        overflowMenu
                    }
                }
        } detail: {
            detail
                .toolbar {
                    accuseItem
                    if sizeClass == .compact && store.selectedSuspect != nil {
                        ToolbarItem(placement: .secondaryAction) {
                            Button { showNotebook = true } label: {
                                Label("Notebook", systemImage: "book.closed")
                            }
                        }
                    }
                    overflowMenu
                }
        }
        .sheet(isPresented: $showAccusation) {
            AccusationSheet()
                .environment(store)
        }
        .sheet(isPresented: $showNotebook) {
            NavigationStack {
                NotebookView(onPresented: { showNotebook = false })
                    .navigationTitle("Notebook")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button { showNotebook = false } label: {
                                Label("Done", systemImage: "checkmark")
                            }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .environment(store)
        }
        .onChange(of: sizeClass) { _, now in
            // The notebook sheet exists only in compact width; in regular width it is in the sidebar.
            if now == .regular && showNotebook {
                showNotebook = false
                store.boardTab = .notebook
            }
        }
        .confirmationDialog("Restart the case?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Restart", role: .destructive, action: store.restart)
        } message: {
            Text("Your notebook and every conversation will be cleared.")
        }
        .overlay {
            if store.isJudging && store.phase != .verdict && !showAccusation {
                JudgingOverlay()
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { store.phase == .verdict },
            set: { if !$0 { store.restart() } })
        ) {
            VerdictView()
                .environment(store)
        }
    }

    @ViewBuilder private var detail: some View {
        if let suspect = store.selectedSuspect {
            InterrogationView(suspect: suspect)
                .id(suspect)
        } else {
            ContentUnavailableView {
                Label("Choose someone to question", systemImage: "person.2")
            } description: {
                Text("Pick a suspect from the case board. Pin anything useful to your notebook.")
            }
        }
    }

    private var accuseItem: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button { showAccusation = true } label: {
                Label("Accuse", systemImage: "hand.point.right")
            }
            .disabled(store.isJudging || store.state?.verdict != nil)
        }
        .visibilityPriority(.high)
    }

    private var overflowMenu: some ToolbarContent {
        ToolbarOverflowMenu {
            Button(action: store.reviewBriefing) {
                Label("Case Briefing", systemImage: "doc.richtext")
            }
            Button(role: .destructive) { confirmRestart = true } label: {
                Label("Restart Case", systemImage: "arrow.counterclockwise")
            }
        }
    }
}

private struct JudgingOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.2).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                Text("The judge is weighing your case…")
                    .font(.headline)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
