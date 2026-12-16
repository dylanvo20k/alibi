// AlibiWidgets/CaseActivityWidget.swift
// The case in progress on the Lock Screen and in the Dynamic Island: suspects questioned, evidence
// found, questions left, and the last thing a suspect said. Every tap opens the case.
import ActivityKit
import SwiftUI
import WidgetKit

/// The game's night look, repeated here because the extension does not link the app's UI.
private enum Ink {
    static let lamp = Color(red: 0.95, green: 0.70, blue: 0.37)
    static let alarm = Color(red: 1.0, green: 0.45, blue: 0.40)
    static let confirm = Color(red: 0.49, green: 0.82, blue: 0.62)
    static let night = Color(red: 0.039, green: 0.051, blue: 0.122)
    static let track = Color(red: 0.149, green: 0.188, blue: 0.353)
}

struct CaseActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CaseActivityAttributes.self) { context in
            CaseLockScreenView(title: context.attributes.caseTitle, state: context.state)
                .widgetURL(link(context.attributes, context.state).url)
                .activityBackgroundTint(Ink.night.opacity(0.92))
                .activitySystemActionForegroundColor(Ink.lamp)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Tally(symbol: "person.2.fill", value: "\(state.suspectsQuestioned)/\(state.suspectCount)",
                          caption: "questioned")
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Tally(symbol: "doc.text.magnifyingglass", value: "\(state.evidenceFound)/\(state.evidenceTotal)",
                          caption: "evidence")
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.attributes.caseTitle)
                            .font(.system(.subheadline, design: .serif).weight(.semibold))
                            .lineLimit(1)
                        StatusText(status: state.status)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        QuestionBudget(state: state)
                        if let line = state.lastLine, let speaker = state.lastSpeaker {
                            LastLine(speaker: speaker, line: line)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                StatusGlyph(status: state.status)
            } compactTrailing: {
                if state.status.isClosed {
                    Text(state.status == .solved ? "Solved" : "Closed")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(state.status == .solved ? Ink.confirm : Ink.alarm)
                } else {
                    HStack(spacing: 2) {
                        Text("\(state.questionsLeft)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .contentTransition(.numericText(value: Double(state.questionsLeft)))
                        Image(systemName: "questionmark.bubble.fill")
                            .font(.caption2)
                    }
                    .foregroundStyle(Ink.lamp)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(state.questionsLeft) questions left")
                }
            } minimal: {
                StatusGlyph(status: state.status)
            }
            .widgetURL(link(context.attributes, state).url)
            .keylineTint(Ink.lamp)
        }
    }

    /// Opens the case, and the suspect who spoke last while the case is open.
    private func link(_ attributes: CaseActivityAttributes, _ state: CaseActivityState) -> CaseActivityLink {
        CaseActivityLink(caseID: attributes.caseID, suspectID: state.status.isClosed ? nil : state.lastSpeakerID)
    }
}

// MARK: Lock Screen

private struct CaseLockScreenView: View {
    let title: String
    let state: CaseActivityState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text(title)
                        .font(.system(.headline, design: .serif))
                        .lineLimit(1)
                } icon: {
                    StatusGlyph(status: state.status)
                }
                Spacer(minLength: 8)
                StatusText(status: state.status)
            }
            HStack(spacing: 0) {
                Tally(symbol: "person.2.fill", value: "\(state.suspectsQuestioned)/\(state.suspectCount)",
                      caption: "questioned")
                Spacer(minLength: 4)
                Tally(symbol: "doc.text.magnifyingglass", value: "\(state.evidenceFound)/\(state.evidenceTotal)",
                      caption: "evidence")
                Spacer(minLength: 4)
                Tally(symbol: "bolt.fill", value: "\(state.contradictions)", caption: "contradictions")
                Spacer(minLength: 4)
                Tally(symbol: "theatermasks.fill", value: "\(state.liesBroken)", caption: "lies broken")
            }
            QuestionBudget(state: state)
            if let line = state.lastLine, let speaker = state.lastSpeaker {
                LastLine(speaker: speaker, line: line)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

// MARK: Pieces

private struct StatusGlyph: View {
    let status: CaseActivityStatus

    var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(tint)
            .accessibilityLabel(status.headline)
    }

    private var symbol: String {
        switch status {
        case .investigating: "magnifyingglass"
        case .accusing: "hand.point.right.fill"
        case .solved: "checkmark.seal.fill"
        case .weakCase: "exclamationmark.triangle.fill"
        case .wrongSuspect: "xmark.seal.fill"
        }
    }

    private var tint: Color {
        switch status {
        case .investigating, .accusing: Ink.lamp
        case .solved: Ink.confirm
        case .weakCase, .wrongSuspect: Ink.alarm
        }
    }
}

private struct StatusText: View {
    let status: CaseActivityStatus

    var body: some View {
        Text(status.headline.uppercased())
            .font(.caption2.monospaced().weight(.semibold))
            .tracking(1)
            .foregroundStyle(status == .solved ? Ink.confirm : status.isClosed ? Ink.alarm : Ink.lamp)
            .lineLimit(1)
    }
}

private struct Tally: View {
    let symbol: String
    let value: String
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.caption2)
                    .foregroundStyle(Ink.lamp)
                Text(value)
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .contentTransition(.numericText())
            }
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(caption)")
    }
}

private struct QuestionBudget: View {
    let state: CaseActivityState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Questions left")
                Spacer()
                Text("\(state.questionsLeft) of \(state.questionsTotal)")
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Ink.track)
                    Capsule().fill(Ink.lamp)
                        .frame(width: proxy.size.width * (1 - state.questionsSpentFraction))
                }
            }
            .frame(height: 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.questionsLeft) of \(state.questionsTotal) questions left")
    }
}

private struct LastLine: View {
    let speaker: String
    let line: String

    var body: some View {
        Text("\(Text(speaker + ": ").bold().foregroundStyle(Ink.lamp))\(Text("\u{201C}\(line)\u{201D}").italic())")
            .font(.footnote)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
