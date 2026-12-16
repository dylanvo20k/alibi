import SwiftUI

/// What sits in the panel position for each phase. Regular width: the half of the arrangement beside the
/// scene. Compact width: the content of the one bottom sheet, which also hosts the examine card.
struct PanelHost: View {
    @Environment(GameStore.self) private var store
    /// Compact width shows the examine card here; regular width shows it over the scene.
    var hostsExamineCard: Bool
    /// The half-open interrogation table replaces the case panel during the investigation.
    var showsTable = false

    var body: some View {
        @Bindable var store = store
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Theme.panel)
            .sheet(isPresented: $store.accusationOpen) {
                AccusationSheet()
                    .presentationDetents([.medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .presentationBackground(Theme.panel)
                    .environment(store)
            }
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .home:
            ScrollView {
                HomeCard().padding()
            }
        case .briefing:
            ScrollView {
                BriefingCard().padding()
            }
        case .investigation:
            if showsTable {
                InterrogationTable()
            } else if hostsExamineCard, let evidence = store.examining {
                ScrollView {
                    ExamineCard(evidence: evidence, floating: false)
                        .padding()
                }
            } else {
                CasePanel()
            }
        case .verdict:
            if store.isRevealComplete {
                VerdictView()
            } else {
                RevealPanel()
            }
        }
    }
}
