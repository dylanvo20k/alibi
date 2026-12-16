import SwiftUI

/// Compact width (any iPhone, or the Duo's outer display): pass-and-play. The ordinary game shell runs on
/// the active detective's store; between turns a curtain hides both notebooks while the phone changes hands.
struct HotseatTurnView: View {
    @Environment(HotseatController.self) private var controller

    var body: some View {
        if let match = controller.match {
            if match.isOver {
                shell(for: controller.viewing)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        MatchResultBanner(perspective: nil)
                    }
            } else if match.awaitingHandoff {
                HandoffCurtain(match: match)
                    .transition(.opacity)
            } else {
                shell(for: match.active)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        TurnBar(match: match)
                    }
            }
        }
    }

    @ViewBuilder private func shell(for detective: Detective) -> some View {
        if let store = controller.store(detective) {
            GameShellView()
                .environment(store)
        }
    }
}

/// Above the shell during a turn: who is playing and what is left of the turn.
private struct TurnBar: View {
    @Environment(HotseatController.self) private var controller
    var match: HotseatMatch

    var body: some View {
        HStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    title(match.active.title)
                    detailText(detail)
                }
                HStack(spacing: 8) {
                    title(match.active.shortTitle)
                    detailText(detail)
                }
                HStack(spacing: 8) {
                    title(match.active.shortTitle)
                    detailText(shortDetail)
                }
                title(match.active.shortTitle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !match.isPlayingAlone {
                if match.turnSpent {
                    Button(action: controller.endTurn) {
                        Label("Pass", systemImage: "arrow.left.arrow.right")
                    }
                    .buttonStyle(.lamp)
                    .fixedSize()
                    .accessibilityHint("Hides your notebook and hands the turn to \(match.active.other.title).")
                } else {
                    Button(action: controller.endTurn) {
                        Label("End Turn", systemImage: "arrow.left.arrow.right")
                    }
                    .buttonStyle(.bordered)
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(match.active.tint.opacity(0.14))
        .background(Theme.panel)
    }

    private func title(_ text: String) -> some View {
        Label(text, systemImage: match.active.systemImage)
            .font(.headline)
            .foregroundStyle(match.active.tint)
            .lineLimit(1)
            .fixedSize()
    }

    private func detailText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
    }

    /// The narrow form: just what is left.
    private var shortDetail: String {
        if match.isPlayingAlone { return "Alone" }
        if match.turnSpent { return "Turn over" }
        return "\(match.movesLeftThisTurn) left"
    }

    private var detail: String {
        if match.isPlayingAlone { return "Playing on alone" }
        if match.turnSpent { return "Turn over" }
        let left = match.movesLeftThisTurn
        return "Turn \(match.turnNumber) · \(left) \(left == 1 ? "question" : "questions") left"
    }
}

/// Between turns: nothing of either notebook shows. The next detective takes the phone and taps in.
struct HandoffCurtain: View {
    @Environment(HotseatController.self) private var controller
    var match: HotseatMatch
    @State private var confirmEnd = false

    private var next: Detective { match.active }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 18) {
                FileLabel(match.turnNumber == 1 ? "Two detectives · one case" : "Turn \(match.turnNumber)")
                Image(systemName: next.systemImage)
                    .font(.system(size: 56))
                    .foregroundStyle(next.tint)
                    .accessibilityHidden(true)
                Text(headline)
                    .caseTitleStyle(.largeTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ScoreCard(match: match)
                Button(action: controller.beginTurn) {
                    Label("I'm \(next.title)", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.lamp)
                .controlSize(.large)
                Button("End Match", role: .destructive) { confirmEnd = true }
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 460)
            .padding(24)
            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.night)
        .confirmationDialog("End the match?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End Match", role: .destructive, action: controller.end)
        } message: {
            Text("Both notebooks will be cleared.")
        }
    }

    private var headline: String {
        match.turnNumber == 1 ? "\(next.title), you're up" : "Pass to \(next.title)"
    }

    private var message: String {
        if match.isOut(next.other) {
            return "\(next.other.title) accused and missed. Their verdict is sealed. Find the proof and you win."
        }
        if match.turnNumber == 1 {
            return "Race on the same case. Each of you has your own questions and notebook. \(match.movesPerTurn) questions a turn; searching the scene is free. First correct accusation wins."
        }
        return "No peeking. \(next.other.title)'s notebook is hidden while you play."
    }
}

/// What each detective has done so far, without saying what they learned.
private struct ScoreCard: View {
    @Environment(HotseatController.self) private var controller
    var match: HotseatMatch

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Detective.allCases) { detective in
                if detective == .two { Divider() }
                HStack {
                    Label(detective.title, systemImage: detective.systemImage)
                        .foregroundStyle(detective.tint)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(summary(detective))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private func summary(_ detective: Detective) -> String {
        if match.isOut(detective) { return "Out" }
        let found = controller.store(detective)?.evidenceProgress.found ?? 0
        let asked = match.totalMoves[detective] ?? 0
        return "\(found) clues · \(asked) asked"
    }
}

/// Once the race is decided: who won, and the way out. In pass-and-play it also switches between files.
struct MatchResultBanner: View {
    @Environment(HotseatController.self) private var controller
    /// The half it sits on in split play; nil in pass-and-play, where it speaks to both.
    var perspective: Detective?

    var body: some View {
        if let match = controller.match {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(headline(match))
                        .caseTitleStyle(.title3)
                        .foregroundStyle(color(match))
                    Spacer()
                    Button("Rematch", systemImage: "arrow.counterclockwise", action: controller.rematch)
                        .buttonStyle(.lamp)
                    Button("Home", systemImage: "house", action: controller.end)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                }
                if perspective == nil, match.hasAccused(.one) || match.hasAccused(.two) {
                    @Bindable var controller = controller
                    Picker("Show the file of", selection: $controller.viewing) {
                        ForEach(Detective.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(color(match).opacity(0.14))
            .background(Theme.panel)
        }
    }

    private func headline(_ match: HotseatMatch) -> String {
        switch match.standing {
        case .racing: return ""
        case .draw: return "A draw. Nobody cracked it."
        case .won(let winner):
            guard let perspective else { return "\(winner.title) cracked the case" }
            return winner == perspective ? "You cracked it first" : "\(winner.title) got there first"
        }
    }

    private func color(_ match: HotseatMatch) -> Color {
        switch match.standing {
        case .won(let winner): (perspective == nil || perspective == winner) ? winner.tint : Theme.alarm
        default: Color.secondary
        }
    }
}
