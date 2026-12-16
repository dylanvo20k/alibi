// Scene/Model/OverheardStaging.swift
// How the diorama plays an overheard conversation: the speaker talks, the partner listens, and the
// camera looks into the speaker's room. A pure layer over the director's snapshot.
import Foundation

enum OverheardStaging {
    struct Cue: Hashable, Sendable {
        var speaker: SuspectID
        var listener: SuspectID
        /// Words of the line streamed so far; 0 while the speaker is still thinking.
        var words: Int
        /// The speaker's room, when the layout knows it.
        var room: RoomID?
    }

    static func stage(_ snapshot: SceneSnapshot, cue: Cue) -> SceneSnapshot {
        var staged = snapshot
        if let room = cue.room {
            staged.focus = .room(room)
        } else {
            staged.focus = .overview
        }
        staged.lighting = .gala
        staged.presented = nil
        for id in staged.suspects.keys {
            staged.suspects[id]?.isSelected = false
        }
        staged.suspects[cue.speaker, default: SuspectVisual()].activity = cue.words > 0 ? .talking : .thinking
        staged.suspects[cue.speaker, default: SuspectVisual()].talkPulse = cue.words
        staged.suspects[cue.listener, default: SuspectVisual()].activity = .listening
        return staged
    }
}
