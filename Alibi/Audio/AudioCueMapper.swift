// Audio/AudioCueMapper.swift
// Pure mapping from game state to sound: which cues fire on a change, and what the score
// should be doing now. No clock, no device, no randomness.
import Foundation

/// Everything the audio needs, copied out of the store. Plain data.
struct AudioFrame: Equatable, Sendable {
    enum Phase: Sendable { case home, briefing, investigation, verdict }
    enum Tab: Sendable { case talk, notebook, people }

    var phase: Phase = .home
    var focus: CameraFocus = .title
    var selectedSuspect: SuspectID?
    var answeringSuspect: SuspectID?
    var isStreaming = false
    var examining: EvidenceID?
    var focusedRoom: RoomID?
    var undiscoveredInFocusedRoom = false
    /// Lamps the player has lit in dark rooms (decision D26).
    var lampsLit = 0
    var collectedCount = 0
    var pinnedCount = 0
    var contradictionCount = 0
    var presentToken: UUID?
    var moods: [SuspectID: Mood] = [:]
    var broken: [SuspectID: Int] = [:]
    var questionsLeft: [SuspectID: Int] = [:]
    var questionsPerSuspect = 0
    var accusationOpen = false
    var accusationCulprit: SuspectID?
    var isJudging = false
    var findingRelation: StatementRelation?
    var revealBeat: RevealBeat?
    var outcome: Outcome?
    var tab: Tab = .people
    var suspects: [SuspectID] = []
}

enum AudioCueMapper {
    // MARK: Cues

    static func cues(from old: AudioFrame?, to new: AudioFrame) -> [AudioCue] {
        guard let old else { return [] }
        var cues: [AudioCue] = []

        // Phase changes.
        if old.phase != new.phase {
            switch (old.phase, new.phase) {
            case (.home, .briefing): cues.append(.caseOpen)
            case (.briefing, .investigation): cues.append(.whoosh(.out))
            default: break
            }
        }

        if new.phase == .investigation && old.phase == .investigation {
            cues += investigationCues(old, new)
        }

        // The reveal (verdict phase).
        if new.phase == .verdict, let beat = new.revealBeat, beat != old.revealBeat || old.phase != .verdict {
            cues.append(.reveal(beat))
            if beat == .restored, let outcome = new.outcome { cues.append(.verdict(outcome)) }
        }
        return cues
    }

    private static func investigationCues(_ old: AudioFrame, _ new: AudioFrame) -> [AudioCue] {
        var cues: [AudioCue] = []

        // Camera moves, outside the lineup.
        if old.focus != new.focus, !new.accusationOpen, !old.accusationOpen, !isLineup(new.focus), !isLineup(old.focus) {
            // Deeper or sideways (a new subject) moves in; stepping back moves out.
            cues.append(.whoosh(depth(new.focus) >= depth(old.focus) ? .in : .out))
            if case .room = new.focus, new.undiscoveredInFocusedRoom { cues.append(.glint) }
        }
        // A lamp lit in a dark room: the same soft glint, once, whether or not the camera moved.
        if new.lampsLit > old.lampsLit, !cues.contains(.glint) { cues.append(.glint) }

        if let s = new.selectedSuspect, s != old.selectedSuspect, !new.accusationOpen {
            cues.append(.motif(s, .introduce))
        }
        if new.examining != nil, new.examining != old.examining { cues.append(.examine) }
        if new.collectedCount > old.collectedCount { cues.append(.take) }
        if new.pinnedCount > old.pinnedCount { cues.append(.pin) }
        if let token = new.presentToken, token != old.presentToken { cues.append(.present) }

        for s in new.suspects where (new.broken[s] ?? 0) > (old.broken[s] ?? 0) {
            cues.append(.lieBreak(s))
        }
        for s in new.suspects {
            guard let before = old.questionsLeft[s], let now = new.questionsLeft[s], now < before, now <= 2 else { continue }
            cues.append(.questionWarning(left: now))
        }

        if new.accusationOpen && !old.accusationOpen { cues.append(.lineupOpen) }
        if new.accusationOpen, let s = new.accusationCulprit, s != old.accusationCulprit {
            cues.append(.motif(s, .lineup))
        }
        if new.isJudging && !old.isJudging && new.accusationCulprit != nil {
            cues.append(.accusationSubmitted)
        }
        if old.isJudging && !new.isJudging && old.accusationCulprit == nil, let relation = new.findingRelation {
            cues.append(.compareResult(relation))
        }
        if old.tab != new.tab { cues.append(.uiTap) }
        return cues
    }

    static func isLineup(_ focus: CameraFocus) -> Bool { focus == .lineup }

    /// Overview 0, room 1, suspect or evidence 2.
    static func depth(_ focus: CameraFocus) -> Int {
        switch focus {
        case .title, .overview, .lineup, .reveal, .cabinet: 0
        case .room: 1
        case .suspect, .evidence, .container, .faceToFace: 2
        }
    }

    // MARK: What each cue sounds like

    /// `variant` rotates sounds that have several takes (taps, whooshes), so repeats are not identical.
    static func sounds(for cue: AudioCue, variant: Int = 0) -> [ScheduledSound] {
        let v = ((variant % SoundID.variants) + SoundID.variants) % SoundID.variants
        switch cue {
        case .caseOpen: return [ScheduledSound(sound: .caseOpen)]
        case .whoosh(let d): return [ScheduledSound(sound: .whoosh(d, variant: v))]
        case .glint: return [ScheduledSound(sound: .glint, delay: 0.35)]
        case .motif(let s, let variant): return [ScheduledSound(sound: .motif(s, variant), delay: variant == .introduce ? 0.2 : 0)]
        case .examine: return [ScheduledSound(sound: .examine)]
        case .take: return [ScheduledSound(sound: .take)]
        case .pin: return [ScheduledSound(sound: .pin)]
        case .present: return [ScheduledSound(sound: .present)]
        case .lieBreak(let s): return [ScheduledSound(sound: .crack), ScheduledSound(sound: .motif(s, .dark), delay: 0.12)]
        case .questionWarning(let left): return [ScheduledSound(sound: .warning(last: left == 0), delay: 0.4)]
        case .lineupOpen: return [ScheduledSound(sound: .lineupOpen)]
        case .accusationSubmitted: return [ScheduledSound(sound: .accusationSubmitted)]
        case .compareResult(let r): return [ScheduledSound(sound: .compare(r))]
        case .uiTap: return [ScheduledSound(sound: .tap(variant: v))]
        case .reveal(let b): return [ScheduledSound(sound: .reveal(b))]
        case .verdict(let o): return [ScheduledSound(sound: .verdict(o), delay: 0.3)]
        }
    }

    static func haptic(for cue: AudioCue) -> HapticPattern? {
        switch cue {
        case .take: .take
        case .pin: .pin
        case .lieBreak: .lieBreak
        case .verdict(let o): .verdict(o)
        default: nil
        }
    }

    /// How long a stinger holds the stems down, in seconds (0: no extra duck).
    static func stingerDuck(for cue: AudioCue) -> Double {
        switch cue {
        case .lieBreak: 3.5
        case .reveal: 2.4
        case .verdict: 5.5
        case .lineupOpen: 2.0
        default: 0
        }
    }

    // MARK: The score

    static func mix(for f: AudioFrame) -> MusicMix {
        var m = MusicMix()
        m.duck = f.answeringSuspect != nil
        m.murmurVoice = f.isStreaming ? f.answeringSuspect : nil

        switch f.phase {
        case .home:
            m.stems = [.pad: 0.7, .bass: 0.55, .celesta: 0.35, .theme: 0.85]
            m.ambience = .night; m.ambienceGain = 0.5; m.brightness = 0.55
        case .briefing:
            m.stems = [.pad: 0.6, .bass: 0.3, .celesta: 0.55, .theme: 0.3]
            m.ambience = .observatory; m.ambienceGain = 0.5; m.brightness = 0.45
        case .investigation:
            if f.accusationOpen {
                m.stems = [.pad: 0.45, .pulse: 0.6, .lineup: 0.9]
                m.ambience = .observatory; m.ambienceGain = 0.2; m.brightness = 0.7; m.fade = 0.4
            } else if f.isJudging && f.accusationCulprit != nil {
                m.stems = [.pad: 0.35, .pulse: 0.25, .lineup: 0.5]
                m.ambience = .archive; m.ambienceGain = 0.5; m.brightness = 0.5; m.fade = 0.4
            } else if let s = f.selectedSuspect {
                let i = intensity(for: s, in: f)
                m.stems = [.pad: 0.5, .bass: 0.3 + 0.4 * i, .celesta: 0.2 * (1 - i),
                           .brushes: i > 0.15 ? 0.25 + 0.6 * i : 0,
                           .pulse: max(0, (i - 0.45) / 0.55) * 0.85]
                m.ambience = Ambience.of(f.focusedRoom); m.ambienceGain = 0.35; m.brightness = 0.3 + 0.6 * i
            } else {
                m.stems = [.pad: 0.5, .bass: 0.25, .celesta: f.examining != nil ? 0.35 : 0.55]
                m.ambience = Ambience.of(f.focusedRoom); m.ambienceGain = 0.7; m.brightness = 0.4
            }
        case .verdict:
            m.fade = 0.6
            switch f.revealBeat ?? .restored {
            case .accused:
                m.stems = [.pad: 0.3, .lineup: 0.45]
                m.ambience = .archive; m.ambienceGain = 0.4; m.brightness = 0.5
            case .hidingPlace:
                m.stems = [.pad: 0.3, .lineup: 0.25]
                m.ambience = .archive; m.ambienceGain = 0.4; m.brightness = 0.5
            case .prizeFound:
                m.stems = [.pad: 0.3]
                m.ambience = .archive; m.ambienceGain = 0.4; m.brightness = 0.5
            case .restored:
                m.ambience = .observatory; m.ambienceGain = 0.4; m.fade = 2.5
                switch f.outcome ?? .solved {
                case .solved:
                    m.stems = [.pad: 0.6, .bass: 0.4, .celesta: 0.5, .theme: 0.8]; m.brightness = 0.6
                case .rightCulpritWeakCase:
                    m.stems = [.pad: 0.5, .bass: 0.2, .celesta: 0.25]; m.brightness = 0.35
                case .wrongCulprit:
                    m.stems = [.pad: 0.35, .pulse: 0.3, .lineup: 0.2]; m.brightness = 0.25
                }
            }
        }
        return m
    }

    /// Interrogation tension, 0...1: the suspect's mood plus how many questions are spent.
    static func intensity(for suspect: SuspectID, in f: AudioFrame) -> Float {
        let base: Float = switch f.moods[suspect] ?? .calm {
        case .calm: 0.15
        case .evasive: 0.4
        case .nervous: 0.6
        case .caught: 0.9
        }
        let total = max(f.questionsPerSuspect, 1)
        let left = min(max(f.questionsLeft[suspect] ?? total, 0), total)
        let spent = 1 - Float(left) / Float(total)
        return (base + 0.3 * spent).clamped(0, 1)
    }
}
