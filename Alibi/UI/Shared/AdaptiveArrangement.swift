import SwiftUI

/// Two-part content (for example text and evidence) laid out for the current width.
///
/// - Compact width (outer display, iPhone portrait): one scrolling column, primary then secondary.
/// - Regular width (inner display): `ArrangementView` with the split style, so the halves sit side by
///   side when wide, stack when tall, and each stays clear of the fold when the device is partially open.
///
/// Navigation containers stay outside (HIG: keep navigation outside of arrangement views).
struct AdaptiveArrangement<Primary: View, Secondary: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let primary: Primary
    private let secondary: Secondary

    init(@ViewBuilder primary: () -> Primary, @ViewBuilder secondary: () -> Secondary) {
        self.primary = primary()
        self.secondary = secondary()
    }

    var body: some View {
        if sizeClass == .regular {
            ArrangementView {
                ScrollView { column(primary) }
            } secondary: {
                ScrollView { column(secondary) }
            }
            .arrangementViewStyle(.split)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    primary
                    secondary
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func column(_ content: some View) -> some View {
        VStack(alignment: .leading, spacing: 20) { content }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
