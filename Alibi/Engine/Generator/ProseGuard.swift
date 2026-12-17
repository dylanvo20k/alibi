// Engine/Generator/ProseGuard.swift
// The gate every model rewrite of a generated case passes (PLAN-GAME SF5). A rewrite may change the wording,
// never the facts: it keeps every clock time, number and case entity, adds none, keeps negation, and passes
// the vocabulary rules. Anything else keeps the template string.
import Foundation

enum ProseGuard {
    /// Words a rewrite may not introduce: they would announce the plot or break the house style.
    static let giveawayWords = ["culprit", "guilty", "confess", "confessed", "hid", "hidden", "solution", "secret",
                                "detective game", "as an ai", "language model"]
    static let negations: Set<String> = ["not", "never", "no", "nobody", "nothing", "none", "nor", "t"]
    static let maxWords = 30

    enum Rejection: Equatable, Sendable {
        case empty, multiline, tooLong, tooShort, times, numbers, entities, newName, negation, banned(String)
    }

    static func accepts(_ rewrite: String, replacing original: String, in caseFile: CaseFile) -> Bool {
        rejection(of: rewrite, replacing: original, in: caseFile) == nil
    }

    /// Why a rewrite is refused; nil when it is accepted.
    static func rejection(of rewrite: String, replacing original: String, in caseFile: CaseFile) -> Rejection? {
        let text = rewrite.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }
        if text.contains(where: \.isNewline) || text.contains("*") || text.contains("#") { return .multiline }

        let words = TopicMatcher.tokenize(text).count, originalWords = TopicMatcher.tokenize(original).count
        let limit = max(maxWords, originalWords)
        if words > limit || Double(words) > Double(max(originalWords, 1)) * 1.5 + 2 { return .tooLong }
        if Double(words) < Double(originalWords) * 0.5 || words < 3 { return .tooShort }

        if CaseVocabulary.clockTimes(in: text) != CaseVocabulary.clockTimes(in: original) { return .times }
        if numbers(in: text) != numbers(in: original) { return .numbers }

        for term in entities(in: caseFile) where CaseVocabulary.mentions(text, term) != CaseVocabulary.mentions(original, term) {
            return .entities
        }
        if hasNewCapitalisedWord(text, original: original) { return .newName }
        if hasNegation(text) != hasNegation(original) { return .negation }

        for word in CaseVocabulary.bannedWords where CaseVocabulary.mentions(text, word) { return .banned(word) }
        for word in giveawayWords where CaseVocabulary.mentions(text, word) && !CaseVocabulary.mentions(original, word) {
            return .banned(word)
        }
        return nil
    }

    /// Names, name parts, item titles, fact places and the prize: everything a rewrite must keep exactly.
    static func entities(in caseFile: CaseFile) -> [String] {
        var terms = CaseVocabulary.entityTerms(in: caseFile)
        terms.insert(CaseVocabulary.normalize(caseFile.title))
        if caseFile.title.hasPrefix("The ") { terms.insert(CaseVocabulary.normalize(String(caseFile.title.dropFirst(4)))) }
        terms.insert(CaseVocabulary.normalize(caseFile.meta.location))
        terms.remove("")
        return terms.sorted()
    }

    /// Runs of digits that are not part of a clock time.
    static func numbers(in text: String) -> [String] {
        var stripped = text
        for time in CaseVocabulary.clockTimes(in: text) {
            stripped = stripped.replacingOccurrences(of: time, with: " ")
        }
        return TopicMatcher.tokenize(stripped).filter { $0.allSatisfy(\.isNumber) }.sorted()
    }

    private static func hasNegation(_ text: String) -> Bool {
        let lower = text.lowercased().replacingOccurrences(of: "’", with: "'")
        if lower.contains("n't") { return true }
        return TopicMatcher.tokenize(lower).contains { negations.contains($0) && $0 != "t" }
    }

    /// A capitalised word that is not at a sentence start and not in the original names something new.
    private static func hasNewCapitalisedWord(_ text: String, original: String) -> Bool {
        let known = Set(TopicMatcher.tokenize(original))
        var sentenceStart = true
        for raw in text.split(whereSeparator: \.isWhitespace) {
            let word = raw.trimmingCharacters(in: .punctuationCharacters)
            defer { sentenceStart = raw.last.map { ".!?:;".contains($0) } ?? false }
            guard let first = word.first, first.isUppercase, !sentenceStart, word != "I" else { continue }
            if word.hasPrefix("I'") || word.hasPrefix("I’") { continue }
            for token in TopicMatcher.tokenize(word) where !known.contains(token) { return true }
        }
        return false
    }
}
