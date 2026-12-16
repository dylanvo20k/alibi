// Features/DailyCase/DailyCaseFeature.swift
// The feature switch and launch arguments.
//   -AlibiFeaturedailycase NO     turn the daily case off (on by default)
//   -AlibiDailyCaseDay 2027-01-02 play another day's case (debug builds)
//   -AlibiDailyCaseOpen YES       open the daily case at launch (debug builds)
import Foundation

enum DailyCaseFeature {
    static let flagArgument = "-AlibiFeaturedailycase"
    static let dayArgument = "-AlibiDailyCaseDay"
    static let openArgument = "-AlibiDailyCaseOpen"
    static let defaultEnabled = true

    static func isEnabled(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard let value = value(after: flagArgument, in: arguments) else { return defaultEnabled }
        return !["no", "false", "0", "off"].contains(value.lowercased())
    }

    /// Today in the player's calendar, unless a debug build was launched with another day.
    static func today(_ arguments: [String] = ProcessInfo.processInfo.arguments, now: Date = Date()) -> DailyCaseDay {
        #if DEBUG
        if let value = value(after: dayArgument, in: arguments), let day = DailyCaseDay(string: value) { return day }
        #endif
        return DailyCaseDay(now)
    }

    static func opensAtLaunch(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        #if DEBUG
        guard let value = value(after: openArgument, in: arguments) else { return false }
        return ["yes", "true", "1"].contains(value.lowercased())
        #else
        return false
        #endif
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.lastIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// The reveal caption when the hidden object comes out of the star-chart box. Nil for authored cases.
    static func foundCaption(for caseFile: CaseFile?) -> String? {
        guard let caseFile, DailyCaseGenerator.isDaily(caseFile) else { return nil }
        return "\(caseFile.title), safe all along."
    }

    /// The day a daily case belongs to, from its id.
    static func day(of caseFile: CaseFile) -> DailyCaseDay? {
        guard DailyCaseGenerator.isDaily(caseFile) else { return nil }
        return DailyCaseDay(string: String(caseFile.id.dropFirst(DailyCaseGenerator.idPrefix.count)))
    }
}
