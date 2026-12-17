// Engine/Approach.swift
// SF1: how a question is asked, and what that does to a suspect's rapport. Pure arithmetic over the
// case's temperaments; the model only reads the tone, the engine decides what it is worth.
import Foundation

/// The register a question or presentation is asked in. The tone reader (or the tone buttons) picks one
/// per move; `SuspectMind.register(_:)` turns it into rapport.
enum Approach: String, Codable, Sendable, CaseIterable {
    case warm, neutral, pressing
}

/// What one registration did to a suspect.
struct RapportChange: Sendable, Hashable {
    /// Rapport after the move, 0...4.
    var rapport: Int
    /// The change actually applied, after the floor and the cap.
    var delta: Int
    /// Guarded memories this move opened, in the suspect's memory order. Their admissions are served the
    /// next time their topic is recalled.
    var opened: [MemoryID]
}

/// The SF1 table.
///
/// | Temperament | warm | neutral | pressing |
/// |---|---|---|---|
/// | `opensToWarmth` | +1 | 0 | -1 |
/// | `yieldsToPressure` | -1 | 0 | +1 |
/// | `steady` | 0 | +1 once one of their stories broke, else 0 | 0 |
///
/// Rapport starts at 0 and stays within 0...4.
enum Rapport {
    static let floor = 0
    static let cap = 4
    static let range = floor...cap

    /// The raw change for one move, before clamping.
    static func delta(for approach: Approach, temperament: Temperament, storyBroken: Bool) -> Int {
        let favoured = temperament.favouredApproach
        switch temperament {
        case .steady:
            return storyBroken && approach == favoured ? 1 : 0
        case .opensToWarmth, .yieldsToPressure:
            if approach == favoured { return 1 }
            return approach == .neutral ? 0 : -1
        }
    }

    /// Rapport after one move from `rapport`, clamped to 0...4.
    static func applying(_ approach: Approach, to rapport: Int, temperament: Temperament, storyBroken: Bool) -> Int {
        clamp(rapport + delta(for: approach, temperament: temperament, storyBroken: storyBroken))
    }

    static func clamp(_ value: Int) -> Int {
        min(cap, max(floor, value))
    }
}

extension Temperament {
    /// The approach that raises this suspect's rapport.
    var favouredApproach: Approach {
        switch self {
        case .opensToWarmth: .warm
        case .yieldsToPressure: .pressing
        case .steady: .neutral
        }
    }
}

extension Memory {
    /// The rapport a guarded memory needs, else nil.
    var opensAt: Int? { guarded?.opensAt }

    /// A guarded memory's opening rule: rapport at the threshold and, when it lists proofs, one of them
    /// already shown to the suspect. Not guarded: never opens through rapport.
    func opensThroughRapport(rapport: Int, shown: Set<Proof>) -> Bool {
        guard let opensAt, isDisclosable, rapport >= opensAt else { return false }
        let proofs = breakingProofs
        return proofs.isEmpty || proofs.contains(where: shown.contains)
    }

    /// Whether presenting `proof` opens this memory now. A guarded memory also needs its rapport.
    func opens(on proof: Proof, rapport: Int) -> Bool {
        guard isDisclosable, breakingProofs.contains(proof) else { return false }
        guard let opensAt else { return true }
        return rapport >= opensAt
    }
}
