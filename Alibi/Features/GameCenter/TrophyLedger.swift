// Features/GameCenter/TrophyLedger.swift
// The local record of trophies and best scores. It is the source of truth for the shelf, so the trophy room
// works offline and without a Game Center account; Game Center is told on a best-effort basis.
import Foundation

struct TrophyLedger: Codable, Sendable, Hashable {
    /// When each trophy was first earned (seconds since 1970).
    private(set) var earned: [Achievement: Double] = [:]
    /// Fewest questions in a solved run, per case.
    private(set) var bestQuestions: [String: Int] = [:]
    private(set) var casesSolved = 0
    /// Reports Game Center has not acknowledged yet.
    private(set) var pendingAchievements: Set<Achievement> = []
    private(set) var pendingScores: [String: Int] = [:]

    var earnedSet: Set<Achievement> { Set(earned.keys) }

    func earnedDate(_ achievement: Achievement) -> Date? {
        earned[achievement].map { Date(timeIntervalSince1970: $0) }
    }

    struct Update: Sendable, Hashable {
        var newlyEarned: [Achievement]
        var newBest: Int?
        var previousBest: Int?
    }

    /// Folds a finished run in. Returns what changed so the UI can celebrate it.
    mutating func record(_ run: CaseRunRecord, at time: Double) -> Update {
        let won = AchievementRules.earned(by: run)
        let fresh = Achievement.shelfOrder.filter { won.contains($0) && earned[$0] == nil }
        for a in fresh {
            earned[a] = time
            pendingAchievements.insert(a)
        }
        if run.outcome == .solved { casesSolved += 1 }
        var update = Update(newlyEarned: fresh, newBest: nil, previousBest: bestQuestions[run.caseID])
        if let score = AchievementRules.leaderboardScore(for: run) {
            if bestQuestions[run.caseID].map({ score < $0 }) ?? true {
                bestQuestions[run.caseID] = score
                update.newBest = score
            }
            // Game Center keeps the best itself; still only send improvements.
            if pendingScores[run.caseID].map({ score < $0 }) ?? true, update.newBest != nil {
                pendingScores[run.caseID] = score
            }
        }
        return update
    }

    mutating func acknowledge(achievements: Set<Achievement>) {
        pendingAchievements.subtract(achievements)
    }

    mutating func acknowledgeScore(caseID: String, score: Int) {
        if pendingScores[caseID] == score { pendingScores[caseID] = nil }
    }

    /// Debug seeding for screenshots.
    mutating func grant(_ achievements: some Sequence<Achievement>, at time: Double) {
        for a in achievements where earned[a] == nil { earned[a] = time }
    }

    // MARK: Persistence

    static let defaultsKey = "AlibiTrophyLedger.v1"

    static func load(from defaults: UserDefaults) -> TrophyLedger {
        guard let data = defaults.data(forKey: defaultsKey),
              let ledger = try? JSONDecoder().decode(TrophyLedger.self, from: data) else { return TrophyLedger() }
        return ledger
    }

    func save(to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}

// Achievement-keyed dictionaries encode as objects, not as alternating arrays.
extension Achievement: CodingKeyRepresentable {}
