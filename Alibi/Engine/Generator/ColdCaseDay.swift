// Engine/Generator/ColdCaseDay.swift
// A cold case belongs to one calendar day in the player's own time zone. The day's string ("2026-12-16") is
// the seed, so everyone who plays on the same day gets the same case.
import Foundation

struct ColdCaseDay: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    var year: Int
    var month: Int
    var day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The calendar day of `date` in `timeZone` (Gregorian, whatever calendar the device uses).
    init(date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2026, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// "2026-12-16"; nil for anything else or an impossible date.
    init?(_ text: String) {
        let parts = text.split(separator: "-").map { Int($0) }
        guard parts.count == 3, let y = parts[0], let m = parts[1], let d = parts[2],
              (1...12).contains(m), (1...Self.daysIn(month: m, year: y)).contains(d) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func < (a: ColdCaseDay, b: ColdCaseDay) -> Bool { a.ordinal < b.ordinal }

    /// Days since 1970-01-01 (proleptic Gregorian), computed without a calendar so it is the same everywhere.
    var ordinal: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    init(ordinal: Int) {
        let z = ordinal + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        self.init(year: yoe + era * 400 + (m <= 2 ? 1 : 0), month: m, day: d)
    }

    func adding(days: Int) -> ColdCaseDay { ColdCaseDay(ordinal: ordinal + days) }

    /// 1 Monday ... 7 Sunday (ISO). 1970-01-01 was a Thursday.
    var isoWeekday: Int {
        let w = ((ordinal % 7) + 7 + 3) % 7      // 0 Monday
        return w + 1
    }

    /// The crossword week: Monday and Tuesday 1, Wednesday and Thursday 2, Friday to Sunday 3.
    var difficulty: Int {
        switch isoWeekday {
        case 1, 2: 1
        case 3, 4: 2
        default: 3
        }
    }

    /// The day as the drawer shows it: "Wednesday 16 December".
    var longTitle: String {
        "\(Self.weekdayNames[isoWeekday - 1]) \(day) \(Self.monthNames[month - 1])"
    }

    /// "Wed 16 Dec".
    var shortTitle: String {
        "\(shortWeekday) \(day) \(Self.monthNames[month - 1].prefix(3))"
    }

    /// "Wed".
    var shortWeekday: String { String(Self.weekdayNames[isoWeekday - 1].prefix(3)) }

    /// Today and the six days before it, newest first.
    func shelf(length: Int = 7) -> [ColdCaseDay] {
        (0..<max(1, length)).map { adding(days: -$0) }
    }

    static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    static let monthNames = ["January", "February", "March", "April", "May", "June", "July", "August",
                             "September", "October", "November", "December"]
}

/// Case IDs of generated cases: "cold-2026-12-16".
enum ColdCaseID {
    static let prefix = "cold-"

    static func make(_ day: ColdCaseDay) -> String { prefix + day.description }

    static func isColdCase(_ caseID: String) -> Bool { caseID.hasPrefix(prefix) }

    static func day(of caseID: String) -> ColdCaseDay? {
        guard isColdCase(caseID) else { return nil }
        return ColdCaseDay(String(caseID.dropFirst(prefix.count)))
    }
}
