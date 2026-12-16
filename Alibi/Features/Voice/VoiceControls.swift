// Features/Voice/VoiceControls.swift
// The composer's voice controls and the modifier that speaks replies as they land.
import SwiftUI

/// Press and hold to ask out loud; let go to send. VoiceOver: activate once to start, again to send.
struct VoiceMicButton: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var director: VoiceDirector { VoiceDirector.shared }
    var suspect: SuspectID
    @State private var typedBefore = ""
    @State private var holding = false

    var body: some View {
        let enabled = store.canSendMove && store.selectedSuspect == suspect
        let active = holding || director.listening == .listening || director.listening == .starting
        Image(systemName: active ? "waveform.circle.fill" : "mic.circle")
            .font(.title)
            .foregroundStyle(active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(enabled ? .primary : .tertiary))
            .symbolEffect(.variableColor.iterative, isActive: active && !reduceMotion)
            .scaleEffect(active && !reduceMotion ? 1.18 : 1)
            .animation(reduceMotion ? nil : .snappy, value: active)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: 600, maximumDistance: 120, perform: {}) { pressing in
                guard enabled || !pressing else { return }
                pressing ? begin() : end()
            }
            .sensoryFeedback(.start, trigger: holding) { _, now in now }
            .accessibilityElement()
            .accessibilityLabel(active ? "Stop and send" : "Ask out loud")
            .accessibilityHint("Hold, say your question, then let go to send it.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { active ? end() : begin() }
            .disabled(!enabled)
    }

    private func begin() {
        guard !holding else { return }
        holding = true
        typedBefore = store.draft
        director.clearFailure()
        director.beginListening { heard in
            store.draft = VoiceScript.draft(typed: typedBefore, heard: heard, limit: GameStore.draftLimit)
        }
    }

    private func end() {
        guard holding else { return }
        holding = false
        Task {
            let heard = await director.endListening()
            guard !heard.isEmpty else { return }
            store.draft = VoiceScript.draft(typed: typedBefore, heard: heard, limit: GameStore.draftLimit)
            if store.selectedSuspect == suspect { store.send() }
        }
    }
}

/// Turns spoken replies on and off. Lives in the composer's status row.
struct VoiceRepliesToggle: View {
    private var director: VoiceDirector { VoiceDirector.shared }

    var body: some View {
        @Bindable var director = director
        Toggle(isOn: $director.repliesOn) {
            Label("Spoken Replies", systemImage: director.repliesOn ? "speaker.wave.2.fill" : "speaker.slash")
        }
        .toggleStyle(.button)
        .labelStyle(.iconOnly)
        .font(.footnote)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("Spoken replies")
    }
}

/// One line over the composer while dictating, or when the microphone could not start.
struct VoiceStatusLine: View {
    private var director: VoiceDirector { VoiceDirector.shared }

    var body: some View {
        switch director.listening {
        case .idle:
            EmptyView()
        case .starting, .listening:
            Label("Listening… let go to send", systemImage: "waveform")
                .font(.footnote)
                .foregroundStyle(Theme.accent)
                .accessibilityAddTraits(.updatesFrequently)
        case .failed(let message):
            Label(message, systemImage: "mic.slash")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

extension View {
    /// Speaks each new suspect reply aloud and stops when the conversation moves on.
    func voiceInterrogation() -> some View { modifier(VoiceInterrogationModifier()) }
}

private struct VoiceInterrogationModifier: ViewModifier {
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        if VoiceFeature.isEnabled {
            let director = VoiceDirector.shared
            let transcripts = store.state?.transcripts ?? [:]
            let count = transcripts.values.reduce(0) { $0 + $1.count }
            content
                .task { director.seed(transcripts) }
                .onChange(of: store.caseFile?.id) { _, _ in
                    director.stopSpeaking()
                    director.seed(store.state?.transcripts ?? [:])
                }
                .onChange(of: count) { old, new in
                    if new < old {
                        director.seed(store.state?.transcripts ?? [:])
                    } else {
                        director.transcriptsChanged(store.state?.transcripts ?? [:], caseFile: store.caseFile)
                    }
                }
                .onChange(of: store.selectedSuspect) { _, now in
                    if now != director.stage.speaker { director.stopSpeaking() }
                }
                .onChange(of: store.isAnswering) { _, now in if now { director.stopSpeaking() } }
                .onChange(of: store.phase) { _, _ in director.stopSpeaking() }
        } else {
            content
        }
    }
}
