import SwiftUI

/// The restrained "case file" look: system components and text styles, an ink-red accent,
/// serif titles and monospaced file labels. No custom art.
enum Theme {
    /// Deep oxblood in light mode, a softer brick red in dark mode.
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.89, green: 0.45, blue: 0.40, alpha: 1)
            : UIColor(red: 0.58, green: 0.13, blue: 0.12, alpha: 1)
    })

    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let suspectBubble = Color(uiColor: .secondarySystemBackground)

    /// Upper bound for chat bubble width, about 34 em at body size. Scales with Dynamic Type.
    static let bubbleMaxWidth: CGFloat = 520
}

/// Small uppercase monospaced label, like a stamp on a folder tab ("CASE FILE", "EXHIBIT").
struct FileLabel: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.caption.monospaced().weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(.secondary)
    }
}

/// A rubber-stamp style outcome badge.
struct Stamp: View {
    var text: String
    var color: Color

    var body: some View {
        Text(text.uppercased())
            .font(.title3.monospaced().weight(.bold))
            .tracking(2)
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(color, lineWidth: 2.5))
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Serif headline used for case and screen titles.
    func caseTitleStyle(_ style: Font.TextStyle = .title) -> some View {
        font(.system(style, design: .serif).weight(.semibold))
    }

    /// A grouped card surface.
    func cardStyle() -> some View {
        padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }
}
