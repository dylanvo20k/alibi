// Engine/SaveStore.swift
// Saved games and where they are kept (PLAN-GAME 1.4, 6.6). Owned by CORE. Pure Foundation.
import Foundation

struct SavedGame: Codable, Sendable {
    enum Phase: String, Codable, Sendable { case briefing, investigation }
    /// The schema this build writes; a save with another schema is discarded.
    static let currentSchema = 1
    var schema = SavedGame.currentSchema
    var caseID: String
    var caseRevision: Int
    var phase: Phase
    var state: GameState
    var minds: [SuspectID: MindSnapshot]
    var record: PlayRecord
    /// One opaque blob per feature, keyed by `GameFeature.saveKey`.
    var featureData: [String: Data]
    var savedAt: Date
    /// Containers standing open in the diorama.
    var opened: Set<String> = []
    /// The wing the player was in, for dioramas with more than one.
    var activeWing: WingID?

    /// Questions spent so far, summed over suspects, against the cap the game runs with.
    func questionsUsed(cap: Int) -> Int {
        state.questionsLeft.values.reduce(0) { $0 + max(0, cap - $1) }
    }
}

/// What looking for a case's save found.
enum SaveLookup: Sendable {
    case none
    case game(SavedGame)
    /// There was a save, but it could not be used (another schema, another case revision, unreadable). It has
    /// been removed; the case card says "This case was updated. Your notes were cleared."
    case discarded

    var game: SavedGame? {
        if case .game(let game) = self { game } else { nil }
    }
}

protocol SaveStoring: Sendable {
    /// Never throws; a fresh state on any failure.
    func loadProgress() -> ProgressState
    func saveProgress(_ progress: ProgressState) throws
    /// Never throws. A save that fails to decode, or has another schema or case revision, is removed.
    func lookupGame(caseID: String, revision: Int) -> SaveLookup
    func saveGame(_ game: SavedGame) throws
    func deleteGame(caseID: String)
    func resetAll()
}

extension SaveStoring {
    /// Nil, and the file removed, on any schema or revision mismatch or decode failure.
    func loadGame(caseID: String, revision: Int) -> SavedGame? {
        lookupGame(caseID: caseID, revision: revision).game
    }
}

enum SaveCoding {
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Only the schema field, read before the whole file so a newer save is recognised as such.
    private struct Header: Decodable { var schema: Int? }

    static func schema(of data: Data) -> Int? {
        (try? decoder().decode(Header.self, from: data))?.schema
    }

    /// Decodes a save and checks it belongs to this build and this revision of the case.
    static func game(from data: Data, caseID: String, revision: Int) -> SavedGame? {
        guard schema(of: data) == SavedGame.currentSchema,
              let game = try? decoder().decode(SavedGame.self, from: data),
              game.caseID == caseID, game.caseRevision == revision
        else { return nil }
        return game
    }

    static func progress(from data: Data) -> ProgressState? {
        guard let schema = schema(of: data), schema <= ProgressState.currentSchema else { return nil }
        return try? decoder().decode(ProgressState.self, from: data)
    }
}

/// Files in `Application Support/Alibi/`: `progress.json` and one `save-<caseID>.json` per case in progress.
/// Writes are atomic. Reads never throw: a bad save is removed, a bad progress file is set aside as
/// `progress.bad.json` for support and play starts fresh.
struct FileSaveStore: SaveStoring {
    static let progressName = "progress.json"
    static let badProgressName = "progress.bad.json"
    static let savePrefix = "save-"

    let directory: URL

    init(directory: URL? = nil) {
        self.directory = directory ?? Self.defaultDirectory
    }

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Alibi", directoryHint: .isDirectory)
    }

    var progressURL: URL { directory.appending(path: Self.progressName) }
    var badProgressURL: URL { directory.appending(path: Self.badProgressName) }

    func saveURL(caseID: String) -> URL {
        directory.appending(path: Self.savePrefix + Self.fileSafe(caseID) + ".json")
    }

    /// Case IDs are slugs already; anything else is reduced to letters, digits, `-` and `_`.
    static func fileSafe(_ caseID: String) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-_")
        let safe = String(caseID.lowercased().map { allowed.contains($0) ? $0 : "_" })
        return safe.isEmpty ? "_" : safe
    }

    // MARK: Progress

    func loadProgress() -> ProgressState {
        let fm = FileManager.default
        guard let data = fm.contents(atPath: progressURL.path(percentEncoded: false)) else { return ProgressState() }
        if let progress = SaveCoding.progress(from: data) { return progress }
        try? fm.removeItem(at: badProgressURL)
        try? fm.moveItem(at: progressURL, to: badProgressURL)
        return ProgressState()
    }

    func saveProgress(_ progress: ProgressState) throws {
        try write(SaveCoding.encoder().encode(progress), to: progressURL)
    }

    // MARK: Games

    func lookupGame(caseID: String, revision: Int) -> SaveLookup {
        let url = saveURL(caseID: caseID)
        guard let data = FileManager.default.contents(atPath: url.path(percentEncoded: false)) else { return .none }
        if let game = SaveCoding.game(from: data, caseID: caseID, revision: revision) { return .game(game) }
        try? FileManager.default.removeItem(at: url)
        return .discarded
    }

    func saveGame(_ game: SavedGame) throws {
        try write(SaveCoding.encoder().encode(game), to: saveURL(caseID: game.caseID))
    }

    func deleteGame(caseID: String) {
        try? FileManager.default.removeItem(at: saveURL(caseID: caseID))
    }

    func resetAll() {
        let fm = FileManager.default
        try? fm.removeItem(at: progressURL)
        try? fm.removeItem(at: badProgressURL)
        let names = (try? fm.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix(Self.savePrefix) && name.hasSuffix(".json") {
            try? fm.removeItem(at: directory.appending(path: name))
        }
    }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }
}

/// In memory, for tests and previews. Keeps encoded bytes, so it follows the file store's rules exactly.
final class MemorySaveStore: SaveStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var progressData: Data?
    private var games: [String: Data] = [:]
    private var writesFail = false

    /// Tests: make every write fail, as a full disk would.
    var failsWrites: Bool {
        get { lock.withLock { writesFail } }
        set { lock.withLock { writesFail = newValue } }
    }

    init() {}

    func loadProgress() -> ProgressState {
        lock.withLock { progressData.flatMap(SaveCoding.progress(from:)) ?? ProgressState() }
    }

    func saveProgress(_ progress: ProgressState) throws {
        let data = try SaveCoding.encoder().encode(progress)
        try lock.withLock {
            if writesFail { throw CocoaError(.fileWriteOutOfSpace) }
            progressData = data
        }
    }

    func lookupGame(caseID: String, revision: Int) -> SaveLookup {
        lock.withLock {
            guard let data = games[caseID] else { return .none }
            if let game = SaveCoding.game(from: data, caseID: caseID, revision: revision) { return .game(game) }
            games[caseID] = nil
            return .discarded
        }
    }

    func saveGame(_ game: SavedGame) throws {
        let data = try SaveCoding.encoder().encode(game)
        try lock.withLock {
            if writesFail { throw CocoaError(.fileWriteOutOfSpace) }
            games[game.caseID] = data
        }
    }

    /// Tests: store raw bytes as a case's save.
    func setRawGame(_ data: Data, caseID: String) { lock.withLock { games[caseID] = data } }

    func deleteGame(caseID: String) { lock.withLock { games[caseID] = nil } }

    func resetAll() {
        lock.withLock {
            progressData = nil
            games = [:]
        }
    }
}
