// AI/Live/PromptEcho.swift
// Pure logic. No FoundationModels import. Catches a reply that repeats the prompt's scaffolding instead of
// speaking: the "What you remember" heading, a speaker label ("Detective:", "Theo:", "Theo just said:"), a
// bulleted list, or the partner's line quoted back. Such a reply passes `ClaimGuard` (every term in it was
// allowed) but reads as a leaked prompt.
import Foundation

enum PromptEcho {
    /// `speakers` are names the prompt uses as line labels besides "Detective" (an overheard partner's first
    /// name). `partnerLine` is what the partner just said, which the reply must not quote back.
    static func isEcho(_ text: String, speakers: [String] = [], partnerLine: String? = nil) -> Bool {
        let lowered = text.lowercased()
        if lowered.contains(LiveTuning.promptPrefix.lowercased()) || lowered.contains("what you remember") { return true }
        let labels = (["detective"] + speakers.map { $0.lowercased() }).map { $0 + ":" }
        for line in lowered.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- ") || trimmed.hasSuffix("just said:") { return true }
            if labels.contains(where: { trimmed.hasPrefix($0) }) { return true }
        }
        if let partnerLine {
            let partner = normalized(partnerLine)
            if partner.count >= 24, normalized(text).contains(partner) { return true }
        }
        return false
    }

    private static func normalized(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }
}
