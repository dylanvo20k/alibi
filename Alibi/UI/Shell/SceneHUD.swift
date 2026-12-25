import SwiftUI

/// Small chips over the scene: evidence found, the first hint, and what the judge is doing.
/// Top-leading and inside the safe area, clear of the outer display's camera housing on the right.
struct SceneHUD: View {
    @Environment(GameStore.self) private var store
    @Environment(FrontDesk.self) private var desk
    @State private var overdue = false

    /// After this long with clues still missing, the counter starts to pulse (PLAN-3D 1.5).
    static let nudgeAfter: Duration = .seconds(120)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CoachBanner()
            DarkRoomsTip()
            if store.phase == .investigation {
                let progress = store.evidenceProgress
                let missing = progress.found < progress.total
                Chip(systemImage: missing ? "magnifyingglass" : "checkmark.seal.fill",
                     text: "Evidence \(progress.found)/\(progress.total)",
                     emphasized: missing && overdue)
                    .accessibilityLabel("Evidence found: \(progress.found) of \(progress.total)")
                    // The one place the count shows (the panel no longer repeats it): UI tests find it here.
                    .accessibilityIdentifier("Evidence \(progress.found)/\(progress.total)")
                if progress.found == 0, store.examining == nil, store.selectedSuspect == nil, desk.campaign.hints,
                   store.features.meta.step(caseFile: store.caseFile) == nil, !store.showsDarkRoomsTip {
                    Chip(systemImage: "hand.tap", text: "Tap anything that glints", emphasized: false)
                }
                OverheardChip()
                FaceToFaceBanner()
                if store.isJudging {
                    Chip(systemImage: "scalemass",
                         text: store.accusationCulprit != nil ? "The judge is weighing your case…" : "Comparing statements…",
                         emphasized: false)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
        }
        .task(id: store.caseFile?.id) {
            overdue = false
            try? await Task.sleep(for: Self.nudgeAfter)
            if !Task.isCancelled { overdue = true }
        }
    }
}

private struct Chip: View {
    var systemImage: String
    var text: String
    var emphasized: Bool

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(emphasized ? Theme.onAccent : .primary)
            .background(emphasized ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.panel.opacity(0.85)),
                        in: Capsule())
            .symbolEffect(.pulse, isActive: emphasized)
            .accessibilityElement(children: .combine)
    }
}
