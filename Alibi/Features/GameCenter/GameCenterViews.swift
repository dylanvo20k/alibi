// Features/GameCenter/GameCenterViews.swift
// `.alibiGameCenter(store)` at the app root: follows the game, fills the shelf, shows the trophy room
// and the trophy banner. Everything is inert when the feature flag is off.
import SwiftUI

extension EnvironmentValues {
    @Entry var trophyCabinet: TrophyCabinet? = nil
}

extension View {
    func alibiGameCenter(_ store: GameStore) -> some View {
        modifier(GameCenterModifier(store: store))
    }
}

/// Adds the trophy shelf to the diorama when the feature is on.
enum TrophyShelfInstall {
    static func decorate(_ blueprint: SceneBlueprint) -> SceneBlueprint {
        guard GameCenterFeature.isEnabled else { return blueprint }
        return TrophyShelf.installed(in: blueprint, slots: TrophyCabinet.slots)
    }
}

private struct GameCenterModifier: ViewModifier {
    let store: GameStore
    @State private var cabinet: TrophyCabinet?
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        if GameCenterFeature.isEnabled {
            wired(content)
        } else {
            content
        }
    }

    private func wired(_ content: Content) -> some View {
        content
            .environment(\.trophyCabinet, cabinet)
            .overlay(alignment: .top) {
                if let cabinet, let update = cabinet.celebration, store.phase == .verdict, store.isRevealComplete {
                    TrophyBanner(update: update) { cabinet.celebration = nil }
                        .padding(.horizontal, 16)
                        .padding(.top, 52)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: cabinet?.celebration)
            .animation(.snappy, value: store.isRevealComplete)
            .sheet(isPresented: Binding(get: { cabinet?.isTrophyRoomOpen ?? false },
                                        set: { cabinet?.isTrophyRoomOpen = $0 })) {
                if let cabinet {
                    TrophyRoomView(cabinet: cabinet, caseTitles: caseTitles)
                        .presentationDetents([.medium, .large])
                        .presentationBackground(Theme.panel)
                        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                        .preferredColorScheme(.dark)
                        .tint(Theme.accent)
                }
            }
            .task {
                guard cabinet == nil else { return }
                let made = TrophyCabinet()
                cabinet = made
                made.start()
                if GameCenterFeature.opensTrophyRoomAtLaunch() { made.isTrophyRoomOpen = true }
                // The stage is built a moment after launch; keep trying until the shelf is there.
                for _ in 0..<60 {
                    if made.syncShelf(animated: false) { break }
                    try? await Task.sleep(for: .milliseconds(250))
                }
                if made.isTrophyRoomOpen { focusShelf(true) }
            }
            .onChange(of: store.phase) { old, new in
                guard let cabinet else { return }
                switch new {
                case .briefing:
                    if old != .investigation, let id = store.caseFile?.id { cabinet.caseOpened(id) }
                case .investigation:
                    cabinet.investigationStarted()
                    let p = store.evidenceProgress
                    cabinet.evidenceChanged(found: p.found, total: p.total)
                case .verdict:
                    if let caseFile = store.caseFile, let state = store.state {
                        cabinet.verdictReached(caseFile: caseFile, state: state)
                    }
                case .home:
                    // Back on the title shot: newly earned trophies rise onto the shelf.
                    cabinet.syncShelf(animated: true)
                }
            }
            .onChange(of: store.evidenceProgress.found) { _, found in
                guard store.phase == .investigation else { return }
                cabinet?.evidenceChanged(found: found, total: store.evidenceProgress.total)
            }
            .onChange(of: store.isJudging) { _, judging in
                if judging, store.phase == .investigation, !store.accusationOpen, store.accusationCulprit == nil {
                    cabinet?.compareStarted()
                }
            }
            .onChange(of: cabinet?.isTrophyRoomOpen ?? false) { _, open in
                focusShelf(open)
                if open { cabinet?.syncShelf(animated: true) }
            }
    }

    private var caseTitles: [String: String] {
        Dictionary(store.availableCases().map { ($0.id, $0.title) }, uniquingKeysWith: { a, _ in a })
    }

    private func focusShelf(_ on: Bool) {
        TrophyShelfStage.focus(on, slotCount: TrophyCabinet.slots.count,
                               coveredBottom: sizeClass == .regular ? 0 : 0.52)
    }
}

// MARK: Home entry point

/// The trophy room button for the title card. Shows how many trophies are on the shelf.
struct TrophyRoomButton: View {
    @Environment(\.trophyCabinet) private var cabinet

    var body: some View {
        if let cabinet {
            let count = cabinet.ledger.earnedSet.count
            Button {
                cabinet.isTrophyRoomOpen = true
            } label: {
                Label {
                    Text("Trophy Room")
                    Spacer()
                    Text("\(count)/\(Achievement.allCases.count)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "trophy")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityLabel("Trophy Room, \(count) of \(Achievement.allCases.count) trophies")
        }
    }
}

// MARK: Banner

private struct TrophyBanner: View {
    var update: TrophyLedger.Update
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: update.newlyEarned.first?.systemImage ?? "trophy.fill")
                .font(.title2)
                .foregroundStyle(Theme.accent)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 3) {
                FileLabel(update.newlyEarned.isEmpty ? "New best" : "Trophy earned")
                Text(headline)
                    .caseTitleStyle(.headline)
                Text(subline)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Dismiss")
            .padding(.top, -10)
            .padding(.trailing, -10)
        }
        .padding(14)
        .frame(maxWidth: 520)
        .background(Theme.cardBackground.opacity(0.96), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .task {
            try? await Task.sleep(for: .seconds(8))
            onDismiss()
        }
    }

    private var headline: String {
        let names = update.newlyEarned.map(\.title)
        if names.isEmpty, let best = update.newBest { return "Solved in \(best) questions" }
        return ListFormatter.localizedString(byJoining: names)
    }

    private var subline: String {
        var parts: [String] = []
        if let best = update.newBest {
            parts.append(update.previousBest.map { "New best: \(best) questions (was \($0))." }
                         ?? "Solved in \(best) questions, now on the leaderboard.")
        }
        parts.append("Find it on the shelf under the title.")
        return parts.joined(separator: " ")
    }
}

// MARK: Trophy room

struct TrophyRoomView: View {
    let cabinet: TrophyCabinet
    var caseTitles: [String: String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Achievement.shelfOrder) { achievement in
                        AchievementRow(achievement: achievement, earned: cabinet.ledger.earnedDate(achievement))
                    }
                } header: {
                    Text("\(cabinet.ledger.earnedSet.count) of \(Achievement.allCases.count) on the shelf")
                }
                .listRowBackground(Theme.cardBackground)

                Section {
                    if cabinet.ledger.bestQuestions.isEmpty {
                        Text("Solve a case to set a best. Fewer questions rank higher.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(cabinet.ledger.bestQuestions.sorted(by: { $0.key < $1.key }), id: \.key) { caseID, best in
                        Button {
                            cabinet.gameCenter.openDashboard(leaderboardCaseID: caseID)
                        } label: {
                            LabeledContent {
                                Text("\(best) questions")
                                    .font(.body.monospacedDigit())
                            } label: {
                                Label(caseTitles[caseID] ?? caseID, systemImage: "list.number")
                            }
                        }
                        .disabled(!cabinet.gameCenter.isSignedIn)
                    }
                } header: {
                    Text("Fewest questions")
                }
                .listRowBackground(Theme.cardBackground)

                Section {
                    gameCenterRow
                } footer: {
                    Text("Trophies are kept on this iPhone and sent to Game Center when you are signed in.")
                }
                .listRowBackground(Theme.cardBackground)
            }
            .nightPanelBackground()
            .navigationTitle("Trophy Room")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder private var gameCenterRow: some View {
        switch cabinet.gameCenter.status {
        case .signedIn(let name):
            Button {
                cabinet.gameCenter.openDashboard()
            } label: {
                Label("Game Center: \(name)", systemImage: "gamecontroller")
            }
        case .signingIn:
            Label("Connecting to Game Center…", systemImage: "gamecontroller")
                .foregroundStyle(.secondary)
        case .unavailable(let reason):
            if cabinet.gameCenter.hasSignInScreen {
                Button {
                    cabinet.gameCenter.presentSignIn()
                } label: {
                    Label("Sign In to Game Center", systemImage: "gamecontroller")
                }
            } else {
                Label(reason, systemImage: "gamecontroller")
                    .foregroundStyle(.secondary)
            }
        case .off:
            Label("Game Center is off", systemImage: "gamecontroller")
                .foregroundStyle(.secondary)
        }
    }
}

private struct AchievementRow: View {
    var achievement: Achievement
    var earned: Date?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: achievement.systemImage)
                .font(.title3)
                .foregroundStyle(earned != nil ? Theme.accent : Color.secondary.opacity(0.5))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(achievement.title)
                    .caseTitleStyle(.headline)
                    .foregroundStyle(earned != nil ? .primary : .secondary)
                Text(achievement.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let earned {
                    Text("Earned \(earned.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption.monospaced())
                        .foregroundStyle(Theme.accent)
                }
            }
            Spacer(minLength: 0)
            if earned == nil {
                Image(systemName: "lock")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(earned != nil ? "Earned" : "Not yet earned")
    }
}
