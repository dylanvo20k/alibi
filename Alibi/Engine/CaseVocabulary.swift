import Foundation

/// Shared term extraction for `SuspectMind.allowedTerms()`, `ClaimGuard` callers and the validator.
enum CaseVocabulary {
    static let honorifics: Set<String> = ["dr", "mr", "mrs", "ms", "miss", "prof"]

    /// Words the section 5 vocabulary rules keep out of authored case text (whole-word match).
    static let bannedWords: [String] = [
        "murder", "murdered", "kill", "killed", "killer", "victim", "crime scene", "crime",
        "weapon", "interrogate", "interrogation", "lie", "lies", "lied", "lying", "liar",
        "deceive", "deceived", "steal", "stole", "stolen", "theft", "thief",
        "blood", "dead", "death", "gun", "knife", "poison", "drug", "drugs", "injury", "injured", "abuse",
    ]

    /// Lowercase case entities: suspect full names and name parts (no honorifics, longer than
    /// 2 letters), evidence titles, and fact places.
    static func entityTerms(in caseFile: CaseFile) -> Set<String> {
        var terms = Set<String>()
        for suspect in caseFile.suspects {
            terms.formUnion(nameTerms(suspect.name))
        }
        for evidence in caseFile.evidence { terms.insert(normalize(evidence.title)) }
        for fact in caseFile.facts { if let place = fact.place { terms.insert(normalize(place)) } }
        terms.remove("")
        return terms
    }

    static func nameTerms(_ name: String) -> Set<String> {
        var terms: Set<String> = [normalize(name)]
        for part in TopicMatcher.tokenize(name) where part.count > 2 && !honorifics.contains(part) {
            terms.insert(part)
        }
        return terms
    }

    /// Clock times written in `text`, lowercased: "8:30" (leading zero dropped, any am/pm dropped),
    /// and "8 pm" / "8 o'clock" forms as "8 pm" / "8 o'clock".
    static func clockTimes(in text: String) -> Set<String> {
        var result = Set<String>()
        let lower = text.lowercased()
        let range = NSRange(lower.startIndex..., in: lower)
        for match in colonTime.matches(in: lower, range: range) {
            guard let h = Range(match.range(at: 1), in: lower), let m = Range(match.range(at: 2), in: lower),
                  let hour = Int(lower[h]) else { continue }
            result.insert("\(hour):\(lower[m])")
        }
        for match in wordTime.matches(in: lower, range: range) {
            guard let h = Range(match.range(at: 1), in: lower), let s = Range(match.range(at: 2), in: lower),
                  let hour = Int(lower[h]) else { continue }
            let suffix = lower[s].replacingOccurrences(of: ".", with: "").replacingOccurrences(of: "’", with: "'")
            result.insert("\(hour) \(suffix)")
        }
        return result
    }

    /// Lowercased with collapsed whitespace.
    static func normalize(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// True when `term` occurs in `text` on word boundaries (case-insensitive).
    static func mentions(_ text: String, _ term: String) -> Bool {
        let textTokens = TopicMatcher.tokenize(text)
        let termTokens = TopicMatcher.tokenize(term)
        guard !termTokens.isEmpty, termTokens.count <= textTokens.count else { return false }
        for start in 0...(textTokens.count - termTokens.count)
        where Array(textTokens[start..<(start + termTokens.count)]) == termTokens {
            return true
        }
        return false
    }

    // Literal patterns; force-try is safe.
    private static let colonTime = try! NSRegularExpression(pattern: #"\b(\d{1,2})[:.](\d{2})\b"#)
    private static let wordTime = try! NSRegularExpression(
        pattern: #"(?<![:.\d])\b(\d{1,2})\s?(a\.?m\.?|p\.?m\.?|o['’]clock)(?![a-z])"#)
}
