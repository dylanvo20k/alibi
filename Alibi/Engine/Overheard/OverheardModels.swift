import Foundation

/// Two suspects who stand close enough to talk. Unordered: `SuspectPair(a, b) == SuspectPair(b, a)`.
struct SuspectPair: Hashable, Sendable {
    let first: SuspectID
    let second: SuspectID

    init(_ a: SuspectID, _ b: SuspectID) {
        if a.rawValue <= b.rawValue { first = a; second = b } else { first = b; second = a }
    }

    var members: [SuspectID] { [first, second] }

    func contains(_ id: SuspectID) -> Bool { id == first || id == second }

    func other(than id: SuspectID) -> SuspectID { id == first ? second : first }
}

/// A conversation that is ready to be overheard: who talks, about what, and who starts.
struct OverheardCue: Hashable, Sendable {
    var pair: SuspectPair
    var topic: TopicID
    var opener: SuspectID
}

/// One line of an overheard conversation, as the engine allows it.
struct OverheardBeat: Hashable, Sendable {
    var speaker: SuspectID
    var listener: SuspectID
    /// What the speaker may draw on for this line, rendered in its current disclosure state.
    /// Empty for a short reaction that adds nothing new.
    var claims: [Claim]
    /// Engine-authored text for this line: the scripted path says it, and the live path falls back to it.
    var fallback: String
}

/// Everything a conversation may contain. Built by `OverheardPlanner`; nothing outside it reaches a session.
struct OverheardPlan: Hashable, Sendable, Identifiable {
    var id: UUID
    var cue: OverheardCue
    var topicLabel: String
    var beats: [OverheardBeat]
}

/// A finished line the player heard.
struct OverheardLine: Hashable, Sendable, Identifiable {
    var id: UUID
    var speaker: SuspectID
    var text: String
    /// Claims the engine served for this line. Non-empty lines can be noted as statements.
    var claims: [ClaimID]
    var origin: ReplyOrigin
}

enum OverheardEvent: Sendable {
    /// Cumulative text of the line being spoken.
    case partial(beat: Int, text: String)
    case line(beat: Int, OverheardLine)
}

/// Performs a planned conversation. The live path runs two sessions in dialogue, the scripted path reads
/// the engine's lines. Implementations never throw for model errors (they fall back to `beat.fallback`);
/// the stream throws only on cancellation.
protocol Eavesdropping: Sendable {
    func perform(_ plan: OverheardPlan) -> AsyncThrowingStream<OverheardEvent, Error>
}

/// A conversation that has been (or is being) overheard.
struct OverheardRecord: Hashable, Sendable, Identifiable {
    var id: UUID { plan.id }
    var plan: OverheardPlan
    /// Counted replies per suspect when it started; the next conversation of the pair waits on these.
    var repliesAtStart: [SuspectID: Int]
    var lines: [OverheardLine] = []
}
