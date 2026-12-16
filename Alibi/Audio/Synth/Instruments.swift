// Audio/Synth/Instruments.swift
// The ensemble: every voice is a function from a note to mono samples. FM, additive,
// Karplus-Strong and filtered noise; no samples, no assets.
import Foundation

/// One note to play. Times in seconds.
struct Note: Sendable, Hashable {
    var time: Double
    var duration: Double
    var midi: Double
    var velocity: Float
    var pan: Float = 0
}

enum Timbre: Sendable, Hashable {
    case celesta
    case vibraphone
    /// Ensemble strings: `brightness` 0...1, `tremolo` in Hz (0 for none), attack in seconds.
    case strings(brightness: Double, tremolo: Double, attack: Double)
    case cello
    case clarinet
    case bass
    case felt
    case timpani
    case glass
    case ride
    case brush(slap: Bool)
    /// Airy high string harmonics.
    case harmonics(tremolo: Double)
}

enum Voice {
    /// Renders one note. The result starts at the note's onset and includes its release tail.
    static func render(_ timbre: Timbre, _ note: Note, sampleRate sr: Double, rng: inout SynthRandom) -> [Float] {
        switch timbre {
        case .celesta: celesta(note, sr)
        case .vibraphone: vibraphone(note, sr, &rng)
        case .strings(let b, let trem, let attack): strings(note, sr, &rng, brightness: b, tremolo: trem, attack: attack)
        case .cello: cello(note, sr, &rng)
        case .clarinet: clarinet(note, sr, &rng)
        case .bass: bass(note, sr, &rng)
        case .felt: felt(note, sr, &rng)
        case .timpani: timpani(note, sr, &rng)
        case .glass: glass(note, sr, &rng)
        case .ride: ride(note, sr, &rng)
        case .brush(let slap): brush(note, sr, &rng, slap: slap)
        case .harmonics(let trem): harmonics(note, sr, &rng, tremolo: trem)
        }
    }

    // MARK: Mallets and bells

    /// FM celesta: a 1:1 pair whose index falls quickly (the bright strike), the resonator's
    /// fourth partial, a short inharmonic tick, and a felt damper at note off.
    static func celesta(_ n: Note, _ sr: Double) -> [Float] {
        let f = Pitch.hz(n.midi)
        let tau = (1.5 * pow(440 / f, 0.35)).clamped(0.35, 3.2)
        let held = min(n.duration, tau * 5)
        let count = Int((held + 0.35) * sr)
        var out = [Float](repeating: 0, count: count)
        var pc = 0.0, p4 = 0.0, p7 = 0.0
        let dc = f / sr, d4 = 4 * f / sr, d7 = 7.03 * f / sr
        let useTick = 7.03 * f < sr * 0.45, useFourth = 4 * f < sr * 0.45
        let v = Double(n.velocity)
        for i in 0..<count {
            let t = Double(i) / sr
            let attack = min(t / 0.0015, 1)
            let damper = t > held ? exp(-(t - held) / 0.07) : 1
            let env = exp(-t / tau) * attack * damper
            let index = (0.9 + 0.8 * v) * exp(-t / 0.07) + 0.2
            let body = sin(2 * .pi * pc + index * sin(2 * .pi * pc))
            var s = body * env
            if useFourth { s += 0.16 * sin(2 * .pi * p4) * exp(-t / (tau * 0.22)) * attack * damper }
            if useTick { s += 0.07 * sin(2 * .pi * p7) * exp(-t / 0.012) }
            out[i] = Float(s * v)
            pc += dc; if pc >= 1 { pc -= 1 }
            p4 += d4; if p4 >= 1 { p4 -= 1 }
            p7 += d7; if p7 >= 1 { p7 -= 1 }
        }
        return out
    }

    /// Vibraphone: tuned bars (1 : 4 : 10), a soft mallet, and the motor's amplitude tremolo.
    static func vibraphone(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let f = Pitch.hz(n.midi)
        let tau = (3.2 * pow(440 / f, 0.4)).clamped(0.6, 5)
        let held = min(n.duration, tau * 4)
        let count = Int((held + 0.2) * sr)
        var out = [Float](repeating: 0, count: count)
        let partials: [(ratio: Double, amp: Double, decay: Double)] = [(1, 1, 1), (4, 0.2, 0.3), (10, 0.05, 0.1)]
            .filter { $0.0 * f < sr * 0.45 }
        var phases = [Double](repeating: 0, count: partials.count)
        let motor = rng.range(0, 1)
        var mallet = Biquad(.lowpass, frequency: 2200 + 2000 * Double(n.velocity), q: 0.6, sampleRate: sr)
        let v = Double(n.velocity)
        for i in 0..<count {
            let t = Double(i) / sr
            let attack = min(t / 0.002, 1)
            let damper = t > held ? exp(-(t - held) / 0.05) : 1
            var s = 0.0
            for k in partials.indices {
                s += partials[k].amp * sin(2 * .pi * phases[k]) * exp(-t / (tau * partials[k].decay))
                phases[k] += partials[k].ratio * f / sr
                if phases[k] >= 1 { phases[k] -= 1 }
            }
            let tremolo = 1 - 0.2 * (0.5 - 0.5 * cos(2 * .pi * (5.2 * t + motor)))
            s *= attack * damper * tremolo
            let click = Double(mallet.process(rng.bipolar())) * exp(-t / 0.004) * 0.35
            out[i] = Float((s + click) * v)
        }
        return out
    }

    /// Inharmonic glass bell, for the lens and for glints.
    static func glass(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let f = Pitch.hz(n.midi)
        let tau0 = (1.8 * pow(880 / f, 0.3)).clamped(0.3, 3)
        let ratios = [1, 2.32, 4.25, 6.63, 9.38], amps = [1, 0.45, 0.28, 0.14, 0.08], taus = [1, 0.6, 0.4, 0.25, 0.18]
        let count = Int((min(n.duration, tau0 * 4) + 0.4) * sr)
        var out = [Float](repeating: 0, count: count)
        var phases = (0..<ratios.count).map { _ in rng.unit() }
        var hp = Biquad(.highpass, frequency: 4000, sampleRate: sr)
        for i in 0..<count {
            let t = Double(i) / sr
            let attack = min(t / 0.001, 1)
            var s = 0.0
            for k in ratios.indices where ratios[k] * f < sr * 0.45 {
                s += amps[k] * sin(2 * .pi * phases[k]) * exp(-t / (tau0 * taus[k]))
                phases[k] += ratios[k] * f / sr
                if phases[k] >= 1 { phases[k] -= 1 }
            }
            let tick = Double(hp.process(rng.bipolar())) * exp(-t / 0.0015) * 0.3
            out[i] = Float((s * attack * 0.6 + tick) * Double(n.velocity))
        }
        return out
    }

    // MARK: Strings

    /// Ensemble strings: five detuned band-limited saws with slow drift, a delayed vibrato,
    /// a low-pass that opens with the envelope, optional bowed tremolo.
    static func strings(_ n: Note, _ sr: Double, _ rng: inout SynthRandom,
                        brightness: Double, tremolo: Double, attack: Double) -> [Float] {
        let f = Pitch.hz(n.midi)
        let env = Envelope(attack: attack, decay: 0.9, sustain: 0.82, release: max(0.6, attack * 1.3),
                           attackCurve: 1.5, tension: 3)
        let count = Int(env.length(held: n.duration) * sr)
        var out = [Float](repeating: 0, count: count)
        let detunes = [-11.0, -5, 0, 5, 11]
        var phases = detunes.map { _ in rng.unit() }
        let drifts = detunes.map { _ in (rate: rng.range(0.15, 0.55), phase: rng.unit()) }
        var filter = Biquad(.lowpass, frequency: 1000, q: 0.6, sampleRate: sr)
        var filter2 = Biquad(.lowpass, frequency: 1000, q: 0.6, sampleRate: sr)
        let tremPhase = rng.unit()
        for i in 0..<count {
            let t = Double(i) / sr
            let e = env.value(at: t, held: n.duration)
            if i % 64 == 0 {
                let cutoff = (500 + 2600 * brightness) * (0.55 + 0.45 * e) + f * 1.5
                filter.set(.lowpass, frequency: cutoff, q: 0.6, sampleRate: sr)
                filter2.set(.lowpass, frequency: cutoff * 1.3, q: 0.55, sampleRate: sr)
            }
            let vibDepth = 5 * ((t - 0.5) / 0.8).clamped(0, 1)
            let vib = vibDepth * sin(2 * .pi * 5.1 * t)
            var s = 0.0
            for k in detunes.indices {
                let cents = detunes[k] + vib + 3 * sin(2 * .pi * (drifts[k].rate * t + drifts[k].phase))
                let dt = f * Pitch.ratio(cents: cents) / sr
                s += Osc.saw(phases[k], dt)
                phases[k] += dt
                if phases[k] >= 1 { phases[k] -= 1 }
            }
            s *= 0.2 * e
            if tremolo > 0 {
                let x = 0.5 + 0.5 * sin(2 * .pi * (tremolo * t + tremPhase))
                s *= 0.35 + 0.65 * pow(x, 1.6)
            }
            out[i] = filter2.process(filter.process(Float(s))) * n.velocity
        }
        return out
    }

    /// A bowed solo cello: two saws through body resonances, bow noise and a singing vibrato.
    static func cello(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let f = Pitch.hz(n.midi)
        let env = Envelope(attack: 0.13, decay: 0.35, sustain: 0.8, release: 0.45, attackCurve: 1.4, tension: 3)
        let count = Int(env.length(held: n.duration) * sr)
        var out = [Float](repeating: 0, count: count)
        var p1 = rng.unit(), p2 = rng.unit()
        var hp = Biquad(.highpass, frequency: 65, sampleRate: sr)
        var body1 = Biquad(.peaking(gainDB: 6), frequency: 250, q: 1.4, sampleRate: sr)
        var body2 = Biquad(.peaking(gainDB: 4), frequency: 720, q: 1.6, sampleRate: sr)
        var body3 = Biquad(.peaking(gainDB: -4), frequency: 1500, q: 1, sampleRate: sr)
        var lp = Biquad(.lowpass, frequency: 2800, q: 0.7, sampleRate: sr)
        var bow = Biquad(.bandpass, frequency: 1900, q: 0.8, sampleRate: sr)
        for i in 0..<count {
            let t = Double(i) / sr
            let e = env.value(at: t, held: n.duration)
            let vibDepth = 14 * ((t - 0.22) / 0.35).clamped(0, 1)
            let cents = vibDepth * sin(2 * .pi * 5.3 * t)
            let dt1 = f * Pitch.ratio(cents: cents) / sr, dt2 = f * Pitch.ratio(cents: cents + 5) / sr
            var s = Osc.saw(p1, dt1) + 0.7 * Osc.saw(p2, dt2)
            p1 += dt1; if p1 >= 1 { p1 -= 1 }
            p2 += dt2; if p2 >= 1 { p2 -= 1 }
            s = s * 0.35 * e
            var x = Float(s)
            x = lp.process(body3.process(body2.process(body1.process(hp.process(x)))))
            x += bow.process(rng.bipolar()) * Float(0.05 * e)
            out[i] = x * n.velocity
        }
        return out
    }

    /// Clarinet: odd harmonics that brighten with breath pressure, a little breath noise.
    static func clarinet(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let f = Pitch.hz(n.midi)
        let env = Envelope(attack: 0.05, decay: 0.2, sustain: 0.85, release: 0.13, attackCurve: 1.2, tension: 3)
        let count = Int(env.length(held: n.duration) * sr)
        var out = [Float](repeating: 0, count: count)
        let weights: [Double] = [1, 0.06, 0.42, 0.04, 0.22, 0.02, 0.12, 0, 0.07, 0, 0.04]
        var phase = 0.0
        var breath = Biquad(.bandpass, frequency: 1500, q: 0.7, sampleRate: sr)
        var lp = Biquad(.lowpass, frequency: 3600, q: 0.7, sampleRate: sr)
        for i in 0..<count {
            let t = Double(i) / sr
            let e = env.value(at: t, held: n.duration)
            let vib = 7 * ((t - 0.3) / 0.4).clamped(0, 1) * sin(2 * .pi * 4.7 * t)
            let bright = 0.35 + 0.65 * pow(e, 1.3)
            var s = 0.0
            for h in weights.indices where weights[h] > 0 && Double(h + 1) * f < sr * 0.45 {
                let w = h == 0 ? 1 : weights[h] * pow(bright, Double(h) / 3)
                s += w * sin(2 * .pi * Double(h + 1) * phase)
            }
            phase += f * Pitch.ratio(cents: vib) / sr
            if phase >= 1 { phase -= 1 }
            var x = Float(s * 0.45 * e)
            x += breath.process(rng.bipolar()) * Float(0.035 * e)
            out[i] = lp.process(x) * n.velocity
        }
        return out
    }

    /// High string harmonics: pure, airy, optionally bowed in tremolo.
    static func harmonics(_ n: Note, _ sr: Double, _ rng: inout SynthRandom, tremolo: Double) -> [Float] {
        let f = Pitch.hz(n.midi)
        let env = Envelope(attack: 0.6, decay: 0.5, sustain: 0.9, release: 1.2, attackCurve: 1.5, tension: 3)
        let count = Int(env.length(held: n.duration) * sr)
        var out = [Float](repeating: 0, count: count)
        var phases = [rng.unit(), rng.unit(), rng.unit()]
        let detune = [-4.0, 0, 4]
        var air = Biquad(.bandpass, frequency: min(f * 2, sr * 0.4), q: 2, sampleRate: sr)
        let tremPhase = rng.unit()
        for i in 0..<count {
            let t = Double(i) / sr
            let e = env.value(at: t, held: n.duration)
            var s = 0.0
            for k in 0..<3 {
                s += sin(2 * .pi * phases[k]) + 0.12 * sin(4 * .pi * phases[k])
                phases[k] += f * Pitch.ratio(cents: detune[k] + 3 * sin(2 * .pi * 4.9 * t)) / sr
                if phases[k] >= 1 { phases[k] -= 1 }
            }
            s *= 0.3 * e
            if tremolo > 0 { s *= 0.4 + 0.6 * (0.5 + 0.5 * sin(2 * .pi * (tremolo * t + tremPhase))) }
            out[i] = (Float(s) + air.process(rng.bipolar()) * Float(0.03 * e)) * n.velocity
        }
        return out
    }

    // MARK: Bass and keys

    /// Plucked upright bass: Karplus-Strong string, a sine body, a finger thump, damped at note off.
    static func bass(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let f = Pitch.hz(n.midi)
        let period = sr / f
        let delay = max(Int((period - 0.5).rounded()), 2)
        let t60 = 2.4
        let g = Float(pow(10, -3 / (t60 * f)))
        let count = Int((n.duration + 0.12) * sr)
        var out = [Float](repeating: 0, count: count)
        var line = [Float](repeating: 0, count: delay + 1)
        var exciter = OnePole(cutoff: 500 + 1400 * Double(n.velocity), sampleRate: sr)
        var mean: Float = 0
        for i in 0..<delay { line[i] = exciter.process(rng.bipolar()); mean += line[i] }
        mean /= Float(delay)
        for i in 0..<delay { line[i] -= mean }
        var lp = Biquad(.lowpass, frequency: 1500, q: 0.6, sampleRate: sr)
        var thumpFilter = Biquad(.lowpass, frequency: 250, q: 0.7, sampleRate: sr)
        var write = 0
        var previous: Float = 0
        var bodyPhase = 0.0
        for i in 0..<count {
            let t = Double(i) / sr
            let read = (write + 1) % (delay + 1)
            let current = line[read]
            let y = g * 0.5 * (current + previous)
            previous = current
            line[write] = y
            write = read
            let body = sin(2 * .pi * bodyPhase) * exp(-t / 0.8) * 0.45
            bodyPhase += f / sr; if bodyPhase >= 1 { bodyPhase -= 1 }
            let thump = Double(thumpFilter.process(rng.bipolar())) * exp(-t / 0.018) * 0.6
            let damper = t > n.duration ? exp(-(t - n.duration) / 0.035) : 1
            let attack = min(t / 0.002, 1)
            out[i] = lp.process(Float((Double(y) * 1.6 + body + thump) * damper * attack)) * n.velocity
        }
        return out
    }

    /// Felt piano: two slightly detuned FM strings with a falling brightness and a soft hammer.
    static func felt(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let f = Pitch.hz(n.midi)
        let tau = (3 * pow(220 / f, 0.5)).clamped(0.5, 6)
        let held = min(n.duration, tau * 4)
        let count = Int((held + 0.3) * sr)
        var out = [Float](repeating: 0, count: count)
        var pa = 0.0, pb = rng.unit()
        let da = f * Pitch.ratio(cents: -1.6) / sr, db = f * Pitch.ratio(cents: 1.6) / sr
        var lp = Biquad(.lowpass, frequency: 2400 + 1500 * Double(n.velocity), q: 0.6, sampleRate: sr)
        var hammer = Biquad(.bandpass, frequency: 900, q: 0.9, sampleRate: sr)
        let v = Double(n.velocity)
        for i in 0..<count {
            let t = Double(i) / sr
            let attack = min(t / 0.003, 1)
            let damper = t > held ? exp(-(t - held) / 0.09) : 1
            let index = (0.6 + 1.2 * v) * exp(-t / 0.22) + 0.12
            let env = (0.75 * exp(-t / tau) + 0.25 * exp(-t / (tau * 0.15))) * attack * damper
            let s = (sin(2 * .pi * pa + index * sin(2 * .pi * pa)) + sin(2 * .pi * pb + index * sin(2 * .pi * pb))) * 0.5
            pa += da; if pa >= 1 { pa -= 1 }
            pb += db; if pb >= 1 { pb -= 1 }
            let h = Double(hammer.process(rng.bipolar())) * exp(-t / 0.006) * 0.3
            out[i] = lp.process(Float((s * env + h) * v))
        }
        return out
    }

    // MARK: Percussion

    /// Timpani: a membrane with inharmonic modes, a slight pitch drop and a felt mallet.
    static func timpani(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let f = Pitch.hz(n.midi)
        let modes: [(Double, Double, Double)] = [(1, 1, 1.5), (1.504, 0.5, 0.9), (1.742, 0.35, 0.7), (2.0, 0.25, 0.6), (2.245, 0.14, 0.5)]
        let count = Int((min(n.duration, 3) + 0.5) * sr)
        var out = [Float](repeating: 0, count: count)
        var phases = [Double](repeating: 0, count: modes.count)
        var mallet = Biquad(.lowpass, frequency: 320, q: 0.8, sampleRate: sr)
        for i in 0..<count {
            let t = Double(i) / sr
            let glide = 1 + 0.035 * exp(-t / 0.03)
            var s = 0.0
            for k in modes.indices {
                s += modes[k].1 * sin(2 * .pi * phases[k]) * exp(-t / modes[k].2)
                phases[k] += modes[k].0 * f * glide / sr
                if phases[k] >= 1 { phases[k] -= 1 }
            }
            let attack = min(t / 0.003, 1)
            let thump = Double(mallet.process(rng.bipolar())) * exp(-t / 0.025) * 1.2
            out[i] = Float((s * attack * 0.6 + thump) * Double(n.velocity))
        }
        return out
    }

    /// Jazz ride: six detuned square partials (the classic metallic cluster) band-passed high,
    /// a bell ping and a stick tick.
    static func ride(_ n: Note, _ sr: Double, _ rng: inout SynthRandom) -> [Float] {
        let base: [Double] = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0].map { $0 * 2.9 }
        let count = Int(1.4 * sr)
        var out = [Float](repeating: 0, count: count)
        var phases = base.map { _ in rng.unit() }
        var bp = Biquad(.bandpass, frequency: 7600, q: 0.7, sampleRate: sr)
        var hp = Biquad(.highpass, frequency: 4200, q: 0.7, sampleRate: sr)
        var tickHP = Biquad(.highpass, frequency: 6000, q: 0.7, sampleRate: sr)
        var pingPhase = 0.0
        for i in 0..<count {
            let t = Double(i) / sr
            var sq = 0.0
            for k in base.indices {
                sq += phases[k] < 0.5 ? 1 : -1
                phases[k] += base[k] / sr
                if phases[k] >= 1 { phases[k] -= 1 }
            }
            let wash = Double(hp.process(bp.process(Float(sq / 6) + rng.bipolar() * 0.35)))
            let env = 0.65 * exp(-t / 0.45) + 0.35 * exp(-t / 0.06)
            let ping = sin(2 * .pi * pingPhase) * exp(-t / 0.3) * 0.12
            pingPhase += 3150 / sr; if pingPhase >= 1 { pingPhase -= 1 }
            let tick = Double(tickHP.process(rng.bipolar())) * exp(-t / 0.002) * 0.6
            out[i] = Float((wash * env + ping + tick) * Double(n.velocity))
        }
        return out
    }

    /// Brushes: a swirl (band-passed noise with a moving centre) or a slap on the backbeat.
    static func brush(_ n: Note, _ sr: Double, _ rng: inout SynthRandom, slap: Bool) -> [Float] {
        let length = slap ? 0.25 : max(n.duration, 0.2) + 0.15
        let count = Int(length * sr)
        var out = [Float](repeating: 0, count: count)
        var bp = Biquad(.bandpass, frequency: 2600, q: 0.9, sampleRate: sr)
        var body = Biquad(.lowpass, frequency: 900, q: 0.7, sampleRate: sr)
        var pink = PinkNoise()
        let sweepUp = rng.chance(0.5)
        for i in 0..<count {
            let t = Double(i) / sr
            let x = t / length
            if i % 32 == 0 {
                let center = slap ? 3200 : (sweepUp ? 2200 + 1800 * x : 4000 - 1800 * x)
                bp.set(.bandpass, frequency: center, q: slap ? 0.8 : 1.1, sampleRate: sr)
            }
            let env: Double
            if slap {
                env = min(t / 0.002, 1) * exp(-t / 0.06)
            } else {
                env = pow(min(t / 0.06, 1), 1.5) * pow(max(1 - x, 0), 1.6) * (0.85 + 0.15 * sin(2 * .pi * 11 * t))
            }
            let white = rng.bipolar()
            var s = bp.process(pink.process(white) * 2.2)
            if slap { s += body.process(white) * Float(exp(-t / 0.02)) * 0.7 }
            out[i] = s * Float(env) * n.velocity
        }
        return out
    }
}
