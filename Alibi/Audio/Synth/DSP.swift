// Audio/Synth/DSP.swift
// Small, allocation-free DSP building blocks. Pure Swift, deterministic, no platform audio APIs.
import Foundation

/// SplitMix64: tiny, fast and fully deterministic for a given seed.
struct SynthRandom: Sendable {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    /// Seed derived from a string (FNV-1a), so sound IDs give stable seeds.
    init(_ label: String, salt: UInt64 = 0) {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in label.utf8 { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01B3 }
        self.init(seed: hash ^ salt)
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func unit() -> Double { Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0) }

    /// Uniform in [lo, hi).
    mutating func range(_ lo: Double, _ hi: Double) -> Double { lo + (hi - lo) * unit() }

    /// Uniform in [-1, 1).
    mutating func bipolar() -> Float { Float(unit() * 2 - 1) }

    /// Approximately normal (sum of four uniforms), mean 0, standard deviation about 1.
    mutating func gaussian() -> Double {
        (unit() + unit() + unit() + unit() - 2) * 1.732
    }

    mutating func pick<T>(_ items: [T]) -> T { items[Int(unit() * Double(items.count)) % items.count] }

    mutating func chance(_ p: Double) -> Bool { unit() < p }
}

enum Pitch {
    static func hz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }
    static func ratio(cents: Double) -> Double { pow(2, cents / 1200) }
}

enum Level {
    static func gain(dB: Double) -> Float { Float(pow(10, dB / 20)) }
    static func dB(_ gain: Float) -> Double { gain <= 0 ? -200 : 20 * log10(Double(gain)) }
}

/// Transposed direct form II biquad (RBJ cookbook coefficients).
struct Biquad: Sendable {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    private var z1: Float = 0, z2: Float = 0

    enum Kind: Sendable { case lowpass, highpass, bandpass, peaking(gainDB: Double), lowShelf(gainDB: Double), highShelf(gainDB: Double) }

    init() {}

    init(_ kind: Kind, frequency: Double, q: Double = 0.707, sampleRate: Double) {
        set(kind, frequency: frequency, q: q, sampleRate: sampleRate)
    }

    /// Recomputes coefficients and keeps the filter state (safe to sweep).
    mutating func set(_ kind: Kind, frequency: Double, q: Double = 0.707, sampleRate: Double) {
        let f = min(max(frequency, 10), sampleRate * 0.45)
        let w = 2 * Double.pi * f / sampleRate
        let cw = cos(w), sw = sin(w)
        let alpha = sw / (2 * max(q, 0.05))
        var nb0 = 1.0, nb1 = 0.0, nb2 = 0.0, na0 = 1.0, na1 = 0.0, na2 = 0.0
        switch kind {
        case .lowpass:
            nb0 = (1 - cw) / 2; nb1 = 1 - cw; nb2 = (1 - cw) / 2
            na0 = 1 + alpha; na1 = -2 * cw; na2 = 1 - alpha
        case .highpass:
            nb0 = (1 + cw) / 2; nb1 = -(1 + cw); nb2 = (1 + cw) / 2
            na0 = 1 + alpha; na1 = -2 * cw; na2 = 1 - alpha
        case .bandpass:
            nb0 = alpha; nb1 = 0; nb2 = -alpha
            na0 = 1 + alpha; na1 = -2 * cw; na2 = 1 - alpha
        case .peaking(let g):
            let a = pow(10, g / 40)
            nb0 = 1 + alpha * a; nb1 = -2 * cw; nb2 = 1 - alpha * a
            na0 = 1 + alpha / a; na1 = -2 * cw; na2 = 1 - alpha / a
        case .lowShelf(let g):
            let a = pow(10, g / 40), s = 2 * sqrt(a) * alpha
            nb0 = a * ((a + 1) - (a - 1) * cw + s); nb1 = 2 * a * ((a - 1) - (a + 1) * cw)
            nb2 = a * ((a + 1) - (a - 1) * cw - s)
            na0 = (a + 1) + (a - 1) * cw + s; na1 = -2 * ((a - 1) + (a + 1) * cw)
            na2 = (a + 1) + (a - 1) * cw - s
        case .highShelf(let g):
            let a = pow(10, g / 40), s = 2 * sqrt(a) * alpha
            nb0 = a * ((a + 1) + (a - 1) * cw + s); nb1 = -2 * a * ((a - 1) + (a + 1) * cw)
            nb2 = a * ((a + 1) + (a - 1) * cw - s)
            na0 = (a + 1) - (a - 1) * cw + s; na1 = 2 * ((a - 1) - (a + 1) * cw)
            na2 = (a + 1) - (a - 1) * cw - s
        }
        b0 = Float(nb0 / na0); b1 = Float(nb1 / na0); b2 = Float(nb2 / na0)
        a1 = Float(na1 / na0); a2 = Float(na2 / na0)
    }

    @inline(__always)
    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    mutating func reset() { z1 = 0; z2 = 0 }

    mutating func process(_ samples: inout [Float]) {
        for i in samples.indices { samples[i] = process(samples[i]) }
    }
}

/// One-pole low-pass, also used as a parameter smoother.
struct OnePole: Sendable {
    var coefficient: Float
    var value: Float = 0

    init(cutoff: Double, sampleRate: Double) {
        coefficient = Float(exp(-2 * Double.pi * cutoff / sampleRate))
    }

    @inline(__always)
    mutating func process(_ x: Float) -> Float {
        value = x + coefficient * (value - x)
        return value
    }
}

/// Paul Kellet's economy pink noise filter over white noise.
struct PinkNoise: Sendable {
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0

    @inline(__always)
    mutating func process(_ white: Float) -> Float {
        b0 = 0.99765 * b0 + white * 0.0990460
        b1 = 0.96300 * b1 + white * 0.2965164
        b2 = 0.57000 * b2 + white * 1.0526913
        return (b0 + b1 + b2 + white * 0.1848) * 0.22
    }
}

enum Osc {
    /// PolyBLEP residual for band-limited saw and square.
    @inline(__always)
    static func polyBLEP(_ t: Double, _ dt: Double) -> Double {
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1
        } else if t > 1 - dt {
            let x = (t - 1) / dt
            return x * x + x + x + 1
        }
        return 0
    }

    /// Band-limited saw for a phase in [0, 1) and phase increment `dt`.
    @inline(__always)
    static func saw(_ phase: Double, _ dt: Double) -> Double {
        (2 * phase - 1) - polyBLEP(phase, dt)
    }

    @inline(__always)
    static func sine(_ phase: Double) -> Double { sin(2 * Double.pi * phase) }
}

extension Double {
    @inline(__always) func clamped(_ lo: Double, _ hi: Double) -> Double { Swift.min(Swift.max(self, lo), hi) }
}

extension Float {
    @inline(__always) func clamped(_ lo: Float, _ hi: Float) -> Float { Swift.min(Swift.max(self, lo), hi) }
}
