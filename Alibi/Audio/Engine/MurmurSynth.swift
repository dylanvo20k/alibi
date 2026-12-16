// Audio/Engine/MurmurSynth.swift
// The murmur under a streaming reply: soft, wordless syllables at the suspect's pitch.
// Rendered live on the audio thread: control values are atomics, state is plain fields
// touched only by the render callback, and nothing allocates or locks.
import AVFoundation
import Synchronization

final class MurmurSynth: @unchecked Sendable {
    // Control, written from the main actor.
    private let active = Atomic<Bool>(false)
    private let pitchBits = Atomic<UInt32>(Float(180).bitPattern)
    private let levelBits = Atomic<UInt32>(Float(0).bitPattern)

    // Render state, render thread only.
    private let sampleRate: Double
    private var rng = SynthRandom(seed: 0xA11B1)
    private var phase = 0.0
    private var gain: Float = 0
    private let gainStep: Float
    private var syllableFrame = 0
    private var syllableLength = 0
    private var gap = 0
    private var syllablesLeft = 0
    private var syllablePitch = 1.0
    private var formant1 = Biquad()
    private var formant2 = Biquad()
    private var lowpass = Biquad()

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        gainStep = Float(1 / (0.08 * sampleRate))
        lowpass.set(.lowpass, frequency: 2600, q: 0.6, sampleRate: sampleRate)
        formant1.set(.bandpass, frequency: 600, q: 4, sampleRate: sampleRate)
        formant2.set(.bandpass, frequency: 1500, q: 5, sampleRate: sampleRate)
    }

    /// The voice to murmur with, or nil for silence. `level` is linear (SFX volume applied).
    func setVoice(pitch: Double?, level: Float) {
        if let pitch { pitchBits.store(Float(pitch).bitPattern, ordering: .relaxed) }
        levelBits.store(level.bitPattern, ordering: .relaxed)
        active.store(pitch != nil, ordering: .releasing)
    }

    var isActive: Bool { active.load(ordering: .relaxed) }

    /// Base pitch per suspect, in Hz. Unknown suspects get one hashed from the ID.
    static func pitch(for suspect: SuspectID) -> Double {
        switch suspect.rawValue {
        case "vance": 196
        case "park": 233
        case "bell": 147
        default:
            hashedPitch(suspect)
        }
    }

    private static func hashedPitch(_ suspect: SuspectID) -> Double {
        var rng = SynthRandom("murmur." + suspect.rawValue)
        return 140 + rng.range(0, 110)
    }

    func makeNode(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [self] isSilence, _, frameCount, bufferList -> OSStatus in
            let silent = render(frames: Int(frameCount), into: bufferList)
            isSilence.pointee = ObjCBool(silent)
            return noErr
        }
    }

    /// Fills every channel; returns true when the output is silent.
    func render(frames: Int, into bufferList: UnsafeMutablePointer<AudioBufferList>) -> Bool {
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        let on = active.load(ordering: .acquiring)
        let base = Double(Float(bitPattern: pitchBits.load(ordering: .relaxed)))
        let level = Float(bitPattern: levelBits.load(ordering: .relaxed))
        if !on && gain <= 0 {
            for buffer in buffers { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
            return true
        }
        guard let first = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return true }
        for i in 0..<frames {
            gain = on ? min(gain + gainStep, 1) : max(gain - gainStep, 0)
            var sample: Float = 0
            if gap > 0 {
                gap -= 1
                sample = formant1.process(0) + 0.5 * formant2.process(0)
            } else {
                if syllableFrame >= syllableLength { startSyllable() }
                let x = Double(syllableFrame) / Double(max(syllableLength, 1))
                let pitch = base * syllablePitch * (1.04 - 0.09 * x)
                let dt = pitch / sampleRate
                let src = Float(Osc.saw(phase, dt))
                phase += dt; if phase >= 1 { phase -= 1 }
                let s = sin(Double.pi * x)
                sample = (formant1.process(src) + 0.5 * formant2.process(src)) * Float(s * s)
                syllableFrame += 1
                if syllableFrame >= syllableLength { endSyllable() }
            }
            first[i] = lowpass.process(sample) * gain * level * 0.9
        }
        for k in 1..<buffers.count {
            if let data = buffers[k].mData { memcpy(data, first, frames * MemoryLayout<Float>.size) }
        }
        return false
    }

    private func startSyllable() {
        if syllablesLeft <= 0 { syllablesLeft = 1 + Int(rng.range(0, 4)) }
        syllableLength = Int(rng.range(0.055, 0.12) * sampleRate)
        syllableFrame = 0
        syllablePitch = 1 + rng.range(-0.07, 0.07)
        let (f1, f2) = Self.vowel(Int(rng.range(0, 5)))
        formant1.set(.bandpass, frequency: f1 * rng.range(0.93, 1.07), q: 4, sampleRate: sampleRate)
        formant2.set(.bandpass, frequency: f2 * rng.range(0.93, 1.07), q: 5, sampleRate: sampleRate)
    }

    private func endSyllable() {
        syllablesLeft -= 1
        gap = Int((syllablesLeft > 0 ? rng.range(0.012, 0.04) : rng.range(0.09, 0.2)) * sampleRate)
    }

    /// Vowel formants (no arrays: nothing to allocate on the render thread).
    private static func vowel(_ k: Int) -> (Double, Double) {
        switch k {
        case 0: (730, 1090)
        case 1: (530, 1840)
        case 2: (390, 1990)
        case 3: (570, 840)
        default: (440, 1020)
        }
    }
}
