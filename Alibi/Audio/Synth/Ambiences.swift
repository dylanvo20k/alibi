// Audio/Synth/Ambiences.swift
// Room tone per room: eight-second seamless loops of hum, wind, clocks and distant gala chatter.
import Foundation

enum Ambiences {
    static let sampleRate = 32_000.0
    static let loopSeconds = 8.0
    private static let fadeSeconds = 1.0

    static func render(_ ambience: Ambience, sampleRate sr: Double = sampleRate, seconds: Double = loopSeconds) -> AudioClip {
        let loop = Int(seconds * sr)
        let fade = Int(fadeSeconds * sr)
        var clip = AudioClip(sampleRate: sr, frames: loop + fade, stereo: true)
        var rng = SynthRandom("ambience." + ambience.rawValue)
        let total = seconds + fadeSeconds
        // Noise-like layers are rendered long and crossfaded into a loop; periodic layers (hum,
        // clocks) are added afterwards, wrapped, so they repeat exactly.
        switch ambience {
        case .observatory:
            wind(&clip, center: 650, rng: &rng, level: 0.09, period: seconds)
        case .gala:
            clip.mix(chatter(seconds: total, sr: sr, voices: 11, lowpass: 2400, rng: &rng), gain: 1)
            clinks(&clip, count: 4, seconds: seconds, rng: &rng, level: 0.12)
        case .galaMuffled:
            clip.mix(chatter(seconds: total, sr: sr, voices: 9, lowpass: 750, rng: &rng), gain: 0.7)
            roomTone(&clip, cutoff: 400, level: 0.025, rng: &rng)
        case .archive:
            roomTone(&clip, cutoff: 500, level: 0.03, rng: &rng)
        case .clock:
            clip.mix(chatter(seconds: total, sr: sr, voices: 7, lowpass: 600, rng: &rng), gain: 0.35)
        case .stairs:
            wind(&clip, center: 260, rng: &rng, level: 0.12, period: seconds)
            clip.mix(chatter(seconds: total, sr: sr, voices: 8, lowpass: 520, rng: &rng), gain: 0.45)
        case .night:
            roomTone(&clip, cutoff: 1100, level: 0.03, rng: &rng)
            crickets(&clip, seconds: total, rng: &rng)
            clip.mix(chatter(seconds: total, sr: sr, voices: 8, lowpass: 450, rng: &rng), gain: 0.3)
        }
        var looped = clip.crossfadeLooped(loopFrames: loop, fade: fade)
        switch ambience {
        case .observatory:
            hum(&looped, base: 110, seconds: seconds, level: 0.045)
        case .archive:
            clock(&looped, interval: 1.0, seconds: seconds, high: 1700, low: 1350, body: 190, level: 0.5, rng: &rng)
        case .clock:
            hum(&looped, base: 120, seconds: seconds, level: 0.012)
            clock(&looped, interval: 0.5, seconds: seconds, high: 3200, low: 2900, body: 420, level: 0.22, rng: &rng)
        default:
            break
        }
        looped.normalize(peakDB: -10)
        return looped
    }

    // MARK: Layers

    /// Mains-like hum with a slow beat. Frequencies are multiples of 1/period so the loop is exact.
    private static func hum(_ clip: inout AudioClip, base: Double, seconds: Double, level: Float) {
        let sr = clip.sampleRate
        let q = 1 / seconds
        let partials: [(Double, Double)] = [(base, 1), (base + q, 0.6), (base * 2, 0.45), (base * 3, 0.2), (base * 3 + 2 * q, 0.15)]
        for i in 0..<clip.frames {
            let t = Double(i) / sr
            var s = 0.0
            for (f, a) in partials { s += a * sin(2 * .pi * f * t) }
            let x = Float(s) * level
            clip.left[i] += x
            clip.right![i] += x * 0.92
        }
    }

    /// Wind through the dome slit: pink noise in a slowly wandering band, gusting.
    private static func wind(_ clip: inout AudioClip, center: Double, rng: inout SynthRandom, level: Float, period: Double) {
        let sr = clip.sampleRate
        var pinkL = PinkNoise(), pinkR = PinkNoise()
        var bpL = Biquad(.bandpass, frequency: center, q: 0.9, sampleRate: sr)
        var bpR = Biquad(.bandpass, frequency: center, q: 0.9, sampleRate: sr)
        let phase = rng.unit()
        for i in 0..<clip.frames {
            let t = Double(i) / sr
            let wander = sin(2 * .pi * (t / period + phase)) * 0.5 + sin(2 * .pi * (3 * t / period)) * 0.25
            if i % 64 == 0 {
                bpL.set(.bandpass, frequency: center * (1 + 0.45 * wander), q: 0.9, sampleRate: sr)
                bpR.set(.bandpass, frequency: center * (1 + 0.45 * wander) * 1.07, q: 0.9, sampleRate: sr)
            }
            let gust = Float(0.6 + 0.4 * (0.5 + 0.5 * sin(2 * .pi * (2 * t / period + phase * 0.5))))
            clip.left[i] += bpL.process(pinkL.process(rng.bipolar())) * level * gust * 3
            clip.right![i] += bpR.process(pinkR.process(rng.bipolar())) * level * gust * 3
        }
    }

    private static func roomTone(_ clip: inout AudioClip, cutoff: Double, level: Float, rng: inout SynthRandom) {
        var pinkL = PinkNoise(), pinkR = PinkNoise()
        var lpL = Biquad(.lowpass, frequency: cutoff, sampleRate: clip.sampleRate)
        var lpR = Biquad(.lowpass, frequency: cutoff, sampleRate: clip.sampleRate)
        for i in 0..<clip.frames {
            clip.left[i] += lpL.process(pinkL.process(rng.bipolar())) * level * 4
            clip.right![i] += lpR.process(pinkR.process(rng.bipolar())) * level * 4
        }
    }

    /// Pendulum clock: alternating tick and tock, a wooden case resonance, in a small room.
    private static func clock(_ clip: inout AudioClip, interval: Double, seconds: Double, high: Double, low: Double,
                              body: Double, level: Float, rng: inout SynthRandom) {
        let sr = clip.sampleRate
        var dry = AudioClip(sampleRate: sr, frames: clip.frames, stereo: false)
        var k = 0
        var t = 0.0
        while t < seconds {
            let pitch = k % 2 == 0 ? high : low
            let count = Int(0.12 * sr)
            var tick = [Float](repeating: 0, count: count)
            var bp = Biquad(.bandpass, frequency: pitch, q: 5, sampleRate: sr)
            var phase = 0.0, bodyPhase = 0.0
            for i in 0..<count {
                let x = Double(i) / sr
                let click = Double(bp.process(rng.bipolar())) * exp(-x / 0.004) * 2.2
                let ring = sin(2 * .pi * phase) * exp(-x / 0.012) * 0.25
                let wood = sin(2 * .pi * bodyPhase) * exp(-x / 0.035) * 0.35
                phase += pitch * 0.5 / sr
                bodyPhase += body / sr
                tick[i] = Float(click + ring + wood)
            }
            dry.add(tick, at: Int(t * sr), gain: level * (k % 2 == 0 ? 1 : 0.85))
            k += 1
            t += interval
        }
        let room = FDNReverb(rt60: 0.9, damping: 3500, preDelay: 0.008, size: 0.55, wet: 0.35, dry: 1)
        let wet = room.process(dry, tail: 1.2)
        clip.mix(wet, wrapping: true)
    }

    /// Distant gala: formant-filtered voices chatting in irregular words, then distance and a room.
    static func chatter(seconds: Double, sr: Double, voices: Int, lowpass: Double, rng: inout SynthRandom) -> AudioClip {
        var clip = AudioClip(sampleRate: sr, seconds: seconds, stereo: true)
        let vowels: [(Double, Double)] = [(730, 1090), (530, 1840), (390, 1990), (570, 840), (440, 1020), (660, 1720)]
        for _ in 0..<voices {
            let f0 = rng.range(105, 235)
            let pan = Float(rng.range(-0.8, 0.8))
            let gain = Float(rng.range(0.4, 1))
            var voice = [Float](repeating: 0, count: clip.frames)
            var f1 = Biquad(.bandpass, frequency: 600, q: 4, sampleRate: sr)
            var f2 = Biquad(.bandpass, frequency: 1500, q: 5, sampleRate: sr)
            var phase = rng.unit()
            var t = rng.range(0, 1.2)
            while t < seconds {
                let syllables = 2 + Int(rng.range(0, 4))
                for s in 0..<syllables {
                    let length = rng.range(0.11, 0.24)
                    let (a, b) = rng.pick(vowels)
                    f1.set(.bandpass, frequency: a * rng.range(0.9, 1.1), q: 4, sampleRate: sr)
                    f2.set(.bandpass, frequency: b * rng.range(0.9, 1.1), q: 5, sampleRate: sr)
                    let start = Int(t * sr), count = Int(length * sr)
                    let rise = s == 0 ? 1.06 : 1.0
                    for i in 0..<count where start + i < voice.count {
                        let x = Double(i) / Double(count)
                        let pitch = f0 * rise * (1 + 0.06 * (0.5 - x))
                        let dt = pitch / sr
                        let src = Osc.saw(phase, dt)
                        phase += dt; if phase >= 1 { phase -= 1 }
                        let env = sin(.pi * x)
                        let y = f1.process(Float(src)) + 0.6 * f2.process(Float(src))
                        voice[start + i] += y * Float(env * env)
                    }
                    t += length + rng.range(0.01, 0.05)
                }
                t += rng.range(0.15, 1.1)
            }
            clip.add(voice, at: 0, gain: gain, pan: pan)
        }
        var lpL = Biquad(.lowpass, frequency: lowpass, q: 0.6, sampleRate: sr)
        var lpR = Biquad(.lowpass, frequency: lowpass, q: 0.6, sampleRate: sr)
        for i in 0..<clip.frames {
            clip.left[i] = lpL.process(clip.left[i])
            clip.right![i] = lpR.process(clip.right![i])
        }
        let hall = FDNReverb(rt60: 1.6, damping: 3000, preDelay: 0.03, size: 1.2, wet: 0.7, dry: 0.5)
        var wet = hall.process(clip, tail: 0)
        wet.normalize(peakDB: -6)
        return wet
    }

    /// Glasses touching somewhere in the crowd.
    private static func clinks(_ clip: inout AudioClip, count: Int, seconds: Double, rng: inout SynthRandom, level: Float) {
        for _ in 0..<count {
            let at = rng.range(0.2, seconds - 0.2)
            for k in 0..<2 {
                let note = Note(time: 0, duration: 0.3, midi: rng.range(97, 104), velocity: level * Float(rng.range(0.5, 1)))
                let samples = Voice.glass(note, clip.sampleRate, &rng)
                clip.add(samples, at: Int((at + Double(k) * rng.range(0.02, 0.05)) * clip.sampleRate),
                         pan: Float(rng.range(-0.6, 0.6)))
            }
        }
    }

    /// Two crickets outside: 4.6 kHz chirps in triplets.
    private static func crickets(_ clip: inout AudioClip, seconds: Double, rng: inout SynthRandom) {
        let sr = clip.sampleRate
        for (pitch, pan, every) in [(4600.0, Float(-0.6), 0.9), (4250.0, Float(0.7), 1.17)] {
            var t = rng.range(0, 0.5)
            while t < seconds {
                let count = Int(0.16 * sr)
                var chirp = [Float](repeating: 0, count: count)
                for i in 0..<count {
                    let x = Double(i) / sr
                    let pulse = max(0, sin(2 * .pi * 28 * x))
                    chirp[i] = Float(sin(2 * .pi * pitch * x) * pulse * pulse * (x < 0.107 ? 1 : 0))
                }
                clip.add(chirp, at: Int(t * sr), gain: 0.015, pan: pan)
                t += every * rng.range(0.92, 1.08)
            }
        }
    }
}
