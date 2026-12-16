// AlibiTests/Audio/SynthTests.swift
// The synthesizer: envelopes, determinism, levels, loops. Pure arrays, no audio device.
import Foundation
import Testing
@testable import Alibi

@Suite("Synth")
struct SynthTests {
    @Test func envelopeShape() {
        let env = Envelope(attack: 0.1, decay: 0.2, sustain: 0.5, release: 0.3)
        #expect(env.value(at: 0, held: 1) == 0)
        #expect(env.value(at: -1, held: 1) == 0)
        #expect(abs(env.value(at: 0.1, held: 1) - 1) < 1e-6)
        #expect(abs(env.value(at: 0.3, held: 1) - 0.5) < 1e-6)
        #expect(abs(env.value(at: 0.9, held: 1) - 0.5) < 1e-6)
        #expect(env.value(at: 1.15, held: 1) < 0.5)
        #expect(env.value(at: 1.3, held: 1) == 0)
        #expect(env.length(held: 1) == 1.3)
        // Released during the attack: falls from where it was, never jumps.
        let early = env.value(at: 0.05, held: 0.05)
        #expect(env.value(at: 0.06, held: 0.05) < early)
        // Monotonic decay.
        var previous = 2.0
        for k in 0...20 {
            let v = env.value(at: 0.1 + Double(k) * 0.01, held: 1)
            #expect(v <= previous + 1e-9)
            previous = v
        }
    }

    @Test func randomIsDeterministic() {
        var a = SynthRandom("seed"), b = SynthRandom("seed"), c = SynthRandom("other")
        let xs = (0..<16).map { _ in a.next() }
        #expect(xs == (0..<16).map { _ in b.next() })
        #expect(xs != (0..<16).map { _ in c.next() })
        var r = SynthRandom(seed: 7)
        for _ in 0..<1000 {
            let u = r.unit()
            #expect(u >= 0 && u < 1)
        }
    }

    @Test(arguments: [SoundID.take, .pin, .tap(variant: 0), .whoosh(.in, variant: 1), .crack, .glint])
    func soundRendersIdenticallyTwice(_ id: SoundID) {
        let a = SoundLibrary.render(id)
        let b = SoundLibrary.render(id)
        #expect(a == b)
        #expect(a.isFinite)
        #expect(a.frames > 0)
    }

    @Test func variantsDiffer() {
        #expect(SoundLibrary.render(.tap(variant: 0)) != SoundLibrary.render(.tap(variant: 1)))
        #expect(SoundLibrary.render(.whoosh(.in, variant: 0)) != SoundLibrary.render(.whoosh(.out, variant: 0)))
    }

    static let allSounds: [SoundID] = SoundID.common + SoundID.motifs(for: ["vance", "park", "bell", "someone"].map {
        SuspectID(rawValue: $0)
    })

    /// Every buffer leaves headroom (peak at or under -1 dBFS) and has a sensible length.
    @Test(arguments: allSounds)
    func soundHasHeadroomAndLength(_ id: SoundID) {
        let clip = SoundLibrary.render(id)
        #expect(clip.isFinite, "\(id.key) has NaN or infinity")
        #expect(clip.isStereo, "\(id.key) is not stereo")
        #expect(clip.peakDBFS <= -1, "\(id.key) peaks at \(clip.peakDBFS) dBFS")
        #expect(clip.peakDBFS > -40, "\(id.key) is near silent")
        let maxSeconds: Double = id.bus == .sfx ? 3.5 : 10
        #expect(clip.duration > 0.03 && clip.duration < maxSeconds, "\(id.key) lasts \(clip.duration) s")
        // Clean start and end.
        #expect(abs(clip.left[0]) < 0.05 && abs(clip.left[clip.frames - 1]) < 1e-3, "\(id.key) clicks")
    }

    @Test func motifsAreDistinctPerSuspect() {
        let vance = SoundLibrary.render(.motif(SuspectID(rawValue: "vance"), .introduce))
        let park = SoundLibrary.render(.motif(SuspectID(rawValue: "park"), .introduce))
        #expect(vance != park)
        #expect(Leitmotif.of(SuspectID(rawValue: "vance")).timbre == .cello)
        #expect(Leitmotif.of(SuspectID(rawValue: "park")).timbre == .clarinet)
        #expect(Leitmotif.of(SuspectID(rawValue: "bell")).timbre == .vibraphone)
        // The dark reading sits an octave lower and slower, with flattened colour tones.
        let motif = Leitmotif.of(SuspectID(rawValue: "vance"))
        let dark = motif.darkCell
        #expect(dark.count == motif.cell.count)
        #expect(dark.map(\.midi) == [50, 53, 51, 44])
        #expect(dark.last!.beat == motif.cell.last!.beat * 2)
    }

    @Test func stemsMatchTheLoopLengthAndWrapSmoothly() {
        // Two bars keeps the test quick; the loop maths is the same as for eight.
        let frames = Int((2 * Score.beatsPerBar * Score.secondsPerBeat * MusicStems.sampleRate).rounded())
        for stem in [MusicStem.bass, .celesta, .theme] {
            let clip = MusicStems.render(stem, bars: 2)
            #expect(clip.frames == frames)
            #expect(clip.isFinite)
            #expect(clip.peakDBFS <= -1)
            // Folded tails: the loop point is no louder a step than the music around it.
            let jump = abs(clip.left[0] - clip.left[clip.frames - 1])
            #expect(jump < 0.1, "\(stem) jumps \(jump) at the loop point")
        }
        #expect(Score.loopFrames(sampleRate: 32_000) == 819_200)
        #expect(Score.loopFrames(sampleRate: 44_100) == 1_128_960)
    }

    @Test func foldedAndCrossfadedLoops() {
        var clip = AudioClip(sampleRate: 1000, frames: 150, stereo: false)
        for i in 0..<150 { clip.left[i] = 1 }
        let folded = clip.folded(loopFrames: 100)
        #expect(folded.frames == 100)
        #expect(folded.left[0] == 2 && folded.left[60] == 1)
        let faded = clip.crossfadeLooped(loopFrames: 100, fade: 50)
        #expect(faded.frames == 100)
        #expect(abs(faded.left[0] - 1) < 1e-6)        // starts on the material just past the end
    }

    @Test func ambienceLoops() {
        let clip = Ambiences.render(.archive, seconds: 2)
        #expect(clip.frames == Int(2 * Ambiences.sampleRate))
        #expect(clip.isFinite && clip.isStereo)
        #expect(clip.peakDBFS <= -1)
        #expect(clip == Ambiences.render(.archive, seconds: 2))
    }

    @Test func biquadLowpassPassesLowsAndCutsHighs() {
        func gain(_ hz: Double) -> Float {
            var f = Biquad(.lowpass, frequency: 1000, sampleRate: 48_000)
            var peak: Float = 0
            for i in 0..<9600 {
                let y = f.process(Float(sin(2 * .pi * hz * Double(i) / 48_000)))
                if i > 4800 { peak = max(peak, abs(y)) }
            }
            return peak
        }
        #expect(gain(100) > 0.95)
        #expect(gain(8000) < 0.05)
    }

    @Test func cutoffMapsBrightness() {
        #expect(abs(AudioGraph.cutoff(brightness: 0) - 2200) < 1)
        #expect(abs(AudioGraph.cutoff(brightness: 1) - 12_000) < 1)
        #expect(AudioGraph.cutoff(brightness: 0.5) > 2200)
    }

    @Test func cacheRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("alibi-audio-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = AudioCache(directory: dir)
        let clip = SoundLibrary.render(.pin)
        #expect(cache.load("pin") == nil)
        var renders = 0
        let first = cache.clip("pin") { renders += 1; return clip }
        let second = cache.clip("pin") { renders += 1; return clip }
        #expect(renders == 1)
        #expect(first == clip && second == clip)
        var mono = AudioClip(sampleRate: 32_000, frames: 3, stereo: false)
        mono.left = [0.25, -0.5, 1]
        cache.store(mono, key: "mono")
        #expect(cache.load("mono") == mono)
    }
}
