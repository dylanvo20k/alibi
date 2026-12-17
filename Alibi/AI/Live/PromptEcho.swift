// AI/Live/PromptEcho.swift
// Pure logic. No FoundationModels import. Catches a reply that repeats the prompt's scaffolding instead of
// speaking: the "What you remember" heading, a "Detective:" or "<name> just said:" line, or a bulleted list.
// Such a reply passes `ClaimGuard` (every term in it was allowed) but reads as a leaked prompt.
import Foundation

enum PromptEcho {
    static func isEcho(_ text: String) -> Bool {
        let lowered = text.lowercased()
        if lowered.contains(LiveTuning.promptPrefix.lowercased()) || lowered.contains("what you remember") { return true }
        for line in lowered.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("detective:") { return true }
            if trimmed.hasSuffix("just said:") { return true }
        }
        return false
    }
}
