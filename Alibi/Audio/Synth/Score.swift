// Audio/Synth/Score.swift
// The shared musical world: tempo, the eight-bar progression, swing and humanized timing.
import Foundation

/// A note in beats, before timing is applied.
struct ScoreNote: Sendable, Hashable {
    var beat: Double
    var length: Double
    var midi: Double
    var velocity: Float
    var pan: Float = 0

    init(_ beat: Double, _ midi: Double, _ length: Double, _ velocity: Float = 0.7, pan: Float = 0) {
        self.beat = beat
        self.length = length
        self.midi = midi
        self.velocity = velocity
        self.pan = pan
    }
}

enum Score {
    /// 75 bpm: an eight-bar loop is exactly 25.6 s, an integer number of frames at 32 and 44.1 kHz.
    static let bpm = 75.0
    static let beatsPerBar = 4.0
    static let bars = 8
    static var secondsPerBeat: Double { 60 / bpm }
    static var loopBeats: Double { beatsPerBar * Double(bars) }
    static var loopSeconds: Double { loopBeats * secondsPerBeat }
    static func loopFrames(sampleRate: Double) -> Int { Int((loopSeconds * sampleRate).rounded()) }

    /// Dm9 | Bbmaj7#11 | Gm9 | A7b9 | Dm9 | Fmaj7/C | Em7b5 | A7b13 — voicings for the strings.
    static let padVoicings: [[Double]] = [
        [50, 57, 60, 64, 65],
        [46, 53, 57, 62, 64],
        [43, 53, 57, 58, 62],
        [45, 55, 58, 61, 64],
        [50, 57, 60, 64, 65],
        [48, 53, 57, 60, 64],
        [40, 50, 55, 58, 62],
        [45, 55, 57, 61, 65],
    ]

    /// Chord tones usable for upper-register melody and arpeggios, as pitch classes.
    static let chordTones: [[Int]] = [
        [2, 5, 9, 0, 4],     // Dm9
        [10, 2, 5, 9, 4],    // Bbmaj7#11
        [7, 10, 2, 5, 9],    // Gm9
        [9, 1, 4, 7, 10],    // A7b9
        [2, 5, 9, 0, 4],
        [5, 9, 0, 4, 7],     // Fmaj7/C
        [4, 7, 10, 2],       // Em7b5
        [9, 1, 7, 5],        // A7b13
    ]

    /// Root of each bar in the bass register.
    static let roots: [Double] = [38, 34, 31, 33, 38, 36, 40, 33]

    /// Swing: an off-beat eighth lands at `ratio` of the beat instead of half way.
    static func swung(_ beat: Double, ratio: Double = 0.6) -> Double {
        let whole = beat.rounded(.down)
        let frac = beat - whole
        if abs(frac - 0.5) < 1e-6 { return whole + ratio }
        return beat
    }

    /// The upper-register tones of a bar between two MIDI bounds.
    static func tones(bar: Int, from lo: Double, to hi: Double) -> [Double] {
        let classes = Set(chordTones[bar % bars])
        return stride(from: lo, through: hi, by: 1).filter { classes.contains(Int($0) % 12) }
    }
}

/// Turns beats into seconds with human feel: small timing drift and velocity variation.
struct Humanizer: Sendable {
    var rng: SynthRandom
    var timing: Double = 0.012          // standard deviation in seconds
    var velocity: Float = 0.08          // relative
    var swing: Double? = nil            // swing ratio for off-beat eighths

    mutating func note(_ n: ScoreNote, beatOffset: Double = 0) -> Note {
        let beat = swing.map { Score.swung(n.beat, ratio: $0) } ?? n.beat
        let time = (beat + beatOffset) * Score.secondsPerBeat + rng.gaussian() * timing
        let v = (n.velocity * (1 + rng.bipolar() * velocity)).clamped(0.05, 1)
        return Note(time: time, duration: n.length * Score.secondsPerBeat, midi: n.midi, velocity: v, pan: n.pan)
    }
}

enum Render {
    /// Places notes into a clip. With `wrap`, notes that start before zero wrap to the end.
    static func notes(_ notes: [Note], _ timbre: Timbre, into clip: inout AudioClip, gain: Float = 1,
                      rng: inout SynthRandom, wrap: Bool = false) {
        for note in notes {
            let samples = Voice.render(timbre, note, sampleRate: clip.sampleRate, rng: &rng)
            var offset = Int((note.time * clip.sampleRate).rounded())
            if offset < 0 && !wrap { offset = 0 }
            clip.add(samples, at: offset, gain: gain, pan: note.pan, wrap: wrap)
        }
    }
}
