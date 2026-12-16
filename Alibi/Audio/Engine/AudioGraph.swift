// Audio/Engine/AudioGraph.swift
// The mixing graph, shared by the live engine and the offline renderer:
//
//   stems ─► stemMixer ─► stemEQ ─┐
//   stingers ─► stingerMixer ─────┴► musicBus ─► musicReverb ─┐
//   sfx ─► sfxMixer ─► sfxReverb ─────────────────────────────┤
//   ambience A/B ─► ambienceMixer ────────────────────────────┤
//   murmur ─► murmurMixer ────────────────────────────────────┴► master ─► limiter ─► mainMixer (−1 dB)
import AVFoundation

final class AudioGraph {
    static let sfxVoices = 8
    static let stingerVoices = 4
    /// The main mixer sits just over 1 dB under full scale, after the limiter (-1.16 dBFS).
    static let ceiling: Float = 0.875

    let engine: AVAudioEngine
    let stemPlayers: [MusicStem: AVAudioPlayerNode]
    let stemMixer = AVAudioMixerNode()
    let stemEQ = AVAudioUnitEQ(numberOfBands: 2)
    let stingerPlayers: [AVAudioPlayerNode]
    let stingerMixer = AVAudioMixerNode()
    let musicBus = AVAudioMixerNode()
    let musicReverb = AVAudioUnitReverb()
    let sfxPlayers: [AVAudioPlayerNode]
    let sfxMixer = AVAudioMixerNode()
    let sfxReverb = AVAudioUnitReverb()
    let ambiencePlayers: [AVAudioPlayerNode]
    let ambienceMixer = AVAudioMixerNode()
    let murmurMixer = AVAudioMixerNode()
    let murmurNode: AVAudioSourceNode
    let master = AVAudioMixerNode()
    let limiter: AVAudioUnitEffect

    static func format(_ sampleRate: Double, stereo: Bool) -> AVAudioFormat {
        AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: stereo ? 2 : 1)!
    }

    init(engine: AVAudioEngine, murmur: MurmurSynth, mixRate: Double) {
        self.engine = engine
        stemPlayers = Dictionary(uniqueKeysWithValues: MusicStem.allCases.map { ($0, AVAudioPlayerNode()) })
        stingerPlayers = (0..<Self.stingerVoices).map { _ in AVAudioPlayerNode() }
        sfxPlayers = (0..<Self.sfxVoices).map { _ in AVAudioPlayerNode() }
        ambiencePlayers = [AVAudioPlayerNode(), AVAudioPlayerNode()]
        limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        let mix = Self.format(mixRate, stereo: true)
        murmurNode = murmur.makeNode(format: Self.format(mixRate, stereo: false))

        let nodes: [AVAudioNode] = [stemMixer, stemEQ, stingerMixer, musicBus, musicReverb, sfxMixer, sfxReverb,
                                    ambienceMixer, murmurMixer, murmurNode, master, limiter]
            + Array(stemPlayers.values) + stingerPlayers + sfxPlayers + ambiencePlayers
        for node in nodes { engine.attach(node) }

        // Stems.
        for (stem, player) in stemPlayers {
            engine.connect(player, to: stemMixer, format: Self.format(MusicStems.sampleRate, stereo: MusicStems.isStereo(stem)))
        }
        engine.connect(stemMixer, to: stemEQ, format: mix)
        engine.connect(stemEQ, to: musicBus, format: mix)
        // Stingers.
        let stingerFormat = Self.format(SoundLibrary.stingerRate, stereo: true)
        for player in stingerPlayers { engine.connect(player, to: stingerMixer, format: stingerFormat) }
        engine.connect(stingerMixer, to: musicBus, format: mix)
        engine.connect(musicBus, to: musicReverb, format: mix)
        engine.connect(musicReverb, to: master, format: mix)
        // Sound effects.
        let sfxFormat = Self.format(SoundLibrary.sfxRate, stereo: true)
        for player in sfxPlayers { engine.connect(player, to: sfxMixer, format: sfxFormat) }
        engine.connect(sfxMixer, to: sfxReverb, format: mix)
        engine.connect(sfxReverb, to: master, format: mix)
        // Ambience.
        let ambienceFormat = Self.format(Ambiences.sampleRate, stereo: true)
        for player in ambiencePlayers { engine.connect(player, to: ambienceMixer, format: ambienceFormat) }
        engine.connect(ambienceMixer, to: master, format: mix)
        // Murmur.
        engine.connect(murmurNode, to: murmurMixer, format: Self.format(mixRate, stereo: false))
        engine.connect(murmurMixer, to: master, format: mix)
        // Master.
        engine.connect(master, to: limiter, format: mix)
        engine.connect(limiter, to: engine.mainMixerNode, format: mix)
        engine.mainMixerNode.outputVolume = Self.ceiling

        // Voicing.
        musicReverb.loadFactoryPreset(.largeHall)
        musicReverb.wetDryMix = 18
        sfxReverb.loadFactoryPreset(.mediumRoom)
        sfxReverb.wetDryMix = 10
        let lowpass = stemEQ.bands[0]
        lowpass.filterType = .lowPass
        lowpass.frequency = 6000
        lowpass.bandwidth = 0.6
        lowpass.bypass = false
        let warmth = stemEQ.bands[1]
        warmth.filterType = .lowShelf
        warmth.frequency = 180
        warmth.gain = 1.5
        warmth.bypass = false
        // A small pre-gain keeps the limiter as a safety net rather than an effect.
        limiter.auAudioUnit.parameterTree?.parameter(withAddress: AUParameterAddress(kLimiterParam_PreGain))?.value = 0
        for player in stemPlayers.values { player.volume = 0 }
        for player in ambiencePlayers { player.volume = 0 }
        stemMixer.outputVolume = 1
        stingerMixer.outputVolume = 0.85
        sfxMixer.outputVolume = 1
        ambienceMixer.outputVolume = 0.6
        murmurMixer.outputVolume = 1
    }

    /// Low-pass frequency for a brightness in 0...1 (2.2 kHz to 12 kHz, exponential).
    static func cutoff(brightness: Float) -> Float {
        2200 * powf(12_000 / 2200, brightness.clamped(0, 1))
    }
}

extension AVAudioPCMBuffer {
    /// Copies a rendered clip into a buffer of the matching format.
    static func make(_ clip: AudioClip) -> AVAudioPCMBuffer? {
        let format = AudioGraph.format(clip.sampleRate, stereo: clip.isStereo)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(clip.frames, 1))),
              let channels = buffer.floatChannelData
        else { return nil }
        buffer.frameLength = AVAudioFrameCount(clip.frames)
        clip.left.withUnsafeBufferPointer { src in
            channels[0].update(from: src.baseAddress!, count: clip.frames)
        }
        if let right = clip.right {
            right.withUnsafeBufferPointer { src in channels[1].update(from: src.baseAddress!, count: clip.frames) }
        }
        return buffer
    }

    /// A copy of frames `from..<frameLength`, for starting a loop mid-way.
    func tail(from start: AVAudioFrameCount) -> AVAudioPCMBuffer? {
        guard start < frameLength, let src = floatChannelData,
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength - start),
              let dst = out.floatChannelData
        else { return nil }
        out.frameLength = frameLength - start
        for c in 0..<Int(format.channelCount) {
            dst[c].update(from: src[c] + Int(start), count: Int(out.frameLength))
        }
        return out
    }
}

extension AVAudioPlayerNode {
    /// Starts playback (iOS 27 throwing API). A failure leaves the node silent; the caller logs misses.
    @discardableResult
    func start() -> Bool {
        (try? playAudio()) != nil
    }
}
