import Foundation

// SF8 The Confession. After a proven case the culprit confesses in their own voice; after a weak case they
// give a non-confession. Pure types; the voices live in AI/Live and AI/Scripted. The brief exists only once
// the case has a verdict: the game is over, so the solution may be used.

/// Everything a confession may draw on.
struct ConfessionBrief: Sendable, Hashable {
    var caseTitle: String
    var culprit: SuspectID
    var name: String
    var role: String
    /// The persona's voice and demeanor, for the live voice.
    var voice: String
    var demeanor: String
    /// True on `solved`: a confession. False on `rightCulpritWeakCase`: a non-confession.
    var proven: Bool
    /// What happened, for a confession only (empty for a non-confession, which must not explain the crime).
    var narrative: String
    var motive: String
    var method: String
    /// The authored line: `Solution.confession` or `nonConfession`. The fallback and the scripted text.
    var authored: String

    /// Nil before a verdict, after a wrong accusation (the culprit walked free), and when the case authors no
    /// line for this outcome.
    init?(caseFile: CaseFile, state: GameState) {
        guard let outcome = state.verdict?.rules.outcome, outcome != .wrongCulprit,
              let suspect = caseFile.suspects.first(where: { $0.id == caseFile.solution.culprit }) else { return nil }
        let solution = caseFile.solution
        let proven = outcome == .solved
        let authored = (proven ? solution.confession : solution.nonConfession)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !authored.isEmpty else { return nil }
        caseTitle = caseFile.title
        culprit = suspect.id
        name = suspect.name
        role = suspect.role
        voice = suspect.persona.voice
        demeanor = suspect.persona.demeanor
        self.proven = proven
        narrative = proven ? solution.narrative : ""
        motive = proven ? solution.motive : ""
        method = proven ? solution.method : ""
        self.authored = authored
    }

    /// The text a confession may restate: names, times and places outside it are fabrication.
    var groundText: String {
        [caseTitle, name, role, narrative, motive, method, authored].joined(separator: "\n")
    }
}

/// The confession as it is spoken: complete sentences so far, then the finished line.
enum ConfessionEvent: Sendable, Hashable {
    /// Every sentence released so far, joined. Never holds an unchecked sentence.
    case partial(String)
    case final(ConfessionLine)
}

struct ConfessionLine: Sendable, Hashable {
    enum Origin: Sendable, Hashable { case model, authored }
    var text: String
    var origin: Origin
}

/// A culprit's voice after the verdict. The stream never throws for model errors: it falls back to the
/// authored line. It throws only on cancellation.
protocol Confessing: Sendable {
    func confess(_ brief: ConfessionBrief) -> AsyncThrowingStream<ConfessionEvent, Error>
}

enum ConfessionText {
    static let maxSentences = 3
    static let maxWords = 70

    /// Sentences of `text`, trimmed, in order.
    static func sentences(_ text: String) -> [String] {
        var result: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sub, _, _, _ in
            if let s = sub?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { result.append(s) }
        }
        return result
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    /// Splits streamed text into sentences known to be complete (a later sentence has begun) and the rest.
    static func completed(in streamed: String) -> (done: [String], pending: String) {
        let all = sentences(streamed)
        guard all.count > 1 else { return ([], streamed) }
        return (Array(all.dropLast()), all.last ?? "")
    }
}
