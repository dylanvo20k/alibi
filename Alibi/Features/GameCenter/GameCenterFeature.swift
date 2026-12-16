// Features/GameCenter/GameCenterFeature.swift
// The switch and identifiers for achievements, leaderboards and the trophy shelf.
import Foundation

enum GameCenterFeature {
    /// On by default. `-AlibiFeaturegamecenter NO` turns the trophies, the shelf and Game Center off.
    static let argument = "-AlibiFeaturegamecenter"

    static var isEnabled: Bool { isEnabled(ProcessInfo.processInfo.arguments) }

    static func isEnabled(_ arguments: [String]) -> Bool {
        guard let index = arguments.lastIndex(of: argument), index + 1 < arguments.count else { return true }
        return !["no", "false", "0"].contains(arguments[index + 1].lowercased())
    }

    /// Prefix for App Store Connect identifiers.
    static let idPrefix = "com.dylanvo20k.alibi"

    /// One "fewest questions" leaderboard per case (sort ascending, integer format, in App Store Connect).
    static func leaderboardID(caseID: String) -> String {
        "\(idPrefix).fewest." + caseID.replacingOccurrences(of: "-", with: "_")
    }

    /// Debug: `-AlibiTrophies all` (or a comma list of achievement keys) pre-fills the shelf for screenshots.
    static func seededTrophies(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Set<Achievement> {
        #if DEBUG
        guard let index = arguments.lastIndex(of: "-AlibiTrophies"), index + 1 < arguments.count else { return [] }
        let value = arguments[index + 1]
        if value == "all" { return Set(Achievement.allCases) }
        return Set(value.split(separator: ",").compactMap { Achievement(rawValue: String($0)) })
        #else
        return []
        #endif
    }

    /// Debug: `-AlibiTrophyRoom YES` opens the trophy room at launch.
    static func opensTrophyRoomAtLaunch(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        #if DEBUG
        guard let index = arguments.lastIndex(of: "-AlibiTrophyRoom"), index + 1 < arguments.count else { return false }
        return ["yes", "true", "1"].contains(arguments[index + 1].lowercased())
        #else
        return false
        #endif
    }

    /// Unit tests and previews never sign in to Game Center.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }
}
