// Audio/AudioModel.swift
// Plain values shared by the pure cue logic, the synthesizer and the engine.
import Foundation

enum MusicStem: String, CaseIterable, Sendable {
    case pad, bass, celesta, theme, brushes, pulse, lineup
}

enum Ambience: String, CaseIterable, Sendable {
    case observatory, gala, galaMuffled, archive, clock, stairs, night

    static func of(_ room: RoomID?) -> Ambience {
        switch room {
        case .domeRoom: .observatory
        case .reception: .gala
        case .giftShop: .galaMuffled
        case .archive: .archive
        case .keyNook: .clock
        case .eastStairs: .stairs
        case nil: .night
        default: .gala
        }
    }
}

enum MotifVariant: String, CaseIterable, Sendable {
    case introduce, lineup, dark
}

enum WhooshDirection: String, Sendable { case `in`, out }

/// Something that happened in the game that should be heard (and maybe felt).
enum AudioCue: Hashable, Sendable {
    case caseOpen
    case whoosh(WhooshDirection)
    case glint
    case motif(SuspectID, MotifVariant)
    case examine
    case take
    case pin
    case present
    case lieBreak(SuspectID)
    case questionWarning(left: Int)
    case lineupOpen
    case accusationSubmitted
    case compareResult(StatementRelation)
    case uiTap
    case reveal(RevealBeat)
    case verdict(Outcome)
}

/// A rendered, cached buffer.
enum SoundID: Hashable, Sendable {
    case whoosh(WhooshDirection, variant: Int)
    case glint
    case examine
    case take
    case pin
    case present
    case tap(variant: Int)
    case warning(last: Bool)
    case compare(StatementRelation)
    case crack
    case motif(SuspectID, MotifVariant)
    case caseOpen
    case lineupOpen
    case accusationSubmitted
    case reveal(RevealBeat)
    case verdict(Outcome)

    enum Bus: Sendable { case sfx, stinger }

    /// Stingers are music: they follow the music volume and duck the stems.
    var bus: Bus {
        switch self {
        case .motif, .caseOpen, .lineupOpen, .accusationSubmitted, .reveal, .verdict: .stinger
        default: .sfx
        }
    }

    var key: String {
        switch self {
        case .whoosh(let d, let v): "whoosh.\(d.rawValue).\(v)"
        case .glint: "glint"
        case .examine: "examine"
        case .take: "take"
        case .pin: "pin"
        case .present: "present"
        case .tap(let v): "tap.\(v)"
        case .warning(let last): last ? "warning.last" : "warning"
        case .compare(let r): "compare.\(r.rawValue)"
        case .crack: "crack"
        case .motif(let s, let v): "motif.\(s.rawValue).\(v.rawValue)"
        case .caseOpen: "caseOpen"
        case .lineupOpen: "lineupOpen"
        case .accusationSubmitted: "accusationSubmitted"
        case .reveal(let b): "reveal.\(b)"
        case .verdict(let o): "verdict.\(o.rawValue)"
        }
    }

    static let variants = 3

    /// Everything that does not depend on the case's suspects.
    static var common: [SoundID] {
        var all: [SoundID] = [.glint, .examine, .take, .pin, .present, .warning(last: false), .warning(last: true),
                              .compare(.contradict), .compare(.consistent), .compare(.unrelated), .crack,
                              .caseOpen, .lineupOpen, .accusationSubmitted]
        for v in 0..<variants { all += [.whoosh(.in, variant: v), .whoosh(.out, variant: v), .tap(variant: v)] }
        all += RevealBeat.allCases.map { .reveal($0) }
        all += [Outcome.solved, .rightCulpritWeakCase, .wrongCulprit].map { .verdict($0) }
        return all
    }

    static func motifs(for suspects: [SuspectID]) -> [SoundID] {
        suspects.flatMap { s in MotifVariant.allCases.map { .motif(s, $0) } }
    }
}

/// A buffer to play, after a delay, on its bus.
struct ScheduledSound: Hashable, Sendable {
    var sound: SoundID
    var delay: Double = 0
    var gain: Float = 1
}

enum HapticPattern: Hashable, Sendable {
    case take, pin, lieBreak, verdict(Outcome)
}

/// Target state of the adaptive score.
struct MusicMix: Equatable, Sendable {
    var stems: [MusicStem: Float] = [:]
    var ambience: Ambience? = nil
    var ambienceGain: Float = 0
    /// 0 dark ... 1 open; drives the stem low-pass.
    var brightness: Float = 0.5
    /// Dialogue in flight: duck the stems.
    var duck = false
    /// The suspect whose reply is streaming, for the murmur.
    var murmurVoice: SuspectID? = nil
    /// Crossfade time constant for stems, seconds.
    var fade: Double = 1.5

    func gain(_ stem: MusicStem) -> Float { stems[stem] ?? 0 }
}
