// AI/Live/AdmissionBeat.swift
// No FoundationModels import. Decision D44: when a story breaks, the admission is the case's own text, and
// the model may put one short beat of reaction in front of it. This file says what a beat may be (pure
// rules) and makes the one attempt at getting one from a session.
import Foundation

/// The beat of reaction before an authored admission.
///
/// A beat is one sentence of at most `LiveTuning.beatMaximumWords` words. It carries no digit, no clock time,
/// no case entity (the guard's vocabulary: names, evidence titles, places) and no other word of the case's
/// own text, no negation, no first-person subject, no past tense and none of the words that read as owning
/// up or as guessing who did it. So it can neither add to the admission nor take any of it back, and it
/// cannot describe anything in the case. Anything else is no beat, and the admission is spoken alone.
enum AdmissionBeat {
    /// Why `text` cannot be a beat (sorted); nil when it can.
    ///
    /// `complete` is false while the text is still streaming: its last word may be unfinished, so that word
    /// is not judged yet and an empty text is not a problem.
    ///
    /// `caseWords` is `vocabulary(of:)` for the case: the beat may use none of them.
    static func problems(in text: String, caseEntities: Set<String>, caseWords: Set<String> = [],
                         promptLine: String? = nil, speakers: [String] = [], complete: Bool = true) -> [String]? {
        let line = unquoted(LiveInterrogator.tidy(text))
        var found: [String] = []

        var words = Self.words(of: line)
        var judged = line
        if !complete, let last = line.last, last.isLetter || last == "'" || last == "\u{2019}" {
            if !words.isEmpty { words.removeLast() }
            judged = String(line[..<lastWordStart(in: line)])
        }
        if complete, words.isEmpty { found.append("empty") }

        if line.contains(where: { markup.contains($0) }) { found.append("markup") }
        if line.contains(where: \.isNumber) { found.append("digit") }
        if sentences(in: line) > 1 { found.append("more than one sentence") }
        if words.count > LiveTuning.beatMaximumWords { found.append("more than \(LiveTuning.beatMaximumWords) words") }
        for word in words {
            if negations.contains(word) || word.hasSuffix("n't") { found.append("negation: \(word)") }
            if firstPerson.contains(word) { found.append("first person: \(word)") }
            if pastTense.contains(word) || isRegularPast(word) { found.append("past tense: \(word)") }
            if isCaseWord(word, in: caseWords) { found.append("case word: \(word)") }
        }
        let normalized = ClaimGuard.normalizeText(judged)
        if containsNoOne(words) { found.append("negation: no one") }
        for phrase in owningUp where ClaimGuard.containsWords(normalized, phrase) { found.append("owning up: \(phrase)") }
        for mention in ClaimGuard().mentions(in: judged, caseEntities: caseEntities).sorted() {
            found.append("names: \(mention)")
        }
        if PromptEcho.isEcho(line, speakers: speakers, promptLine: promptLine) { found.append("echoes the prompt") }
        return found.isEmpty ? nil : Array(Set(found)).sorted()
    }

    /// The beat as it is shown: one line, without quotation marks around it, closed with a full stop when it
    /// ends on a letter.
    static func polished(_ text: String) -> String {
        var line = unquoted(LiveInterrogator.tidy(text))
        if let last = line.last, last.isLetter { line.append(".") }
        return line
    }

    /// The whole reply: the beat, when there is one, and then the admission exactly as authored.
    static func reply(beat: String?, admission: String) -> String {
        guard let beat, !beat.isEmpty else { return admission }
        return beat + " " + admission
    }

    // MARK: Lexicon

    /// Stage directions, labels and quoted speech have no place in a beat.
    private static let markup: Set<Character> = ["*", "_", "#", "[", "]", "(", ")", "{", "}", "<", ">", ":", "\"", "\u{201C}", "\u{201D}"]

    /// Negations, and the words that deny without one ("Ah—this is wrong." before an admission).
    static let negations: Set<String> = [
        "never", "not", "no", "none", "nobody", "nothing", "nowhere", "neither", "nor", "cannot", "nope", "nah",
        "wrong", "impossible", "unthinkable", "untrue", "false", "nonsense",
    ]

    /// Every first-person subject, so no beat can say what the suspect did, saw or was.
    static let firstPerson: Set<String> = [
        "i", "i'm", "i've", "i'd", "i'll", "im", "ive", "we", "we're", "we've", "we'd", "we'll",
    ]

    /// Irregular past forms; regular ones are caught by their ending. A beat is a reaction in the present, so
    /// it cannot narrate an event.
    static let pastTense: Set<String> = [
        "was", "were", "had", "did", "been", "went", "gone", "saw", "seen", "heard", "left", "took", "taken",
        "gave", "given", "came", "got", "made", "said", "told", "found", "knew", "known", "thought", "kept",
        "put", "ran", "stood", "sat", "lost", "broke", "broken", "hid", "hidden", "held", "brought", "caught",
        "met", "sent", "wrote", "written", "stole", "stolen", "fell", "felt", "began", "done",
    ]

    /// Words that read as owning up to the whole affair, as a guess about it, or as putting it on someone
    /// else: the guard's own list of such phrases, and the ones a short reaction is most likely to reach for.
    static let owningUp: [String] = StoryGuard.incriminating + [
        "guilty", "confess", "confession", "got me", "have me", "found me out", "game is up", "game up",
        "did it", "done it", "thief", "culprit", "blame", "my fault",
        // and the ones that put it on someone else
        "setup", "set up", "frame", "trap", "betrayal", "betray", "liar", "lie", "lies",
    ].map(ClaimGuard.normalizeText)

    // MARK: The case's own words

    /// Every word of four letters or more that the case file uses anywhere (the setting, the briefing, topics,
    /// facts, evidence, the suspects and all they can say, the solution), as stems, without the everyday
    /// words. A beat that uses one of them is describing the case ("Paint on the spine, the wrong shade."),
    /// which a reaction must not do.
    static func vocabulary(of caseFile: CaseFile) -> Set<String> {
        var texts = [caseFile.title, caseFile.briefing, caseFile.setting, caseFile.meta.location, caseFile.meta.tagline,
                     caseFile.solution.motive, caseFile.solution.method, caseFile.solution.narrative]
        for topic in caseFile.topics { texts.append(topic.label); texts.append(contentsOf: topic.keywords) }
        for fact in caseFile.facts { texts.append(fact.text); texts.append(fact.place ?? "") }
        for evidence in caseFile.evidence { texts.append(evidence.title); texts.append(evidence.detail) }
        for suspect in caseFile.suspects {
            texts.append(suspect.name)
            texts.append(suspect.role)
            for memory in suspect.memories { texts.append(contentsOf: memory.allClaims(of: suspect.id).map(\.text)) }
        }
        var out = Set<String>()
        for text in texts {
            for word in words(of: text) where word.count >= 4 && !everyday.contains(word) { out.insert(stem(word)) }
        }
        return out
    }

    static func isCaseWord(_ word: String, in caseWords: Set<String>) -> Bool {
        word.count >= 4 && !everyday.contains(word) && caseWords.contains(stem(word))
    }

    /// "paints", "painted" and "painting" are "paint".
    static func stem(_ word: String) -> String {
        var w = word
        if w.hasSuffix("'s") { w.removeLast(2) }
        for (suffix, shortest) in [("ing", 6), ("ed", 5), ("es", 5)] where w.hasSuffix(suffix) && w.count >= shortest {
            return String(w.dropLast(suffix.count))
        }
        if w.hasSuffix("s"), !w.hasSuffix("ss"), w.count >= 4 { w.removeLast() }
        return w
    }

    /// Words a reaction may use even when the case's text uses them too.
    static let everyday: Set<String> = [
        "that", "this", "these", "those", "there", "here", "then", "than", "what", "when", "where", "which", "while",
        "with", "from", "into", "about", "have", "your", "yours", "mine", "they", "them", "their", "well", "fine",
        "good", "very", "quite", "rather", "really", "truly", "just", "only", "such", "like", "must", "will", "would",
        "could", "should", "shall", "might", "right", "indeed", "course", "enough", "again", "always", "already",
        "still", "even", "ever", "also", "some", "every", "each", "both", "more", "most", "much", "many", "little",
        "long", "after", "before", "because", "though", "until", "upon", "please", "thank", "thanks", "sorry", "dear",
        "lord", "heavens", "heaven", "goodness", "gracious", "detective", "suppose", "mean", "know", "think", "look",
        "come", "that's", "it's", "what's", "there's", "here's", "you're", "you've", "you'd", "you'll", "does",
        "being", "sure", "true", "thing", "things", "something", "anything", "everything", "someone", "anyone",
        "everyone", "time", "moment", "mind", "word", "words", "sake", "mercy", "bother", "trouble",
    ]

    // MARK: Text

    /// Lowercase words; an apostrophe stays inside its word ("didn't").
    static func words(of text: String) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'") {
            if ch.isLetter || ch.isNumber || ch == "'" {
                current.append(ch)
            } else if !current.isEmpty {
                out.append(current)
                current = ""
            }
        }
        if !current.isEmpty { out.append(current) }
        return out.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) }.filter { !$0.isEmpty }
    }

    /// "walked", "happened"; not "indeed" or "need".
    private static func isRegularPast(_ word: String) -> Bool {
        word.count > 3 && word.hasSuffix("ed") && !word.hasSuffix("eed")
    }

    private static func containsNoOne(_ words: [String]) -> Bool {
        zip(words, words.dropFirst()).contains { $0 == "no" && $1 == "one" }
    }

    /// Sentences begun: a new one starts at the first letter after a full stop, a question mark or an
    /// exclamation mark. An ellipsis is a pause, not an end.
    static func sentences(in text: String) -> Int {
        var count = 0
        var open = false
        var ended = false
        let characters = Array(text)
        for (index, ch) in characters.enumerated() {
            if ch.isLetter || ch.isNumber {
                if !open || ended { count += 1 }
                open = true
                ended = false
            } else if ch == "!" || ch == "?" {
                ended = open
            } else if ch == "." {
                let inEllipsis = (index > 0 && characters[index - 1] == ".")
                    || (index + 1 < characters.count && characters[index + 1] == ".")
                if !inEllipsis { ended = open }
            }
        }
        return count
    }

    private static func lastWordStart(in line: String) -> String.Index {
        var index = line.endIndex
        while index > line.startIndex {
            let before = line.index(before: index)
            let ch = line[before]
            guard ch.isLetter || ch.isNumber || ch == "'" || ch == "\u{2019}" else { break }
            index = before
        }
        return index
    }

    /// Drops one pair of quotation marks around the whole line.
    private static func unquoted(_ line: String) -> String {
        let pairs: [(Character, Character)] = [("\"", "\""), ("\u{201C}", "\u{201D}")]
        for (open, close) in pairs where line.count >= 2 && line.first == open && line.last == close {
            return String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        return line
    }
}

// MARK: - The attempt

extension AdmissionBeat {
    /// How the one attempt at a beat ended.
    enum Outcome: Sendable {
        /// The model spoke a beat, already polished.
        case spoken(String)
        /// The model's text broke the rules; it was stopped as soon as it did. What it had said by then is
        /// kept for the console line only.
        case rejected([String], said: String)
        /// No text in time, or the beat was not finished in time.
        case slow
        /// The session threw.
        case failed(any Error)
        case cancelled
    }

    /// Asks `driver` once. The beat's text is passed to `partial` as it streams, for as long as it keeps
    /// to the rules; the first text that breaks them stops the generation. Never throws.
    static func attempt(on driver: any SessionDriving, prompt: String, caseEntities: Set<String>,
                        caseWords: Set<String> = [], promptLine: String? = nil, speakers: [String] = [],
                        deadline: ReplyDeadline = .beat,
                        partial: @escaping @Sendable (String) -> Void) async -> Outcome {
        let verdict = Verdict()
        do {
            let output = try await DeadlineRace.run(firstToken: deadline.firstToken, total: deadline.total,
                                                    stoppable: { onText, stop in
                try await driver.respond(to: prompt) { raw in
                    let text = LiveInterrogator.tidy(raw)
                    guard !text.isEmpty, verdict.problems == nil else { return }
                    onText()
                    if let problems = problems(in: text, caseEntities: caseEntities, caseWords: caseWords,
                                               promptLine: promptLine, speakers: speakers, complete: false) {
                        verdict.reject(problems, said: text)
                        stop()
                    } else {
                        partial(text)
                    }
                }
            })
            if let problems = verdict.problems { return .rejected(problems, said: verdict.said) }
            if let problems = problems(in: output.text, caseEntities: caseEntities, caseWords: caseWords,
                                       promptLine: promptLine, speakers: speakers) {
                return .rejected(problems, said: LiveInterrogator.tidy(output.text))
            }
            return .spoken(polished(output.text))
        } catch is ReplyStopped {
            return .rejected(verdict.problems ?? [], said: verdict.said)
        } catch is ReplyTimedOut {
            return Task.isCancelled ? .cancelled : .slow
        } catch {
            if Task.isCancelled { return .cancelled }
            if let problems = verdict.problems { return .rejected(problems, said: verdict.said) }
            return .failed(error)
        }
    }

    private final class Verdict: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [String]?
        private var text = ""
        var problems: [String]? { lock.withLock { found } }
        var said: String { lock.withLock { text } }
        func reject(_ problems: [String], said: String) {
            lock.withLock {
                guard found == nil else { return }
                found = problems
                text = said
            }
        }
    }
}
