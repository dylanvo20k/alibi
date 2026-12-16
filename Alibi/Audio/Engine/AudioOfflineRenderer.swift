// Audio/Engine/AudioOfflineRenderer.swift
// Renders the real mixing graph faster than real time in manual rendering mode: no audio device
// needed. Used by tests (levels through the limiter) and for exporting cues to WAV for review.
import AVFoundation

enum AudioOfflineRenderer {
    struct Event {
        var clip: AudioClip
        var bus: SoundID.Bus
        var delay: Double = 0
        var gain: Float = 1
    }

    enum Failure: Error { case buffer, render(AVAudioEngineManualRenderingStatus) }

    /// Renders `seconds` of the graph with looping stems at the given gains, the events,
    /// and optionally the murmur voice. Returns the stereo master output.
    static func render(seconds: Double, stems: [(MusicStem, AudioClip, Float)] = [], ambience: (AudioClip, Float)? = nil,
                       events: [Event] = [], murmurPitch: Double? = nil, sampleRate: Double = 48_000) throws -> AudioClip {
        let engine = AVAudioEngine()
        let format = AudioGraph.format(sampleRate, stereo: true)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        let murmur = MurmurSynth(sampleRate: sampleRate)
        let graph = AudioGraph(engine: engine, murmur: murmur, mixRate: sampleRate)
        if let murmurPitch { murmur.setVoice(pitch: murmurPitch, level: 0.05) }
        try engine.start()

        for (stem, clip, gain) in stems {
            guard let buffer = AVAudioPCMBuffer.make(clip), let player = graph.stemPlayers[stem] else { throw Failure.buffer }
            player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            player.volume = gain
            player.start()
        }
        if let (clip, gain) = ambience, let buffer = AVAudioPCMBuffer.make(clip) {
            graph.ambiencePlayers[0].scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            graph.ambiencePlayers[0].volume = gain
            graph.ambiencePlayers[0].start()
        }
        var sfx = 0, stinger = 0
        for event in events {
            guard let buffer = AVAudioPCMBuffer.make(event.clip) else { throw Failure.buffer }
            let player: AVAudioPlayerNode
            switch event.bus {
            case .sfx: player = graph.sfxPlayers[sfx % graph.sfxPlayers.count]; sfx += 1
            case .stinger: player = graph.stingerPlayers[stinger % graph.stingerPlayers.count]; stinger += 1
            }
            let when = AVAudioTime(sampleTime: AVAudioFramePosition(event.delay * buffer.format.sampleRate),
                                   atRate: buffer.format.sampleRate)
            player.scheduleBuffer(buffer, at: when, options: [], completionHandler: nil)
            player.volume = event.gain
            player.start()
        }

        let total = Int(seconds * sampleRate)
        var out = AudioClip(sampleRate: sampleRate, frames: total, stereo: true)
        guard let chunk = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: engine.manualRenderingMaximumFrameCount)
        else { throw Failure.buffer }
        var written = 0
        while written < total {
            let frames = AVAudioFrameCount(min(Int(chunk.frameCapacity), total - written))
            let status = try engine.renderOffline(frames, to: chunk)
            guard status == .success, let data = chunk.floatChannelData else { throw Failure.render(status) }
            let n = Int(chunk.frameLength)
            for i in 0..<n {
                out.left[written + i] = data[0][i]
                out.right![written + i] = data[1][i]
            }
            written += n
        }
        engine.stop()
        return out
    }

    /// 16-bit PCM WAV bytes for a clip.
    static func wav(_ clip: AudioClip) -> Data {
        let channels = clip.isStereo ? 2 : 1
        let rate = Int(clip.sampleRate)
        var data = Data()
        func u32(_ v: Int) { var x = UInt32(v).littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: Int) { var x = UInt16(v).littleEndian; data.append(Data(bytes: &x, count: 2)) }
        let bytes = clip.frames * channels * 2
        data.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(channels); u32(rate)
        u32(rate * channels * 2); u16(channels * 2); u16(16)
        data.append(contentsOf: Array("data".utf8)); u32(bytes)
        var samples = [Int16](repeating: 0, count: clip.frames * channels)
        for i in 0..<clip.frames {
            samples[i * channels] = Int16((clip.left[i].clamped(-1, 1) * 32767).rounded())
            if let right = clip.right { samples[i * 2 + 1] = Int16((right[i].clamped(-1, 1) * 32767).rounded()) }
        }
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
