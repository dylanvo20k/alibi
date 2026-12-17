// Features/Pressure/PressureModel.swift
// Pressure and rapport: how the detective's tone changes the way a suspect talks. Pure Foundation.
//
// The engine still owns disclosure: nothing here decides which claims a suspect serves. Pressure and
// rapport change only the voice (how much flavour wraps the claims) and the posture of the figure.
import Foundation

/// Launch flag. On by default; `-AlibiFeaturepressure NO` turns it off.
enum PressureFeature {
    static let argument = "-AlibiFeaturepressure"

    static let isEnabled: Bool = isEnabled(ProcessInfo.processInfo.arguments)

    static func isEnabled(_ arguments: [String]) -> Bool {
        guard let index = arguments.lastIndex(of: argument) else { return true }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return true }
        return !["no", "false", "0", "off"].contains(arguments[valueIndex].lowercased())
    }
}

/// How a question sounds, as read by the tone classifier.
enum QuestionTone: String, CaseIterable, Codable, Sendable, Hashable {
    case friendly, neutral, accusatory, threatening

    var label: String {
        switch self {
        case .friendly: "Friendly"
        case .neutral: "Neutral"
        case .accusatory: "Accusatory"
        case .threatening: "Threatening"
        }
    }
}

/// How a suspect carries themselves, derived from pressure and rapport.
enum PressureStance: String, CaseIterable, Codable, Sendable, Hashable {
    /// Rapport is high: warm and talkative, more flavour around the same facts.
    case chatty
    /// The default voice. Replies are exactly what they were without this feature.
    case steady
    /// Pressure is building: clipped, no small talk.
    case guarded
    /// Pressure is high: terse and reluctant, the bare minimum.
    case cornered

    var label: String {
        switch self {
        case .chatty: "Chatty"
        case .steady: "At ease"
        case .guarded: "Guarded"
        case .cornered: "Cornered"
        }
    }
}

/// One suspect's running temperature. Both values are 0...100.
struct Temper: Codable, Sendable, Hashable {
    var pressure = 0
    var rapport = 0
    var lastTone: QuestionTone?
    var turns = 0

    static let range = 0...100

    var stance: PressureStance {
        if pressure >= PressureTuning.corneredAt { return .cornered }
        if pressure >= PressureTuning.guardedAt { return .guarded }
        if rapport >= PressureTuning.chattyAt { return .chatty }
        return .steady
    }

    /// Applies a question's tone.
    mutating func apply(_ tone: QuestionTone) {
        let delta = PressureTuning.delta(for: tone)
        pressure = Self.clamp(pressure + delta.pressure)
        rapport = Self.clamp(rapport + delta.rapport)
        lastTone = tone
        turns += 1
    }

    /// Applies a presentation of notebook evidence. A presentation that breaks a story stings more.
    mutating func applyPresentation(broke: Bool) {
        pressure = Self.clamp(pressure + PressureTuning.presentation + (broke ? PressureTuning.brokenStory : 0))
        if broke { rapport = Self.clamp(rapport - PressureTuning.brokenStoryRapportCost) }
        turns += 1
    }

    /// Face to Face: being challenged with someone's words while they stand beside you adds to a presentation.
    mutating func applyConfrontation() {
        pressure = Self.clamp(pressure + PressureTuning.confrontation)
    }

    /// Face to Face: the visitor whose words broke the host's story eases (their word held up). Not a turn.
    mutating func applyVindication() {
        pressure = Self.clamp(pressure - PressureTuning.vindicationRelief)
        rapport = Self.clamp(rapport + PressureTuning.vindicationRapport)
    }

    private static func clamp(_ value: Int) -> Int { min(range.upperBound, max(range.lowerBound, value)) }
}

enum PressureTuning {
    static let guardedAt = 40
    static let corneredAt = 70
    static let chattyAt = 45

    static let presentation = 10
    static let brokenStory = 15
    static let brokenStoryRapportCost = 5

    /// Face to Face (SF2): extra pressure on the host, and the visitor's relief when the story breaks.
    static let confrontation = 8
    static let vindicationRelief = 8
    static let vindicationRapport = 6

    static func delta(for tone: QuestionTone) -> (pressure: Int, rapport: Int) {
        switch tone {
        case .friendly: (-12, 16)
        case .neutral: (-5, 3)
        case .accusatory: (22, -10)
        case .threatening: (40, -22)
        }
    }
}

/// Every suspect's temper for one game.
struct PressureLedger: Codable, Sendable, Hashable {
    private(set) var tempers: [SuspectID: Temper] = [:]

    func temper(for suspect: SuspectID) -> Temper { tempers[suspect] ?? Temper() }
    func stance(for suspect: SuspectID) -> PressureStance { temper(for: suspect).stance }

    mutating func record(_ tone: QuestionTone, for suspect: SuspectID) {
        tempers[suspect, default: Temper()].apply(tone)
    }

    mutating func recordPresentation(broke: Bool, comment tone: QuestionTone?, for suspect: SuspectID) {
        if let tone { tempers[suspect, default: Temper()].apply(tone) }
        tempers[suspect, default: Temper()].applyPresentation(broke: broke)
    }

    /// A presentation staged Face to Face: the presentation, the confrontation's extra pressure on the host
    /// and, when the story broke, the visitor's relief.
    mutating func recordConfrontation(broke: Bool, comment tone: QuestionTone?, host: SuspectID, visitor: SuspectID) {
        recordPresentation(broke: broke, comment: tone, for: host)
        tempers[host, default: Temper()].applyConfrontation()
        if broke, visitor != host { tempers[visitor, default: Temper()].applyVindication() }
    }

    /// The temper a move would leave behind, used to set the voice before the reply exists.
    /// Presentations assume the story holds; the real outcome is recorded when the reply lands.
    /// `confrontedBy` is the visitor when the presentation is staged Face to Face.
    func projected(_ move: PlayerMove, tone: QuestionTone?, for suspect: SuspectID,
                   confrontedBy visitor: SuspectID? = nil) -> Temper {
        var copy = self
        switch move {
        case .question:
            copy.record(tone ?? .neutral, for: suspect)
        case .present:
            if let visitor {
                copy.recordConfrontation(broke: false, comment: tone, host: suspect, visitor: visitor)
            } else {
                copy.recordPresentation(broke: false, comment: tone, for: suspect)
            }
        }
        return copy.temper(for: suspect)
    }
}
