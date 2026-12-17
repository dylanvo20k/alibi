import SwiftUI

/// The night look: panels in the deep blues of the diorama at night, warm lamp light for the accent,
/// serif titles and monospaced file labels. Scene colours live in the scene's palette; these are the
/// panel colours that sit beside it. The app runs in dark appearance so system controls match.
enum Theme {
    /// Warm lamp amber: buttons, icons, the selected state.
    static let accent = Color(red: 0.95, green: 0.70, blue: 0.37)
    /// Text drawn on the accent.
    static let onAccent = Color(red: 0.10, green: 0.08, blue: 0.06)
    /// Alarm red for wrong answers and broken lies; readable on the night panels.
    static let alarm = Color(red: 1.0, green: 0.45, blue: 0.40)
    /// A muted green for confirmed findings.
    static let confirm = Color(red: 0.49, green: 0.82, blue: 0.62)

    /// Behind the scene and outside every panel.
    static let night = Color(red: 0.039, green: 0.051, blue: 0.122)
    /// The case panel and sheets.
    static let panel = Color(red: 0.071, green: 0.098, blue: 0.20)
    /// Cards and grouped rows on the panel.
    static let cardBackground = Color(red: 0.106, green: 0.137, blue: 0.251)
    /// Raised controls, input fields.
    static let raised = Color(red: 0.149, green: 0.188, blue: 0.353)

    static let suspectBubble = cardBackground
    static let playerBubble = Color(red: 0.247, green: 0.302, blue: 0.533)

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

    /// A card surface on the night panel.
    func cardStyle() -> some View {
        padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    /// Lists and forms on the night panel instead of the system grouped background.
    func nightPanelBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.panel)
    }
}

/// The main call to action on a night panel: lamp-amber fill, dark text.
struct ProminentLampButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
                .foregroundStyle(Theme.onAccent)
                .fontWeight(.semibold)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
    }
}

extension PrimitiveButtonStyle where Self == ProminentLampButtonStyle {
    static var lamp: ProminentLampButtonStyle { ProminentLampButtonStyle() }
}

/// The second action beside a lamp button: a raised night capsule with light text, the same height.
struct QuietLampButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietBody(configuration: configuration)
    }

    private struct QuietBody: View {
        var configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(.primary)
                .fontWeight(.semibold)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(minHeight: 50)
                .background(Theme.raised.opacity(configuration.isPressed ? 0.65 : 1), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.07)))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Capsule())
        }
    }
}

extension ButtonStyle where Self == QuietLampButtonStyle {
    static var quietLamp: QuietLampButtonStyle { QuietLampButtonStyle() }
}
