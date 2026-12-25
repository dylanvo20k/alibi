import SwiftUI

/// What sits in the panel position for each phase. Regular width: the half of the arrangement beside the
/// scene. Compact width: the content of the one bottom sheet, which also hosts the examine card.
struct PanelHost: View {
    @Environment(GameStore.self) private var store
    @Environment(FrontDesk.self) private var desk
    /// Compact width shows the examine card here; regular width shows it over the scene.
    var hostsExamineCard: Bool
    /// The compact sheet rests at its lowest detent: after the reveal it shows the verdict's peek.
    var isPeeking = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Theme.panel)
            // Opened and closed only through the store: when a fold or rotation tears this host down, the
            // system's dismissal is ignored and the sheet comes back on the new host with its choices.
            .sheet(isPresented: Binding(get: { store.accusationOpen }, set: { _ in })) {
                AccusationSheet()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { store.accusationSheetHeight = $0 }
                    .presentationDetents([.medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .presentationBackground(Theme.panel)
                    .environment(store)
            }
            .overheardSheet()
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .title, .cabinet:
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
            if hostsExamineCard, isPeeking, desk.campaign.pendingWrongVerdict || store.isRevealComplete {
                VerdictPeek()
            } else if desk.campaign.pendingWrongVerdict {
                WrongCulpritPanel()
            } else if store.isRevealComplete {
                VerdictView()
            } else {
                RevealPanel()
            }
        }
    }
}
