// Features/IntentsWidgets/App/IntentsWidgetsBridge.swift
// Connects the game to the system surfaces: publishes the case board for the widget and Spotlight
// whenever play changes, and applies links from Siri, Shortcuts, widget taps and Spotlight results.
import CoreSpotlight
import SwiftUI
import WidgetKit

extension View {
    /// Attach once, around the game root. No-op when the feature is off.
    func intentsAndWidgets(_ store: GameStore) -> some View {
        modifier(IntentsWidgetsBridge(store: store, enabled: IntentsWidgetsFeature.isEnabled))
    }
}

struct IntentsWidgetsBridge: ViewModifier {
    let store: GameStore
    let enabled: Bool
    @State private var router = IntentRouter.shared
    @State private var gallery = IntentsWidgetsFeature.showsGallery

    func body(content: Content) -> some View {
        if enabled {
            content
                .onOpenURL { url in
                    if let link = AlibiLink(url: url) { apply(link) }
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    if let link = CaseSpotlight.link(from: activity) { apply(link) }
                }
                .onChange(of: router.pending, initial: true) { _, _ in
                    if let link = router.take() { apply(link) }
                }
                .onChange(of: board, initial: true) { _, board in
                    publish(board)
                }
                .task {
                    AlibiShortcuts.updateAppShortcutParameters()
                    if let link = IntentsWidgetsFeature.launchLink { apply(link) }
                }
                .overlay {
                    if gallery {
                        WidgetGalleryView(live: board) { gallery = false }
                    }
                }
        } else {
            content
        }
    }

    /// The board as it stands, timestamp pinned so unchanged play compares equal.
    private var board: CaseBoardSnapshot {
        CaseBoardBuilder.snapshot(caseFile: store.caseFile, state: store.state, phase: store.phase,
                                  now: .distantPast)
    }

    private func publish(_ board: CaseBoardSnapshot) {
        var stamped = board
        stamped.updatedAt = .now
        guard BoardStore.shared.save(stamped) else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: CaseBoardWidgetKind.kind)
        let caseFile = store.caseFile ?? (try? CaseRepository().loadCase(id: IntentsWidgetsFeature.defaultCaseID))
        guard let caseFile else { return }
        let entries = CaseSpotlight.entries(caseFile: caseFile, board: board,
                                            collected: CaseSpotlight.collectedEvidence(in: store.state))
        Task { await CaseSpotlight.index(entries, caseID: caseFile.id) }
    }

    private func apply(_ link: AlibiLink) {
        let target = store.caseFile ?? (try? CaseRepository().loadCase(id: IntentsWidgetsFeature.defaultCaseID))
        let context = RouteContext(
            phase: store.phase, openCaseID: store.caseFile?.id, isClosed: store.state?.verdict != nil,
            suspects: Set(target?.suspects.map(\.id.rawValue) ?? []),
            evidence: Set(target?.evidence.map(\.id.rawValue) ?? []),
            defaultCaseID: IntentsWidgetsFeature.defaultCaseID)
        for step in RoutePlanner.plan(link, in: context) {
            switch step {
            case .startCase(let id): try? store.startCase(id: id)
            case .beginInvestigation: store.beginInvestigation()
            case .select(let suspect): store.select(suspect)
            case .fillDraft(let text): store.draft = text
            case .examine(let evidence): store.examine(evidence)
            case .showPeople:
                store.selectedSuspect = nil
                store.boardTab = .people
            }
        }
    }
}
