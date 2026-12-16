// Audio/Synth/Envelope.swift
// ADSR envelopes with curved segments, evaluated as a pure function of time.
import Foundation

struct Envelope: Sendable, Hashable {
    var attack: Double          // seconds to peak
    var decay: Double           // seconds from peak to sustain
    var sustain: Double         // level 0...1 held while the note is down
    var release: Double         // seconds from note off to silence
    /// Shape of attack: 1 linear, above 1 slower start (swell), below 1 punchy.
    var attackCurve: Double = 1
    /// Decay and release are exponential-like: higher is a faster initial drop.
    var tension: Double = 4

    static let pluck = Envelope(attack: 0.003, decay: 0.6, sustain: 0, release: 0.08, attackCurve: 0.7, tension: 5)
    static let pad = Envelope(attack: 1.1, decay: 0.8, sustain: 0.85, release: 1.8, attackCurve: 1.6, tension: 3)

    /// Level at `t` seconds after note on, for a note held `held` seconds.
    func value(at t: Double, held: Double) -> Double {
        guard t >= 0 else { return 0 }
        if t < held {
            return heldLevel(at: t)
        }
        let start = heldLevel(at: held)
        let r = (t - held) / max(release, 1e-4)
        guard r < 1 else { return 0 }
        return start * Self.fall(r, tension)
    }

    /// Total length of the sound, including release.
    func length(held: Double) -> Double { held + release }

    private func heldLevel(at t: Double) -> Double {
        if t < attack {
            return pow(t / max(attack, 1e-5), attackCurve)
        }
        let d = (t - attack) / max(decay, 1e-5)
        if d >= 1 { return sustain }
        return sustain + (1 - sustain) * Self.fall(d, tension)
    }

    /// Normalized fall from 1 to 0 over x in 0...1, exponential-shaped and exactly 0 at 1.
    private static func fall(_ x: Double, _ k: Double) -> Double {
        guard k > 0.001 else { return 1 - x }
        return (exp(-k * x) - exp(-k)) / (1 - exp(-k))
    }
}
