import SwiftUI

/// Wraps the single-player shell. When a two-detective match is running it takes over the screen:
/// split halves on a wide display, pass-and-play on a narrow one. Branches on size class only.
struct HotseatRootView: View {
    @Environment(GameStore.self) private var store
    @State private var controller = HotseatController()

    var body: some View {
        Group {
            if HotseatFeature.isEnabled, controller.isActive {
                HotseatMatchView()
            } else {
                GameShellView()
            }
        }
        .environment(controller)
        .task { await autostart() }
    }

    private func autostart() async {
        guard HotseatFeature.isEnabled, HotseatFeature.autostart, !controller.isActive,
              let caseID = store.availableCases().first?.id
        else { return }
        #if DEBUG
        if let step = HotseatFeature.demoStep {
            await HotseatDemo.run(controller, caseID: caseID, step: step)
            return
        }
        #endif
        try? controller.begin(caseID: caseID, style: .turns)
    }
}

/// Picks the composition for the current width and keeps the match's style in step with it.
struct HotseatMatchView: View {
    @Environment(HotseatController.self) private var controller
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var style: HotseatStyle { sizeClass == .regular ? .simultaneous : .turns }

    var body: some View {
        Group {
            switch style {
            case .simultaneous: HotseatSplitView()
            case .turns: HotseatTurnView()
            }
        }
        .background(Theme.night)
        .onAppear { controller.setStyle(style) }
        .onChange(of: style) { _, now in controller.setStyle(now) }
    }
}

/// The entry point on the title card.
struct HotseatHomeButton: View {
    @Environment(HotseatController.self) private var controller: HotseatController?
    var caseID: String
    @State private var failure: String?

    var body: some View {
        if HotseatFeature.isEnabled, let controller {
            Button {
                do {
                    try controller.begin(caseID: caseID, style: .turns)
                } catch {
                    failure = error.localizedDescription
                }
            } label: {
                Label("Two Detectives", systemImage: "person.2.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityHint("Race a friend on the same case. First correct accusation wins.")
            .alert("Couldn't open the case", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
        }
    }
}

extension Detective {
    /// Detective 1 carries the lamp amber, detective 2 a moonlit blue.
    var tint: Color {
        switch self {
        case .one: Theme.accent
        case .two: Color(red: 0.55, green: 0.78, blue: 0.98)
        }
    }

    var systemImage: String {
        switch self {
        case .one: "1.circle.fill"
        case .two: "2.circle.fill"
        }
    }
}
