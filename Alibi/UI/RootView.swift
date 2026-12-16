import SwiftUI

/// The app's root: one game shell for every phase, so the 3D stage is created once and phases only
/// change what it shows. The app runs in dark appearance to match the night scene.
struct RootView: View {
    var body: some View {
        GameShellView()
            .modifier(ForcedLayout())
            .modifier(DailyCaseRecorder())
            .preferredColorScheme(.dark)
            .tint(Theme.accent)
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
