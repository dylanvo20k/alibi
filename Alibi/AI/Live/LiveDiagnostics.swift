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
        /// The parts objected to were left out and the rest of the model's reply was kept.
        case trimmed
    }

    /// `ALIBI_LIVE error who=<id> attempt=<n> type=<error type> description=<what it says>`: a generation
    /// threw an error the classifier has no class for. `attempt` counts sessions within the turn.
    static func errorLine(who: String, attempt: Int, error: any Error) -> String {
        "ALIBI_LIVE error who=\(who) attempt=\(attempt) type=\(String(reflecting: type(of: error))) "
            + "description=\(oneLine(String(describing: error))) localized=\(oneLine(error.localizedDescription))"
    }

    /// `ALIBI_LIVE guard who=<id> tripped=<guard> action=<regenerate|replaced|trimmed> detail=<terms or
    /// problems, or for a trim what was left out>`.
    static func guardLine(who: String, tripped: GuardTrip, action: GuardAction, detail: [String]) -> String {
        "ALIBI_LIVE guard who=\(who) tripped=\(tripped.rawValue) action=\(action.rawValue) "
            + "detail=\(oneLine(detail.joined(separator: "; ")))"
    }

    /// `ALIBI_LIVE degraded who=<id> reason=<why>`: the suspect answers in the engine's words from here on.
    static func degradedLine(who: String, reason: String) -> String {
        "ALIBI_LIVE degraded who=\(who) reason=\(oneLine(reason))"
    }

    /// `ALIBI_LIVE admission who=<id> beat=spoken` or `ALIBI_LIVE admission who=<id> beat=none why=<reason>`
    /// (for a beat that broke the rules, `why=rules(<which>) said=<what the model had said>`):
    /// a story broke and the admission was spoken in the authored words (decision D44), after a beat of
    /// reaction from the model or, when `why` says so, without one. `who` is the suspect, or
    /// `<speaker>(overheard)` for a line of an overheard conversation.
    static func admissionLine(who: String, beat: AdmissionBeat.Outcome?, classify: FailureClassifier) -> String {
        let head = "ALIBI_LIVE admission who=\(who) "
        switch beat {
        case .spoken?: return head + "beat=spoken"
        case .rejected(let problems, let said)?:
            return head + "beat=none why=rules(\(oneLine(problems.joined(separator: "; ")))) said=\(oneLine(said))"
        case .slow?: return head + "beat=none why=slow"
        case .failed(let error)?: return head + "beat=none why=error(\(classify(error)))"
        case .cancelled?: return head + "beat=none why=cancelled"
        case nil: return head + "beat=none why=degraded"
        }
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
