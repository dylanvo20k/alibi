import SwiftUI

/// The top of the notebook: the Sergeant's three strengths and the last thought, in the detective's own voice.
struct MonologueSection: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue

    var body: some View {
        if monologue.isEnabled, store.phase == .investigation {
            Section {
                if monologue.isThinking {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Turning it over…")
                            .font(.system(.subheadline, design: .serif).italic())
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                } else if let thought = monologue.thought {
                    ThoughtCard(thought: thought)
                }
                ThinkButton()
            } header: {
                Text("Inner Monologue")
            } footer: {
                Text(footer)
            }
            .listRowBackground(Theme.cardBackground)
            #if DEBUG
            .task {
                // `-AlibiMonologueThink YES`: think once when the section first shows, for screenshots.
                // `-AlibiMonologueStrength direction|answer` picks the strength.
                if UserDefaults.standard.bool(forKey: "AlibiMonologueThink"), monologue.budget(in: store).used == 0 {
                    let strength: HintStrength = switch UserDefaults.standard.string(forKey: "AlibiMonologueStrength") {
                    case "direction": .direction
                    case "answer": .answer
                    default: .nudge
                    }
                    monologue.think(in: store, strength: strength)
                }
            }
            #endif
        }
    }

    private var footer: String {
        let left = monologue.remaining(in: store)
        if left == 0 { return "No more second thoughts on this case. You're on your own now." }
        let total = monologue.allowance(in: store)
        return "\(left) of \(total) thoughts left on this case. Nudges and directions are free; an answer costs the third star."
    }
}

extension HintStrength {
    var title: String {
        switch self {
        case .nudge: "Nudge"
        case .direction: "Direction"
        case .answer: "Answer"
        }
    }

    var caption: String {
        switch self {
        case .nudge: "Something I've missed"
        case .direction: "Who, or where"
        case .answer: "The next move"
        }
    }

    var symbol: String {
        switch self {
        case .nudge: "cloud.fog"
        case .direction: "signpost.right"
        case .answer: "key"
        }
    }
}

/// The three strengths, side by side (stacked at large text sizes). The answer asks first, because it costs
/// the third star.
struct ThinkButton: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue
    @State private var confirmAnswer = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            VStack(spacing: 8) { buttons }
        }
        .padding(.vertical, 4)
        .confirmationDialog("Take the answer?", isPresented: $confirmAnswer, titleVisibility: .visible) {
            Button("Show Me the Next Move") { monologue.think(in: store, strength: .answer) }
        } message: {
            Text("Your detective will spell out the next move. A case solved with an answer earns at most two stars.")
        }
    }

    @ViewBuilder private var buttons: some View {
        ForEach([HintStrength.nudge, .direction, .answer], id: \.self) { strength in
            Button {
                if strength == .answer, store.state?.hints.strongest != .answer { confirmAnswer = true }
                else { monologue.think(in: store, strength: strength) }
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: strength.symbol)
                        .font(.body.weight(.semibold))
                    Text(strength.title)
                        .font(.subheadline.weight(.semibold))
                    Text(strength.caption)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 64)
                .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 12))
            .tint(strength == .answer ? Theme.alarm : Theme.accent)
            .disabled(!monologue.canThink(in: store) || store.isAnswering)
            .accessibilityLabel("Think it over: \(strength.title)")
            .accessibilityHint(hint(for: strength))
        }
    }

    private func hint(for strength: HintStrength) -> String {
        let left = "Uses one of \(monologue.remaining(in: store)) thoughts left."
        switch strength {
        case .nudge: return "\(left) Points at what you have missed, without naming anyone."
        case .direction: return "\(left) Names who to talk to or where to look."
        case .answer: return "\(left) Spells out the next move. Costs the third star."
        }
    }
}

/// One thought: the recap in serif italics, the pointer in lamp amber, its strength, a way to follow the
/// lead, and "think harder" for the same step one strength up.
private struct ThoughtCard: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue
    var thought: MonologueThought
    @State private var confirmAnswer = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                FileLabel("Thinking aloud")
                StrengthChip(strength: thought.strength)
                Spacer()
                Button {
                    monologue.dismissThought()
                } label: {
                    Label("Dismiss", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text(thought.recap)
                .font(.system(.body, design: .serif).italic())
                .lineSpacing(2)
            Text(thought.nudge)
                .font(.system(.body, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.accent)
                .lineSpacing(2)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { actions }
                VStack(alignment: .leading, spacing: 8) { actions }
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .confirmationDialog("Take the answer?", isPresented: $confirmAnswer, titleVisibility: .visible) {
            Button("Show Me the Next Move") { monologue.think(in: store, strength: .answer) }
        } message: {
            Text("Your detective will spell out the next move. A case solved with an answer earns at most two stars.")
        }
    }

    @ViewBuilder private var actions: some View {
        if let suspect = thought.lead.suspect, store.selectedSuspect != suspect, store.questionsLeft(for: suspect) > 0 {
            Button {
                store.select(suspect)
            } label: {
                Label("Go to \(store.name(of: suspect))", systemImage: "person.fill.questionmark")
            }
            .buttonStyle(.bordered)
        } else if let dark = darkRoom {
            Button {
                store.lightLamp(in: dark)
            } label: {
                Label("Light the lamp", systemImage: "lightbulb")
            }
            .buttonStyle(.bordered)
            .disabled(!store.features.darkRooms.isDark(dark, in: store))
        } else if let room = room {
            Button {
                store.focusRoom(room.id)
            } label: {
                Label("Go to the \(room.title)", systemImage: "door.left.hand.open")
            }
            .buttonStyle(.bordered)
        }
        // A thought that only says a room is dark would say it again: there is nothing harder to think.
        if thought.darkRoom == nil, let harder = thought.strength.stronger, monologue.canThink(in: store) {
            Button {
                if harder == .answer, store.state?.hints.strongest != .answer { confirmAnswer = true }
                else { monologue.think(in: store, strength: harder) }
            } label: {
                Label("Think Harder", systemImage: "arrow.up.forward.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityHint(harder == .answer
                ? "Uses another thought to spell out the next move. Costs the third star."
                : "Uses another thought to name who to talk to or where to look.")
        }
    }

    /// The dark room the thought is about (D26), when the layout knows it.
    private var darkRoom: RoomID? {
        guard let title = thought.darkRoom, let layout = store.sceneLayout else { return nil }
        return layout.orderedRooms.first { DetectiveMonologue.roomTitle($0, layout: layout) == title }
    }

    /// The room the lead names, when the layout knows it.
    private var room: (id: RoomID, title: String)? {
        let title: String? = switch thought.lead {
        case .searchRoom(let room): room
        case .take(_, let room): room
        default: nil
        }
        guard let title, let layout = store.sceneLayout,
              let id = layout.orderedRooms.first(where: { DetectiveMonologue.roomTitle($0, layout: layout) == title })
        else { return nil }
        return (id, title)
    }
}

private struct StrengthChip: View {
    var strength: HintStrength

    var body: some View {
        Text(strength.title.uppercased())
            .font(.caption2.weight(.bold))
            .tracking(0.8)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(strength == .answer ? Theme.alarm : Theme.accent)
            .overlay(Capsule().strokeBorder(strength == .answer ? Theme.alarm : Theme.accent, lineWidth: 1))
            .accessibilityLabel("\(strength.title) strength")
    }
}

/// The case result on the verdict screen: the plan's stars (PLAN-GAME 1.3) and the lines behind them.
struct CaseScoreCard: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue

    var body: some View {
        if let caseFile = store.caseFile, let state = store.state,
           let score = CaseScore.score(caseFile: caseFile, state: state) {
            let lines = monologue.isEnabled ? score.lines : [score.proofLine, score.evidenceLine]
            VStack(alignment: .leading, spacing: 8) {
                FileLabel("Detective rating")
                HStack(spacing: 4) {
                    ForEach(0..<CaseScore.maxStars, id: \.self) { index in
                        Image(systemName: index < score.stars ? "star.fill" : "star")
                            .foregroundStyle(index < score.stars ? Theme.accent : Color.secondary)
                    }
                }
                .font(.title3)
                .accessibilityHidden(true)
                Text(score.title)
                    .caseTitleStyle(.title3)
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .cardStyle()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Detective rating: \(score.stars) of \(CaseScore.maxStars) stars, \(score.title). "
                                + lines.joined(separator: ". "))
        }
    }
}
