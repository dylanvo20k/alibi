// AI/Live/StoryGuard.swift
// Pure logic. No FoundationModels import. The second half of the reply check, after `ClaimGuard`:
// `ClaimGuard` catches invented times and names; this catches invented *story*.
import Foundation

/// Catches a suspect reply that says more than the engine served, in four ways:
///
/// 1. **Self-incrimination and speculation.** Phrases such as "I was the one", "I took", "someone else must"
///    are rejected unless the suspect's own served or earlier claims contain them.
/// 2. **Invented events.** With nothing served this turn, the reply may not narrate what the suspect did,
///    saw or heard ("I was just checking the east corridor").
/// 3. **Contradictions** of the claims served this turn: staying put versus moving ("stayed all evening"
///    against "I went"), and "never X" against "I X".
/// 4. **Admission drift.** An admission must keep every time in the admitted claims and most of their
///    content words, and must not run much longer than them.
///
/// All matching is on `ClaimGuard.normalizeText` forms, so "I'd planned" is matched as "i d planned".
struct StoryGuard: Sendable {
    init() {}

    /// What a reply is checked against.
    struct Context: Sendable {
        /// Texts of the claims served this turn (the "What you remember" lines).
        var served: [String]
        /// Texts the suspect has said before in this game (earlier served claims).
        var said: [String] = []
        /// True for a presentation that broke a story: `served` are the admissions.
        var isAdmission = false
    }

    /// nil when the reply is acceptable, otherwise a short description of each problem (sorted).
    func problems(in text: String, context: Context) -> [String]? {
        let reply = ClaimGuard.normalizeText(text)
        guard !reply.isEmpty else { return nil }
        let served = context.served.map(ClaimGuard.normalizeText)
        let memory = served + context.said.map(ClaimGuard.normalizeText)
        var found: [String] = []

        for phrase in Self.incriminating where Self.contains(reply, phrase) && !memory.contains(where: { Self.contains($0, phrase) }) {
            found.append("unserved: \(phrase)")
        }
        if served.isEmpty {
            for phrase in Self.events where Self.contains(reply, phrase) && !memory.contains(where: { Self.contains($0, phrase) }) {
                found.append("event: \(phrase)")
            }
        } else {
            found += contradictions(reply: reply, served: served)
        }
        if context.isAdmission, !served.isEmpty {
            found += drift(text: text, reply: reply, admissions: context.served)
        }
        return found.isEmpty ? nil : Array(Set(found)).sorted()
    }

    // MARK: Contradictions

    func contradictions(reply: String, served: [String]) -> [String] {
        var found: [String] = []
        let novel: ([String]) -> [String] = { phrases in
            phrases.filter { p in Self.contains(reply, p) && !served.contains { Self.contains($0, p) } }
        }
        let servedStays = served.contains { s in Self.stays.contains { Self.contains(s, $0) } }
        let servedMoves = served.contains { s in Self.moves.contains { Self.contains(s, $0) } }
        if servedMoves { found += novel(Self.stays).map { "contradicts: \($0)" } }
        if servedStays { found += novel(Self.moves).map { "contradicts: \($0)" } }

        // "I never touched the key" served, "I touched it" said.
        for s in served {
            let w = s.split(separator: " ").map(String.init)
            for (i, word) in w.enumerated() where Self.negations.contains(word) {
                var k = i + 1
                if word == "didn" || word == "did", k < w.count, w[k] == "t" || w[k] == "not" { k += 1 }
                guard k < w.count else { continue }
                for form in Self.affirmativeForms(of: w[k]) {
                    let phrase = "i " + form
                    if Self.contains(reply, phrase), !served.contains(where: { Self.contains($0, phrase) }) {
                        found.append("contradicts: never \(w[k])")
                    }
                }
            }
        }
        return found
    }

    // MARK: Admissions

    /// Minimum share of the admissions' content words the reply must keep.
    static let admissionCoverage = 0.4

    func drift(text: String, reply: String, admissions: [String]) -> [String] {
        var found: [String] = []
        let replyTimes = Set(ClaimGuard.times(in: text).times)
        for admission in admissions {
            for time in ClaimGuard.times(in: admission).times where !replyTimes.contains(time) {
                found.append("drops time: \(time)")
            }
        }
        let wanted = Set(admissions.flatMap { Self.contentWords(ClaimGuard.normalizeText($0)) })
        if !wanted.isEmpty {
            let have = Set(Self.contentWords(reply))
            let share = Double(wanted.intersection(have).count) / Double(wanted.count)
            if share < Self.admissionCoverage { found.append("drifts from admission") }
        }
        let limit = admissions.joined(separator: " ").count * 3 / 2 + 60
        if text.count > limit { found.append("admission too long") }
        return found
    }

    // MARK: Lexicon

    private static func normalized(_ phrases: [String]) -> [String] {
        phrases.map(ClaimGuard.normalizeText).filter { !$0.isEmpty }
    }

    /// Confessions, plans and guesses about who did it.
    static let incriminating = normalized([
        "I was the one", "it was me", "I did it", "I took", "I stole", "I grabbed", "I opened", "I hid",
        "I had planned", "I'd planned", "I planned", "my plan", "what I want", "what I wanted",
        "I saw the case", "saw the case open", "I saw the lens", "I saw who", "I saw someone",
        "someone else must", "must have taken", "must've taken", "must've had", "must have had",
        "who'd trade", "would trade", "I bet", "I suspect", "if you ask me", "gave way", "untouched", "still there",
    ])

    /// First-person narration; only allowed when a memory says it.
    static let events = normalized([
        "I saw", "I heard", "I went", "I left", "I slipped", "I noticed", "I watched", "I walked", "I headed",
        "I was just", "I was checking", "I was on", "I was in the", "I was near", "I was by", "I stayed", "I remained",
    ])

    static let stays = normalized([
        "stayed there all", "remained near", "never left", "didn't leave", "did not leave", "all evening", "all night",
        "throughout the evening", "the whole evening", "the whole time", "never went", "never moved",
    ])

    static let moves = normalized([
        "I went", "I slipped", "I left", "I headed", "I walked", "went up", "went down", "went back",
        "came down", "coming down", "I came", "I ran",
    ])

    private static let negations: Set<String> = ["never", "didn", "did"]

    private static let irregular: [String: [String]] = [
        "go": ["went", "go", "gone"], "went": ["went", "go", "gone"], "see": ["saw", "seen", "see"],
        "saw": ["saw", "seen"], "take": ["took", "taken"], "took": ["took", "taken"], "leave": ["left"],
        "left": ["left"], "come": ["came"], "came": ["came"], "get": ["got"], "have": ["had"], "hear": ["heard"],
        "know": ["knew"], "give": ["gave"], "hold": ["held"], "keep": ["kept"],
    ]

    /// The affirmative forms "I <form>" that contradict "never <verb>".
    static func affirmativeForms(of verb: String) -> [String] {
        if let forms = irregular[verb] { return forms }
        guard verb.count >= 3, verb.allSatisfy(\.isLetter) else { return [] }
        if verb.hasSuffix("ed") { return [verb] }
        return verb.hasSuffix("e") ? [verb + "d"] : [verb + "ed"]
    }

    private static let stopwords: Set<String> = [
        "that", "this", "with", "from", "into", "about", "there", "their", "they", "them", "then", "than", "were",
        "what", "when", "where", "which", "while", "would", "could", "should", "because", "after", "before",
        "have", "been", "just", "only", "very", "some", "said", "tell", "told", "your", "yours", "mine", "here",
        "fine", "yes", "all", "right", "will", "for", "and", "the", "was",
    ]

    static func contentWords(_ normalized: String) -> [String] {
        normalized.split(separator: " ").map(String.init).filter { w in
            w.count >= 4 && !stopwords.contains(w) && !ClaimGuard.isCanonicalTime(w) && !w.allSatisfy(\.isNumber)
        }
    }

    static func contains(_ haystack: String, _ needle: String) -> Bool {
        ClaimGuard.containsWords(haystack, needle)
    }
}
