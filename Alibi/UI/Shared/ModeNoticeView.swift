import SwiftUI

/// One-time explanation shown on Home when suspects are scripted rather than live (PLAN 5).
struct ModeNoticeView: View {
    var reason: ScriptedReason

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text("Scripted edition").font(.subheadline.weight(.semibold))
                Text(message).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "text.book.closed")
                .foregroundStyle(Theme.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    var message: String { Self.message(for: reason) }

    /// The one sentence that says why suspects are scripted. The title and Settings both use it.
    static func message(for reason: ScriptedReason) -> String {
        switch reason {
        case .deviceNotEligible:
            "This device can't run the on-device model. You're playing the scripted edition."
        case .intelligenceOff:
            "Turn on Apple Intelligence in Settings to question live suspects. Until then, you're playing the scripted edition."
        case .modelDownloading:
            "The model is still downloading. You're playing the scripted edition for now."
        case .unsupportedLanguage:
            "The on-device model doesn't support your device language yet. You're playing the scripted edition."
        case .forced:
            "Suspects follow a fixed script in this build."
        }
    }
}
