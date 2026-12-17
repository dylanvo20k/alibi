// Engine/MindSnapshot.swift
// A suspect's disclosure state as a value, so a game can be saved and resumed (PLAN-GAME 1.4).
// `SuspectMind.snapshot()` writes it and `SuspectMind(suspect:caseFile:restoring:)` reads it; `recall` is
// identical before and after a round trip.
import Foundation

struct MindSnapshot: Codable, Sendable, Hashable {
    /// Memories that changed state, in the order they did.
    var disclosed: [MemoryID] = []
    /// Memories whose claims have been said to the player, oldest first.
    var servedOrder: [MemoryID] = []
    /// Titles and texts of everything shown to the suspect (they may repeat its terms).
    var presentedText: [String] = []
    /// 0...4 (SF1); read by guarded memories.
    var rapport = 0
    /// Proofs shown to the suspect, in order. A guarded memory that needs a proof opens once rapport
    /// reaches its threshold after the proof was shown.
    var shown: [Proof] = []

    init(disclosed: [MemoryID] = [], servedOrder: [MemoryID] = [], presentedText: [String] = [],
         rapport: Int = 0, shown: [Proof] = []) {
        self.disclosed = disclosed
        self.servedOrder = servedOrder
        self.presentedText = presentedText
        self.rapport = rapport
        self.shown = shown
    }

    private enum CodingKeys: String, CodingKey { case disclosed, servedOrder, presentedText, rapport, shown }

    /// Missing keys take their defaults, so a save written before a field existed still loads.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        disclosed = try c.decodeIfPresent([MemoryID].self, forKey: .disclosed) ?? []
        servedOrder = try c.decodeIfPresent([MemoryID].self, forKey: .servedOrder) ?? []
        presentedText = try c.decodeIfPresent([String].self, forKey: .presentedText) ?? []
        rapport = try c.decodeIfPresent(Int.self, forKey: .rapport) ?? 0
        shown = try c.decodeIfPresent([Proof].self, forKey: .shown) ?? []
    }
}
