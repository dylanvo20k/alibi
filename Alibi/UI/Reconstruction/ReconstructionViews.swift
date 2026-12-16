import SwiftUI

/// The caption card over the scene while the evening replays: the clock, the fact itself, how far through
/// the night we are, and a way out. Sits at the top of the stage, inside the safe area.
struct ReconstructionCaptionOverlay: View {
    @Environment(ReconstructionDirector.self) private var director: ReconstructionDirector?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let director, let playback = director.playback {
            TimelineView(.periodic(from: playback.startedAt, by: playback.fixedTime == nil ? 0.1 : 3600)) { context in
                if let caption = director.caption(at: context.date) {
                    card(caption, director: director)
                        .id(caption.index)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: caption.index)
                }
            }
            .frame(maxWidth: 560)
        }
    }

    private func card(_ caption: (beat: ReconstructionScript.Beat, index: Int, count: Int, progress: Double),
                      director: ReconstructionDirector) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(caption.beat.clock)
                    .font(.title3.monospacedDigit().weight(.bold))
                    .foregroundStyle(caption.beat.alarm ? Theme.alarm : Theme.accent)
                FileLabel("\(caption.index + 1) of \(caption.count)")
                    .lineLimit(1)
                    .accessibilityHidden(true)
                Spacer(minLength: 8)
                Button(action: director.stop) {
                    Label("Skip", systemImage: "forward.end.fill")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityHint("Ends the replay and returns to the verdict")
            }
            Text(caption.beat.caption)
                .caseTitleStyle(.body)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ProgressView(value: caption.progress)
                .tint(Theme.accent)
                .accessibilityHidden(true)
        }
        .padding(14)
        .background(Theme.panel.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.raised, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(caption.beat.clock). \(caption.beat.caption)")
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// On the verdict: replays the evening on demand.
struct ReconstructionReplayButton: View {
    @Environment(GameStore.self) private var store
    @Environment(ReconstructionDirector.self) private var director: ReconstructionDirector?

    var body: some View {
        if ReconstructionFeature.isEnabled, let director, let caseFile = store.caseFile, let layout = store.sceneLayout {
            Button {
                director.play(caseFile: caseFile, layout: layout)
            } label: {
                Label(director.isPlaying ? "Replaying the Evening…" : "Replay the Evening", systemImage: "film")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(director.isPlaying)
        }
    }
}
