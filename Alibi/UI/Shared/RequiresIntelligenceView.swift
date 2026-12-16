import FoundationModels
import SwiftUI

/// Shown instead of the game in Release builds when the on-device model is unavailable.
/// Explains why and how to fix it, and calls `onAvailable` as soon as the model becomes available.
/// This is the one UI file allowed to import FoundationModels (README-agents rule 7).
struct RequiresIntelligenceView: View {
    var reason: ScriptedReason
    var onAvailable: @MainActor () -> Void

    @Environment(\.openURL) private var openURL
    @State private var didSignal = false

    init(reason: ScriptedReason, onAvailable: @escaping @MainActor () -> Void) {
        self.reason = reason
        self.onAvailable = onAvailable
    }

    var body: some View {
        // Reading `availability` in `body` subscribes to changes: the model is Observable.
        let isAvailable = SystemLanguageModel.default.isAvailable
        NavigationStack {
            AdaptiveArrangement {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: symbol)
                        .font(.largeTitle)
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                    Text(headline)
                        .caseTitleStyle(.title)
                    Text(explanation)
                        .font(.body)
                }
            } secondary: {
                VStack(alignment: .leading, spacing: 20) {
                    if !steps.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                                Label {
                                    Text(step)
                                } icon: {
                                    Text("\(index + 1)")
                                        .font(.subheadline.monospacedDigit().weight(.semibold))
                                }
                            }
                        }
                        .cardStyle()
                    }
                    if reason == .modelDownloading {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Waiting for the model. The game starts automatically when it's ready.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if reason == .intelligenceOff {
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        } label: {
                            Label("Open Settings", systemImage: "gear")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
            }
            .navigationTitle("Alibi")
        }
        .tint(Theme.accent)
        .task { signalIfAvailable(isAvailable) }
        .onChange(of: isAvailable) { _, now in signalIfAvailable(now) }
    }

    private func signalIfAvailable(_ available: Bool) {
        guard available, !didSignal else { return }
        didSignal = true
        onAvailable()
    }

    private var symbol: String {
        switch reason {
        case .modelDownloading: "arrow.down.circle"
        case .unsupportedLanguage: "globe"
        default: "apple.intelligence"
        }
    }

    private var headline: String {
        switch reason {
        case .deviceNotEligible: "This iPhone can't run Alibi"
        case .intelligenceOff: "Turn on Apple Intelligence"
        case .modelDownloading: "Getting the suspects ready"
        case .unsupportedLanguage: "Language not supported yet"
        case .forced: "Apple Intelligence required"
        }
    }

    private var explanation: String {
        switch reason {
        case .deviceNotEligible:
            "Every suspect in Alibi is played by Apple's on-device language model, which needs an iPhone that supports Apple Intelligence."
        case .intelligenceOff:
            "Every suspect in Alibi is played by Apple's on-device language model. It runs privately on your iPhone, but Apple Intelligence has to be on."
        case .modelDownloading:
            "Apple Intelligence is on, and the on-device model is still downloading. This can take a while on a new device; staying on Wi-Fi and power helps."
        case .unsupportedLanguage:
            "Alibi is in English, and the on-device model doesn't support your current language and region settings."
        case .forced:
            "Alibi needs Apple's on-device language model to play."
        }
    }

    private var steps: [String] {
        switch reason {
        case .intelligenceOff:
            ["Open Settings.", "Tap Apple Intelligence & Siri.", "Turn on Apple Intelligence, then come back here."]
        case .unsupportedLanguage:
            ["Open Settings > General > Language & Region.", "Set a language Apple Intelligence supports, such as English.", "Come back here."]
        default:
            []
        }
    }
}
