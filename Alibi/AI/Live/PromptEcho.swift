// AI/Live/PromptEcho.swift
// Pure logic. No FoundationModels import. Catches a reply that repeats the prompt's scaffolding instead of
// speaking: the "What you remember" heading, a speaker label ("Detective:", "Theo:", "Theo just said:"), a
// bulleted list, or the prompt's own line quoted back. Such a reply passes `ClaimGuard` (every term in it was
// allowed) but reads as a leaked prompt.
import Foundation

enum PromptEcho {
    /// `speakers` are names the prompt uses as line labels besides "Detective" (an overheard partner's first
    /// name). `promptLine` is the line this turn's prompt ends on (the detective's words, or what the overheard
    /// partner just said), which the reply must not quote back.
    ///
    /// A label counts wherever a line of the prompt could start, not only at the head of a line: replies are
    /// flattened to one paragraph before they are checked, so a label the model put on a line of its own
    /// arrives in the middle of one ("…for a catalogue proof. Detective: Take a look at this: …").
    static func isEcho(_ text: String, speakers: [String] = [], promptLine: String? = nil) -> Bool {
        let lowered = text.lowercased()
        if lowered.contains(LiveTuning.promptPrefix.lowercased()) || lowered.contains("what you remember") { return true }
        for line in lowered.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- ") || trimmed.hasSuffix("just said:") { return true }
        }
        let quoted = promptLine.map(normalized) ?? ""
        let labels = (["detective"] + speakers.map { $0.lowercased() }).filter { !$0.isEmpty }.map { $0 + ":" }
        for label in labels {
            var rest = lowered[...]
            while let found = rest.range(of: label) {
                let before = lowered[..<found.lowerBound]
                if opensASentence(after: before) { return true }
                // In the middle of a sentence a label is speech ("I told the detective: nothing."), unless the
                // prompt's own line follows it.
                if !quoted.isEmpty, before.last.map({ !$0.isLetter && !$0.isNumber }) ?? true,
                   normalized(String(lowered[found.upperBound...])).hasPrefix(quoted) { return true }
                rest = lowered[found.upperBound...]
            }
        }
        if quoted.count >= minimumQuoteLength, normalized(text).contains(quoted) { return true }
        return false
    }

    /// A shorter prompt line is not looked for by itself: "Who did it?" said back is an answer's opening.
    static let minimumQuoteLength = 24

    /// What ends a sentence, or closes a quotation or an emphasis around one.
    private static let sentenceEnds: Set<Character> = [".", "!", "?", "…", ":", ";", "\"", "”", "“", "'", "’", ")", "]", "*", "_", "—", "–"]

    /// True when the text before a label ends where a new line of the prompt could begin: nothing at all, a
    /// line break, or the end of a sentence.
    private static func opensASentence(after before: Substring) -> Bool {
        guard let last = before.last(where: { $0 != " " && $0 != "\t" }) else { return true }
        return last.isNewline || sentenceEnds.contains(last)
    }

    private static func normalized(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }
}
