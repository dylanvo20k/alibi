import SwiftUI

/// The scene beside the panel. Regular width: `ArrangementView` with the split style, so scene and panel
/// sit on opposite sides of the fold (side by side when wide, stacked when half open) and neither crosses
/// it. Compact width: the scene alone; the panel is a bottom sheet owned by the shell.
///
/// Sibling of `AdaptiveArrangement`, without its `ScrollView`s: the scene must never scroll.
/// Navigation stays outside (HIG: keep navigation outside of arrangement views).
struct StageArrangement<Stage: View, Panel: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let stage: Stage
    private let panel: Panel
    /// Interrogation table (half-open device): always scene above, panel below.
    private let stacksVertically: Bool

    init(stacksVertically: Bool = false, @ViewBuilder stage: () -> Stage, @ViewBuilder panel: () -> Panel) {
        self.stacksVertically = stacksVertically
        self.stage = stage()
        self.panel = panel()
    }

    var body: some View {
        if sizeClass == .regular {
            ArrangementView {
                stage
            } secondary: {
                panel
            }
            .arrangementViewStyle(stacksVertically ? .split.axes(.vertical) : .split)
        } else {
            stage
        }
    }
}
