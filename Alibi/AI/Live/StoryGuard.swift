// AI/Live/StoryGuard.swift
// Pure logic. No FoundationModels import. The second half of the reply check, after `ClaimGuard`:
// `ClaimGuard` catches invented times and names; this catches invented *story*.
import Foundation

/// Catches a suspect reply that says more than the engine served, in four ways:
///
/// 1. **Self-incrimination and speculation.** Phrases such as "I was the one", "I took", "someone else must"
///    are rejected unless the suspect's own served or earlier claims contain them. So are "no one" and
///    "nobody": a suspect may not clear everybody else on their own account.
/// 2. **Invented events.** With nothing served this turn, the reply may not narrate what the suspect did,
///    saw or heard ("I was just checking the east corridor").
/// 3. **Contradictions** of the claims served this turn: staying put versus moving ("stayed all evening"
///    against "I went"), and "never X" against "I X".
/// 4. **Admission drift.** An admission must keep every time in the admitted claims and most of their
///    content words, and must not run much longer than them. (Since decision D44 an admission is the
///    authored text and is not checked; the rule stays for a caller that asks for it.)
/// 5. **Unfounded statements** (`unfounded`). What the suspect says they did, saw or were must come from
///    what they remember: the claims served this turn, what they have told before, and their own stock
///    lines. "I <verb>" needs that verb in the memory; "I was <somewhere>" needs the place in it; "I never
///    <verb> <something>" needs a denial of that something in it. And a sentence that shares almost no
///    word with the memory, the setting or the question is an invention, whoever its subject is.
/// 6. **Telling nothing that was served** (`toldNothing`). The claims served this turn are recorded as what
///    the suspect said, and a pinned statement cites them. A reply that tells none of them (it answers from
///    elsewhere, or repeats an earlier answer) would leave the record and the words apart.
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
        /// The suspect's own stock lines (what they say when they know nothing, deflect, or are unmoved):
        /// authored text, so part of what they may say.
        var ownLines: [String] = []
        /// The public setting and the detective's words this turn: not the suspect's memory, but not
        /// inventions either.
        var background: [String] = []
        /// False leaves rules 5 and 6 out.
        var checksGrounding = true
    }

    /// nil when the reply is acceptable, otherwise a short description of each problem (sorted).
    func problems(in text: String, context: Context) -> [String]? {
        let reply = ClaimGuard.normalizeText(text)
        guard !reply.isEmpty else { return nil }
        let served = context.served.map(ClaimGuard.normalizeText)
        let memory = served + context.said.map(ClaimGuard.normalizeText)
        var found: [String] = []

        // The suspect's own stock lines are theirs to say: "That's past what I saw." is not an invented event.
        let own = memory + context.ownLines.map(ClaimGuard.normalizeText)
        found += unserved(in: reply, memory: own)
        if served.isEmpty {
            for phrase in Self.events where Self.contains(reply, phrase) && !own.contains(where: { Self.contains($0, phrase) }) {
                found.append("event: \(phrase)")
            }
        } else {
            found += contradictions(reply: reply, served: served)
        }
        if context.isAdmission, !served.isEmpty {
            found += drift(text: text, reply: reply, admissions: context.served)
        }
        if context.checksGrounding {
            let memory = context.served + context.said + context.ownLines
            found += unfounded(in: text, memory: memory, background: context.background)
            if toldNothing(in: text, served: context.served) { found.append("tells nothing served") }
        }
        return found.isEmpty ? nil : Array(Set(found)).sorted()
    }

    /// Rule 1 on normalized text: the phrases of `incriminating` and `sweeping` that the memory does not hold.
    func unserved(in reply: String, memory: [String]) -> [String] {
        (Self.incriminating + Self.sweeping)
            .filter { phrase in Self.contains(reply, phrase) && !memory.contains { Self.contains($0, phrase) } }
            .map { "unserved: \($0)" }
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

    // MARK: Unfounded statements

    /// One first-person clause: "I [never] <word> <rest>".
    struct FirstPerson: Hashable, Sendable {
        /// A denial about the past: "I never", "I didn't", "I was not". "I don't gossip" is a habit, not one.
        var negated: Bool
        /// The clause is built on "to be": "I was ...", "I'm ...".
        var isBeing: Bool
        /// The first word after "I" that is not an auxiliary or an adverb; nil when the clause ends there.
        var word: String?
        /// Lemmas of the content words after `word`.
        var rest: [String]
        var clause: String
        /// False for a clause that opens on a past verb and takes its subject from the clause before.
        var hasSubject = true
    }

    /// Minimum share of a sentence's content words that must be known (memory, setting, question).
    static let knownShare = 0.25
    /// A sentence with fewer content words than this is not judged by that share.
    static let judgedSentenceWords = 3

    /// Rule 5. `memory` is what the suspect may tell from; `background` is the setting and the question.
    func unfounded(in text: String, memory: [String], background: [String]) -> [String] {
        let memoryLemmas = Set(memory.flatMap(Self.words).map(Self.lemma))
        let known = memoryLemmas.union(background.flatMap(Self.words).map(Self.lemma))
        let remembered = memory.flatMap(Self.firstPerson)
        var found: [String] = []

        for said in Self.firstPerson(in: text) {
            guard let word = said.word else { continue }
            let base = Self.lemma(word)
            if Self.mental.contains(base) { continue }
            if said.negated {
                // "I didn't see it." says nothing; "I didn't see anyone near the case." does.
                if said.rest.isEmpty, Self.perception.contains(base) { continue }
                let grounded = remembered.contains { memory in
                    guard memory.negated else { return false }
                    if said.rest.isEmpty { return memory.word.map(Self.lemma) == base }
                    return !Set(said.rest).isDisjoint(with: memory.rest)
                }
                if !grounded { found.append("denies: \(said.clause)") }
            } else if said.isBeing, Self.placing.contains(word) {
                // "I was by the dessert table": the table must be remembered. "I was backstage": backstage must.
                let place = said.rest.first ?? (Self.places.contains(word) ? base : nil)
                if let place, !memoryLemmas.contains(place) { found.append("unfounded: \(said.clause)") }
            } else if !memoryLemmas.contains(base) {
                // "I saw the prompt corner" is fine when the memory has the prompt corner in view.
                let seenInMemory = Self.perception.contains(base) && !said.rest.isEmpty
                    && said.rest.allSatisfy(memoryLemmas.contains)
                if !seenInMemory { found.append(said.hasSubject ? "unfounded: i \(word)" : "unfounded: \(said.clause)") }
            }
        }

        for sentence in Self.sentences(of: text) {
            let content = Self.contentLemmas(sentence)
            guard content.count >= Self.judgedSentenceWords else { continue }
            let share = Double(content.filter(known.contains).count) / Double(content.count)
            if share < Self.knownShare { found.append("unfounded sentence: \(sentence)") }
        }
        return found
    }

    /// Minimum share of a served claim's content words a reply must use to count as telling it.
    static let toldShare = 0.3

    /// Rule 6: true when claims were served and the reply tells none of them.
    func toldNothing(in text: String, served: [String]) -> Bool {
        guard !served.isEmpty else { return false }
        let reply = Set(Self.words(text).map(Self.lemma))
        return !served.contains { claim in
            let content = Set(Self.contentLemmas(claim))
            guard !content.isEmpty else { return true }
            return Double(content.intersection(reply).count) / Double(content.count) >= Self.toldShare
        }
    }

    // MARK: Trimming

    /// The reply without the parts rule 5 objects to, and what was left out; nil when there is nothing to
    /// leave out, or nothing would be left.
    ///
    /// A whole sentence goes when it is an unfounded sentence. Otherwise a sentence is cut at the dash before
    /// the first stretch that holds an unfounded first-person statement or a phrase of rule 1, and loses
    /// everything from there on; if that is its first stretch, the sentence goes. Every word kept is the
    /// model's own, in its own order: nothing is added but a full stop where a sentence was cut. The caller
    /// checks what is left like any reply.
    func trimmed(_ text: String, context: Context) -> (text: String, dropped: [String])? {
        guard context.checksGrounding else { return nil }
        let memory = context.served + context.said + context.ownLines
        let normalizedMemory = memory.map(ClaimGuard.normalizeText)
        var kept: [String] = []
        var dropped: [String] = []
        for sentence in Self.sentences(of: text) {
            if unfounded(in: sentence, memory: memory, background: context.background)
                .contains(where: { $0.hasPrefix("unfounded sentence") }) {
                dropped.append(sentence)
                continue
            }
            let stretches = Self.stretches(of: sentence)
            let sound = stretches.map { stretch in
                unfounded(in: stretch.text, memory: memory, background: context.background).isEmpty
                    && unserved(in: ClaimGuard.normalizeText(stretch.text), memory: normalizedMemory).isEmpty
            }
            if !sound.contains(false) {
                kept.append(sentence)
                continue
            }
            // Only the end of a sentence is cut: what follows the first unsound stretch goes with it, so that
            // what is kept is the sentence's own beginning and never a piece from its middle.
            let cut = sound.firstIndex(of: false) ?? stretches.count
            dropped.append(stretches[cut...].map { $0.text.trimmingCharacters(in: .whitespaces) + ($0.dash.map(String.init) ?? "") }
                .joined().trimmingCharacters(in: CharacterSet(charactersIn: "\u{2014}\u{2013} ")))
            var rebuilt = ""
            for (index, stretch) in stretches[..<cut].enumerated() {
                rebuilt += stretch.text.trimmingCharacters(in: .whitespaces)
                if index + 1 < cut, let dash = stretch.dash { rebuilt.append(dash) }
            }
            if let last = rebuilt.last, last.isLetter || last.isNumber { rebuilt += "." }
            if Self.words(rebuilt).count > 1 { kept.append(rebuilt) }
        }
        guard !dropped.isEmpty, !kept.isEmpty else { return nil }
        return (kept.joined(separator: " "), dropped)
    }

    /// A sentence cut at its dashes: each stretch and the dash that followed it.
    static func stretches(of sentence: String) -> [(text: String, dash: Character?)] {
        var out: [(text: String, dash: Character?)] = []
        var current = ""
        for ch in sentence {
            if ch == "\u{2014}" || ch == "\u{2013}" {
                out.append((current, ch))
                current = ""
            } else {
                current.append(ch)
            }
        }
        out.append((current, nil))
        return out.filter { !words($0.text).isEmpty }
    }

    /// The first-person clauses of `text`, in order. A clause that opens on a past verb or a past denial
    /// with no subject ("... and watched the stars from the roof", "... and didn't see a soul") carries the
    /// subject on, so it is read the same way.
    /// A habit or an inability ("I don't gossip", "I can't say") is not a statement about the evening and
    /// is left out.
    static func firstPerson(in text: String) -> [FirstPerson] {
        var found: [FirstPerson] = []
        func read(_ clause: [String], after index: Int, hasSubject: Bool) {
            var chain: [String] = []
            var next = index + 1
            while next < clause.count, auxiliaries.contains(clause[next]) || negatives.contains(clause[next]) {
                chain.append(clause[next])
                next += 1
            }
            let negated = chain.contains(where: pastNegatives.contains)
                || (chain.contains { $0 == "not" || $0 == "no" } && chain.contains(where: pastAuxiliaries.contains))
            if !negated, chain.contains(where: negatives.contains) { return }
            let isBeing = (index >= 0 && clause[index] == "i'm") || chain.contains(where: beings.contains)
            let word = next < clause.count ? clause[next] : nil
            let rest = word == nil ? [] : clause[(next + 1)...].filter(isContent).map(lemma)
            found.append(FirstPerson(negated: negated, isBeing: isBeing, word: word, rest: rest,
                                     clause: clause.joined(separator: " "), hasSubject: hasSubject))
        }
        for clause in clauses(of: text) {
            let subjects = clause.indices.filter { firstPersons.contains(clause[$0]) }
            if subjects.isEmpty, let first = clause.first, isPastForm(first) || pastNegatives.contains(first) {
                read(clause, after: -1, hasSubject: false)
            }
            for index in subjects { read(clause, after: index, hasSubject: true) }
        }
        return found
    }

    /// "went", "watched": a past form. The words that are also plain helpers in the present are not.
    static func isPastForm(_ word: String) -> Bool {
        if let base = irregularBases[word] { return base != word && !["is", "are", "am", "has"].contains(word) }
        return word.count >= 5 && word.hasSuffix("ed") && !word.hasSuffix("eed")
    }

    /// Lowercase words, cut into clauses at punctuation and at the conjunctions that start a new clause.
    static func clauses(of text: String) -> [[String]] {
        var out: [[String]] = []
        var current: [String] = []
        func close() {
            if !current.isEmpty { out.append(current); current = [] }
        }
        for piece in pieces(of: text) {
            switch piece {
            case .word(let word):
                if clauseStarters.contains(word) { close() } else { current.append(word) }
            case .stop, .pause:
                close()
            }
        }
        close()
        return out
    }

    /// The sentences of `text`, as written. A full stop after a title ("Mr.") or an initial ("C.") does
    /// not end one.
    static func sentences(of text: String) -> [String] {
        var out: [String] = []
        var current = ""
        var word = ""
        var ended = false
        for ch in text {
            if ended, !ch.isWhitespace, !sentenceEnds.contains(ch), !closers.contains(ch) {
                let done = current.trimmingCharacters(in: .whitespaces)
                if !done.isEmpty { out.append(done) }
                current = ""
                ended = false
            }
            current.append(ch)
            if ch == ".", ClaimGuard.honorifics.contains(word.lowercased()) || word.count == 1 && word != "I" && word.first?.isLetter == true {
                ended = false
            } else if sentenceEnds.contains(ch) {
                ended = true
            } else if !ch.isWhitespace, !closers.contains(ch) {
                ended = false
            }
            if ch.isLetter || ch.isNumber { word.append(ch) } else { word = "" }
        }
        let last = current.trimmingCharacters(in: .whitespaces)
        if !last.isEmpty { out.append(last) }
        return out.filter { !words($0).isEmpty }
    }

    private static let sentenceEnds: Set<Character> = [".", "!", "?", "\u{2026}"]
    /// Marks that may close a sentence after its last stop.
    private static let closers: Set<Character> = ["\"", "\u{201D}", "'", "\u{2019}", ")"]

    private enum Piece { case word(String), pause, stop }

    /// Words (an apostrophe stays inside its word) and the punctuation between them.
    private static func pieces(of text: String) -> [Piece] {
        var out: [Piece] = []
        var current = ""
        func closeWord() {
            let word = current.trimmingCharacters(in: CharacterSet(charactersIn: "'"))
            if !word.isEmpty { out.append(.word(word)) }
            current = ""
        }
        let characters = Array(text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'"))
        for (index, ch) in characters.enumerated() {
            if ch.isLetter || ch.isNumber || ch == "'" {
                current.append(ch)
                continue
            }
            closeWord()
            if sentenceEnds.contains(ch) {
                out.append(.stop)
            } else if [",", ";", ":", "\u{2014}", "\u{2013}"].contains(ch) {
                out.append(.pause)
            } else if ch == "-", index > 0, characters[index - 1] == " " {
                out.append(.pause)
            }
        }
        closeWord()
        return out
    }

    static func words(_ text: String) -> [String] {
        pieces(of: text).compactMap { if case .word(let word) = $0 { word } else { nil } }
    }

    private static func isContent(_ word: String) -> Bool {
        word.count >= 4 && !commonWords.contains(word) && !word.allSatisfy(\.isNumber)
    }

    static func contentLemmas(_ text: String) -> [String] {
        words(text).filter(isContent).map(lemma)
    }

    /// A rough base form, the same for every form of a word: "stepped", "stepping" and "steps" are "step";
    /// "left" and "leaving" are "leav". Only ever compared with other lemmas.
    static func lemma(_ word: String) -> String {
        var w = word
        if w.hasSuffix("'s") { w.removeLast(2) }
        if let base = irregularBases[w] {
            w = base
        } else if let suffix = ["ing", "ed", "es"].first(where: { w.hasSuffix($0) && w.count >= 5 }) {
            w.removeLast(suffix.count)
            let letters = Array(w)
            if letters.count >= 3, letters[letters.count - 1] == letters[letters.count - 2],
               !"aeioulsz".contains(letters[letters.count - 1]) {
                w.removeLast()
            }
        } else if w.hasSuffix("s"), !w.hasSuffix("ss"), w.count >= 4 {
            w.removeLast()
        }
        if w.hasSuffix("e"), w.count >= 4 { w.removeLast() }
        return w
    }

    static let firstPersons: Set<String> = ["i", "i'm", "i've", "i'd", "i'll"]

    static let negatives: Set<String> = [
        "never", "not", "no", "cannot", "didn't", "wasn't", "don't", "couldn't", "can't", "won't", "wouldn't",
        "haven't", "hadn't", "doesn't", "isn't", "weren't",
    ]

    /// Words between "I" and what the clause is about.
    static let auxiliaries: Set<String> = [
        "did", "do", "does", "had", "have", "has", "was", "were", "am", "been", "be", "would", "could", "can", "will",
        "shall", "should", "might", "must", "may", "just", "only", "still", "always", "also", "really", "simply",
        "certainly", "already", "even", "ever", "so", "too", "quite", "very", "all", "both", "then", "now", "merely",
        "hardly", "barely", "truly", "honestly", "usually", "often", "sometimes", "once", "first", "later", "soon",
    ]

    static let beings: Set<String> = ["was", "were", "am", "been", "be", "wasn't", "weren't"]
    static let pastNegatives: Set<String> = ["never", "didn't", "wasn't", "weren't", "hadn't", "haven't", "couldn't"]
    static let pastAuxiliaries: Set<String> = ["did", "was", "were", "had", "have", "could"]

    /// Words that start a new clause.
    static let clauseStarters: Set<String> = ["and", "but", "when", "while", "because", "before", "after", "until"]

    /// Knowing, thinking, saying and feeling are not doing, seeing or being somewhere (as lemmas).
    static let mental: Set<String> = Set([
        "know", "remember", "recall", "think", "suppose", "say", "tell", "mean", "meant", "believe", "guess", "wish",
        "hope", "understand", "swear", "promise", "assure", "admit", "insist", "repeat", "imagine", "doubt", "expect",
        "assume", "wonder", "regret", "beg", "ask", "answer", "afraid", "sorry", "sure", "certain", "glad", "fine",
        "want", "need", "like", "prefer", "trust", "care", "mind", "dare", "speak", "help", "explain", "confess",
        "apologise", "apologize", "fear", "feel",
    ].map(lemma))

    /// Seeing and hearing (as lemmas).
    static let perception: Set<String> = Set(["see", "hear", "notice", "spot", "watch", "look"].map(lemma))

    /// After "I was": words that place the suspect, so that the next content word is where.
    static let placing: Set<String> = [
        "in", "at", "by", "near", "on", "with", "there", "here", "alone", "outside", "inside", "back", "up", "down",
        "the", "a", "an", "my", "out", "over", "under", "behind", "beside", "between", "among", "around", "away", "off",
        "upstairs", "downstairs", "backstage", "onstage", "nowhere", "somewhere", "right", "standing", "sitting",
        "busy", "from", "into", "to", "through", "along", "across", "past", "toward", "towards", "that", "this", "his",
        "her", "their", "its",
    ]

    /// The placing words that are a place by themselves.
    static let places: Set<String> = ["upstairs", "downstairs", "backstage", "onstage", "outside", "inside"]

    private static let irregularBases: [String: String] = [
        "saw": "see", "seen": "see", "went": "go", "gone": "go", "left": "leave", "took": "take", "taken": "take",
        "heard": "hear", "came": "come", "stood": "stand", "sat": "sit", "kept": "keep", "held": "hold",
        "gave": "give", "given": "give", "found": "find", "told": "tell", "said": "say", "knew": "know",
        "known": "know", "thought": "think", "made": "make", "did": "do", "done": "do", "had": "have", "has": "have",
        "got": "get", "ran": "run", "hid": "hide", "hidden": "hide", "brought": "bring", "caught": "catch",
        "lost": "lose", "met": "meet", "sent": "send", "wrote": "write", "written": "write", "fell": "fall",
        "felt": "feel", "began": "begin", "was": "be", "were": "be", "been": "be", "am": "be", "is": "be", "are": "be",
        "slept": "sleep", "spoke": "speak", "spoken": "speak", "woke": "wake", "paid": "pay", "led": "lead",
        "rang": "ring", "sold": "sell", "bought": "buy", "drew": "draw", "wore": "wear",
    ]

    /// Words too common to count for or against a sentence.
    static let commonWords: Set<String> = [
        "that", "this", "these", "those", "there", "here", "then", "than", "what", "when", "where", "which", "while",
        "with", "from", "into", "about", "have", "your", "yours", "mine", "they", "them", "their", "well", "fine",
        "good", "very", "quite", "rather", "really", "truly", "just", "only", "such", "like", "must", "will", "would",
        "could", "should", "shall", "might", "right", "indeed", "course", "enough", "again", "always", "already",
        "still", "even", "ever", "also", "some", "every", "each", "both", "more", "most", "much", "many", "little",
        "long", "after", "before", "because", "though", "until", "upon", "please", "thank", "thanks", "sorry", "dear",
        "lord", "heavens", "heaven", "goodness", "gracious", "detective", "suppose", "mean", "know", "think", "look",
        "come", "does", "being", "sure", "true", "thing", "things", "something", "anything", "everything", "someone",
        "anyone", "everyone", "time", "moment", "mind", "word", "words", "never", "nothing", "nobody", "were", "been",
        "afraid", "tell", "told", "said", "says", "asked", "night", "evening", "tonight", "today", "back", "away",
        "down", "over", "under", "hers", "ours", "it's", "that's", "what's", "there's", "can't", "won't", "didn't",
        "wasn't", "don't", "couldn't", "wouldn't", "haven't", "hadn't", "isn't", "doesn't", "weren't", "i'll",
        "you're", "you've", "we're", "whole", "else", "other", "another", "same", "kind", "sort", "anyway", "perhaps",
        "maybe", "simply", "certainly", "honestly", "exactly",
    ]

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

    /// Clearing everybody else; only allowed when a memory says it.
    static let sweeping = normalized(["no one", "nobody"])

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
