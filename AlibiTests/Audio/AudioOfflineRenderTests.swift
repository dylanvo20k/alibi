// AlibiTests/Audio/AudioOfflineRenderTests.swift
// The real mixing graph rendered in manual rendering mode: no audio device involved.
import AVFoundation
import Foundation
import Testing
@testable import Alibi

@Suite("Audio offline render")
struct AudioOfflineRenderTests {
    @Test func cueThroughTheGraphStaysUnderTheCeiling() throws {
        let crack = SoundLibrary.render(.crack)
        let take = SoundLibrary.render(.take)
        let out = try AudioOfflineRenderer.render(seconds: 2, events: [
            .init(clip: crack, bus: .sfx),
            .init(clip: take, bus: .sfx, delay: 0.05),
        ])
        #expect(out.isFinite)
        #expect(out.peak > 0.01, "graph produced silence")
        #expect(out.peakDBFS < -1, "peak \(out.peakDBFS) dBFS")
    }

    @Test func loopingStemAndMurmurRender() throws {
        let bass = MusicStems.render(.bass, bars: 1)
        let out = try AudioOfflineRenderer.render(seconds: 1.5, stems: [(.bass, bass, 1)], murmurPitch: 196)
        #expect(out.isFinite)
        #expect(out.peak > 0.001)
        #expect(out.peakDBFS < -1)
    }

    @Test func wavHeader() {
        var clip = AudioClip(sampleRate: 44_100, frames: 10, stereo: true)
        clip.left[0] = 0.5
        let data = AudioOfflineRenderer.wav(clip)
        #expect(data.count == 44 + 10 * 4)
        #expect(String(data: data.prefix(4), encoding: .ascii) == "RIFF")
    }
}
