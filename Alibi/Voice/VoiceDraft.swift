// Voice/VoiceDraft.swift
// SF7: pure text handling for dictated questions. No speech or audio here, so all of it is unit tested.
// Owned by DEV.
import Foundation

/// The words heard so far: what the transcriber has settled, plus the segment still being recognised.
struct VoiceTranscript: Equatable, Sendable {
    private(set) var finalized = ""
    private(set) var volatile = ""

    var text: String { VoiceDraft.join(finalized, volatile) }
    var isEmpty: Bool { text.isEmpty }

    mutating func apply(_ update: TranscriptUpdate) {
        switch update.kind {
        case .final(let words):
            finalized = VoiceDraft.join(finalized, words)
            volatile = ""
        case .volatile(let words):
            volatile = VoiceDraft.collapse(words)
        case .level:
            break
        }
    }

    mutating func reset() {
        finalized = ""
        volatile = ""
    }
}

enum VoiceDraft {
    /// Words that open a question in English. A heard sentence starting with one gets a question mark.
    static let questionOpeners: Set<String> = [
        "who", "whom", "whose", "what", "when", "where", "why", "which", "how",
        "did", "do", "does", "were", "was", "are", "is", "am", "can", "could", "would", "will",
        "should", "have", "has", "had", "may", "might", "shall", "must", "isn't", "wasn't", "weren't",
        "didn't", "doesn't", "don't", "haven't", "hasn't", "won't", "wouldn't", "couldn't", "aren't",
    ]

    /// The question field's text: whatever was typed before speaking, then the heard words, cut to the
    /// field's limit at a word boundary when possible.
    static func compose(typed: String, heard: String, limit: Int) -> String {
        let spoken = tidy(heard)
        let joined = join(typed.trimmingCharacters(in: .whitespacesAndNewlines), spoken)
        return clip(joined, to: limit)
    }

    /// Spacing collapsed, first letter capitalised, and a question mark when the words read as a
    /// question and do not already end in punctuation.
    static func tidy(_ heard: String) -> String {
        var text = collapse(heard)
        guard let first = text.first else { return "" }
        text = first.uppercased() + text.dropFirst()
        if let last = text.last, !last.isPunctuation, readsAsQuestion(text) {
            text += "?"
        }
        return text
    }

    /// True when the sentence, or a clause after a comma ("Mr Bell, who gave you the ticket"), opens with a
    /// question word.
    static func readsAsQuestion(_ text: String) -> Bool {
        text.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == ":" }).contains { clause in
            let first = clause.split(whereSeparator: \.isWhitespace).first
                .map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) } ?? ""
            return questionOpeners.contains(first)
        }
    }

    /// Joins two pieces of text with one space, skipping empty pieces.
    static func join(_ a: String, _ b: String) -> String {
        let a = collapse(a), b = collapse(b)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + " " + b
    }

    static func collapse(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Cuts to `limit` characters, preferring the last word boundary in the final fifth.
    static func clip(_ text: String, to limit: Int) -> String {
        guard text.count > limit, limit > 0 else { return text }
        let head = String(text.prefix(limit))
        if let space = head.lastIndex(of: " "), head.distance(from: head.startIndex, to: space) >= limit * 4 / 5 {
            return String(head[..<space])
        }
        return head
    }
}

/// The case's proper nouns, given to the recogniser as contextual strings so "Vance" is not heard as
/// "vans". Built from what the player can see: names, roles, evidence and room titles.
enum VoiceVocabulary {
    /// The recogniser takes a short list; names come first.
    static let limit = 60

    static func terms(for caseFile: CaseFile?, roomTitles: [String] = []) -> [String] {
        guard let caseFile else { return [] }
        var terms: [String] = []
        for suspect in caseFile.suspects {
            terms.append(suspect.name)
            // "Dr. Helena Vance" is also asked about as "Vance" and "Helena".
            terms += suspect.name.split(separator: " ").map(String.init)
                .map { $0.trimmingCharacters(in: .punctuationCharacters) }
                .filter { $0.count > 2 && $0.first?.isUppercase == true }
        }
        terms += caseFile.evidence.map(\.title)
        terms += roomTitles
        terms.append(caseFile.title)
        var seen = Set<String>()
        return Array(terms.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }.prefix(limit))
    }
}
