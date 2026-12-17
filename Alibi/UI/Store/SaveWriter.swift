// UI/Store/SaveWriter.swift
// Writes saves and progress off the main actor, in order, newest first. Owned by CORE.
import Foundation

/// One serial queue for every write, so a delete never overtakes the save before it. A save that is
/// superseded before its turn comes is skipped: only the newest game of a case is ever encoded and written.
/// Completions run on the main actor with `true` for success.
final class SaveWriter: @unchecked Sendable {
    private let saves: any SaveStoring
    private let queue = DispatchQueue(label: "alibi.saves", qos: .utility)
    private let lock = NSLock()
    /// The newest requested write per file ("progress" or a case ID).
    private var latest: [String: Int] = [:]
    private var counter = 0

    init(saves: any SaveStoring) {
        self.saves = saves
    }

    func saveGame(_ game: SavedGame, done: @escaping @MainActor (Bool) -> Void) {
        let ticket = take(game.caseID)
        let saves = saves
        queue.async { [self] in
            guard isLatest(ticket, for: game.caseID) else { return }
            let ok = (try? saves.saveGame(game)) != nil
            Task { @MainActor in done(ok) }
        }
    }

    func saveProgress(_ progress: ProgressState, done: @escaping @MainActor (Bool) -> Void) {
        let ticket = take(Self.progressKey)
        let saves = saves
        queue.async { [self] in
            guard isLatest(ticket, for: Self.progressKey) else { return }
            let ok = (try? saves.saveProgress(progress)) != nil
            Task { @MainActor in done(ok) }
        }
    }

    func deleteGame(caseID: String) {
        _ = take(caseID)     // any save of this case still queued is now stale
        let saves = saves
        queue.async { saves.deleteGame(caseID: caseID) }
    }

    func resetAll() {
        lock.withLock {
            for key in latest.keys { counter += 1; latest[key] = counter }
        }
        let saves = saves
        queue.async { saves.resetAll() }
    }

    /// Returns once every write queued so far has finished.
    func flush() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async { continuation.resume() }
        }
    }

    /// Blocks until queued writes have finished, before reading a save back. Writes are small and few.
    func drain() {
        queue.sync {}
    }

    private static let progressKey = "\u{0}progress"

    private func take(_ key: String) -> Int {
        lock.withLock {
            counter += 1
            latest[key] = counter
            return counter
        }
    }

    private func isLatest(_ ticket: Int, for key: String) -> Bool {
        lock.withLock { latest[key] == ticket }
    }
}
