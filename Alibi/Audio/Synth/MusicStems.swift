// Audio/Synth/MusicStems.swift
// The adaptive score: seven stems over one eight-bar progression. Every stem is the same length
// and wraps its own tails, so any combination loops seamlessly and crossfades are just gains.
import Foundation

enum MusicStems {
    static let sampleRate = 32_000.0

    static func isStereo(_ stem: MusicStem) -> Bool { stem == .pad || stem == .brushes }

    /// Renders one stem. `bars` below 8 renders a shorter loop (tests).
    static func render(_ stem: MusicStem, bars: Int = Score.bars, sampleRate sr: Double = sampleRate) -> AudioClip {
        let frames = Int((Double(bars) * Score.beatsPerBar * Score.secondsPerBeat * sr).rounded())
        var clip = AudioClip(sampleRate: sr, frames: frames, stereo: isStereo(stem))
        var rng = SynthRandom("stem." + stem.rawValue)
        switch stem {
        case .pad: pad(&clip, bars: bars, rng: &rng)
        case .bass: bass(&clip, bars: bars, rng: &rng)
        case .celesta: celesta(&clip, bars: bars, rng: &rng)
        case .theme: theme(&clip, bars: bars, rng: &rng)
        case .brushes: brushes(&clip, bars: bars, rng: &rng)
        case .pulse: pulse(&clip, bars: bars, rng: &rng)
        case .lineup: lineup(&clip, bars: bars, rng: &rng)
        }
        clip.normalize(peakDB: peakTarget(stem))
        return clip
    }

    /// Stems sit at different peaks so the mix table's gains read as musical balance.
    static func peakTarget(_ stem: MusicStem) -> Double {
        switch stem {
        case .pad: -9
        case .bass: -8
        case .celesta: -12
        case .theme: -9
        case .brushes: -14
        case .pulse: -11
        case .lineup: -10
        }
    }

    // MARK: Stems

    private static func pad(_ clip: inout AudioClip, bars: Int, rng: inout SynthRandom) {
        // Two decorrelated renders, one per side, give a wide, living ensemble.
        for side in 0..<2 {
            var mono = AudioClip(sampleRate: clip.sampleRate, frames: clip.frames, stereo: false)
            var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.03, velocity: 0.06)
            var notes: [Note] = []
            for bar in 0..<bars {
                let voicing = Score.padVoicings[bar % Score.bars]
                for (k, midi) in voicing.enumerated() {
                    let v: Float = k == 0 ? 0.62 : (k == voicing.count - 1 ? 0.5 : 0.56)
                    notes.append(human.note(ScoreNote(Double(bar) * 4, midi, 4.1, v)))
                }
            }
            var voiceRNG = SynthRandom(seed: rng.next())
            Render.notes(notes, .strings(brightness: 0.32, tremolo: 0, attack: 1.0), into: &mono, rng: &voiceRNG, wrap: true)
            if side == 0 { clip.left = mono.left } else { clip.right = mono.left }
        }
    }

    private static func bass(_ clip: inout AudioClip, bars: Int, rng: inout SynthRandom) {
        // A swung two-feel that walks into bars 5 and 1.
        let line: [[ScoreNote]] = [
            [ScoreNote(0, 38, 1.8, 0.85), ScoreNote(2, 33, 1.8, 0.7)],
            [ScoreNote(0, 34, 1.8, 0.85), ScoreNote(2, 41, 1.8, 0.7)],
            [ScoreNote(0, 31, 1.8, 0.85), ScoreNote(2, 38, 1.8, 0.7)],
            [ScoreNote(0, 33, 0.9, 0.85), ScoreNote(1, 37, 0.9, 0.65), ScoreNote(2, 40, 0.9, 0.7), ScoreNote(3, 39, 0.9, 0.65)],
            [ScoreNote(0, 38, 1.8, 0.85), ScoreNote(2, 33, 1.3, 0.7), ScoreNote(3.5, 38, 0.4, 0.4)],
            [ScoreNote(0, 36, 1.8, 0.85), ScoreNote(2, 41, 1.8, 0.7)],
            [ScoreNote(0, 40, 1.8, 0.85), ScoreNote(2, 34, 1.8, 0.7)],
            [ScoreNote(0, 33, 0.9, 0.85), ScoreNote(1, 43, 0.9, 0.65), ScoreNote(2, 40, 0.9, 0.7), ScoreNote(3, 37, 0.9, 0.7)],
        ]
        var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.007, velocity: 0.07, swing: 0.62)
        var notes: [Note] = []
        for bar in 0..<bars {
            for n in line[bar % Score.bars] { notes.append(human.note(n, beatOffset: Double(bar) * 4)) }
        }
        Render.notes(notes, .bass, into: &clip, rng: &rng, wrap: true)
    }

    private static func celesta(_ clip: inout AudioClip, bars: Int, rng: inout SynthRandom) {
        // Sparse, seeded figures from chord tones high up: a music box in an empty gallery.
        var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.01, velocity: 0.1, swing: 0.6)
        var notes: [Note] = []
        for bar in 0..<bars {
            let tones = Score.tones(bar: bar, from: 74, to: 93)
            let base = Double(bar) * 4
            if rng.chance(0.35) {
                // A rising three-note arpeggio.
                let start = Int(rng.range(0, Double(max(tones.count - 3, 1))))
                let at = rng.pick([0.5, 1.5, 2.5])
                for k in 0..<3 where start + k < tones.count {
                    notes.append(human.note(ScoreNote(at + 0.5 * Double(k), tones[start + k], 1.2, 0.42 + 0.06 * Float(k),
                                                      pan: Float(k - 1) * 0.25), beatOffset: base))
                }
            } else {
                var slots = [0.0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5]
                let count = 2 + Int(rng.range(0, 2))
                for _ in 0..<count {
                    let index = Int(rng.range(0, Double(slots.count)))
                    let slot = slots.remove(at: min(index, slots.count - 1))
                    notes.append(human.note(ScoreNote(slot, rng.pick(tones), 1.5, Float(rng.range(0.3, 0.55)),
                                                      pan: Float(rng.range(-0.4, 0.4))), beatOffset: base))
                }
            }
        }
        Render.notes(notes, .celesta, into: &clip, rng: &rng, wrap: true)
    }

    /// The title theme, on vibraphone with a celesta an octave above.
    static let themeMelody: [ScoreNote] = [
        ScoreNote(0, 69, 1.5), ScoreNote(1.5, 74, 0.5), ScoreNote(2, 76, 0.5), ScoreNote(2.5, 77, 1.5),
        ScoreNote(4, 76, 1), ScoreNote(5, 74, 0.5), ScoreNote(5.5, 69, 2.5),
        ScoreNote(8.5, 70, 0.5), ScoreNote(9, 74, 0.5), ScoreNote(9.5, 77, 1), ScoreNote(10.5, 81, 1.5),
        ScoreNote(12, 79, 1), ScoreNote(13, 77, 0.5), ScoreNote(13.5, 76, 0.5), ScoreNote(14, 73, 2),
        ScoreNote(16.5, 74, 0.5), ScoreNote(17, 77, 0.5), ScoreNote(17.5, 81, 1), ScoreNote(18.5, 84, 1.5),
        ScoreNote(20, 81, 1), ScoreNote(21, 79, 0.5), ScoreNote(21.5, 76, 2.5),
        ScoreNote(24.5, 79, 0.5), ScoreNote(25, 82, 1), ScoreNote(26, 81, 0.5), ScoreNote(26.5, 79, 1.5),
        ScoreNote(28, 77, 1), ScoreNote(29, 76, 1), ScoreNote(30, 73, 1), ScoreNote(31, 69, 1),
    ]

    private static func theme(_ clip: inout AudioClip, bars: Int, rng: inout SynthRandom) {
        var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.009, velocity: 0.07, swing: 0.6)
        let limit = Double(bars) * 4
        var vibes: [Note] = []
        var bells: [Note] = []
        for n in themeMelody where n.beat < limit {
            // Phrase shape: stronger on long notes and phrase peaks.
            var shaped = n
            shaped.velocity = n.length >= 1.5 ? 0.78 : 0.62
            let played = human.note(shaped)
            vibes.append(played)
            var bell = played
            bell.midi += 12
            bell.velocity *= 0.33
            bell.pan = 0.25
            bells.append(bell)
        }
        Render.notes(vibes, .vibraphone, into: &clip, rng: &rng, wrap: true)
        Render.notes(bells, .celesta, into: &clip, rng: &rng, wrap: true)
    }

    private static func brushes(_ clip: inout AudioClip, bars: Int, rng: inout SynthRandom) {
        var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.006, velocity: 0.12, swing: 0.64)
        var ride: [Note] = [], swirl: [Note] = [], slap: [Note] = []
        for bar in 0..<bars {
            let base = Double(bar) * 4
            // "Ding, ding-a ding, ding-a."
            for (beat, v) in [(0.0, 0.5), (1, 0.68), (1.5, 0.4), (2, 0.52), (3, 0.68), (3.5, 0.4)] {
                ride.append(human.note(ScoreNote(beat, 0, 0.5, Float(v), pan: 0.35), beatOffset: base))
            }
            for beat in [0.0, 2] { swirl.append(human.note(ScoreNote(beat, 0, 1.9, 0.5, pan: -0.2), beatOffset: base)) }
            for beat in [1.0, 3] { slap.append(human.note(ScoreNote(beat, 0, 0.3, 0.55, pan: -0.1), beatOffset: base)) }
        }
        Render.notes(ride, .ride, into: &clip, gain: 0.8, rng: &rng, wrap: true)
        Render.notes(swirl, .brush(slap: false), into: &clip, rng: &rng, wrap: true)
        Render.notes(slap, .brush(slap: true), into: &clip, rng: &rng, wrap: true)
    }

    private static func pulse(_ clip: inout AudioClip, bars: Int, rng: inout SynthRandom) {
        // Muted piano octaves on the root, accented 3+3+2, over low tremolo strings.
        var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.005, velocity: 0.08)
        var keys: [Note] = [], strings: [Note] = []
        for bar in 0..<bars {
            let base = Double(bar) * 4
            let root = Score.roots[bar % Score.bars] + 12
            for step in 0..<8 {
                let beat = Double(step) * 0.5
                let accent = [0, 3, 6].contains(step)
                let v: Float = accent ? 0.7 : 0.32
                keys.append(human.note(ScoreNote(beat, root, 0.3, v), beatOffset: base))
                keys.append(human.note(ScoreNote(beat, root + 12, 0.3, v * 0.6), beatOffset: base))
            }
            strings.append(human.note(ScoreNote(0, root, 4.05, 0.5), beatOffset: base))
            strings.append(human.note(ScoreNote(0, root + 7, 4.05, 0.4), beatOffset: base))
        }
        Render.notes(keys, .felt, into: &clip, rng: &rng, wrap: true)
        Render.notes(strings, .strings(brightness: 0.2, tremolo: 7.5, attack: 0.25), into: &clip, gain: 0.8,
                     rng: &rng, wrap: true)
    }

    private static func lineup(_ clip: inout AudioClip, bars: Int, rng: inout SynthRandom) {
        // Glassy harmonics held over a timpani heartbeat; a roll into each half.
        var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.006, velocity: 0.06)
        var high: [Note] = [], drum: [Note] = []
        for bar in 0..<bars {
            let base = Double(bar) * 4
            let isDominant = bar % 4 == 3
            if bar % 2 == 0 {
                for (k, midi) in [74.0, 81, 88].enumerated() {
                    high.append(human.note(ScoreNote(0, midi, 8.1, 0.45 - 0.05 * Float(k), pan: Float(k - 1) * 0.4),
                                           beatOffset: base))
                }
            }
            let pitch: Double = isDominant ? 33 : 38
            drum.append(human.note(ScoreNote(0, pitch, 1, 0.75), beatOffset: base))
            drum.append(human.note(ScoreNote(0.6, pitch, 1, 0.45), beatOffset: base))
            if isDominant {
                for k in 0..<16 {
                    let v = 0.15 + 0.5 * Float(k) / 15
                    drum.append(human.note(ScoreNote(2 + Double(k) * 0.125, 33, 0.2, v), beatOffset: base))
                }
            }
        }
        Render.notes(high, .harmonics(tremolo: 6.2), into: &clip, rng: &rng, wrap: true)
        Render.notes(drum, .timpani, into: &clip, gain: 0.9, rng: &rng, wrap: true)
    }
}
