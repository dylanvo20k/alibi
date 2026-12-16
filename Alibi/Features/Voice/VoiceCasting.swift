// Features/Voice/VoiceCasting.swift
// Pure casting: which system voice, rate and pitch each suspect speaks with. No audio, no clock.
import Foundation

enum VoiceGender: String, Sendable, Hashable { case female, male, unspecified }

/// A system voice, copied out of the speech framework so casting stays testable.
struct VoiceCandidate: Hashable, Sendable {
    var id: String
    var name: String
    var language: String             // BCP 47, e.g. "en-GB"
    var gender: VoiceGender
    var quality: Int                 // 1 default, 2 enhanced, 3 premium
}

/// How one suspect sounds. `rate` uses the synthesizer's 0...1 scale (0.5 is the system default).
struct VoiceProfile: Hashable, Sendable {
    var voiceID: String?
    var language: String
    var rate: Float
    var pitch: Float                 // 0.5...2, 1 is neutral
    var volume: Float = 1
}

enum VoiceCasting {
    static let defaultRate: Float = 0.5
    static let rateRange: ClosedRange<Float> = 0.40...0.60
    static let pitchRange: ClosedRange<Float> = 0.75...1.35
    /// Two suspects who end up on the same voice are pushed at least this far apart in pitch.
    static let sharedVoicePitchStep: Float = 0.14

    // MARK: Hints from the case text

    /// Reads the pronouns the case author used in the persona. Majority wins; a tie is unspecified.
    static func genderHint(for suspect: Suspect) -> VoiceGender {
        let text = [suspect.persona.voice, suspect.persona.demeanor, suspect.role].joined(separator: " ")
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        let female = words.filter { ["she", "her", "hers", "herself", "woman", "mrs", "ms"].contains($0) }.count
        let male = words.filter { ["he", "him", "his", "himself", "man", "mr"].contains($0) }.count
        if female > male { return .female }
        if male > female { return .male }
        return .unspecified
    }

    private static let slower = ["precise", "formal", "measured", "composed", "careful", "deliberate", "slow", "patient"]
    private static let faster = ["talkative", "eager", "quick", "nervous", "rapid", "excited", "brisk", "chatty"]
    private static let lower = ["plain", "gruff", "dry", "practical", "smooth", "deep", "low", "short"]
    private static let higher = ["nervous", "eager", "bright", "excitable", "anxious", "cheerful"]

    /// A delivery from the persona's adjectives, plus a small stable jitter from the suspect's id so
    /// two personas with no keywords still sound different.
    static func baseDelivery(for suspect: Suspect) -> (rate: Float, pitch: Float) {
        let text = (suspect.persona.voice + " " + suspect.persona.demeanor).lowercased()
        let words = Set(text.split { !$0.isLetter }.map(String.init))
        func hits(_ list: [String]) -> Float { Float(list.filter(words.contains).count) }
        var rate = defaultRate - 0.025 * hits(slower) + 0.03 * hits(faster)
        var pitch: Float = 1 - 0.05 * hits(lower) + 0.06 * hits(higher)
        let jitter = stableUnit(suspect.id.rawValue)          // -1...1
        rate += 0.01 * jitter
        pitch += 0.04 * jitter
        return (clamp(rate, rateRange), clamp(pitch, pitchRange))
    }

    // MARK: Casting

    /// One profile per suspect. Voices in `language` (prefix match on the language code) are preferred,
    /// matched on gender and quality, and each suspect gets a different voice while any are left.
    static func cast(_ suspects: [Suspect], voices: [VoiceCandidate], language: String = "en-US") -> [SuspectID: VoiceProfile] {
        let code = languageCode(language)
        let pool = voices.filter { languageCode($0.language) == code }
            .sorted { $0.id < $1.id }
        var used: Set<String> = []
        var result: [SuspectID: VoiceProfile] = [:]
        for suspect in suspects {
            let gender = genderHint(for: suspect)
            let pick = pool.max { score($0, gender: gender, language: language, used: used)
                < score($1, gender: gender, language: language, used: used) }
            if let pick { used.insert(pick.id) }
            let delivery = baseDelivery(for: suspect)
            result[suspect.id] = VoiceProfile(voiceID: pick?.id, language: pick?.language ?? language,
                                              rate: delivery.rate, pitch: delivery.pitch)
        }
        return separateSharedVoices(result, order: suspects.map(\.id))
    }

    /// Higher is better. Reusing a voice costs more than any other mismatch.
    static func score(_ voice: VoiceCandidate, gender: VoiceGender, language: String, used: Set<String>) -> Int {
        var score = voice.quality * 10
        if gender != .unspecified {
            if voice.gender == gender { score += 100 } else if voice.gender != .unspecified { score -= 100 }
        }
        if voice.language.caseInsensitiveCompare(language) == .orderedSame { score += 5 }
        if used.contains(voice.id) { score -= 1_000 }
        return score
    }

    /// Suspects sharing a voice (or with no voice at all) are spread in pitch: 0, +step, -step, +2 step...
    static func separateSharedVoices(_ profiles: [SuspectID: VoiceProfile], order: [SuspectID]) -> [SuspectID: VoiceProfile] {
        var result = profiles
        var groups: [String: [SuspectID]] = [:]
        for id in order { if let p = profiles[id] { groups[p.voiceID ?? "", default: []].append(id) } }
        for ids in groups.values where ids.count > 1 {
            for (index, id) in ids.enumerated() where index > 0 {
                let magnitude = Float((index + 1) / 2) * sharedVoicePitchStep
                let offset = index.isMultiple(of: 2) ? -magnitude : magnitude
                result[id]?.pitch = clamp((profiles[id]?.pitch ?? 1) + offset, pitchRange)
            }
        }
        return result
    }

    // MARK: Per-line delivery

    /// A broken story comes out slower and a touch higher; a dodge comes out quicker.
    static func delivery(_ profile: VoiceProfile, for reply: SuspectReply?) -> VoiceProfile {
        guard let reply else { return profile }
        var out = profile
        if !reply.brokeMemories.isEmpty {
            out.rate = clamp(profile.rate - 0.05, rateRange)
            out.pitch = clamp(profile.pitch + 0.06, pitchRange)
        } else if case .fallback = reply.origin {
            out.rate = clamp(profile.rate + 0.03, rateRange)
        }
        return out
    }

    // MARK: Helpers

    static func languageCode(_ tag: String) -> String {
        String(tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? "").lowercased()
    }

    /// FNV-1a of the string mapped to -1...1. Stable across launches (unlike `hashValue`).
    static func stableUnit(_ string: String) -> Float {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return Float(hash % 2001) / 1000 - 1
    }

    static func clamp(_ value: Float, _ range: ClosedRange<Float>) -> Float {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
