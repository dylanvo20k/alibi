// Features/BodyLanguage/TellProfile.swift
// Authored reliability of each suspect's body language. Pure data.
import Foundation

/// How honest a suspect's body is. Tells are a noisy signal, never a lie detector: a cover story does not
/// always show, and nerves sometimes show on the truth.
struct TellProfile: Hashable, Sendable {
    /// The tell this person falls back on (their habit). Learnable, but not exclusive.
    var signature: MicroTellKind
    /// Chance a tell shows while telling a cover story.
    var onCover: Double
    /// Chance a tell shows while dodging (a withheld fact).
    var onDeflection: Double
    /// Chance of a false alarm: a tell on a true answer, a dodge the player can already see, or small talk.
    var falseAlarm: Double
    /// Chance a genuine tell uses the signature; the rest are spread over the other kinds.
    var signatureShare: Double
    /// Chance a false alarm uses the signature (lower than `signatureShare`, so the signature means more).
    var falseSignatureShare: Double

    /// Added to every chance at full pressure (all questions used).
    static let pressureBoostGenuine = 0.10
    static let pressureBoostFalse = 0.18
    static let ceiling = 0.95

    static let `default` = TellProfile(signature: .postureShift, onCover: 0.7, onDeflection: 0.6, falseAlarm: 0.15,
                                       signatureShare: 0.6, falseSignatureShare: 0.34)

    /// Authored for the Halley Lens cast (PLAN-3D 3.4 habits).
    static func profile(for suspect: SuspectID) -> TellProfile {
        switch suspect.rawValue {
        case "vance":
            // Composed curator. Her eyes give her away; she rarely fidgets for nothing.
            TellProfile(signature: .eyeDart, onCover: 0.85, onDeflection: 0.7, falseAlarm: 0.12,
                        signatureShare: 0.8, falseSignatureShare: 0.3)
        case "park":
            // A jumpy guard who plays with his keys whatever the question. Many false alarms.
            TellProfile(signature: .handFidget, onCover: 0.8, onDeflection: 0.8, falseAlarm: 0.32,
                        signatureShare: 0.65, falseSignatureShare: 0.55)
        case "bell":
            // A smooth talker: covers show less often, but when they do it is in his shoulders.
            TellProfile(signature: .postureShift, onCover: 0.6, onDeflection: 0.55, falseAlarm: 0.08,
                        signatureShare: 0.85, falseSignatureShare: 0.25)
        default:
            .default
        }
    }
}
