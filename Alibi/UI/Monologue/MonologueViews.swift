import SwiftUI

/// The top of the notebook: "Think It Over" and the last thought, in the detective's own voice.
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
                if UserDefaults.standard.bool(forKey: "AlibiMonologueThink"), monologue.budget(in: store).used == 0 {
                    monologue.think(in: store)
                }
            }
            #endif
        }
    }

    private var footer: String {
        let left = monologue.budget(in: store).remaining
        if left == 0 { return "No more second thoughts on this case. You're on your own now." }
        return "Your detective sums up the notebook and points at a loose thread. \(left) of \(MonologueBudget.hintsPerCase) left. A thought that gives the answer away costs the third star."
    }
}

/// The button that spends a hint. Also used from the toolbar's overflow menu.
struct ThinkButton: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue

    var body: some View {
        Button {
            monologue.think(in: store)
        } label: {
            Label(monologue.thought == nil ? "Think It Over" : "Think Again", systemImage: "cloud.fog")
        }
        .disabled(!monologue.canThink(in: store) || store.isAnswering)
        .accessibilityHint("Uses one of \(monologue.budget(in: store).remaining) hints. A hint that gives the answer away costs the third star.")
    }
}

/// One thought: the recap in serif italics, the nudge in lamp amber, and a way to follow the lead.
private struct ThoughtCard: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue
    var thought: MonologueThought

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                FileLabel("Thinking aloud")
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
            if let suspect = thought.lead.suspect, store.selectedSuspect != suspect,
               store.questionsLeft(for: suspect) > 0 {
                Button {
                    store.select(suspect)
                } label: {
                    Label("Go to \(store.name(of: suspect))", systemImage: "person.fill.questionmark")
                }
                .buttonStyle(.bordered)
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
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
