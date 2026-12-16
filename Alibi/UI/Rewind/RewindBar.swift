import SwiftUI

/// The scrubber over the diorama: the clock, a 7 pm to 10 pm slider with a tick for each thing
/// learned (red where a story falls apart), playback, and one line per suspect.
struct RewindBar: View {
    @Environment(GameStore.self) private var store
    @Environment(RewindModel.self) private var rewind

    private var timeline: RewindTimeline? { store.caseFile.flatMap(RewindScript.timeline(for:)) }
    private var knowledge: RewindKnowledge { RewindKnowledge(state: store.state) }

    var body: some View {
        @Bindable var rewind = rewind
        let knowledge = knowledge
        let frame = timeline?.frame(at: rewind.wholeMinute, knowing: knowledge)
        let lies = timeline?.contradictionMinutes(knowing: knowledge) ?? []
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                FileLabel("Rewind")
                Text(RewindTimeline.clock(rewind.wholeMinute))
                    .caseTitleStyle(.title2)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityLabel("Time \(RewindTimeline.clock(rewind.wholeMinute))")
                Spacer(minLength: 0)
                if !lies.isEmpty {
                    Button { rewind.jump(toNextOf: lies) } label: {
                        Label("Next Lie", systemImage: "exclamationmark.triangle")
                            .labelStyle(.iconOnly)
                    }
                    .tint(Theme.alarm)
                    .accessibilityHint("Jumps to the next moment a story falls apart")
                }
                Button(action: rewind.togglePlay) {
                    Label(rewind.isPlaying ? "Pause" : "Play", systemImage: rewind.isPlaying ? "pause.fill" : "play.fill")
                        .labelStyle(.iconOnly)
                }
                Button(action: rewind.close) {
                    Label("Close Rewind", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                }
                .tint(.secondary)
            }
            .buttonStyle(.borderless)
            .font(.title3)

            VStack(spacing: 2) {
                if let timeline {
                    MarkStrip(marks: timeline.marks(knowing: knowledge))
                        .frame(height: 6)
                        .padding(.horizontal, 2)
                }
                Slider(value: $rewind.minute, in: 0...Double(RewindTimeline.range.upperBound), step: 1) {
                    Text("Time")
                } minimumValueLabel: {
                    Text("7").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                } maximumValueLabel: {
                    Text("10").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                } onEditingChanged: { editing in
                    if editing { rewind.pause() }
                }
                .tint(Theme.accent)
                .accessibilityValue(RewindTimeline.clock(rewind.wholeMinute))
            }

            if let frame {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(store.suspects) { suspect in
                        if let figure = frame.figures[suspect.id] {
                            SuspectLine(name: suspect.name, figure: figure)
                        }
                    }
                }
                Text("Pale figures are what they told you. Solid ones are established. Red marks a broken story.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No timeline is drawn for this case.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 20))
        .animation(.snappy, value: rewind.wholeMinute)
    }
}

private struct SuspectLine: View {
    var name: String
    var figure: RewindFigure

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 20)
            Text(name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        switch figure.status {
        case .unaccounted: "questionmark.circle"
        case .claimed: "person.wave.2"
        case .confirmed: "checkmark.circle.fill"
        case .contradicted: "exclamationmark.triangle.fill"
        }
    }

    private var color: Color {
        switch figure.status {
        case .unaccounted, .claimed: .secondary
        case .confirmed: Theme.confirm
        case .contradicted: Theme.alarm
        }
    }

    private var detail: String {
        switch figure.status {
        case .unaccounted:
            "Unaccounted for"
        case .claimed:
            "Says \(figure.claimed?.rewindName ?? "")"
        case .confirmed:
            figure.confirmed?.rewindName ?? ""
        case .contradicted:
            "Says \(figure.claimed?.rewindName ?? ""), was \(figure.confirmed?.rewindName ?? "")"
        }
    }
}

/// Small ticks above the slider track for each known beat.
private struct MarkStrip: View {
    var marks: [RewindMark]

    var body: some View {
        GeometryReader { proxy in
            // The slider's track starts after its min label and ends before its max label; the labels are
            // narrow, so the strip is inset to match.
            let inset: CGFloat = 22
            let width = max(proxy.size.width - inset * 2, 1)
            ForEach(marks, id: \.minute) { mark in
                Capsule()
                    .fill(mark.isContradiction ? Theme.alarm : Theme.accent.opacity(0.7))
                    .frame(width: 2.5, height: proxy.size.height)
                    .position(x: inset + width * CGFloat(mark.minute) / CGFloat(RewindTimeline.range.upperBound),
                              y: proxy.size.height / 2)
            }
        }
        .accessibilityHidden(true)
    }
}
