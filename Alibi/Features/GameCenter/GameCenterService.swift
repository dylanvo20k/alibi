// Features/GameCenter/GameCenterService.swift
// The only file that talks to GameKit. Signing in is optional: without an account (or without the
// Game Center capability) the trophies still fill the shelf and reports wait in the ledger.
import Foundation
import GameKit
import Observation
import UIKit

@MainActor @Observable
final class GameCenterService {
    enum Status: Equatable, Sendable {
        case off                     // feature disabled or running tests
        case signingIn
        case signedIn(String)        // display name
        case unavailable(String)     // a short reason for the trophy room footer
    }

    private(set) var status: Status = .off
    /// Set when Game Center hands us its sign-in screen; the trophy room presents it.
    @ObservationIgnored private var signInController: UIViewController?
    private(set) var hasSignInScreen = false

    var isSignedIn: Bool { if case .signedIn = status { true } else { false } }

    func authenticate(onSignedIn: @escaping @MainActor () -> Void) {
        guard GameCenterFeature.isEnabled, !GameCenterFeature.isRunningTests else { status = .off; return }
        status = .signingIn
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let controller {
                    self.signInController = controller
                    self.hasSignInScreen = true
                    self.status = .unavailable("Sign in to Game Center to share your trophies.")
                    return
                }
                self.signInController = nil
                self.hasSignInScreen = false
                if GKLocalPlayer.local.isAuthenticated {
                    self.status = .signedIn(GKLocalPlayer.local.displayName)
                    onSignedIn()
                } else {
                    self.status = .unavailable(error == nil ? "Game Center is off." : "Game Center is not available right now.")
                }
            }
        }
    }

    /// Presents Game Center's own sign-in screen if it offered one.
    func presentSignIn() {
        guard let controller = signInController, let top = Self.topController() else { return }
        top.present(controller, animated: true)
    }

    /// Opens the Game Center dashboard on the achievements or one case's leaderboard.
    func openDashboard(leaderboardCaseID: String? = nil) {
        guard isSignedIn else { return }
        if let caseID = leaderboardCaseID {
            GKAccessPoint.shared.trigger(leaderboardID: GameCenterFeature.leaderboardID(caseID: caseID),
                                         playerScope: .global, timeScope: .allTime) {}
        } else {
            GKAccessPoint.shared.trigger(state: .achievements) {}
        }
    }

    /// Sends what the ledger still owes Game Center. Returns what was acknowledged.
    func flush(achievements: Set<Achievement>, scores: [String: Int]) async -> (achievements: Set<Achievement>, scores: [String: Int]) {
        guard isSignedIn else { return ([], [:]) }
        var sentAchievements: Set<Achievement> = []
        if !achievements.isEmpty {
            let reports = achievements.map { a -> GKAchievement in
                let report = GKAchievement(identifier: a.gameCenterID)
                report.percentComplete = 100
                report.showsCompletionBanner = true
                return report
            }
            do {
                try await GKAchievement.report(reports)
                sentAchievements = achievements
            } catch {}
        }
        var sentScores: [String: Int] = [:]
        for (caseID, score) in scores {
            do {
                try await GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local,
                                                    leaderboardIDs: [GameCenterFeature.leaderboardID(caseID: caseID)])
                sentScores[caseID] = score
            } catch {}
        }
        return (sentAchievements, sentScores)
    }

    private static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
