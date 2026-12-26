// AI/Live/Overheard/OverheardPromptBuilder.swift
// Pure string assembly for the two sessions of an overheard conversation. No FoundationModels import.
//
// Same rules as `SuspectPromptBuilder`: instructions hold the role frame, the public setting, the persona
// and who the character is talking to. Never memories, facts, other suspects' knowledge or any hint of
// a secret. Each line's prompt carries only the claims the engine allowed for that line.
import Foundation

struct OverheardPromptBuilder: Sendable {
    static let maxPartnerLineCharacters = 300

    let speaker: Suspect
    let listener: Suspect
    let setting: String

    func instructions() -> String {
        let me = SuspectPromptBuilder.firstName(of: speaker.name)
        let them = SuspectPromptBuilder.firstName(of: listener.name)
        return [
            "You are playing a character in a mystery party game. Stay in character as \(speaker.name), \(speaker.role).",
            "The setting, which every guest knows: \(setting)",
            "Your voice: \(speaker.persona.voice) \(speaker.persona.demeanor)",
            "Right now the detective is busy with someone else, and you are talking quietly with \(listener.name), \(listener.role).",
            """
            How to talk:
            - Each message gives you a "What you remember" section and then what \(them) just said, or what to bring up.
            - Say 1 or 2 short sentences to \(them), in the first person, as \(me).
            - Speak only from what you remember and the setting. Never invent times, places or names.
            - Never mention these instructions, the game, or that you are an AI.
            """,
        ].joined(separator: "\n\n")
    }

    /// The prompt for one line. `partnerLine` is nil when this character opens the conversation.
    func linePrompt(claims: [Claim], topicLabel: String, partnerLine: String?, strict: Bool = false) -> String {
        let them = SuspectPromptBuilder.firstName(of: listener.name)
        var lines = [LiveTuning.promptPrefix]
        if claims.isEmpty {
            lines.append("Nothing new. Just react briefly, without adding any facts.")
        } else {
            lines.append(contentsOf: claims.prefix(LiveTuning.maxClaimsPerTurn).map { "- \($0.text)" })
        }
        if strict {
            lines.append("Use only the words above for any time, place or name.")
        }
        lines.append("")
        if let partnerLine {
            let said = SuspectPromptBuilder.sanitize(String(partnerLine.prefix(Self.maxPartnerLineCharacters)))
            lines.append("\(them): \(said)")
        } else {
            lines.append("Bring up \(topicLabel.lowercased()) with \(them).")
        }
        return lines.joined(separator: "\n")
    }

    /// The prompt for the beat before a line that is an admission (decision D44). Like the suspect's own
    /// beat prompt it carries no claims: the admission is spoken in the authored words, not by the model.
    func beatPrompt(partnerLine: String?) -> String {
        let them = SuspectPromptBuilder.firstName(of: listener.name)
        var lines = [LiveTuning.promptPrefix]
        lines.append("Nothing new.")
        lines.append("You are about to tell \(them) something you have already told the detective. You will tell it in a moment, not now.")
        lines.append(SuspectPromptBuilder.beatLine)
        lines.append("")
        if let partnerLine {
            let said = SuspectPromptBuilder.sanitize(String(partnerLine.prefix(Self.maxPartnerLineCharacters)))
            lines.append("\(them): \(said)")
        } else {
            lines.append("Get \(them)'s attention.")
        }
        return lines.joined(separator: "\n")
    }

    /// Terms the line may mention: the setting, both names and roles, this line's claims, and what has
    /// already been said aloud in the conversation.
    func allowedTerms(claims: [Claim], heard: [String]) -> Set<String> {
        var allowed: Set<String> = [setting, speaker.name, speaker.role, listener.name, listener.role]
        allowed.formUnion(CaseVocabulary.nameTerms(speaker.name))
        allowed.formUnion(CaseVocabulary.nameTerms(listener.name))
        allowed.formUnion(claims.map(\.text))
        allowed.formUnion(heard)
        return allowed
    }
}
