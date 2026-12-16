// Features/GameCenter/Achievements.swift
// What a finished case earns. Pure Foundation: the rules read a run record, never the store.
import Foundation

/// The six brass trophies. The raw value is the stable key used on the shelf and in saved data.
enum Achievement: String, CaseIterable, Codable, Sendable, Identifiable {
    case caseClosed, liarsUndone, unaided, economical, swiftEye, airtight

    var id: String { rawValue }

    /// Game Center achievement identifier (configure the same IDs in App Store Connect).
    var gameCenterID: String { "\(GameCenterFeature.idPrefix).achievement.\(rawValue)" }

    var title: String {
        switch self {
        case .caseClosed: "Case Closed"
        case .liarsUndone: "Every Lie Broken"
        case .unaided: "No Hints Needed"
        case .economical: "Few Words"
        case .swiftEye: "Swift Eye"
        case .airtight: "Airtight"
        }
    }

    var detail: String {
        switch self {
        case .caseClosed: "Name the culprit and make the case stick."
        case .liarsUndone: "Break every lie and draw out every withheld fact in one case."
        case .unaided: "Solve a case without comparing statements and before the evidence nudge."
        case .economical: "Solve a case in \(AchievementRules.economicalQuestionLimit) questions or fewer."
        case .swiftEye: "Find every piece of evidence within \(Int(AchievementRules.swiftEyeSeconds)) seconds."
        case .airtight: "Establish motive, means and opportunity in one accusation."
        }
    }

    var systemImage: String {
        switch self {
        case .caseClosed: "trophy.fill"
        case .liarsUndone: "theatermasks.fill"
        case .unaided: "eye.slash.fill"
        case .economical: "questionmark.bubble.fill"
        case .swiftEye: "hourglass"
        case .airtight: "star.fill"
        }
    }

    /// Shelf order, left to right.
    static let shelfOrder: [Achievement] = [.caseClosed, .liarsUndone, .unaided, .economical, .swiftEye, .airtight]
}

/// Everything about one finished case that the rules look at. Built by `RunTracker`.
struct CaseRunRecord: Codable, Sendable, Hashable {
    var caseID: String
    var outcome: Outcome
    /// Questions and presentations that counted against a suspect's limit.
    var questionsAsked: Int
    /// Lies plus withheld facts in the case.
    var deceptionsTotal: Int
    /// Of those, how many the player broke or unlocked.
    var deceptionsBroken: Int
    var comparesUsed: Int
    var evidenceTotal: Int
    /// Seconds from the start of the investigation until the last piece was taken; nil if never all found.
    var allEvidenceAfter: Double?
    var motive: Support
    var means: Support
    var opportunity: Support
}

enum AchievementRules {
    static let economicalQuestionLimit = 12
    static let swiftEyeSeconds: Double = 60
    /// Matches the evidence counter's nudge (SceneHUD.nudgeAfter).
    static let hintNudgeSeconds: Double = 120

    static func earned(by run: CaseRunRecord) -> Set<Achievement> {
        var result: Set<Achievement> = []
        let solved = run.outcome == .solved
        if solved { result.insert(.caseClosed) }
        if run.deceptionsTotal > 0, run.deceptionsBroken >= run.deceptionsTotal { result.insert(.liarsUndone) }
        if let after = run.allEvidenceAfter, run.evidenceTotal > 0, after <= swiftEyeSeconds { result.insert(.swiftEye) }
        if solved {
            let nudged = (run.allEvidenceAfter ?? .infinity) > hintNudgeSeconds
            if run.comparesUsed == 0, !nudged { result.insert(.unaided) }
            if run.questionsAsked <= economicalQuestionLimit { result.insert(.economical) }
            if [run.motive, run.means, run.opportunity].allSatisfy({ $0 == .established }) { result.insert(.airtight) }
        }
        return result
    }

    /// The leaderboard score for a run, or nil when it does not qualify (only solved cases are ranked).
    static func leaderboardScore(for run: CaseRunRecord) -> Int? {
        run.outcome == .solved ? run.questionsAsked : nil
    }

    /// Fractional progress toward each achievement after this run, for Game Center's percentComplete.
    static func progress(of run: CaseRunRecord) -> [Achievement: Double] {
        let earned = earned(by: run)
        var result: [Achievement: Double] = [:]
        for a in Achievement.allCases { result[a] = earned.contains(a) ? 100 : 0 }
        if !earned.contains(.liarsUndone), run.deceptionsTotal > 0 {
            result[.liarsUndone] = (100 * Double(run.deceptionsBroken) / Double(run.deceptionsTotal)).rounded(.down)
        }
        return result
    }
}
