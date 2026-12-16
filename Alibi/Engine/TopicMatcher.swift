import Foundation

/// Case-insensitive, word-boundary keyword matcher. Multi-word keywords match token sequences
/// and outrank single words. A trailing "s" or "es" on a text word still matches (cheap plural).
struct TopicMatcher: Sendable {
    private struct Entry: Sendable {
        var id: TopicID
        var keywords: [[String]]
    }

    private let entries: [Entry]

    init(topics: [Topic]) {
        entries = topics.map { topic in
            var seen = Set<[String]>()
            let keywords = topic.keywords
                .map(Self.tokenize)
                .filter { !$0.isEmpty && seen.insert($0).inserted }
            return Entry(id: topic.id, keywords: keywords)
        }
    }

    /// Ranked, at most `limit` topics. Case-insensitive, word-boundary keyword match.
    func topics(in text: String, limit: Int = 3) -> [TopicID] {
        guard limit > 0 else { return [] }
        let tokens = Self.tokenize(text)
        guard !tokens.isEmpty else { return [] }
        var scored: [(index: Int, score: Int, id: TopicID)] = []
        for (index, entry) in entries.enumerated() {
            let score = entry.keywords.reduce(0) { sum, keyword in
                Self.contains(tokens, keyword) ? sum + keyword.count : sum
            }
            if score > 0 { scored.append((index, score, entry.id)) }
        }
        scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }
        return scored.prefix(limit).map(\.id)
    }

    /// Lowercased, diacritic-folded alphanumeric runs. "Theo's 8:30" -> ["theo", "s", "8", "30"].
    static func tokenize(_ text: String) -> [String] {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        var tokens: [String] = []
        var current = ""
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                current.unicodeScalars.append(scalar)
            } else if !current.isEmpty {
                tokens.append(current)
                current = ""
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    private static func contains(_ tokens: [String], _ keyword: [String]) -> Bool {
        guard keyword.count <= tokens.count else { return false }
        for start in 0...(tokens.count - keyword.count) {
            var matched = true
            for (offset, word) in keyword.enumerated() where !wordMatches(tokens[start + offset], word) {
                matched = false
                break
            }
            if matched { return true }
        }
        return false
    }

    private static func wordMatches(_ token: String, _ word: String) -> Bool {
        token == word || token == word + "s" || token == word + "es"
    }
}
