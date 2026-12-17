// UI/Voice/VoiceSettings.swift
// Settings section: Ask Out Loud (SF7, opt-in, D10). Turning it on is the only moment the app asks for
// the microphone. Absent where on-device transcription is unsupported. Owned by DEV.
// UI slot (PLAN-GAME 8.2): the settings screen hosts it inside its `Form`.
import SwiftUI
import UIKit

struct VoiceSettings: View {
    @Environment(GameStore.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        let voice = store.features.voice
        if voice.showsSettings {
            Section {
                Toggle(isOn: Binding(get: { voice.isEnabled }, set: { on in Task { await voice.setEnabled(on) } })) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ask Out Loud")
                            Text("Hold the microphone in the question bar and speak.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "mic.fill").foregroundStyle(Theme.accent)
                    }
                }
                .disabled(isPreparing(voice.availability))
                status(voice)
            } header: {
                Text("Voice Questions")
            } footer: {
                footer(voice)
            }
            .task { await voice.refreshAvailability() }
        }
    }

    @ViewBuilder private func status(_ voice: VoiceModel) -> some View {
        switch voice.availability {
        case .preparing(let progress):
            VStack(alignment: .leading, spacing: 6) {
                Text("Getting speech recognition ready…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let progress {
                    ProgressView(value: progress).tint(Theme.accent)
                } else {
                    ProgressView().frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityElement(children: .combine)
        case .denied where !voice.isEnabled:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Label("Allow the Microphone in Settings", systemImage: "gear")
            }
        case .modelMissing:
            Button {
                Task { await voice.setEnabled(true) }
            } label: {
                Label("Try Again", systemImage: "arrow.clockwise")
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder private func footer(_ voice: VoiceModel) -> some View {
        switch voice.availability {
        case .denied:
            Text("Alibi needs the microphone to hear your questions. You can allow it in Settings.")
        case .modelMissing:
            Text(VoiceFailure.modelUnavailable.message)
        default:
            Text("Your voice is turned into text on this iPhone while you hold the button. Nothing is recorded, kept or sent.")
        }
    }

    private func isPreparing(_ availability: VoiceAvailability) -> Bool {
        if case .preparing = availability { return true }
        return false
    }
}
