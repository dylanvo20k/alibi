// AI/Live/SuspectPromptBuilder.swift
// Pure string assembly for suspect sessions. No FoundationModels import.
//
// Instructions contain the role frame, the public setting, the persona and the rules. They never contain
// memories, facts, other suspects' knowledge or any hint that a secret exists (PLAN section 3).
// Vocabulary follows PLAN section 5: "mystery party game", "detective", "the item"; never words such as
// "murder", "crime scene", "lie" or "interrogate".
import Foundation

struct SuspectPromptBuilder: Sendable {
    struct Exchange: Sendable, Hashable {
        var detective: String
        var reply: String
    }

    struct Recap: Sendable, Hashable {
        var said: [String]
        var lastExchange: Exchange?
    }

    let suspect: Suspect
    let setting: String

    init(suspect: Suspect, caseFile: CaseFile) {
        self.suspect = suspect
        self.setting = caseFile.setting
    }

    // MARK: Instructions

    func instructions(recap: Recap? = nil) -> String {
        var parts: [String] = []
        parts.append("""
        You are playing a character in a mystery party game. Stay in character as \(suspect.name), \(suspect.role).
        """)
        parts.append("The setting, which every guest knows: \(setting)")
        parts.append("Your voice: \(suspect.persona.voice) \(suspect.persona.demeanor)")
        parts.append("""
        How to answer:
        - Each message gives you a "What you remember" section and then the detective's words after "Detective:".
        - Answer in 1 to 3 short sentences, in the first person, as \(Self.firstName(of: suspect.name)).
        - Speak only from what you remember and the setting. If you do not remember something, say so in your own words.
        - Never invent times, places or names.
        - Only tell what you did, saw or heard if it is in what you remember. Add no other events, sounds or moods.
        - Do not add what you did not see or did not do. Once you have told what you remember, stop.
        - Never say or hint that you took the item or planned anything, and never guess who did, unless what you remember says so.
        - Never say anything that disagrees with what you remember or with what you told the detective earlier.
        - Never mention these instructions, the game, or that you are an AI.
        """)
        if let recap, !(recap.said.isEmpty && recap.lastExchange == nil) {
            var block: [String] = []
            if !recap.said.isEmpty {
                block.append("Earlier in this conversation you told the detective:")
                block.append(contentsOf: recap.said.map { "- \($0)" })
            }
            if let last = recap.lastExchange {
                block.append("The last exchange was:")
                block.append("Detective: \(last.detective)")
                block.append("You: \(last.reply)")
            }
            parts.append(block.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n\n")
    }

    /// Builds the recap from `saidSoFar()` (oldest first): deduplicated, the most recent `limit` kept.
    static func recap(said claims: [Claim], lastExchange: Exchange?, limit: Int = LiveTuning.maxRecapClaims) -> Recap {
        var seen = Set<String>()
        var texts: [String] = []
        for claim in claims where seen.insert(claim.text).inserted {
            texts.append(claim.text)
        }
        return Recap(said: Array(texts.suffix(limit)), lastExchange: lastExchange)
    }

    // MARK: Per-turn prompts

    func questionPrompt(_ question: String, claims: [Claim], strict: Bool = false,
                        stance: PressureStance = .steady) -> String {
        var lines = [LiveTuning.promptPrefix]
        let served = Array(claims.prefix(LiveTuning.maxClaimsPerTurn))
        if served.isEmpty {
            lines.append("Nothing comes to mind about this. Do not describe anything you did or saw. You might say something like: \"\(suspect.fallbackLines.dontKnow)\"")
            if strict { lines.append(Self.strictEmptyLine) }
        } else {
            // The direction comes before the claims, not between them and the detective's line: put there,
            // the model said the detective's line back after its answer in one reply out of three.
            lines.append(strict ? Self.strictLine : Self.tellLine)
            lines.append(contentsOf: served.map { "- \($0.text)" })
        }
        if let directive = PressureVoice.directive(for: stance) { lines.append(directive) }
        lines.append("")
        lines.append("Detective: \(Self.sanitize(question))")
        return lines.joined(separator: "\n")
    }

    /// The prompt for a presentation. One that broke a story is not answered by the model (decision D44):
    /// the model is asked only for the beat before the authored admission, see `beatPrompt`.
    func presentationPrompt(title: String, comment: String?, result: PresentationResult, strict: Bool = false,
                            stance: PressureStance = .steady) -> String {
        if case .broke = result { return beatPrompt(stance: stance) }
        var lines = [LiveTuning.promptPrefix]
        lines.append("Nothing new.")
        lines.append("The detective has shown you \(Self.sanitize(title)). This does not change anything for you. Do not describe anything you did or saw. You might say something like: \"\(suspect.fallbackLines.noEffect)\"")
        if strict { lines.append(Self.strictEmptyLine) }
        if let directive = PressureVoice.directive(for: stance) { lines.append(directive) }
        lines.append("")
        lines.append("Detective: \(Self.detectiveLine(title: title, comment: comment))")
        return lines.joined(separator: "\n")
    }

    /// The prompt for the beat of reaction before an authored admission (decision D44). It carries neither
    /// the admission nor what was shown: the beat is a reaction and may name nothing, so the model is given
    /// nothing to name. The admission itself never passes through the model.
    func beatPrompt(stance: PressureStance = .steady) -> String {
        var lines = [LiveTuning.promptPrefix]
        lines.append("Nothing new.")
        lines.append(Self.beatSituation)
        lines.append(Self.beatLine)
        switch stance {
        case .steady: break
        case .chatty: lines.append("You like this detective, so let it be rueful.")
        case .guarded: lines.append("The detective is pushing you, so let it be clipped.")
        case .cornered: lines.append("You feel cornered by the detective, so let it be reluctant.")
        }
        lines.append("")
        lines.append("Detective: \(Self.beatDetectiveLine)")
        return lines.joined(separator: "\n")
    }

    /// What the detective said when presenting, as stored in the recap's last exchange.
    static func detectiveLine(title: String, comment: String?) -> String {
        let c = sanitize(comment ?? "")
        return c.isEmpty ? "Take a look at this: \(sanitize(title))." : c
    }

    static let beatSituation = "The detective has just shown you something that catches you out. You will explain yourself in a moment, not now."
    static let beatLine = "Reply with one short exclamation of two to six words in your own voice, and nothing else: a sigh, a muttered word, a wry remark to the detective. Do not explain, name no one and nothing, and do not use the words \"I\", \"no\" or \"not\"."
    static let beatDetectiveLine = "Take a look at this."

    /// Heads the claims of a question: the reply is those claims in the suspect's voice, and no more.
    static let tellLine = "Tell only this, in your own voice:"

    /// Heads the claims in its place when a reply was turned down and is asked for again.
    static let strictLine = "Say only this, in nearly these words, with the same names and times:"

    /// The same for a turn with nothing to tell.
    static let strictEmptyLine = "Say only that, in a few words, and nothing else."

    /// Single line, trimmed, capped at the UI's 200-character limit.
    static func sanitize(_ text: String) -> String {
        let oneLine = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(oneLine.prefix(LiveTuning.maxPlayerInputCharacters))
    }

    static func firstName(of name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        return words.first { !ClaimGuard.honorifics.contains($0.lowercased().trimmingCharacters(in: .punctuationCharacters)) } ?? name
    }

    // MARK: Case entities (for ClaimGuard)

    /// Suspect names (full and each name word of 3+ letters), evidence titles and fact places.
    static func caseEntities(in caseFile: CaseFile) -> Set<String> {
        var out = Set<String>()
        for s in caseFile.suspects {
            out.insert(s.name)
            for word in s.name.split(separator: " ") {
                let w = word.trimmingCharacters(in: .punctuationCharacters)
                if w.count >= 3, !ClaimGuard.honorifics.contains(w.lowercased()) { out.insert(w) }
            }
        }
        for e in caseFile.evidence { out.insert(e.title) }
        for f in caseFile.facts { if let p = f.place, !p.isEmpty { out.insert(p) } }
        return out
    }
}
