// Audio/Synth/SoundLibrary.swift
// Every sound effect and stinger, designed in code. Each `SoundID` renders the same samples
// every time (seeded by its key), as a stereo clip with its own loudness target.
import Foundation

enum SoundLibrary {
    static let sfxRate = 44_100.0
    static let stingerRate = 32_000.0

    static func sampleRate(for id: SoundID) -> Double { id.bus == .sfx ? sfxRate : stingerRate }

    static func render(_ id: SoundID) -> AudioClip {
        var rng = SynthRandom(id.key)
        let sr = sampleRate(for: id)
        var clip: AudioClip
        switch id {
        case .whoosh(let direction, _): clip = whoosh(direction, sr, &rng)
        case .glint: clip = glint(sr, &rng)
        case .examine: clip = examine(sr, &rng)
        case .take: clip = take(sr, &rng)
        case .pin: clip = pin(sr, &rng)
        case .present: clip = present(sr, &rng)
        case .tap(let variant): clip = tap(sr, &rng, variant: variant)
        case .warning(let last): clip = warning(sr, &rng, last: last)
        case .compare(let relation): clip = compare(relation, sr, &rng)
        case .crack: clip = crack(sr, &rng)
        case .motif(let suspect, let variant): clip = Leitmotifs.render(suspect, variant, sampleRate: sr, rng: &rng)
        case .caseOpen: clip = caseOpen(sr, &rng)
        case .lineupOpen: clip = lineupOpen(sr, &rng)
        case .accusationSubmitted: clip = accusationSubmitted(sr, &rng)
        case .reveal(let beat): clip = reveal(beat, sr, &rng)
        case .verdict(let outcome): clip = verdict(outcome, sr, &rng)
        }
        clip.trimTail()
        clip.fadeEdges(in: 0.0005, out: 0.03)
        clip.normalize(peakDB: peakTarget(id))
        return clip
    }

    /// Loudness by role: UI ticks whisper, the lie break and the verdict land.
    static func peakTarget(_ id: SoundID) -> Double {
        switch id {
        case .tap: -20
        case .whoosh: -15
        case .glint: -14
        case .pin: -12
        case .examine, .present: -11
        case .warning, .compare: -10
        case .take: -7
        case .crack: -3
        case .motif(_, .introduce): -8
        case .motif(_, .lineup): -9
        case .motif(_, .dark): -5
        case .caseOpen, .accusationSubmitted: -7
        case .lineupOpen: -6
        case .reveal: -5
        case .verdict: -4
        }
    }

    // MARK: Helpers

    static func room(_ clip: AudioClip, rt60: Double, wet: Float, tail: Double, size: Double = 1, damping: Double = 4500) -> AudioClip {
        FDNReverb(rt60: rt60, damping: damping, preDelay: 0.015, size: size, wet: wet, dry: 1).process(clip, tail: tail)
    }

    static func notes(_ list: [Note], _ timbre: Timbre, into clip: inout AudioClip, gain: Float = 1, rng: inout SynthRandom) {
        Render.notes(list, timbre, into: &clip, gain: gain, rng: &rng)
    }

    /// Filtered noise shaped by an envelope function and a moving band. `band(x)` gives the centre
    /// frequency for x in 0...1 across the duration.
    static func noise(seconds: Double, sr: Double, rng: inout SynthRandom, q: Double = 1, pink: Bool = true,
                      band: (Double) -> Double, envelope: (Double) -> Double) -> [Float] {
        let count = Int(seconds * sr)
        var out = [Float](repeating: 0, count: count)
        var filter = Biquad(.bandpass, frequency: band(0), q: q, sampleRate: sr)
        var p = PinkNoise()
        for i in 0..<count {
            let x = Double(i) / Double(max(count - 1, 1))
            if i % 32 == 0 { filter.set(.bandpass, frequency: band(x), q: q, sampleRate: sr) }
            let white = rng.bipolar()
            let src = pink ? p.process(white) * 3 : white
            out[i] = filter.process(src) * Float(envelope(x))
        }
        return out
    }

    /// A short wooden knock: a damped low sine with a falling pitch and a click.
    static func knock(sr: Double, rng: inout SynthRandom, pitch: Double = 190, decay: Double = 0.05) -> [Float] {
        let count = Int(0.2 * sr)
        var out = [Float](repeating: 0, count: count)
        var bp = Biquad(.bandpass, frequency: pitch * 6.5, q: 3, sampleRate: sr)
        var phase = 0.0
        for i in 0..<count {
            let t = Double(i) / sr
            phase += pitch * (1 + 0.3 * exp(-t / 0.01)) / sr
            let body = sin(2 * .pi * phase) * exp(-t / decay)
            let click = Double(bp.process(rng.bipolar())) * exp(-t / 0.004) * 1.5
            out[i] = Float(body + click) * min(Float(t / 0.0005), 1)
        }
        return out
    }

    // MARK: Sound effects

    private static func whoosh(_ direction: WhooshDirection, _ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        let seconds = rng.range(0.5, 0.62)
        let inward = direction == .in
        let lo = rng.range(260, 340), hi = rng.range(2100, 2700)
        let band: (Double) -> Double = { x in
            let k = inward ? x : 1 - x
            return lo * pow(hi / lo, k)
        }
        let peak = inward ? 0.72 : 0.25
        let env: (Double) -> Double = { x in
            x < peak ? pow(x / peak, 2) : pow(max(1 - (x - peak) / (1 - peak), 0), 1.8)
        }
        let left = noise(seconds: seconds, sr: sr, rng: &rng, q: 1.1, band: band, envelope: env)
        let right = noise(seconds: seconds, sr: sr, rng: &rng, q: 1.1, band: { band($0) * 1.08 }, envelope: env)
        var clip = AudioClip(sampleRate: sr, frames: min(left.count, right.count), stereo: true)
        // Drift across the stereo field with the move.
        for i in 0..<clip.frames {
            let x = Float(i) / Float(clip.frames)
            let p = inward ? x : 1 - x
            clip.left[i] = left[i] * (1.15 - 0.5 * p)
            clip.right![i] = right[i] * (0.65 + 0.5 * p)
        }
        return clip
    }

    private static func glint(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 1.0, stereo: true)
        let pool: [Double] = [86, 88, 90, 93, 95, 98, 100]
        let count = 5 + Int(rng.range(0, 3))
        var pings: [Note] = []
        for k in 0..<count {
            let at = 0.03 + Double(k) * 0.085 + rng.range(-0.02, 0.03)
            pings.append(Note(time: at, duration: 0.4, midi: rng.pick(pool) + rng.range(-0.08, 0.08),
                              velocity: Float(rng.range(0.25, 0.5)) * (1 - Float(k) * 0.07), pan: Float(rng.range(-0.7, 0.7))))
        }
        notes(pings, .glass, into: &clip, rng: &rng)
        let air = noise(seconds: 0.9, sr: sr, rng: &rng, q: 0.7, pink: false, band: { 8000 + 2000 * $0 },
                        envelope: { x in sin(.pi * x) * 0.06 })
        clip.add(air, at: 0)
        return room(clip, rt60: 1.6, wet: 0.3, tail: 1.2, size: 0.8, damping: 7000)
    }

    private static func examine(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 0.6, stereo: true)
        clip.add(knock(sr: sr, rng: &rng, pitch: 230, decay: 0.035), at: 0, gain: 0.5, pan: -0.1)
        let lift = noise(seconds: 0.4, sr: sr, rng: &rng, q: 0.8, band: { 1200 + 2200 * $0 },
                         envelope: { x in pow(sin(.pi * x), 1.5) * 0.5 })
        clip.add(lift, at: Int(0.04 * sr), pan: 0.15)
        notes([Note(time: 0.12, duration: 0.3, midi: 93, velocity: 0.18, pan: 0.3)], .glass, into: &clip, rng: &rng)
        return room(clip, rt60: 0.8, wet: 0.2, tail: 0.5, size: 0.6)
    }

    private static func take(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 1.4, stereo: true)
        clip.add(knock(sr: sr, rng: &rng, pitch: 170, decay: 0.06), at: 0, gain: 0.8)
        let swish = noise(seconds: 0.28, sr: sr, rng: &rng, q: 0.9, band: { 2600 - 1400 * $0 },
                          envelope: { x in pow(sin(.pi * x), 2) * 0.45 })
        clip.add(swish, at: Int(0.02 * sr), pan: -0.25)
        // Up a fifth: found it.
        notes([Note(time: 0.07, duration: 0.5, midi: 81, velocity: 0.62, pan: -0.15),
               Note(time: 0.17, duration: 0.8, midi: 88, velocity: 0.75, pan: 0.15)], .celesta, into: &clip, rng: &rng)
        notes([Note(time: 0.17, duration: 0.6, midi: 76, velocity: 0.25, pan: 0)], .vibraphone, into: &clip, rng: &rng)
        return room(clip, rt60: 1.3, wet: 0.25, tail: 1.0, size: 0.8)
    }

    private static func pin(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 0.35, stereo: true)
        let count = Int(0.12 * sr)
        var tink = [Float](repeating: 0, count: count)
        var hp = Biquad(.highpass, frequency: 5000, sampleRate: sr)
        for i in 0..<count {
            let t = Double(i) / sr
            let click = Double(hp.process(rng.bipolar())) * exp(-t / 0.0015)
            let metal = sin(2 * .pi * 3100 * t) * exp(-t / 0.05) * 0.5 + sin(2 * .pi * 4650 * t) * exp(-t / 0.025) * 0.3
            tink[i] = Float(click + metal)
        }
        clip.add(tink, at: 0, pan: 0.1)
        clip.add(knock(sr: sr, rng: &rng, pitch: 420, decay: 0.012), at: Int(0.004 * sr), gain: 0.35)
        let paper = noise(seconds: 0.12, sr: sr, rng: &rng, q: 0.8, band: { _ in 2800 }, envelope: { x in (1 - x) * 0.25 })
        clip.add(paper, at: Int(0.01 * sr), pan: -0.1)
        return room(clip, rt60: 0.7, wet: 0.15, tail: 0.4, size: 0.5)
    }

    private static func present(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 1.4, stereo: true)
        let slide = noise(seconds: 0.36, sr: sr, rng: &rng, q: 0.7, band: { 700 * pow(4, $0) },
                          envelope: { x in pow(sin(.pi * min(x * 1.2, 1)), 1.2) * 0.5 })
        clip.add(slide, at: 0, pan: -0.3)
        clip.add(knock(sr: sr, rng: &rng, pitch: 140, decay: 0.07), at: Int(0.32 * sr), gain: 0.6, pan: 0.1)
        notes([Note(time: 0.33, duration: 0.8, midi: 50, velocity: 0.55),
               Note(time: 0.33, duration: 0.8, midi: 62, velocity: 0.3)], .felt, into: &clip, rng: &rng)
        return room(clip, rt60: 1.4, wet: 0.22, tail: 1.0)
    }

    private static func tap(_ sr: Double, _ rng: inout SynthRandom, variant: Int) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 0.08, stereo: true)
        let pitch = 1150 * (1 + 0.045 * Double(variant - 1))
        let count = Int(0.07 * sr)
        var tick = [Float](repeating: 0, count: count)
        var bp = Biquad(.bandpass, frequency: 3000, q: 2, sampleRate: sr)
        for i in 0..<count {
            let t = Double(i) / sr
            tick[i] = Float(sin(2 * .pi * pitch * t) * exp(-t / 0.011) + Double(bp.process(rng.bipolar())) * exp(-t / 0.0018) * 0.8)
        }
        clip.add(tick, at: 0)
        return clip
    }

    private static func warning(_ sr: Double, _ rng: inout SynthRandom, last: Bool) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: last ? 2.2 : 1.0, stereo: true)
        let pitches: [Double] = last ? [330, 294, 247] : [330, 330]
        for (k, p) in pitches.enumerated() {
            let tock = knock(sr: sr, rng: &rng, pitch: p / 2, decay: 0.09)
            clip.add(tock, at: Int((Double(k) * (last ? 0.26 : 0.2)) * sr), gain: k == 0 ? 0.9 : 0.75)
        }
        if last {
            notes([Note(time: 0.52, duration: 1.2, midi: 38, velocity: 0.8)], .bass, into: &clip, rng: &rng)
            notes([Note(time: 0.5, duration: 0.9, midi: 50, velocity: 0.4)], .strings(brightness: 0.1, tremolo: 0, attack: 0.3),
                  into: &clip, rng: &rng)
        } else {
            notes([Note(time: 0.02, duration: 0.5, midi: 38, velocity: 0.35)], .felt, into: &clip, rng: &rng)
        }
        // Muffle: the counter is felt more than heard.
        var lpL = Biquad(.lowpass, frequency: 1800, sampleRate: sr), lpR = Biquad(.lowpass, frequency: 1800, sampleRate: sr)
        lpL.process(&clip.left)
        lpR.process(&clip.right!)
        return room(clip, rt60: 1.0, wet: 0.2, tail: 0.8, size: 0.7)
    }

    private static func compare(_ relation: StatementRelation, _ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 2.2, stereo: true)
        switch relation {
        case .contradict:
            notes([Note(time: 0, duration: 0.25, midi: 76, velocity: 0.5, pan: -0.2),
                   Note(time: 0, duration: 0.25, midi: 77, velocity: 0.5, pan: 0.2),
                   Note(time: 0.24, duration: 1.1, midi: 68, velocity: 0.75, pan: -0.1),
                   Note(time: 0.24, duration: 1.1, midi: 74, velocity: 0.75, pan: 0.1)], .vibraphone, into: &clip, rng: &rng)
            notes([Note(time: 0.24, duration: 0.6, midi: 38, velocity: 0.6)], .bass, into: &clip, rng: &rng)
        case .consistent:
            notes([Note(time: 0, duration: 1.2, midi: 74, velocity: 0.55),
                   Note(time: 0.12, duration: 1.2, midi: 81, velocity: 0.6)], .vibraphone, into: &clip, rng: &rng)
            notes([Note(time: 0.24, duration: 0.8, midi: 86, velocity: 0.4, pan: 0.3)], .celesta, into: &clip, rng: &rng)
        case .unrelated:
            notes([Note(time: 0, duration: 0.9, midi: 69, velocity: 0.45)], .vibraphone, into: &clip, rng: &rng)
        }
        return room(clip, rt60: 1.6, wet: 0.25, tail: 1.2)
    }

    private static func crack(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 0.9, stereo: true)
        // Splintering: three bursts of bright noise.
        for (k, at) in [0.0, 0.011, 0.029].enumerated() {
            let burst = noise(seconds: 0.09, sr: sr, rng: &rng, q: 0.5, pink: false, band: { 3800 - 1500 * $0 },
                              envelope: { x in exp(-x * 9) * (k == 0 ? 1 : 0.6) })
            clip.add(burst, at: Int(at * sr), gain: 1.4, pan: Float(k - 1) * 0.35)
        }
        // Glass shards.
        var shards: [Note] = []
        for _ in 0..<8 {
            shards.append(Note(time: rng.range(0.005, 0.16), duration: 0.12, midi: rng.range(99, 110),
                               velocity: Float(rng.range(0.1, 0.3)), pan: Float(rng.range(-0.8, 0.8))))
        }
        notes(shards, .glass, into: &clip, rng: &rng)
        // The floor drops out: a sub thump with a falling pitch.
        let count = Int(0.6 * sr)
        var thump = [Float](repeating: 0, count: count)
        var phase = 0.0
        for i in 0..<count {
            let t = Double(i) / sr
            phase += (42 + 30 * exp(-t / 0.05)) / sr
            thump[i] = Float(sin(2 * .pi * phase) * exp(-t / 0.22) * min(t / 0.002, 1))
        }
        clip.add(thump, at: 0, gain: 1.1)
        return room(clip, rt60: 1.8, wet: 0.3, tail: 1.2)
    }

    // MARK: Stingers

    private static func caseOpen(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 3.4, stereo: true)
        // A celesta glissando up D dorian into the theme's opening cell.
        let scale: [Double] = [74, 76, 77, 79, 81, 83, 84, 86, 88, 89, 91, 93]
        var gliss: [Note] = []
        for (k, m) in scale.enumerated() {
            gliss.append(Note(time: Double(k) * 0.055, duration: 0.6, midi: m, velocity: 0.25 + 0.03 * Float(k),
                              pan: -0.5 + Float(k) / Float(scale.count)))
        }
        notes(gliss, .celesta, into: &clip, rng: &rng)
        let cell: [(Double, Double, Double)] = [(0.8, 69, 0.55), (1.2, 74, 0.25), (1.45, 76, 0.25), (1.7, 77, 1.2)]
        notes(cell.map { Note(time: $0.0, duration: $0.2, midi: $0.1, velocity: 0.6) }, .vibraphone, into: &clip, rng: &rng)
        notes([50.0, 57, 60, 64, 65].map { Note(time: 0.5, duration: 2.2, midi: $0, velocity: 0.35) },
              .strings(brightness: 0.35, tremolo: 0, attack: 0.9), into: &clip, rng: &rng)
        return room(clip, rt60: 2.4, wet: 0.35, tail: 2.0, size: 1.2)
    }

    private static func lineupOpen(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 4.5, stereo: true)
        var roll: [Note] = []
        for k in 0..<24 {
            let x = Float(k) / 23
            roll.append(Note(time: Double(k) * 0.065 + rng.range(-0.004, 0.004), duration: 0.2, midi: 38,
                             velocity: 0.12 + 0.55 * x * x, pan: k % 2 == 0 ? -0.15 : 0.15))
        }
        roll.append(Note(time: 1.6, duration: 1.5, midi: 38, velocity: 1))
        notes(roll, .timpani, into: &clip, rng: &rng)
        notes([50.0, 51, 57].map { Note(time: 0.3, duration: 2.6, midi: $0, velocity: 0.45) },
              .strings(brightness: 0.3, tremolo: 0, attack: 1.1), into: &clip, rng: &rng)
        notes([Note(time: 1.6, duration: 2.2, midi: 86, velocity: 0.5)], .harmonics(tremolo: 6), into: &clip, rng: &rng)
        return room(clip, rt60: 2.8, wet: 0.35, tail: 2.0, size: 1.3)
    }

    private static func accusationSubmitted(_ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 3.6, stereo: true)
        clip.add(knock(sr: sr, rng: &rng, pitch: 110, decay: 0.1), at: 0, gain: 0.9)
        notes([Note(time: 0, duration: 1.5, midi: 33, velocity: 0.9)], .timpani, into: &clip, rng: &rng)
        notes([50.0, 57].map { Note(time: 0.15, duration: 2.6, midi: $0, velocity: 0.5) },
              .strings(brightness: 0.18, tremolo: 0, attack: 0.6), into: &clip, rng: &rng)
        return room(clip, rt60: 2.6, wet: 0.3, tail: 2.0, size: 1.3)
    }

    private static func reveal(_ beat: RevealBeat, _ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 3.2, stereo: true)
        switch beat {
        case .accused:
            notes([Note(time: 0, duration: 2, midi: 38, velocity: 1)], .timpani, into: &clip, rng: &rng)
            notes([Note(time: 0, duration: 1.5, midi: 38, velocity: 0.7), Note(time: 0, duration: 1.5, midi: 39, velocity: 0.6)],
                  .felt, into: &clip, rng: &rng)
            notes([Note(time: 0.05, duration: 2.3, midi: 50, velocity: 0.55, pan: -0.3),
                   Note(time: 0.05, duration: 2.3, midi: 63, velocity: 0.45, pan: 0.3)],
                  .strings(brightness: 0.35, tremolo: 7, attack: 0.15), into: &clip, rng: &rng)
        case .hidingPlace:
            notes([38.0, 45].map { Note(time: 0, duration: 2.4, midi: $0, velocity: 0.55) },
                  .strings(brightness: 0.2, tremolo: 9, attack: 0.4), into: &clip, rng: &rng)
            clip.add(creak(sr: sr, rng: &rng, seconds: 1.1), at: Int(0.5 * sr), gain: 0.5, pan: 0.3)
            for k in 0..<3 {
                clip.add(knock(sr: sr, rng: &rng, pitch: k % 2 == 0 ? 260 : 220, decay: 0.03), at: Int((0.2 + Double(k) * 0.8) * sr),
                         gain: 0.2, pan: -0.4)
            }
        case .prizeFound:
            let arpeggio: [Double] = [74, 78, 81, 86, 90, 93]
            notes(arpeggio.enumerated().map { k, m in
                Note(time: Double(k) * 0.11, duration: 1.6, midi: m, velocity: 0.4 + 0.05 * Float(k), pan: -0.5 + 0.2 * Float(k))
            }, .glass, into: &clip, rng: &rng)
            notes([86.0, 93].map { Note(time: 0.3, duration: 2.2, midi: $0, velocity: 0.4) }, .harmonics(tremolo: 0),
                  into: &clip, rng: &rng)
            notes(arpeggio.map { Note(time: 0.66, duration: 1.4, midi: $0 + 12, velocity: 0.2, pan: 0.3) }, .celesta,
                  into: &clip, rng: &rng)
        case .restored:
            notes([Note(time: 0, duration: 1.2, midi: 81, velocity: 0.5)], .vibraphone, into: &clip, rng: &rng)
            notes([Note(time: 0, duration: 1.5, midi: 38, velocity: 0.5)], .timpani, into: &clip, rng: &rng)
        }
        return room(clip, rt60: 2.6, wet: 0.35, tail: 2.2, size: 1.3)
    }

    private static func verdict(_ outcome: Outcome, _ sr: Double, _ rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: 6.5, stereo: true)
        switch outcome {
        case .solved:
            // The Picardy third: the theme's minor world resolves to D major.
            notes([50.0, 57, 62, 66, 69, 76].map { Note(time: 0.1, duration: 4.2, midi: $0, velocity: 0.5) },
                  .strings(brightness: 0.5, tremolo: 0, attack: 0.7), into: &clip, rng: &rng)
            notes([Note(time: 0.4, duration: 0.5, midi: 69, velocity: 0.62), Note(time: 0.8, duration: 0.3, midi: 74, velocity: 0.55),
                   Note(time: 1.05, duration: 0.3, midi: 76, velocity: 0.55), Note(time: 1.3, duration: 2.6, midi: 78, velocity: 0.75)],
                  .vibraphone, into: &clip, rng: &rng)
            notes([86.0, 90, 93, 98, 100].enumerated().map { k, m in
                Note(time: 1.3 + Double(k) * 0.09, duration: 1.8, midi: m, velocity: 0.35, pan: -0.4 + 0.2 * Float(k))
            }, .celesta, into: &clip, rng: &rng)
            notes([Note(time: 0.1, duration: 3, midi: 38, velocity: 0.8)], .bass, into: &clip, rng: &rng)
            var roll: [Note] = []
            for k in 0..<10 { roll.append(Note(time: 0.4 + Double(k) * 0.08, duration: 0.2, midi: 38, velocity: 0.1 + 0.04 * Float(k))) }
            roll.append(Note(time: 1.3, duration: 1.5, midi: 38, velocity: 0.7))
            notes(roll, .timpani, into: &clip, gain: 0.7, rng: &rng)
        case .rightCulpritWeakCase:
            // Right name, no proof: a G minor colour that never settles on its D.
            notes([43.0, 50, 55, 58, 57].map { Note(time: 0, duration: 1.9, midi: $0, velocity: 0.45) },
                  .strings(brightness: 0.3, tremolo: 0, attack: 0.6), into: &clip, rng: &rng)
            notes([50.0, 55, 57, 62].map { Note(time: 2.0, duration: 2.8, midi: $0, velocity: 0.45) },
                  .strings(brightness: 0.25, tremolo: 0, attack: 0.8), into: &clip, rng: &rng)
            notes([Note(time: 0.3, duration: 0.4, midi: 69, velocity: 0.5), Note(time: 0.7, duration: 0.4, midi: 74, velocity: 0.45),
                   Note(time: 1.1, duration: 0.4, midi: 76, velocity: 0.45), Note(time: 2.0, duration: 2.2, midi: 79, velocity: 0.55)],
                  .vibraphone, into: &clip, rng: &rng)
            notes([Note(time: 0, duration: 1.8, midi: 31, velocity: 0.6), Note(time: 2.0, duration: 2.5, midi: 38, velocity: 0.55)],
                  .bass, into: &clip, rng: &rng)
        case .wrongCulprit:
            notes([Note(time: 0, duration: 2, midi: 26, velocity: 0.8), Note(time: 0, duration: 2, midi: 27, velocity: 0.7),
                   Note(time: 0, duration: 2, midi: 33, velocity: 0.6)], .felt, into: &clip, rng: &rng)
            notes([Note(time: 0, duration: 2, midi: 38, velocity: 1)], .timpani, into: &clip, rng: &rng)
            notes([Note(time: 0.5, duration: 1.2, midi: 63, velocity: 0.7), Note(time: 1.75, duration: 2.6, midi: 62, velocity: 0.65)],
                  .cello, into: &clip, rng: &rng)
            notes([38.0, 44, 51].map { Note(time: 0.4, duration: 3.6, midi: $0, velocity: 0.4) },
                  .strings(brightness: 0.12, tremolo: 0, attack: 1.2), into: &clip, rng: &rng)
        }
        return room(clip, rt60: 3.0, wet: 0.35, tail: 2.5, size: 1.4)
    }

    /// An old wooden lid: a resonant band driven by irregular stick-slip pulses.
    static func creak(sr: Double, rng: inout SynthRandom, seconds: Double) -> [Float] {
        let count = Int(seconds * sr)
        var out = [Float](repeating: 0, count: count)
        var bp = Biquad(.bandpass, frequency: 320, q: 9, sampleRate: sr)
        var bp2 = Biquad(.bandpass, frequency: 960, q: 7, sampleRate: sr)
        var next = 0
        for i in 0..<count {
            let x = Double(i) / Double(count)
            if i % 32 == 0 {
                bp.set(.bandpass, frequency: 300 + 140 * x + 30 * sin(x * 17), q: 9, sampleRate: sr)
                bp2.set(.bandpass, frequency: 900 + 380 * x, q: 7, sampleRate: sr)
            }
            var impulse: Float = 0
            if i >= next {
                impulse = Float(rng.range(0.5, 1))
                next = i + Int(sr / rng.range(35, 70))
            }
            let env = Float(sin(.pi * x))
            out[i] = (bp.process(impulse) * 3 + bp2.process(impulse) * 1.5) * env
        }
        return out
    }
}
