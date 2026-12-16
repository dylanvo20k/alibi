import SwiftUI

/// The app's root. Reads `GameStore` from the environment and routes
/// Home -> Briefing -> Investigation -> Verdict.
struct RootView: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        Group {
            switch store.phase {
            case .home:
                HomeView()
            case .briefing:
                BriefingView()
            case .investigation, .verdict:
                InvestigationView()
            }
        }
        .tint(Theme.accent)
        .animation(.default, value: store.phase)
    }
}
