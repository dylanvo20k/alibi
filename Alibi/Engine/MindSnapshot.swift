// Engine/MindSnapshot.swift
// A suspect's disclosure state as a value, so a game can be saved and resumed (PLAN-GAME 1.4).
// Owned by ENG: `SuspectMind.snapshot()` and `SuspectMind(suspect:caseFile:restoring:)` arrive with the
// engine work; `recall` must be identical before and after a round trip.
import Foundation

struct MindSnapshot: Codable, Sendable, Hashable {
    var disclosed: [MemoryID] = []
    var servedOrder: [MemoryID] = []
    var presentedText: [String] = []
    var rapport = 0                       // 0...4 (SF1); read by guarded memories
}
