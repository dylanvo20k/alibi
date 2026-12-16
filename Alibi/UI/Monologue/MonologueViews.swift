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
                if UserDefaults.standard.bool(forKey: "AlibiMonologueThink"), monologue.budget.used == 0 {
                    monologue.think(in: store)
                }
            }
            #endif
        }
    }

    private var footer: String {
        let left = monologue.budget.remaining
        if left == 0 { return "No more second thoughts on this case. You're on your own now." }
        return "Your detective sums up the notebook and points at a loose thread. \(left) of \(MonologueBudget.hintsPerCase) left; each one costs a star on your rating."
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
        .accessibilityHint("Uses one of \(monologue.budget.remaining) hints and lowers your final rating by a star.")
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

/// The end-of-case rating on the verdict screen: stars, a title, and what the hints cost.
struct MonologueRatingCard: View {
    @Environment(GameStore.self) private var store
    @Environment(DetectiveMonologue.self) private var monologue

    var body: some View {
        if let rating = monologue.rating(in: store) {
            VStack(alignment: .leading, spacing: 8) {
                FileLabel("Detective rating")
                HStack(spacing: 4) {
                    ForEach(0..<DetectiveRating.maxStars, id: \.self) { index in
                        Image(systemName: index < rating.stars ? "star.fill" : "star")
                            .foregroundStyle(index < rating.stars ? Theme.accent : Color.secondary)
                    }
                }
                .font(.title3)
                .accessibilityHidden(true)
                Text(rating.title)
                    .caseTitleStyle(.title3)
                Text(rating.hintLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .cardStyle()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Detective rating: \(rating.stars) of \(DetectiveRating.maxStars) stars, \(rating.title). \(rating.hintLine)")
        }
    }
}
