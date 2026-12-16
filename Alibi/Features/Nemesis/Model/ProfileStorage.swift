// Features/Nemesis/Model/ProfileStorage.swift
// Where the detective profile lives between launches: one JSON file in Application Support.
import Foundation

protocol ProfileStorage: Sendable {
    func load() -> DetectiveProfile
    func save(_ profile: DetectiveProfile)
    func reset()
}

/// A JSON file. A missing or unreadable file loads as an empty profile; it is never fatal.
struct FileProfileStorage: ProfileStorage {
    let url: URL

    init(url: URL) {
        self.url = url
    }

    /// `Application Support/Alibi/detective-profile.json`.
    static func standard() -> FileProfileStorage {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                 appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return FileProfileStorage(url: base.appending(path: "Alibi", directoryHint: .isDirectory)
            .appending(path: "detective-profile.json"))
    }

    func load() -> DetectiveProfile {
        guard let data = try? Data(contentsOf: url),
              let profile = try? Self.decoder.decode(DetectiveProfile.self, from: data),
              profile.version <= DetectiveProfile.currentVersion
        else { return DetectiveProfile() }
        return profile
    }

    func save(_ profile: DetectiveProfile) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder.encode(profile).write(to: url, options: .atomic)
        } catch {
            // Losing the profile is not worth interrupting a game for.
        }
    }

    func reset() {
        try? FileManager.default.removeItem(at: url)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

/// In memory, for tests and previews.
final class MemoryProfileStorage: ProfileStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var profile: DetectiveProfile

    init(_ profile: DetectiveProfile = DetectiveProfile()) {
        self.profile = profile
    }

    func load() -> DetectiveProfile { lock.withLock { profile } }
    func save(_ profile: DetectiveProfile) { lock.withLock { self.profile = profile } }
    func reset() { lock.withLock { profile = DetectiveProfile() } }
}
