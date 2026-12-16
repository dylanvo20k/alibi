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

            Scrubber(minute: $rewind.minute, marks: timeline?.marks(knowing: knowledge) ?? [],
                     onScrub: rewind.pause)

            if let frame {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(store.suspects) { suspect in
                        if let figure = frame.figures[suspect.id] {
                            SuspectLine(name: Self.shortName(suspect.name), figure: figure)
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

    /// "Dr. Imogen Vance" -> "Vance", so the status fits beside it.
    static func shortName(_ name: String) -> String {
        name.split(separator: " ").last.map(String.init) ?? name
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

/// The evening as a track: a tick for each known beat (red where a story falls apart), the played part
/// in lamp amber, and a playhead. Drag or tap anywhere on it. VoiceOver sees a standard slider.
private struct Scrubber: View {
    @Binding var minute: Double
    var marks: [RewindMark]
    var onScrub: () -> Void

    private static let total = Double(RewindTimeline.range.upperBound)
    private static let thumb: CGFloat = 22

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let inset = Self.thumb / 2
                let width = max(proxy.size.width - Self.thumb, 1)
                let x = { (m: Double) in inset + width * CGFloat(m / Self.total) }
                let mid = proxy.size.height / 2
                ZStack(alignment: .topLeading) {
                    Capsule().fill(Theme.raised)
                        .frame(width: width, height: 6)
                        .position(x: inset + width / 2, y: mid)
                    Capsule().fill(Theme.accent.opacity(0.85))
                        .frame(width: max(x(minute) - inset, 0), height: 6)
                        .position(x: inset + max(x(minute) - inset, 0) / 2, y: mid)
                    ForEach(marks, id: \.minute) { mark in
                        Capsule()
                            .fill(mark.isContradiction ? Theme.alarm : Theme.confirm.opacity(0.8))
                            .frame(width: 3, height: 16)
                            .position(x: x(Double(mark.minute)), y: mid)
                    }
                    Circle()
                        .fill(.white)
                        .shadow(radius: 2)
                        .frame(width: Self.thumb, height: Self.thumb)
                        .position(x: x(minute), y: mid)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    onScrub()
                    let fraction = Double((value.location.x - inset) / width)
                    minute = (min(max(fraction, 0), 1) * Self.total).rounded()
                })
            }
            .frame(height: 30)
            GeometryReader { proxy in
                let width = max(proxy.size.width - Self.thumb, 1)
                ForEach([(0, "7 pm"), (60, "8"), (120, "9"), (180, "10 pm")], id: \.0) { m, label in
                    Text(label)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .position(x: Self.thumb / 2 + width * CGFloat(Double(m) / Self.total), y: proxy.size.height / 2)
                }
            }
            .frame(height: 14)
            .accessibilityHidden(true)
        }
        .accessibilityRepresentation {
            Slider(value: $minute, in: 0...Self.total, step: 1) { Text("Time") }
                .accessibilityValue(RewindTimeline.clock(Int(minute.rounded())))
        }
    }
}
