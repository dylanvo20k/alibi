// Features/BodyLanguage/TellEngine.swift
// Decides, from engine state, whether a reply shows a tell. Pure and deterministic: the same reply in the
// same game always reads the same way.
import Foundation

/// What a reply's body language does. `kind == nil` means the suspect held still.
struct TellReading: Hashable, Sendable {
    var kind: MicroTellKind?
    /// Seconds after the reply lands before the tell starts.
    var delay: Double
    /// True when the tell sat on a cover story or a dodge. Engine-internal until the verdict.
    var isGenuine: Bool

    static let still = TellReading(kind: nil, delay: 0, isGenuine: false)
}

enum TellEngine {
    /// Earliest and latest start of a tell after the reply lands.
    static let delayRange = 0.35...1.25

    /// Reads one finished reply. `seed` is the reply's message ID; `pressure` is 0...1 (see `pressure`).
    static func reading(for reply: SuspectReply, profile: TellProfile, pressure: Double, seed: UUID) -> TellReading {
        // A broken story plays the caught beat instead; nothing subtle to read.
        guard reply.brokeMemories.isEmpty else { return .still }
        let p = min(max(pressure.isNaN ? 0 : pressure, 0), 1)
        let kinds = reply.claims.compactMap(kind(of:))
        let chance: Double
        let genuine: Bool
        if kinds.contains(.cover) {
            chance = profile.onCover + TellProfile.pressureBoostGenuine * p
            genuine = true
        } else if kinds.contains(.deflection) {
            chance = profile.onDeflection + TellProfile.pressureBoostGenuine * p
            genuine = true
        } else {
            chance = profile.falseAlarm + TellProfile.pressureBoostFalse * p
            genuine = false
        }
        guard roll(seed, "fire") < min(chance, TellProfile.ceiling) else { return .still }
        let share = genuine ? profile.signatureShare : profile.falseSignatureShare
        let kind: MicroTellKind
        if roll(seed, "kind") < share {
            kind = profile.signature
        } else {
            let others = MicroTellKind.allCases.filter { $0 != profile.signature }
            kind = others[min(Int(roll(seed, "other") * Double(others.count)), others.count - 1)]
        }
        let delay = delayRange.lowerBound + (delayRange.upperBound - delayRange.lowerBound) * roll(seed, "delay")
        return TellReading(kind: kind, delay: delay, isGenuine: genuine)
    }

    /// How hard the suspect has been pressed: the share of their questions used, plus a little for each
    /// presentation that landed nothing. 0...1.
    static func pressure(questionsLeft: Int, questionsPerSuspect: Int, transcript: [ChatMessage]) -> Double {
        guard questionsPerSuspect > 0 else { return 0 }
        let used = Double(questionsPerSuspect - min(max(questionsLeft, 0), questionsPerSuspect))
        let shown = transcript.filter { $0.presented != nil }.count
        return min(used / Double(questionsPerSuspect) + 0.05 * Double(shown), 1)
    }

    /// The topics a reply spoke about, from its claims (what the notebook files the tell under).
    static func topics(of reply: SuspectReply, in caseFile: CaseFile) -> [TopicID] {
        var result: [TopicID] = []
        for claim in reply.claims {
            guard let memory = memory(of: claim, in: caseFile), !result.contains(memory.topic) else { continue }
            result.append(memory.topic)
        }
        return result
    }

    // MARK: Claim IDs

    /// `ClaimID` is "<memoryID>/<kind>" (Contracts/IDs.swift).
    static func kind(of claim: ClaimID) -> ClaimKind? {
        guard let slash = claim.rawValue.lastIndex(of: "/") else { return nil }
        return ClaimKind(rawValue: String(claim.rawValue[claim.rawValue.index(after: slash)...]))
    }

    static func memoryID(of claim: ClaimID) -> MemoryID? {
        guard let slash = claim.rawValue.lastIndex(of: "/") else { return nil }
        return MemoryID(rawValue: String(claim.rawValue[..<slash]))
    }

    static func memory(of claim: ClaimID, in caseFile: CaseFile) -> Memory? {
        guard let id = memoryID(of: claim) else { return nil }
        return caseFile.suspects.lazy.flatMap(\.memories).first { $0.id == id }
    }

    // MARK: Rolls

    /// A uniform number in 0..<1 from the seed and a salt (FNV-1a, then a final mix).
    static func roll(_ seed: UUID, _ salt: String) -> Double {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func eat(_ byte: UInt8) {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        withUnsafeBytes(of: seed.uuid) { for byte in $0 { eat(byte) } }
        for byte in salt.utf8 { eat(byte) }
        hash ^= hash >> 33
        hash = hash &* 0xff51_afd7_ed55_8ccd
        hash ^= hash >> 33
        return Double(hash >> 11) / Double(UInt64(1) << 53)
    }

    /// A stable integer for a message, used as the stage cue token.
    static func token(for seed: UUID) -> Int {
        Int(truncatingIfNeeded: UInt64(roll(seed, "token") * Double(UInt32.max)))
    }
}
