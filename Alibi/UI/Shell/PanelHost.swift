import SwiftUI

/// What sits in the panel position for each phase. Regular width: the half of the arrangement beside the
/// scene. Compact width: the content of the one bottom sheet, which also hosts the examine card.
struct PanelHost: View {
    @Environment(GameStore.self) private var store
    @Environment(FrontDesk.self) private var desk
    /// Compact width shows the examine card here; regular width shows it over the scene.
    var hostsExamineCard: Bool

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
            .overheardSheet()
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .home:
            FrontOfHousePanel()
        case .briefing:
            ScrollView {
                BriefingCard().padding()
            }
        case .investigation:
            if hostsExamineCard, let evidence = store.examining {
                ScrollView {
                    ExamineCard(evidence: evidence, floating: false)
                        .padding()
                }
            } else {
                CasePanel()
            }
        case .verdict:
            if desk.campaign.pendingWrongVerdict {
                WrongCulpritPanel()
            } else if store.isRevealComplete {
                VerdictView()
            } else {
                RevealPanel()
            }
        }
    }
}
