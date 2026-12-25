// AI/Live/LiveDiagnostics.swift
// Console lines that say why a live reply was not the model's own words, so a walkthrough log explains
// itself. Pure string assembly, no FoundationModels import. Printed in DEBUG builds only; nothing here
// reaches the player.
import Foundation

enum LiveDiagnostics {
    /// The check that turned a model reply down.
    enum GuardTrip: String, Sendable {
        case promptEcho = "prompt-echo"
        case claimGuard = "claim-guard"
        case storyGuard = "story-guard"
    }

    /// What happened to the reply that tripped a guard.
    enum GuardAction: String, Sendable {
        /// The model was asked again with the strict prompt.
        case regenerate
        /// The engine's own words were used (`fallback(guardFailed)`).
        case replaced
    }

    /// `ALIBI_LIVE error who=<id> attempt=<n> type=<error type> description=<what it says>`: a generation
    /// threw an error the classifier has no class for. `attempt` counts sessions within the turn.
    static func errorLine(who: String, attempt: Int, error: any Error) -> String {
        "ALIBI_LIVE error who=\(who) attempt=\(attempt) type=\(String(reflecting: type(of: error))) "
            + "description=\(oneLine(String(describing: error))) localized=\(oneLine(error.localizedDescription))"
    }

    /// `ALIBI_LIVE guard who=<id> tripped=<guard> action=<regenerate|replaced> detail=<terms or problems>`.
    static func guardLine(who: String, tripped: GuardTrip, action: GuardAction, detail: [String]) -> String {
        "ALIBI_LIVE guard who=\(who) tripped=\(tripped.rawValue) action=\(action.rawValue) "
            + "detail=\(oneLine(detail.joined(separator: "; ")))"
    }

    /// `ALIBI_LIVE degraded who=<id> reason=<why>`: the suspect answers in the engine's words from here on.
    static func degradedLine(who: String, reason: String) -> String {
        "ALIBI_LIVE degraded who=\(who) reason=\(oneLine(reason))"
    }

    static func emit(_ line: @autoclosure () -> String) {
        #if DEBUG
        print(line())
        fflush(stdout)
        #endif
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
