// Audio/Synth/AudioClip.swift
// A rendered sound in plain arrays: mono or stereo, with mixing, looping and analysis helpers.
import Foundation

struct AudioClip: Sendable, Equatable {
    var sampleRate: Double
    var left: [Float]
    /// nil for a mono clip.
    var right: [Float]?

    init(sampleRate: Double, frames: Int, stereo: Bool) {
        self.sampleRate = sampleRate
        left = [Float](repeating: 0, count: max(frames, 0))
        right = stereo ? [Float](repeating: 0, count: max(frames, 0)) : nil
    }

    init(sampleRate: Double, seconds: Double, stereo: Bool) {
        self.init(sampleRate: sampleRate, frames: Int((seconds * sampleRate).rounded(.up)), stereo: stereo)
    }

    init(sampleRate: Double, left: [Float], right: [Float]?) {
        self.sampleRate = sampleRate
        self.left = left
        self.right = right
    }

    var frames: Int { left.count }
    var isStereo: Bool { right != nil }
    var duration: Double { Double(frames) / sampleRate }

    /// Adds a mono signal at a frame offset with an equal-power pan (-1 left ... 1 right).
    /// Samples past the end are dropped unless `wrap` is set, in which case they wrap to the start.
    mutating func add(_ signal: [Float], at offset: Int, gain: Float = 1, pan: Float = 0, wrap: Bool = false) {
        let angle = Double((pan.clamped(-1, 1) + 1) * 0.25) * Double.pi
        let gl = isStereo ? gain * Float(cos(angle)) * Float(2.0.squareRoot()) : gain
        let gr = gain * Float(sin(angle)) * Float(2.0.squareRoot())
        let n = frames
        guard n > 0 else { return }
        left.withUnsafeMutableBufferPointer { l in
            for i in signal.indices {
                var j = offset + i
                if j >= n || j < 0 {
                    guard wrap else { if j >= n { break } else { continue } }
                    j = ((j % n) + n) % n
                }
                l[j] += signal[i] * gl
            }
        }
        guard right != nil else { return }
        right!.withUnsafeMutableBufferPointer { r in
            for i in signal.indices {
                var j = offset + i
                if j >= n || j < 0 {
                    guard wrap else { if j >= n { break } else { continue } }
                    j = ((j % n) + n) % n
                }
                r[j] += signal[i] * gr
            }
        }
    }

    /// Mixes another clip of the same rate in at a frame offset. With `wrapping`, frames past
    /// the end continue from the start (for loops).
    mutating func mix(_ other: AudioClip, at offset: Int = 0, gain: Float = 1, wrapping: Bool = false) {
        let otherRight = other.right ?? other.left
        guard frames > 0 else { return }
        for i in 0..<other.frames {
            var j = offset + i
            if wrapping { j = ((j % frames) + frames) % frames }
            guard j >= 0 else { continue }
            if j >= frames { break }
            if right != nil {
                left[j] += other.left[i] * gain
                right![j] += otherRight[i] * gain
            } else {
                left[j] += (other.left[i] + otherRight[i]) * 0.5 * gain
            }
        }
    }

    mutating func scale(_ gain: Float) {
        for i in left.indices { left[i] *= gain }
        if right != nil { for i in right!.indices { right![i] *= gain } }
    }

    var peak: Float {
        var p: Float = 0
        for x in left { p = max(p, abs(x)) }
        if let right { for x in right { p = max(p, abs(x)) } }
        return p
    }

    var rms: Float {
        guard frames > 0 else { return 0 }
        var sum: Double = 0
        for x in left { sum += Double(x * x) }
        if let right { for x in right { sum += Double(x * x) } }
        return Float((sum / Double(frames * (isStereo ? 2 : 1))).squareRoot())
    }

    var peakDBFS: Double { Level.dB(peak) }
    var rmsDBFS: Double { Level.dB(rms) }
    var isFinite: Bool { left.allSatisfy(\.isFinite) && (right?.allSatisfy(\.isFinite) ?? true) }

    /// Scales so the peak sits at `dB` dBFS (silence stays silent).
    mutating func normalize(peakDB dB: Double) {
        let p = peak
        guard p > 1e-9 else { return }
        scale(Level.gain(dB: dB) / p)
    }

    /// Short fades so the clip starts and ends at zero (no clicks).
    mutating func fadeEdges(in fadeIn: Double = 0.002, out fadeOut: Double = 0.02) {
        let a = min(Int(fadeIn * sampleRate), frames)
        let b = min(Int(fadeOut * sampleRate), frames)
        for i in 0..<a {
            let g = Float(i) / Float(max(a, 1))
            left[i] *= g
            if right != nil { right![i] *= g }
        }
        for i in 0..<b {
            let j = frames - 1 - i
            let g = Float(i) / Float(max(b, 1))
            left[j] *= g
            if right != nil { right![j] *= g }
        }
    }

    /// Drops trailing near-silence (below `floorDB`), keeping a short fade.
    mutating func trimTail(floorDB: Double = -72) {
        let floor = Level.gain(dB: floorDB)
        var last = frames - 1
        while last > 0, abs(left[last]) < floor, abs(right?[last] ?? 0) < floor { last -= 1 }
        let keep = min(frames, last + Int(0.05 * sampleRate))
        left.removeLast(frames - keep)
        if right != nil { right!.removeLast(right!.count - keep) }
        fadeEdges(in: 0, out: 0.03)
    }

    /// Seamless loop for event music: everything past `loopFrames` is folded back onto the start,
    /// so tails ring across the loop point exactly as if the music kept going.
    func folded(loopFrames: Int) -> AudioClip {
        var out = AudioClip(sampleRate: sampleRate, frames: loopFrames, stereo: isStereo)
        for i in 0..<frames {
            let j = i % loopFrames
            out.left[j] += left[i]
            if let right { out.right![j] += right[i] }
        }
        return out
    }

    /// Seamless loop for continuous textures: the `fade` frames past the loop end are crossfaded
    /// (equal power) into the start. Needs at least `loopFrames + fade` frames.
    func crossfadeLooped(loopFrames: Int, fade: Int) -> AudioClip {
        precondition(frames >= loopFrames + fade)
        var out = AudioClip(sampleRate: sampleRate, frames: loopFrames, stereo: isStereo)
        for i in 0..<loopFrames { out.left[i] = left[i] }
        if let right { for i in 0..<loopFrames { out.right![i] = right[i] } }
        for i in 0..<fade {
            let x = Double(i) / Double(fade)
            let gIn = Float(sin(x * .pi / 2)), gOut = Float(cos(x * .pi / 2))
            out.left[i] = left[i] * gIn + left[loopFrames + i] * gOut
            if let right { out.right![i] = right[i] * gIn + right[loopFrames + i] * gOut }
        }
        return out
    }

    /// Spectral centroid in Hz over the loudest second (naive DFT on 2048 samples), for analysis.
    func spectralCentroid() -> Double {
        let n = 2048
        guard frames >= n else { return 0 }
        // Find the loudest window by RMS.
        var best = 0, bestEnergy: Float = -1
        var start = 0
        while start + n <= frames {
            var e: Float = 0
            for i in stride(from: start, to: start + n, by: 4) { e += left[i] * left[i] }
            if e > bestEnergy { bestEnergy = e; best = start }
            start += n / 2
        }
        var num = 0.0, den = 0.0
        for k in stride(from: 1, to: n / 2, by: 2) {
            var re = 0.0, im = 0.0
            let w = 2 * Double.pi * Double(k) / Double(n)
            for i in stride(from: 0, to: n, by: 1) {
                let hann = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n - 1))
                let x = Double(left[best + i]) * hann
                re += x * cos(w * Double(i))
                im -= x * sin(w * Double(i))
            }
            let mag = (re * re + im * im).squareRoot()
            num += mag * Double(k) * sampleRate / Double(n)
            den += mag
        }
        return den > 0 ? num / den : 0
    }
}
