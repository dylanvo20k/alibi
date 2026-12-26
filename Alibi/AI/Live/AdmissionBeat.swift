// AI/Live/AdmissionBeat.swift
// No FoundationModels import. Decision D44: when a story breaks, the admission is the case's own text, and
// the model may put one short beat of reaction in front of it. This file says what a beat may be (pure
// rules) and makes the one attempt at getting one from a session.
import Foundation

/// The beat of reaction before an authored admission.
///
/// A beat is one sentence of at most `LiveTuning.beatMaximumWords` words. It carries no digit, no clock time,
/// no case entity (the guard's vocabulary: names, evidence titles, places), no negation, no first-person
/// subject, no past tense and none of the words that read as owning up or as guessing who did it. So it can
/// neither add to the admission nor take any of it back. Anything else is no beat, and the admission is
/// spoken alone.
enum AdmissionBeat {
    /// Why `text` cannot be a beat (sorted); nil when it can.
    ///
    /// `complete` is false while the text is still streaming: its last word may be unfinished, so that word
    /// is not judged yet and an empty text is not a problem.
    static func problems(in text: String, caseEntities: Set<String>, promptLine: String? = nil,
                         speakers: [String] = [], complete: Bool = true) -> [String]? {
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

    static let negations: Set<String> = [
        "never", "not", "no", "none", "nobody", "nothing", "nowhere", "neither", "nor", "cannot", "nope", "nah",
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

    /// Words that read as owning up to the whole affair, or as a guess about it: the guard's own list of
    /// such phrases, and the ones a short reaction is most likely to reach for.
    static let owningUp: [String] = StoryGuard.incriminating + [
        "guilty", "confess", "confession", "got me", "have me", "found me out", "game is up", "game up",
        "did it", "done it", "thief", "culprit", "blame", "my fault",
    ].map(ClaimGuard.normalizeText)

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
        /// The model's text broke the rules; it was stopped as soon as it did.
        case rejected([String])
        /// No text in time, or the beat was not finished in time.
        case slow
        /// The session threw.
        case failed(any Error)
        case cancelled
    }

    /// Asks `driver` once. The beat's text is passed to `partial` as it streams, for as long as it keeps
    /// to the rules; the first text that breaks them stops the generation. Never throws.
    static func attempt(on driver: any SessionDriving, prompt: String, caseEntities: Set<String>,
                        promptLine: String? = nil, speakers: [String] = [], deadline: ReplyDeadline = .beat,
                        partial: @escaping @Sendable (String) -> Void) async -> Outcome {
        let verdict = Verdict()
        do {
            let output = try await DeadlineRace.run(firstToken: deadline.firstToken, total: deadline.total,
                                                    stoppable: { onText, stop in
                try await driver.respond(to: prompt) { raw in
                    let text = LiveInterrogator.tidy(raw)
                    guard !text.isEmpty, verdict.problems == nil else { return }
                    onText()
                    if let problems = problems(in: text, caseEntities: caseEntities, promptLine: promptLine,
                                               speakers: speakers, complete: false) {
                        verdict.reject(problems)
                        stop()
                    } else {
                        partial(text)
                    }
                }
            })
            if let problems = verdict.problems { return .rejected(problems) }
            if let problems = problems(in: output.text, caseEntities: caseEntities, promptLine: promptLine,
                                       speakers: speakers) {
                return .rejected(problems)
            }
            return .spoken(polished(output.text))
        } catch is ReplyStopped {
            return .rejected(verdict.problems ?? [])
        } catch is ReplyTimedOut {
            return Task.isCancelled ? .cancelled : .slow
        } catch {
            if Task.isCancelled { return .cancelled }
            if let problems = verdict.problems { return .rejected(problems) }
            return .failed(error)
        }
    }

    private final class Verdict: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [String]?
        var problems: [String]? { lock.withLock { found } }
        func reject(_ problems: [String]) { lock.withLock { if found == nil { found = problems } } }
    }
}
