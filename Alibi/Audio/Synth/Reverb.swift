// Audio/Synth/Reverb.swift
// Offline room: input diffusion (allpass chain) into an 8-line feedback delay network with
// Hadamard mixing and frequency-dependent decay. Baked into stingers for a dense, smooth tail.
import Foundation

struct FDNReverb: Sendable {
    var rt60: Double = 2.4            // seconds to decay 60 dB at low frequencies
    var damping: Double = 4200        // Hz, the loop low-pass (higher frequencies decay faster)
    var preDelay: Double = 0.018
    var size: Double = 1              // scales delay lengths
    var wet: Float = 0.3
    var dry: Float = 1

    private static let baseMs: [Double] = [29.7, 37.1, 41.1, 43.7, 53.0, 59.9, 67.1, 73.3]
    private static let diffuserMs: [Double] = [4.77, 3.59, 12.73, 9.31]

    /// Returns a stereo clip, `tail` seconds longer than the input.
    func process(_ input: AudioClip, tail: Double) -> AudioClip {
        let sr = input.sampleRate
        let total = input.frames + Int(tail * sr)
        var out = AudioClip(sampleRate: sr, frames: total, stereo: true)
        let inRight = input.right ?? input.left

        let lengths = Self.baseMs.map { max(Int($0 * size * sr / 1000), 8) }
        var offsets = [Int](repeating: 0, count: 8)
        for k in 1..<8 { offsets[k] = offsets[k - 1] + lengths[k - 1] }
        var store = [Float](repeating: 0, count: lengths.reduce(0, +))
        var heads = [Int](repeating: 0, count: 8)
        let gains = lengths.map { Float(pow(10, -3 * Double($0) / (rt60 * sr))) }
        let damp = Float(exp(-2 * Double.pi * damping / sr))
        var lowState = [Float](repeating: 0, count: 8)

        let pre = max(Int(preDelay * sr), 1)
        var preLine = [Float](repeating: 0, count: pre)
        var preHead = 0

        let dLengths = Self.diffuserMs.map { max(Int($0 * sr / 1000), 2) }
        var dOffsets = [Int](repeating: 0, count: dLengths.count)
        for k in 1..<dLengths.count { dOffsets[k] = dOffsets[k - 1] + dLengths[k - 1] }
        var dStore = [Float](repeating: 0, count: dLengths.reduce(0, +))
        var dHeads = [Int](repeating: 0, count: dLengths.count)
        let dGain: Float = 0.62

        var inputHP = Biquad(.highpass, frequency: 120, sampleRate: sr)
        var outL = Biquad(.highShelf(gainDB: -3), frequency: 6000, sampleRate: sr)
        var outR = Biquad(.highShelf(gainDB: -3), frequency: 6000, sampleRate: sr)
        let norm: Float = 0.353_553_4

        store.withUnsafeMutableBufferPointer { lines in
        dStore.withUnsafeMutableBufferPointer { diff in
            for i in 0..<total {
                let dryL: Float = i < input.frames ? input.left[i] : 0
                let dryR: Float = i < input.frames ? inRight[i] : 0
                // Pre-delay.
                let delayed = preLine[preHead]
                preLine[preHead] = inputHP.process((dryL + dryR) * 0.5)
                preHead += 1; if preHead == pre { preHead = 0 }
                // Input diffusion: four Schroeder allpasses.
                var x = delayed
                for k in 0..<dLengths.count {
                    let index = dOffsets[k] + dHeads[k]
                    let buffered = diff[index]
                    let v = x + dGain * buffered
                    diff[index] = v
                    x = buffered - dGain * v
                    dHeads[k] += 1; if dHeads[k] == dLengths[k] { dHeads[k] = 0 }
                }
                // Read the network and mix it with an 8-point Hadamard.
                var t = SIMD8<Float>()
                for k in 0..<8 { t[k] = lines[offsets[k] + heads[k]] }
                let a = SIMD8<Float>(t[0] + t[1], t[0] - t[1], t[2] + t[3], t[2] - t[3],
                                     t[4] + t[5], t[4] - t[5], t[6] + t[7], t[6] - t[7])
                let b = SIMD8<Float>(a[0] + a[2], a[1] + a[3], a[0] - a[2], a[1] - a[3],
                                     a[4] + a[6], a[5] + a[7], a[4] - a[6], a[5] - a[7])
                let h = SIMD8<Float>(b[0] + b[4], b[1] + b[5], b[2] + b[6], b[3] + b[7],
                                     b[0] - b[4], b[1] - b[5], b[2] - b[6], b[3] - b[7]) * norm
                for k in 0..<8 {
                    // One-pole low-pass in the loop: highs decay faster, like a real room.
                    lowState[k] = h[k] + damp * (lowState[k] - h[k])
                    let sign: Float = k % 2 == 0 ? 1 : -1
                    lines[offsets[k] + heads[k]] = lowState[k] * gains[k] + x * sign * 0.5
                    heads[k] += 1; if heads[k] == lengths[k] { heads[k] = 0 }
                }
                let wetL = (t[0] - t[2] + t[4] - t[6]) * 0.5
                let wetR = (t[1] - t[3] + t[5] - t[7]) * 0.5
                out.left[i] = dryL * dry + outL.process(wetL) * wet
                out.right![i] = dryR * dry + outR.process(wetR) * wet
            }
        }
        }
        return out
    }
}
