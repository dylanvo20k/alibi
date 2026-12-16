// Features/GameCenter/TrophyCabinet.swift
// Watches the game through plain callbacks, keeps the ledger, tells Game Center and fills the shelf.
import Foundation
import Observation

@MainActor @Observable
final class TrophyCabinet {
    private(set) var ledger: TrophyLedger
    /// The last finished run's changes, for the celebration banner. Cleared when it is dismissed.
    var celebration: TrophyLedger.Update?
    private(set) var lastRun: CaseRunRecord?
    var isTrophyRoomOpen = false
    let gameCenter = GameCenterService()

    @ObservationIgnored private var tracker = RunTracker()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: @MainActor () -> Double

    nonisolated static let slots: [TrophyShelf.Slot] = Achievement.shelfOrder.map { TrophyShelf.Slot(key: $0.rawValue, style: style(of: $0)) }

    nonisolated static func style(of achievement: Achievement) -> TrophyShelf.Style {
        switch achievement {
        case .caseClosed: .cup
        case .liarsUndone: .tablet
        case .unaided: .obelisk
        case .economical: .question
        case .swiftEye: .hourglass
        case .airtight: .star
        }
    }

    init(defaults: UserDefaults = .standard, now: @escaping @MainActor () -> Double = { Date().timeIntervalSince1970 },
         seeded: Set<Achievement> = GameCenterFeature.seededTrophies()) {
        self.defaults = defaults
        self.now = now
        var ledger = TrophyLedger.load(from: defaults)
        if !seeded.isEmpty { ledger.grant(seeded, at: now()) }
        self.ledger = ledger
    }

    // MARK: Game events (called by the view modifier)

    func caseOpened(_ caseID: String) { tracker.begin(caseID: caseID) }

    func investigationStarted() { tracker.investigationStarted(at: now()) }

    func evidenceChanged(found: Int, total: Int) { tracker.evidenceChanged(found: found, total: total, at: now()) }

    func compareStarted() { tracker.compareUsed() }

    /// The verdict is in: score the run, save, celebrate and report.
    func verdictReached(caseFile: CaseFile, state: GameState) {
        guard let run = tracker.finish(caseFile: caseFile, state: state) else { return }
        lastRun = run
        let update = ledger.record(run, at: now())
        ledger.save(to: defaults)
        if !update.newlyEarned.isEmpty || update.newBest != nil { celebration = update }
        Task { await flushToGameCenter() }
    }

    // MARK: Game Center

    func start() {
        gameCenter.authenticate { [weak self] in
            Task { await self?.flushToGameCenter() }
        }
    }

    func flushToGameCenter() async {
        guard gameCenter.isSignedIn else { return }
        let sent = await gameCenter.flush(achievements: ledger.pendingAchievements, scores: ledger.pendingScores)
        ledger.acknowledge(achievements: sent.achievements)
        for (caseID, score) in sent.scores { ledger.acknowledgeScore(caseID: caseID, score: score) }
        ledger.save(to: defaults)
    }

    // MARK: Shelf

    var earnedKeys: Set<String> { Set(ledger.earnedSet.map(\.rawValue)) }

    /// Pushes the earned set to the stage; false until the stage has been built.
    @discardableResult
    func syncShelf(animated: Bool) -> Bool {
        TrophyShelfStage.apply(earned: earnedKeys, allKeys: Self.slots.map(\.key), animated: animated)
    }
}
