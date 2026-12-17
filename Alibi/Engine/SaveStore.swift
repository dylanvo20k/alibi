// Engine/SaveStore.swift
// Saved games and where they are kept (PLAN-GAME 1.4). Owned by CORE. Pure Foundation.
// `FileSaveStore` (Application Support/Alibi/, atomic writes, discard on any mismatch) is CORE's to write.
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
}

protocol SaveStoring: Sendable {
    /// Never throws; a fresh state on any failure.
    func loadProgress() -> ProgressState
    func saveProgress(_ progress: ProgressState) throws
    /// Nil, and the file removed, on any schema or revision mismatch or decode failure.
    func loadGame(caseID: String, revision: Int) -> SavedGame?
    func saveGame(_ game: SavedGame) throws
    func deleteGame(caseID: String)
    func resetAll()
}

/// In memory, for tests and previews.
final class MemorySaveStore: SaveStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var progress = ProgressState()
    private var games: [String: SavedGame] = [:]

    init() {}

    func loadProgress() -> ProgressState { lock.withLock { progress } }
    func saveProgress(_ progress: ProgressState) throws { lock.withLock { self.progress = progress } }

    func loadGame(caseID: String, revision: Int) -> SavedGame? {
        lock.withLock {
            guard let game = games[caseID] else { return nil }
            guard game.caseRevision == revision, game.schema == SavedGame.currentSchema else {
                games[caseID] = nil
                return nil
            }
            return game
        }
    }

    func saveGame(_ game: SavedGame) throws { lock.withLock { games[game.caseID] = game } }
    func deleteGame(caseID: String) { lock.withLock { games[caseID] = nil } }

    func resetAll() {
        lock.withLock {
            progress = ProgressState()
            games = [:]
        }
    }
}
