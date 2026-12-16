// Features/Pressure/PressureVoice.swift
// How a stance sounds. The scripted edition wraps the engine's claim text in a little stance flavour; the
// live edition adds one line of direction to the per-turn prompt. In both, the claims are untouched:
// the same facts come out whatever the tone, only the wrapping changes. Pure Foundation.
import Foundation

enum PressureVoice {
    // MARK: Live

    /// One line for the per-turn prompt, or nil for the steady voice (prompts stay as they were).
    /// Vocabulary follows the prompt rules: no words that frame the scene as a crime or a falsehood.
    static func directive(for stance: PressureStance) -> String? {
        switch stance {
        case .steady:
            nil
        case .chatty:
            "You like this detective. Be warm and a little talkative: you may add one sentence about how you feel or about the party, but no new names, times or places."
        case .guarded:
            "The detective is pushing you. Sound wary and clipped: one or two short sentences, nothing extra."
        case .cornered:
            "You feel cornered by the detective. Answer in one short, reluctant sentence with only what you remember."
        }
    }

    // MARK: Scripted

    /// Composes a scripted answer to a question. `steady` is byte for byte the reply without this feature.
    /// `index` rotates the flavour lines deterministically.
    static func scriptedAnswer(stance: PressureStance, opener: String?, body: String, index: Int) -> String {
        switch stance {
        case .steady:
            return ScriptedReplyComposer.join(opener: opener, body: body)
        case .chatty:
            let core = ScriptedReplyComposer.join(opener: opener, body: body)
            return core + " " + pick(warmTails, index)
        case .guarded:
            return pick(guardedLeads, index) + " " + body
        case .cornered:
            return pick(corneredLeads, index) + " " + body + " " + pick(corneredTails, index)
        }
    }

    /// The authored "I don't know" line in a stance's voice.
    static func scriptedEmpty(stance: PressureStance, line: String, index: Int) -> String {
        switch stance {
        case .steady: line
        case .chatty: line + " " + pick(warmTails, index)
        case .guarded: pick(guardedLeads, index) + " " + line
        case .cornered: line + " " + pick(corneredTails, index)
        }
    }

    /// Whether a scripted question reply should consume an opener (only the voices that use one).
    static func usesOpener(_ stance: PressureStance) -> Bool {
        stance == .steady || stance == .chatty
    }

    static let warmTails = [
        "Ask me anything you like, Detective.",
        "It is nice to talk to someone who listens.",
        "I do hope that helps you.",
        "Strange night, isn't it?",
    ]

    static let guardedLeads = ["Fine.", "If you must know.", "Briefly, then.", "As I said."]

    static let corneredLeads = ["Again?", "Look.", "Enough.", "All right."]

    static let corneredTails = ["That's all.", "I'm done talking.", "Nothing more.", "Leave it there."]

    private static func pick(_ lines: [String], _ index: Int) -> String {
        lines[((index % lines.count) + lines.count) % lines.count]
    }
}
