// Audio/Synth/AudioCache.swift
// Rendered clips kept in Caches, so the synthesis runs once per install rather than every launch.
// Bump `version` whenever a sound's design changes.
import Foundation

struct AudioCache: Sendable {
    static let version = 1

    let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    static var standard: AudioCache? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return AudioCache(directory: caches.appendingPathComponent("AlibiAudio/v\(version)", isDirectory: true))
    }

    private func url(_ key: String) -> URL { directory.appendingPathComponent(key + ".pcm") }

    /// Header: sample rate (Float64), channels (UInt32), frames (UInt32); then Float32 samples per channel.
    func load(_ key: String) -> AudioClip? {
        guard let data = try? Data(contentsOf: url(key), options: .mappedIfSafe), data.count >= 16 else { return nil }
        return data.withUnsafeBytes { raw -> AudioClip? in
            let rate = raw.loadUnaligned(fromByteOffset: 0, as: Float64.self)
            let channels = Int(raw.loadUnaligned(fromByteOffset: 8, as: UInt32.self))
            let frames = Int(raw.loadUnaligned(fromByteOffset: 12, as: UInt32.self))
            guard rate > 0, (1...2).contains(channels), data.count == 16 + channels * frames * 4 else { return nil }
            func channel(_ c: Int) -> [Float] {
                [Float](unsafeUninitializedCapacity: frames) { buffer, count in
                    let src = UnsafeRawBufferPointer(rebasing: raw[(16 + c * frames * 4)...])
                    _ = memcpy(buffer.baseAddress!, src.baseAddress!, frames * 4)
                    count = frames
                }
            }
            return AudioClip(sampleRate: rate, left: channel(0), right: channels == 2 ? channel(1) : nil)
        }
    }

    func store(_ clip: AudioClip, key: String) {
        var data = Data(capacity: 16 + clip.frames * (clip.isStereo ? 8 : 4))
        var rate = clip.sampleRate
        var channels = UInt32(clip.isStereo ? 2 : 1)
        var frames = UInt32(clip.frames)
        data.append(Data(bytes: &rate, count: 8))
        data.append(Data(bytes: &channels, count: 4))
        data.append(Data(bytes: &frames, count: 4))
        clip.left.withUnsafeBytes { data.append(contentsOf: $0) }
        clip.right?.withUnsafeBytes { data.append(contentsOf: $0) }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url(key), options: .atomic)
    }

    /// Loads a clip, or renders and stores it.
    func clip(_ key: String, render: () -> AudioClip) -> AudioClip {
        if let cached = load(key) { return cached }
        let made = render()
        store(made, key: key)
        return made
    }
}
