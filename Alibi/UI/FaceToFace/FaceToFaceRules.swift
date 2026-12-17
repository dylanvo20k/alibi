// UI/FaceToFace/FaceToFaceRules.swift
// SF2 Face to Face: who a statement can be put to, and what came of it. Pure over the game state.
// Owned by INT. Nothing here decides disclosure: a confrontation is `present(.claim)` with staging.
import Foundation

enum FaceToFaceRules {
    /// One suspect a statement could be put to.
    struct Host: Hashable, Sendable, Identifiable {
        var id: SuspectID
        var name: String
        /// False when the suspect has no questions left (a confrontation costs one of theirs).
        var canAsk: Bool
    }

    enum Outcome: String, Codable, Sendable, Hashable {
        /// The host's story gave way.
        case broke
        /// The host answered and stood by their story.
        case held
        /// No reply was recorded (the turn was cancelled and refunded).
        case cancelled
    }

    /// The speaker of a statement entry; nil for evidence and contradictions.
    static func visitor(of entry: NotebookEntry) -> SuspectID? {
        if case .statement(let statement) = entry.content { return statement.suspect }
        return nil
    }

    /// Every other suspect, in case order, for a statement entry. Empty for anything else or a closed case.
    static func hosts(for entry: NotebookEntry, caseFile: CaseFile?, state: GameState?) -> [Host] {
        guard let caseFile, let state, state.verdict == nil, let visitor = visitor(of: entry),
              caseFile.suspects.contains(where: { $0.id == visitor })
        else { return [] }
        return caseFile.suspects.filter { $0.id != visitor }.map {
            Host(id: $0.id, name: $0.name, canAsk: state.canAsk($0.id))
        }
    }

    /// Whether this statement can be put to `host` right now. `busy` is true while a reply streams, the judge
    /// runs, or another confrontation plays.
    static func canConfront(_ host: SuspectID, with entry: NotebookEntry, caseFile: CaseFile?, state: GameState?,
                            busy: Bool) -> Bool {
        guard !busy else { return false }
        return hosts(for: entry, caseFile: caseFile, state: state).contains { $0.id == host && $0.canAsk }
    }

    /// The outcome of the presentation recorded at `index` of the host's transcript (the player's message).
    /// The reply is the next message from the host.
    static func outcome(in transcript: [ChatMessage], presentedAt index: Int) -> (Outcome, ClaimID?) {
        guard index < transcript.count, transcript[index].author == .player,
              case .claim(let claim)? = transcript[index].presented
        else { return (.cancelled, nil) }
        guard index + 1 < transcript.count, let reply = transcript[index + 1].reply else { return (.cancelled, claim) }
        return (reply.brokeMemories.isEmpty ? .held : .broke, claim)
    }

    /// A player message that put another suspect's words to `host`: the speaker of the presented claim.
    static func visitor(in message: ChatMessage, host: SuspectID, caseFile: CaseFile?) -> SuspectID? {
        guard message.author == .player, case .claim(let id)? = message.presented,
              let claim = caseFile?.claim(withID: id), claim.suspect != host
        else { return nil }
        return claim.suspect
    }
}
