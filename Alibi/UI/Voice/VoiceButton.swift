// UI/Voice/VoiceButton.swift
// Composer, leading: ask out loud (SF7). Absent unless the setting is on and transcription is ready.
// Owned by DEV. UI slot (PLAN-GAME 8.2): the host view calls it and lays out correctly while it is empty.
//
// One gesture, three ways to use it, each with a twin:
// - hold, speak, let go: the words stay in the question field to review (Send sends them);
// - hold, speak, slide up, let go: sends at once;
// - tap to start, tap again to stop (also the VoiceOver action; "Stop and Send" is a named action).
import SwiftUI

struct VoiceButton: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        let voice = store.features.voice
        if voice.showsButton, let suspect = store.selectedSuspect {
            VoiceHoldButton(voice: voice, suspect: suspect)
        }
    }
}

private struct VoiceHoldButton: View {
    @Environment(GameStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let voice: VoiceModel
    let suspect: SuspectID

    /// A press shorter than this, without moving, is a tap: listening stays on until the next tap.
    private static let tapDuration: TimeInterval = 0.35
    /// Slide this far up while holding to send on release.
    private static let sendDistance: CGFloat = 56

    @State private var pressStart: Date?
    @State private var startedByThisPress = false
    @State private var latched = false
    @State private var sendArmed = false
    @State private var finishing = false

    private var enabled: Bool { store.canSendMove && store.selectedSuspect == suspect }
    private var active: Bool { voice.state.isActive }

    var body: some View {
        disc
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .highPriorityGesture(press, including: enabled ? .all : .none)
            .opacity(enabled ? 1 : 0.4)
            .overlay(alignment: .bottomLeading) { caption }
            .sensoryFeedback(.start, trigger: active) { _, now in now }
            .sensoryFeedback(.impact(weight: .light), trigger: sendArmed) { _, now in now }
            .sensoryFeedback(.warning, trigger: voice.failure) { _, now in now != nil }
            .accessibilityElement()
            .accessibilityLabel(active ? "Stop listening" : "Ask out loud")
            .accessibilityValue(active ? voice.transcript.text : "")
            .accessibilityHint(active ? "Stops and leaves your question to review."
                                      : "Starts listening. Say your question, then activate again to stop.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(active ? .updatesFrequently : [])
            .accessibilityInputLabels(["Ask out loud", "Microphone", "Dictate"])
            .accessibilityAction { enabled ? toggle() : () }
            .accessibilityAction(named: "Stop and Send") { if active { stop(send: true) } }
            .onChange(of: store.selectedSuspect) { _, _ in voice.cancel() }
            .onChange(of: store.isAnswering) { _, answering in if answering { voice.cancel() } }
            .onChange(of: voice.state) { _, state in if state == .idle { latched = false } }
            .onDisappear { voice.cancel() }
            .task(id: voice.failure) {
                guard voice.failure != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { voice.clearFailure() }
            }
    }

    // MARK: Look

    private var disc: some View {
        let tint = sendArmed ? Theme.confirm : Theme.accent
        let symbol = sendArmed ? "arrow.up" : active ? "waveform" : "mic.fill"
        return ZStack {
            Circle()
                .fill(active ? AnyShapeStyle(tint) : AnyShapeStyle(Theme.raised))
            if active {
                // The level ring breathes with the voice (a still ring with Reduce Motion).
                Circle()
                    .stroke(tint.opacity(0.55), lineWidth: 3)
                    .scaleEffect(reduceMotion ? 1.18 : 1.08 + CGFloat(voice.level) * 0.38)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: voice.level)
            }
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(active ? Theme.onAccent : Theme.accent)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.variableColor.iterative, options: .repeating,
                              isActive: active && !sendArmed && !reduceMotion)
        }
        .scaleEffect(active && !reduceMotion ? 1.06 : 1)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: active)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: sendArmed)
    }

    @ViewBuilder private var caption: some View {
        if let text = captionText {
            Text(text)
                .font(.footnote.weight(.medium))
                .foregroundStyle(voice.failure != nil && !active ? Color.primary : Theme.onAccent)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(captionBackground, in: Capsule())
                .frame(width: 300, alignment: .leading)
                .offset(y: -52)
                .transition(.opacity.combined(with: .offset(y: 6)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var captionBackground: AnyShapeStyle {
        if active { return AnyShapeStyle(sendArmed ? Theme.confirm : Theme.accent) }
        return AnyShapeStyle(Theme.raised)
    }

    private var captionText: String? {
        if active {
            if sendArmed { return "Release to send" }
            if voice.state == .starting { return "Getting ready…" }
            return latched ? "Listening · tap to stop" : "Listening · slide up to send"
        }
        return voice.failure?.message
    }

    // MARK: Gesture

    private var press: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if pressStart == nil {
                    pressStart = .now
                    startedByThisPress = !active
                    if !active { start() }
                }
                let armed = active && !latched && value.translation.height < -Self.sendDistance
                if armed != sendArmed { sendArmed = armed }
            }
            .onEnded { value in
                let held = pressStart.map { Date.now.timeIntervalSince($0) } ?? 0
                let moved = abs(value.translation.height) > 10 || abs(value.translation.width) > 10
                let send = sendArmed
                pressStart = nil
                sendArmed = false
                if startedByThisPress, held < Self.tapDuration, !moved, !send {
                    latched = true                      // a tap: keep listening until the next tap
                } else if !startedByThisPress, latched {
                    stop(send: false)                   // the tap that ends a latched session
                } else {
                    stop(send: send)
                }
            }
    }

    private func toggle() {
        if active { stop(send: false) } else { latched = true; start() }
    }

    private func start() {
        voice.begin(typed: store.draft, vocabulary: vocabulary, limit: GameStore.draftLimit) { text in
            store.draft = text
        }
    }

    private func stop(send: Bool) {
        guard !finishing else { return }
        finishing = true
        latched = false
        Task {
            let heard = await voice.finish()
            finishing = false
            if send, !heard.isEmpty, store.selectedSuspect == suspect { store.send() }
        }
    }

    private var vocabulary: [String] {
        let rooms = store.sceneLayout.map { layout in layout.orderedRooms.compactMap { layout.roomTitles[$0] } } ?? []
        return VoiceVocabulary.terms(for: store.caseFile, roomTitles: rooms)
    }
}
