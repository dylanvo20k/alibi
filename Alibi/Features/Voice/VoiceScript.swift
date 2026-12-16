// Features/Voice/VoiceScript.swift
// Pure helpers: what to say, when, and how the figure moves while it is said.
import Foundation

enum VoiceScript {
    /// Text as it should be spoken: no markup, no stray quotes, dashes read as pauses.
    static func spokenText(_ text: String) -> String {
        var out = text
        for mark in ["*", "_", "#", "`", "\u{201C}", "\u{201D}", "\""] { out = out.replacingOccurrences(of: mark, with: "") }
        for dash in [" \u{2014} ", "\u{2014}", " \u{2013} ", " -- "] { out = out.replacingOccurrences(of: dash, with: ", ") }
        return out.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Suspect replies that are in the transcripts but not in `seen`, oldest first within each suspect.
    static func unseenReplies(in transcripts: [SuspectID: [ChatMessage]], seen: Set<UUID>) -> [(SuspectID, ChatMessage)] {
        transcripts.keys.sorted { $0.rawValue < $1.rawValue }.flatMap { id in
            (transcripts[id] ?? []).compactMap { message -> (SuspectID, ChatMessage)? in
                guard case .suspect(let who) = message.author, !seen.contains(message.id) else { return nil }
                return (who, message)
            }
        }
    }

    /// Every message id in the transcripts.
    static func allIDs(in transcripts: [SuspectID: [ChatMessage]]) -> Set<UUID> {
        Set(transcripts.values.flatMap { $0.map(\.id) })
    }

    /// Joins the finished part of a transcription with the part still being recognised.
    static func joined(_ parts: String...) -> String {
        parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The draft while dictating: whatever was typed before the hold, then what is being said.
    static func draft(typed: String, heard: String, limit: Int) -> String {
        String(joined(typed, heard).prefix(limit))
    }
}

/// What the voice layer adds to the diorama. Applied after `SceneDirector`, so engine truth (moods,
/// caught beats, focus) is untouched: only the activity and the talk pulse of a figure change.
struct VoiceStage: Hashable, Sendable {
    /// The suspect whose line is being spoken aloud.
    var speaker: SuspectID?
    /// Grows by one per spoken word; never reset, so the stage always sees an increase.
    var pulse = 0
    /// Replies are spoken: while a reply streams in as text the figure thinks, and talks once the voice starts.
    var holdsStreamingTalk = false

    func apply(to snapshot: SceneSnapshot) -> SceneSnapshot {
        guard holdsStreamingTalk || speaker != nil else { return snapshot }
        var out = snapshot
        if holdsStreamingTalk {
            for (id, visual) in out.suspects where visual.activity == .talking && id != speaker {
                out.suspects[id]?.activity = .thinking
                out.suspects[id]?.talkPulse = 0
            }
        }
        // A new question to the same suspect (thinking) wins over the end of the last line.
        if let speaker, let visual = out.suspects[speaker], visual.activity != .thinking {
            out.suspects[speaker]?.activity = .talking
            out.suspects[speaker]?.talkPulse = pulse
        }
        return out
    }
}
