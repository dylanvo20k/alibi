// Audio/Synth/Leitmotifs.swift
// One short melodic cell per suspect, in their own timbre, with three readings:
// introduce (on selection), lineup (under suspicion) and dark (when a lie breaks).
import Foundation

struct Leitmotif: Sendable, Hashable {
    var timbre: Timbre
    /// (beat, midi, length in beats)
    var cell: [ScoreNote]
    var sparkle = false

    static func of(_ suspect: SuspectID) -> Leitmotif {
        switch suspect.rawValue {
        case "vance":
            // Dr. Vance, the curator: poised, descending, a cello.
            return Leitmotif(timbre: .cello, cell: [ScoreNote(0, 62, 1, 0.7), ScoreNote(1, 65, 0.5, 0.62),
                                             ScoreNote(1.5, 64, 0.5, 0.6), ScoreNote(2, 57, 2, 0.68)])
        case "park":
            // Theo Park, the guard: quick, circling, a clarinet.
            return Leitmotif(timbre: .clarinet, cell: [ScoreNote(0, 69, 0.5, 0.62), ScoreNote(0.5, 72, 0.5, 0.6),
                                                ScoreNote(1, 74, 0.5, 0.68), ScoreNote(1.5, 72, 0.25, 0.55),
                                                ScoreNote(1.75, 69, 0.25, 0.55), ScoreNote(2, 67, 1.5, 0.62)])
        case "bell":
            // Marcus Bell, the guest: champagne, a vibraphone with celesta sparkle.
            return Leitmotif(timbre: .vibraphone, cell: [ScoreNote(0, 77, 0.5, 0.62), ScoreNote(0.5, 81, 0.5, 0.62),
                                                  ScoreNote(1, 84, 0.5, 0.7), ScoreNote(1.5, 82, 2, 0.66)],
                      sparkle: true)
        default:
            // Other cases: a cell hashed from the ID, on the celesta, in D dorian.
            var rng = SynthRandom("motif." + suspect.rawValue)
            let pool: [Double] = [69, 71, 72, 74, 76, 77, 79, 81]
            let cell = (0..<4).map { k in ScoreNote(Double(k) * 0.5, rng.pick(pool), k == 3 ? 2 : 0.5, 0.6) }
            return Leitmotif(timbre: .celesta, cell: cell)
        }
    }

    /// The dark reading: an octave down, E, A and B bent flat (Phrygian colour, a tritone over D).
    var darkCell: [ScoreNote] {
        cell.map { n in
            var d = n
            d.midi -= 12
            switch Int(d.midi) % 12 {
            case 4, 9, 11: d.midi -= 1
            default: break
            }
            d.beat *= 2
            d.length *= 2
            return d
        }
    }
}

enum Leitmotifs {
    static func render(_ suspect: SuspectID, _ variant: MotifVariant, sampleRate sr: Double, rng: inout SynthRandom) -> AudioClip {
        let motif = Leitmotif.of(suspect)
        let beat = Score.secondsPerBeat
        switch variant {
        case .introduce:
            var clip = AudioClip(sampleRate: sr, seconds: 4.5, stereo: true)
            var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.008, velocity: 0.05)
            let melody = motif.cell.map { human.note($0, beatOffset: 0.1) }
            Render.notes(melody, motif.timbre, into: &clip, rng: &rng)
            if motif.sparkle {
                Render.notes(melody.map { var n = $0; n.midi += 12; n.velocity *= 0.3; n.pan = 0.3; return n }, .celesta,
                             into: &clip, rng: &rng)
            }
            // A soft dyad underneath.
            Render.notes([50.0, 57].map { Note(time: 0, duration: 3.2 * beat, midi: $0, velocity: 0.22) },
                         .strings(brightness: 0.2, tremolo: 0, attack: 0.5), into: &clip, rng: &rng)
            return SoundLibrary.room(clip, rt60: 2.2, wet: 0.32, tail: 2.0, size: 1.1)
        case .lineup:
            var clip = AudioClip(sampleRate: sr, seconds: 3.5, stereo: true)
            var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.006, velocity: 0.05)
            let melody = motif.cell.prefix(3).map { n -> Note in
                var m = n
                m.velocity *= 0.85
                var played = human.note(m, beatOffset: 0.15)
                played.time *= 0.8
                return played
            }
            Render.notes(Array(melody), motif.timbre, into: &clip, rng: &rng)
            Render.notes([Note(time: 0, duration: 1.2, midi: 38, velocity: 0.7)], .timpani, into: &clip, rng: &rng)
            Render.notes([Note(time: 0, duration: 2.4, midi: 86, velocity: 0.35)], .harmonics(tremolo: 6.5), into: &clip, rng: &rng)
            return SoundLibrary.room(clip, rt60: 2.4, wet: 0.35, tail: 1.8, size: 1.2)
        case .dark:
            var clip = AudioClip(sampleRate: sr, seconds: 6, stereo: true)
            var human = Humanizer(rng: SynthRandom(seed: rng.next()), timing: 0.012, velocity: 0.05)
            let melody = motif.darkCell.map { human.note($0, beatOffset: 0.35) }
            let timbre: Timbre = motif.timbre == .celesta ? .felt : motif.timbre
            Render.notes(melody, timbre, into: &clip, rng: &rng)
            // Low cluster and a dark string bed, swelling in behind the crack.
            Render.notes([Note(time: 0.05, duration: 2.5, midi: 26, velocity: 0.7), Note(time: 0.05, duration: 2.5, midi: 27, velocity: 0.55),
                          Note(time: 0.05, duration: 2.5, midi: 32, velocity: 0.5)], .felt, into: &clip, rng: &rng)
            Render.notes([Note(time: 0.05, duration: 1.5, midi: 38, velocity: 0.85)], .timpani, into: &clip, rng: &rng)
            Render.notes([38.0, 44, 51].map { Note(time: 0.2, duration: 4, midi: $0, velocity: 0.38) },
                         .strings(brightness: 0.15, tremolo: 0, attack: 1.4), into: &clip, rng: &rng)
            return SoundLibrary.room(clip, rt60: 3.5, wet: 0.45, tail: 2.6, size: 1.4, damping: 3200)
        }
    }
}
