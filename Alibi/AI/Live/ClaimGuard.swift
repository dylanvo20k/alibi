// AI/Live/ClaimGuard.swift
// Pure logic. No FoundationModels import (PLAN section 3, "How the engine stops leaks and contradictions").
import Foundation

/// Catches fabrication in a suspect reply: every clock time and every known case entity the reply mentions
/// must also appear in the allowed terms (what the engine served, the public setting, the player's own words).
///
/// Matching is done on a normalized form: lowercase, punctuation folded to spaces, honorifics removed,
/// leading articles removed from terms, word-boundary comparison. Times are canonicalized to 12-hour `h:mm`.
struct ClaimGuard: Sendable {
    init() {}

    /// nil when the text is acceptable, otherwise the offending terms (normalized, sorted).
    func violations(in text: String, allowed: Set<String>, caseEntities: Set<String>) -> [String]? {
        let found = mentions(in: text, caseEntities: caseEntities)
        guard !found.isEmpty else { return nil }

        let entityForms = Set(caseEntities.map(Self.normalizeTerm).filter { !$0.isEmpty })
        var allowedTimes = Set<String>()
        var allowedTerms = Set<String>()
        for term in allowed {
            allowedTimes.formUnion(Self.times(in: term).times)
            let normalized = Self.normalizeTerm(term)
            if !normalized.isEmpty { allowedTerms.insert(normalized) }
        }

        var accepted = Set<String>()
        var rejected: [String] = []
        for mention in found {
            let isAllowed: Bool
            if Self.isCanonicalTime(mention) {
                isAllowed = allowedTimes.contains(mention)
            } else {
                isAllowed = allowedTerms.contains { term in
                    term == mention
                        || Self.containsWords(term, mention)
                        || (entityForms.contains(term) && Self.containsWords(mention, term))
                }
            }
            if isAllowed { accepted.insert(mention) } else { rejected.append(mention) }
        }
        // A name part inside an accepted longer mention is fine ("park" inside an accepted "theo park").
        let offending = rejected.filter { short in
            !accepted.contains { long in Self.containsWords(long, short) }
        }
        // Drop a reported mention that sits inside a longer reported one ("theo" inside "theo park").
        let reduced = offending.filter { short in
            !offending.contains { long in long != short && Self.containsWords(long, short) }
        }
        return reduced.isEmpty ? nil : Array(Set(reduced)).sorted()
    }

    /// Canonical times and normalized case entities that occur in `text`.
    func mentions(in text: String, caseEntities: Set<String>) -> Set<String> {
        let (times, remainder) = Self.times(in: text)
        var result = Set(times)
        let padded = " " + Self.normalizeText(remainder) + " "
        for entity in caseEntities {
            let normalized = Self.normalizeTerm(entity)
            guard !normalized.isEmpty else { continue }
            if padded.contains(" " + normalized + " ") { result.insert(normalized) }
        }
        return result
    }

    /// The canonical `h:mm` form if `term` contains a clock time, else nil.
    static func canonicalTime(_ term: String) -> String? {
        times(in: term).times.first
    }

    // MARK: - Normalization

    static let honorifics: Set<String> = ["dr", "mr", "mrs", "ms", "miss", "prof"]
    static let articles: Set<String> = ["the", "a", "an"]

    /// Lowercase, fold punctuation to spaces, drop honorifics, collapse spaces.
    static func normalizeText(_ text: String) -> String {
        words(of: text).joined(separator: " ")
    }

    /// `normalizeText` plus removal of leading articles. Used for entities and allowed terms.
    static func normalizeTerm(_ term: String) -> String {
        var w = words(of: term)
        while let first = w.first, articles.contains(first), w.count > 1 { w.removeFirst() }
        return w.joined(separator: " ")
    }

    private static func words(of text: String) -> [String] {
        let folded = text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "'s ", with: " ")
        var current = ""
        var out: [String] = []
        for ch in folded {
            if ch.isLetter || ch.isNumber || ch == ":" {
                current.append(ch)
            } else {
                if !current.isEmpty { out.append(current); current = "" }
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ":")) }
            .filter { !$0.isEmpty && !honorifics.contains($0) }
    }

    /// True when `haystack` contains `needle` as a whole word sequence. Both must be normalized.
    static func containsWords(_ haystack: String, _ needle: String) -> Bool {
        (" " + haystack + " ").contains(" " + needle + " ")
    }

    static func isCanonicalTime(_ s: String) -> Bool {
        let parts = s.split(separator: ":")
        return parts.count == 2 && parts.allSatisfy { $0.allSatisfy(\.isNumber) }
    }

    // MARK: - Times

    private static let hourWords: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
        "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "noon": 12, "midnight": 12,
    ]
    private static let minuteWords: [String: Int] = [
        "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
    ]

    private static func canonical(hour: Int, minute: Int) -> String? {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h):" + (minute < 10 ? "0\(minute)" : "\(minute)")
    }

    private static func hourValue(_ token: String) -> Int? {
        if let h = hourWords[token] { return h }
        if let n = Int(token), (0...23).contains(n) { return n }
        return nil
    }

    /// Finds clock times. Returns the canonical times and the text with digit-form times blanked out,
    /// so their digits are not matched again as entities.
    static func times(in text: String) -> (times: [String], remainder: String) {
        var found: [String] = []
        let lower = Array(text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'"))
        var remainder = lower
        var i = 0

        func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
        func readNumber(_ start: Int) -> (Int, Int)? {
            var j = start
            while j < lower.count, isDigit(lower[j]) { j += 1 }
            guard j > start, j - start <= 2, let n = Int(String(lower[start..<j])) else { return nil }
            return (n, j)
        }
        func skipSpaces(_ start: Int) -> Int {
            var j = start
            while j < lower.count, lower[j] == " " { j += 1 }
            return j
        }
        /// Reads an am/pm or o'clock suffix at `start`. Returns its end index.
        func readSuffix(_ start: Int) -> Int? {
            let rest = String(lower[start..<min(lower.count, start + 7)])
            for s in ["a.m.", "p.m.", "am", "pm", "o'clock", "oclock"] where rest.hasPrefix(s) {
                let end = start + s.count
                if end == lower.count || !lower[end].isLetter { return end }
            }
            return nil
        }

        while i < lower.count {
            let atBoundary = i == 0 || !(lower[i - 1].isLetter || isDigit(lower[i - 1]) || lower[i - 1] == ":")
            guard atBoundary, isDigit(lower[i]), let (hour, afterHour) = readNumber(i) else { i += 1; continue }
            // h:mm or h.mm
            if afterHour < lower.count, lower[afterHour] == ":" || lower[afterHour] == ".",
               afterHour + 1 < lower.count, isDigit(lower[afterHour + 1]),
               let (minute, afterMinute) = readNumber(afterHour + 1), afterMinute - afterHour - 1 == 2,
               afterMinute == lower.count || !isDigit(lower[afterMinute]) {
                var end = afterMinute
                var h = hour
                let s = skipSpaces(afterMinute)
                if let suffixEnd = readSuffix(s) {
                    if lower[s] == "p", h < 12 { h += 12 }
                    end = suffixEnd
                }
                if let c = canonical(hour: h, minute: minute) {
                    found.append(c)
                    for k in i..<end { remainder[k] = " " }
                    i = end
                    continue
                }
            }
            // "9 pm", "9pm", "9 o'clock"
            let s = skipSpaces(afterHour)
            if afterHour == lower.count || !isDigit(lower[afterHour]), let suffixEnd = readSuffix(s),
               let c = canonical(hour: hour, minute: 0), hour <= 12 {
                found.append(c)
                for k in i..<suffixEnd { remainder[k] = " " }
                i = suffixEnd
                continue
            }
            i = afterHour
        }

        // Word forms, on normalized words of what is left.
        let w = words(of: String(remainder))
        var j = 0
        while j < w.count {
            func at(_ k: Int) -> String? { k < w.count ? w[k] : nil }
            if w[j] == "half", at(j + 1) == "past", let n = at(j + 2), let h = hourValue(n), let c = canonical(hour: h, minute: 30) {
                found.append(c); j += 3; continue
            }
            if w[j] == "quarter", let dir = at(j + 1), dir == "past" || dir == "to" || dir == "after",
               let n = at(j + 2), let h = hourValue(n) {
                let c = dir == "to" ? canonical(hour: (h + 11) % 12, minute: 45) : canonical(hour: h, minute: 15)
                if let c { found.append(c) }
                j += 3; continue
            }
            if let h = hourWords[w[j]] {
                if at(j + 1) == "o", at(j + 2) == "clock", let c = canonical(hour: h, minute: 0) {
                    found.append(c); j += 3; continue
                }
                if at(j + 1) == "oclock", let c = canonical(hour: h, minute: 0) {
                    found.append(c); j += 2; continue
                }
                if let next = at(j + 1), let m = minuteWords[next], h != 12 || w[j] == "twelve" {
                    var minute = m
                    var consumed = 2
                    if m >= 20, let tail = at(j + 2), let unit = hourWords[tail], unit < 10 {
                        minute += unit; consumed = 3
                    }
                    if let c = canonical(hour: h, minute: minute) { found.append(c) }
                    j += consumed; continue
                }
            }
            j += 1
        }
        return (found, String(remainder))
    }
}
