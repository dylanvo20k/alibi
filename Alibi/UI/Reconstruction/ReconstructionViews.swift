import SwiftUI

/// The caption card over the scene while the evening replays: the clock, the fact itself, how far through
/// the night we are, and a way out. Sits at the top of the stage, inside the safe area, and stays there: from
/// one beat to the next only its words change, with a short fade (decision D21).
struct ReconstructionCaptionOverlay: View {
    @Environment(ReconstructionDirector.self) private var director: ReconstructionDirector?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far a line may travel while it fades in, in points.
    static let captionShift: CGFloat = 3

    var body: some View {
        if let director, let playback = director.playback {
            TimelineView(.periodic(from: playback.startedAt, by: playback.fixedTime == nil ? 0.1 : 3600)) { context in
                if let caption = director.caption(at: context.date) {
                    card(caption, director: director)
                        .animation(.easeInOut(duration: reduceMotion ? 0.2 : 0.3), value: caption.index)
                }
            }
            .frame(maxWidth: 560)
            .transition(.opacity)
        }
    }

    private func card(_ caption: (beat: ReconstructionScript.Beat, index: Int, count: Int, progress: Double),
                      director: ReconstructionDirector) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(caption.beat.clock)
                    .font(.title3.monospacedDigit().weight(.bold))
                    .foregroundStyle(caption.beat.alarm ? Theme.alarm : Theme.accent)
                    .contentTransition(.opacity)
                FileLabel("\(caption.index + 1) of \(caption.count)")
                    .lineLimit(1)
                    .contentTransition(.opacity)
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
                // A new beat is a new line of text: the old one fades out where it stands, the new one
                // fades in over it, and the card only grows or shrinks to fit.
                .id(caption.index)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: Self.captionShift)))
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

/// On the verdict: replays the evening on demand. Offered only when the outcome allows it (solved or a
/// weak case); after a wrong accusation the player first has to ask for the solution. Closes the rewind
/// first, so the rewind puts the figures back before the replay saves where they stand.
struct ReconstructionReplayButton: View {
    @Environment(GameStore.self) private var store
    @Environment(ReconstructionDirector.self) private var director: ReconstructionDirector?
    @Environment(RewindModel.self) private var rewind: RewindModel?
    @State private var confirmSolution = false

    var body: some View {
        if ReconstructionFeature.isEnabled, let director, let caseFile = store.caseFile, let layout = store.sceneLayout,
           let outcome = store.state?.verdict?.rules.outcome {
            if ReconstructionFeature.offersReplay(after: outcome, solutionRequested: director.solutionRequested) {
                Button {
                    rewind?.close()
                    director.play(caseFile: caseFile, layout: layout)
                } label: {
                    Label(director.isPlaying ? "Replaying the Evening…" : "Replay the Evening", systemImage: "film")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(director.isPlaying)
            } else {
                Button { confirmSolution = true } label: {
                    Label("Show the Solution", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .confirmationDialog("Show the solution?", isPresented: $confirmSolution, titleVisibility: .visible) {
                    Button("Replay the Evening") {
                        director.requestSolution()
                        rewind?.close()
                        director.play(caseFile: caseFile, layout: layout)
                    }
                } message: {
                    Text("The night replays as it really happened, culprit included.")
                }
            }
        }
    }
}
