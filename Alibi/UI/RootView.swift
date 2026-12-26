import SwiftUI

/// The app's root: one game shell for every phase, so the 3D stage is created once and phases only
/// change what it shows. The app runs in dark appearance to match the night scene.
struct RootView: View {
    @Environment(GameStore.self) private var store
    @State private var monologue = DetectiveMonologue()
    @State private var desk: FrontDesk?

    var body: some View {
        Group {
            if let desk, desk.storeID == ObjectIdentifier(store) {
                GameShellView()
                    .environment(desk)
            } else {
                Theme.night.ignoresSafeArea()
            }
        }
        .environment(monologue)
        .onAppear(perform: makeDesk)
        .onChange(of: ObjectIdentifier(store)) { _, _ in makeDesk() }
        .onChange(of: store.phase) { old, new in
            // A new game starts from the title or the cabinet (and leaving returns there): fresh hints.
            if old.isOutsideCase || new.isOutsideCase { monologue.reset() }
            if new.isOutsideCase { desk?.follow(isCabinet: new == .cabinet) }
        }
        .deviceFeatures()
        .modifier(ForcedLayout())
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
    }

    /// The front desk belongs to one store: a rebuilt environment (the gate passing) gets a new one.
    private func makeDesk() {
        guard desk?.storeID != ObjectIdentifier(store) else { return }
        desk = FrontDesk(campaign: StoreCampaign(store: store),
                         previewCases: FrontDeskLaunch.previewCases(store),
                         storeID: ObjectIdentifier(store))
        FrontDeskLaunch.apply(to: desk)
    }
}

/// Debug only: `-AlibiForceLayout split` or `stacked` overrides the size class, so both compositions
/// can be captured on any display (PLAN-3D 6.2). Release builds always follow the system.
private struct ForcedLayout: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "AlibiForceLayout") {
        case "split": content.environment(\.horizontalSizeClass, .regular)
        case "stacked": content.environment(\.horizontalSizeClass, .compact)
        default: content
        }
        #else
        content
        #endif
    }
}

/// Settings and the pause menu as sheets, and the More menu's "Restart the case?". The shell applies this on
/// every host that can be on top: on itself, inside the compact panel sheet, and inside the accusation sheet.
/// Only the topmost presentation can present, so exactly one of them is active at a time. Anything the shell
/// presents goes through here: a presentation hung on a host that is already presenting takes that host's
/// sheet down with it.
struct FrontSheets: ViewModifier {
    @Environment(FrontDesk.self) private var desk
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue
    var isActive: Bool
    /// The More menu's Restart Case is waiting for its answer. The shell owns the flag.
    var confirmsRestart: Binding<Bool> = .constant(false)

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: binding(\.isSettingsOpen)) {
                NavigationStack { SettingsView() }
                    .presentationBackground(Theme.panel)
                    .environment(desk)
                    .environment(store)
                    .environment(monologue)
                    .tint(Theme.accent)
            }
            .sheet(isPresented: binding(\.isPauseOpen)) {
                PauseMenu()
                    .presentationDetents([.medium, .large])
                    .presentationBackground(Theme.panel)
                    .environment(desk)
                    .environment(store)
                    .environment(monologue)
                    .tint(Theme.accent)
            }
            .confirmationDialog("Restart the case?", isPresented: restartBinding, titleVisibility: .visible) {
                Button("Restart", role: .destructive, action: desk.restartCase)
            } message: {
                Text("Your notebook and every conversation will be cleared.")
            }
    }

    private var restartBinding: Binding<Bool> {
        Binding(get: { isActive && confirmsRestart.wrappedValue }, set: { if !$0 { confirmsRestart.wrappedValue = false } })
    }

    private func binding(_ flag: ReferenceWritableKeyPath<FrontDesk, Bool>) -> Binding<Bool> {
        Binding(get: { isActive && desk[keyPath: flag] }, set: { if !$0 { desk[keyPath: flag] = false } })
    }
}

extension View {
    func frontSheets(isActive: Bool, confirmsRestart: Binding<Bool> = .constant(false)) -> some View {
        modifier(FrontSheets(isActive: isActive, confirmsRestart: confirmsRestart))
    }
}

/// Debug launch arguments for reviewing the front of house. Inert in Release builds.
///
/// - `-AlibiShowAllCases YES`: the pager also lists bundled cases whose diorama is not built, locked.
/// - `-AlibiFront cases|settings|pause`: opens on the case select, or with Settings or the pause menu up
///   (pause with `-AlibiAutoplay`, once a case is open).
@MainActor
enum FrontDeskLaunch {
    static func previewCases(_ store: GameStore) -> [CaseFile] {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "AlibiShowAllCases") ? store.catalogCases() : []
        #else
        []
        #endif
    }

    static func apply(to desk: FrontDesk?) {
        #if DEBUG
        guard let desk else { return }
        switch UserDefaults.standard.string(forKey: "AlibiFront") {
        case "cases": desk.openCases()
        case "settings": desk.isSettingsOpen = true
        case "pause": desk.isPauseOpen = true
        default: break
        }
        if let id = UserDefaults.standard.string(forKey: "AlibiFrontCase") { desk.browsedCaseID = id }
        #endif
    }
}
