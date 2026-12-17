// UI/Confession/ConfessionSection.swift
// Results section: the culprit's confession, or the non-confession after a weak case (SF8). Owned by SGT.
// UI slot (PLAN-GAME 8.2): the host lays it out like any card; it is empty until it applies.
import SwiftUI

/// Speaks once the reveal is over and the replay of the evening has finished or been skipped, so the endings
/// come one at a time: reveal, replay, confession, then the morning paper.
struct ConfessionSection: View {
    @Environment(GameStore.self) private var store
    @Environment(ReconstructionDirector.self) private var director: ReconstructionDirector?

    private var model: ConfessionModel { store.features.confession }

    private var isDue: Bool {
        guard store.phase == .verdict, store.isRevealComplete, ConfessionModel.applies(to: store) else { return false }
        let replayHolds = director?.holdsTheStage(outcome: store.state?.verdict?.rules.outcome,
                                                  hasLayout: store.sceneLayout != nil) ?? false
        return !replayHolds
    }

    var body: some View {
        if isDue {
            ConfessionCard(model: model)
                .task(id: ConfessionModel.key(for: store)) { model.begin(for: store) }
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

private struct ConfessionCard: View {
    let model: ConfessionModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let brief = model.brief {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    FileLabel(brief.proven ? "Confession" : "No confession")
                    Spacer()
                    if model.isSpeaking {
                        SpeakingDots(animated: !reduceMotion)
                            .accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(brief.name)
                        .caseTitleStyle(.title3)
                    Text(brief.role)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                HStack(alignment: .top, spacing: 10) {
                    Text("\u{201C}")
                        .font(.system(size: 44, weight: .bold, design: .serif))
                        .foregroundStyle(Theme.accent)
                        .frame(height: 30, alignment: .top)
                        .accessibilityHidden(true)
                    Text(model.text.isEmpty ? " " : model.text)
                        .font(.system(.body, design: .serif).italic())
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentTransition(.opacity)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: model.text)
                }
                if model.line != nil {
                    Text("\u{2014} \(brief.name)")
                        .font(.system(.subheadline, design: .serif).italic())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .transition(.opacity)
                }
            }
            .cardStyle()
            .contentShape(Rectangle())
            .onTapGesture { model.finishNow() }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: model.line)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText(brief))
            .accessibilityHint(model.isSpeaking ? "Double-tap to hear it all now." : "")
            .accessibilityAddTraits(model.isSpeaking ? .updatesFrequently : [])
            .accessibilityAction { model.finishNow() }
        }
    }

    private func accessibilityText(_ brief: ConfessionBrief) -> String {
        let title = brief.proven ? "Confession" : "No confession"
        if model.isSpeaking { return "\(title) from \(brief.name), \(brief.role). Speaking." }
        return "\(title) from \(brief.name), \(brief.role): \(model.text)"
    }
}

/// Three dots that breathe while the culprit is speaking.
private struct SpeakingDots: View {
    var animated: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.2, paused: !animated)) { context in
            let phase = animated ? context.date.timeIntervalSinceReferenceDate * 2.4 : 0
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 5, height: 5)
                        .opacity(animated ? 0.35 + 0.65 * max(0, sin(phase - Double(index) * 0.9)) : 0.8)
                }
            }
        }
    }
}
