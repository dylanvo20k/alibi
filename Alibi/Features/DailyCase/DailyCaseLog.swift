// Features/DailyCase/DailyCaseLog.swift
// Which daily cases were played and how they ended, and the solved streak. The first verdict of a day counts.
import Foundation

struct DailyCaseLog: Codable, Sendable, Hashable {
    /// Day string ("2026-12-16") to the outcome of that day's first verdict.
    private(set) var results: [String: Outcome] = [:]

    func result(on day: DailyCaseDay) -> Outcome? { results[day.description] }

    /// Records the first verdict for `day`; later ones (a replay) are ignored. True if it was recorded.
    @discardableResult
    mutating func record(_ outcome: Outcome, on day: DailyCaseDay) -> Bool {
        guard results[day.description] == nil else { return false }
        results[day.description] = outcome
        return true
    }

    /// Consecutive solved days ending today, or ending yesterday while today is still unplayed.
    func streak(asOf today: DailyCaseDay) -> Int {
        var day = result(on: today) == nil ? today.adding(days: -1) : today
        var count = 0
        while result(on: day) == .solved {
            count += 1
            day = day.adding(days: -1)
        }
        return count
    }

    var solvedCount: Int { results.values.filter { $0 == .solved }.count }
}

/// Keeps the log in `UserDefaults`.
@MainActor
enum DailyCaseLogStore {
    static let key = "AlibiDailyCaseLog"

    static func load(_ defaults: UserDefaults = .standard) -> DailyCaseLog {
        guard let data = defaults.data(forKey: key),
              let log = try? JSONDecoder().decode(DailyCaseLog.self, from: data) else { return DailyCaseLog() }
        return log
    }

    static func save(_ log: DailyCaseLog, _ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(log) { defaults.set(data, forKey: key) }
    }
}
