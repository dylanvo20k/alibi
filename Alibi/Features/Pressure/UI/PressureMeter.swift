// Features/Pressure/UI/PressureMeter.swift
// The visible pressure meter above an interview: pressure and rapport as two segmented gauges, the
// suspect's current stance, and how the last question came across.
import SwiftUI

struct PressureMeter: View {
    @Environment(GameStore.self) private var store
    var suspect: SuspectID

    var body: some View {
        let tracker = store.pressure
        let temper = tracker.temper(for: suspect)
        let stance = tracker.stance(for: suspect)
        let tone = tracker.lastTone(for: suspect)

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(stance.label, systemImage: stance.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(stance.tint)
                    .contentTransition(.symbolEffect(.replace))
                Spacer(minLength: 8)
                if let tone {
                    ToneChip(tone: tone)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else if temper.turns == 0 {
                    Text("Courtesy loosens tongues")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { gauges(temper) }
                VStack(alignment: .leading, spacing: 5) { gauges(temper) }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel)
        .overlay(alignment: .bottom) { Divider() }
        .animation(.spring(duration: 0.45), value: temper)
        .animation(.spring(duration: 0.45), value: stance)
        .animation(.easeOut(duration: 0.2), value: tone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(stance: stance, temper: temper, tone: tone))
    }

    @ViewBuilder private func gauges(_ temper: Temper) -> some View {
        SegmentGauge(label: "Pressure", value: temper.pressure,
                     tint: temper.pressure >= PressureTuning.corneredAt ? Theme.alarm : Theme.accent)
        SegmentGauge(label: "Rapport", value: temper.rapport, tint: Theme.confirm)
    }

    private func accessibilityText(stance: PressureStance, temper: Temper, tone: QuestionTone?) -> String {
        var text = "\(store.name(of: suspect)) is \(stance.label.lowercased()). Pressure \(temper.pressure) percent, rapport \(temper.rapport) percent."
        if let tone { text += " Your last question sounded \(tone.label.lowercased())." }
        return text
    }
}

private struct SegmentGauge: View {
    var label: String
    var value: Int
    var tint: Color

    private let segments = 10

    var body: some View {
        HStack(spacing: 8) {
            Text(label.uppercased())
                .font(.caption2.monospaced().weight(.semibold))
                .tracking(1)
                .foregroundStyle(.secondary)
                .fixedSize()
            HStack(spacing: 2) {
                ForEach(0..<segments, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(fill(index))
                        .frame(minWidth: 6, maxWidth: 14, minHeight: 6, maxHeight: 6)
                }
            }
        }
    }

    private func fill(_ index: Int) -> Color {
        let lit = Int((Double(value) / 100 * Double(segments)).rounded(.up))
        return index < lit ? tint : Theme.raised
    }
}

private struct ToneChip: View {
    var tone: QuestionTone

    var body: some View {
        HStack(spacing: 4) {
            Text("Heard as")
                .foregroundStyle(.secondary)
            Text(tone.label)
                .fontWeight(.semibold)
                .foregroundStyle(tone.tint)
        }
        .font(.caption)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Theme.raised, in: Capsule())
    }
}

extension PressureStance {
    var symbol: String {
        switch self {
        case .chatty: "bubble.left.and.text.bubble.right"
        case .steady: "person"
        case .guarded: "shield.lefthalf.filled"
        case .cornered: "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .chatty: Theme.confirm
        case .steady: .primary
        case .guarded: Theme.accent
        case .cornered: Theme.alarm
        }
    }
}

extension QuestionTone {
    var tint: Color {
        switch self {
        case .friendly: Theme.confirm
        case .neutral: .primary
        case .accusatory: Theme.accent
        case .threatening: Theme.alarm
        }
    }
}
