// Features/Pressure/PressurePosture.swift
// Pressure shows in the figure: a pressed suspect folds into the evasive pose, a cornered one fidgets.
// Applied on top of the scene director's snapshot. It only ever replaces the calm mood, so the director's
// own tells (nervous, caught) always win. Pure Foundation.
import Foundation

enum PressurePosture {
    static func mood(for stance: PressureStance) -> Mood? {
        switch stance {
        case .chatty, .steady: nil
        case .guarded: .evasive
        case .cornered: .nervous
        }
    }

    static func apply(_ stances: [SuspectID: PressureStance], to snapshot: SceneSnapshot) -> SceneSnapshot {
        var out = snapshot
        for (id, stance) in stances {
            guard let mood = mood(for: stance), var visual = out.suspects[id], visual.mood == .calm else { continue }
            visual.mood = mood
            out.suspects[id] = visual
        }
        return out
    }
}
