import SwiftUI
import UIKit

/// What sits in the panel position for each phase. Regular width: the half of the arrangement beside the
/// scene. Compact width: the content of the one bottom sheet, which also hosts the examine card.
struct PanelHost: View {
    @Environment(GameStore.self) private var store
    @Environment(FrontDesk.self) private var desk
    @Environment(DetectiveMonologue.self) private var monologue
    /// Compact width shows the examine card here; regular width shows it over the scene.
    var hostsExamineCard: Bool
    /// The compact sheet rests at its lowest detent: after the reveal it shows the verdict's peek.
    var isPeeking = false
    /// The shell's "Restart the case?" flag, for the accusation sheet to ask on while it is on top.
    var confirmsRestart: Binding<Bool> = .constant(false)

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
                    // The toolbar stays in reach behind this sheet, and this sheet is then the one on top.
                    .frontSheets(isActive: true, confirmsRestart: confirmsRestart)
                    .environment(store)
                    .environment(desk)
                    .environment(monologue)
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

// MARK: - The compact panel's sheet

extension View {
    /// The compact panel's sheet: up exactly while `isPresented` is true, and never lost. Only the shell opens
    /// and closes it (the player cannot swipe it away). If the system takes it down anyway while it should be
    /// up, it is presented again a moment later:
    ///
    /// - a dismissal the system reports clears the binding at once and sets it again after `restoreDelay`;
    /// - one it does not report is seen because the sheet's own view has left the window: after `grace` the
    ///   binding is cleared and set again, and this repeats until the view is back in a window.
    ///
    /// Debug builds: `-AlibiDropPanelSheet YES` takes the sheet down once, for the test that it comes back.
    func keptSheet<Sheet: View>(isPresented: Bool, @ViewBuilder content: @escaping () -> Sheet) -> some View {
        modifier(KeptSheet(isPresented: isPresented, sheet: content))
    }
}

/// What the kept sheet's watch sees, and what it does about it when nothing changes in the meantime.
struct PanelSheetWatch: Hashable, Sendable {
    /// The shell wants the sheet up.
    var wanted: Bool
    /// The binding is held down until the sheet is presented again.
    var lost: Bool
    /// The sheet's content is in a window.
    var shown: Bool

    /// A sheet's dismissal has run its course by then, so presenting again is not refused.
    static let restoreDelay: Duration = .milliseconds(600)
    /// Longer than a presentation takes to put its view in the window (0.9 s was measured as a case opens).
    static let grace: Duration = .seconds(2)

    /// The next value of `lost`, and how long to wait before setting it. Nil when all is as it should be.
    var remedy: (after: Duration, lost: Bool)? {
        guard wanted else { return lost ? (.zero, false) : nil }
        if lost { return (Self.restoreDelay, false) }
        return shown ? nil : (Self.grace, true)
    }
}

private struct KeptSheet<Sheet: View>: ViewModifier {
    var isPresented: Bool
    var sheet: () -> Sheet
    @State private var isLost = false
    /// The sheet's views that are in a window now: one while it is on screen, none otherwise.
    @State private var inWindow: Set<UUID> = []

    func body(content: Content) -> some View {
        let watch = PanelSheetWatch(wanted: isPresented, lost: isLost, shown: !inWindow.isEmpty)
        content
            .sheet(isPresented: Binding(get: { isPresented && !isLost }, set: { if !$0, isPresented { isLost = true } })) {
                sheet().background {
                    WindowWatch(inWindow: $inWindow)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .task(id: watch) {
                guard let remedy = watch.remedy else { return }
                try? await Task.sleep(for: remedy.after)
                if !Task.isCancelled { isLost = remedy.lost }
            }
    }
}

/// Keeps `inWindow` to the views of its kind that are in a window: a sheet's content holds one, so the set is
/// empty exactly while the sheet is not on screen. Each view reports under its own name, so a late word from
/// a sheet that has gone cannot be taken for the sheet that replaced it.
private struct WindowWatch: UIViewRepresentable {
    @Binding var inWindow: Set<UUID>

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        view.report = { [binding = $inWindow] id, isIn in
            if isIn { binding.wrappedValue.insert(id) } else { binding.wrappedValue.remove(id) }
        }
    }

    static func dismantleUIView(_ view: Probe, coordinator: ()) {
        view.say(false)
    }

    final class Probe: UIView {
        let id = UUID()
        var report: ((UUID, Bool) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            say(nil)
            #if DEBUG
            dropOnceIfAsked()
            #endif
        }

        /// Reports after the update that moved the view: where it is by then, or `fixed` when the view is going.
        func say(_ fixed: Bool?) {
            let id = id, report = report
            Task { @MainActor [weak self] in
                report?(id, fixed ?? (self?.window != nil))
            }
        }

        #if DEBUG
        private static var hasDropped = false

        /// `-AlibiDropPanelSheet YES`: eight seconds after the sheet first shows, takes it down behind the
        /// shell's back, once, so a test can watch it come back.
        private func dropOnceIfAsked() {
            guard window != nil, !Self.hasDropped, UserDefaults.standard.bool(forKey: "AlibiDropPanelSheet") else { return }
            Self.hasDropped = true
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(8))
                var responder: UIResponder? = self
                while let current = responder, !(current is UIViewController) { responder = current.next }
                (responder as? UIViewController)?.presentingViewController?.dismiss(animated: true)
            }
        }
        #endif
    }
}
