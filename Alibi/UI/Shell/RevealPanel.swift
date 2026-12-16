import SwiftUI

/// One line per reveal beat while the camera tells what happened, with a way to skip to the verdict.
struct RevealPanel: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FileLabel("The reveal")
            Text(caption)
                .caseTitleStyle(.title3)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
            Button(action: store.skipReveal) {
                Label("Skip to the Verdict", systemImage: "forward.end")
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.panel)
        .animation(.default, value: store.revealBeat)
    }

    private var caption: String {
        let accused = store.accusationCulprit.map { store.name(of: $0) } ?? "The accused"
        switch store.revealBeat ?? .restored {
        case .accused: return "You named \(accused)."
        case .archive: return "Down in the archive, a box of star charts…"
        case .lensFound: return DailyCaseFeature.foundCaption(for: store.caseFile) ?? "The Halley Lens, safe all along."
        case .restored:
            let culprit = store.caseFile.map { store.name(of: $0.solution.culprit) } ?? "the culprit"
            return "Back where it belongs. It was \(culprit)."
        }
    }
}
