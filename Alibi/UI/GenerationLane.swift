import Foundation

/// The app runs one model generation at a time (IDEAS finding F4). Suspect turns and the judge are the
/// foreground and are already kept apart by `GameStore`; background work (overheard conversations) claims
/// this lane, may only start while the foreground is idle, and is cancelled when the foreground starts.
@MainActor
final class GenerationLane {
    private var holder: (id: UUID, preempt: @MainActor () -> Void)?

    /// True while background work holds the lane.
    var isBackgroundBusy: Bool { holder != nil }

    /// Claims the lane for background work. Returns nil if the foreground is busy or the lane is held.
    /// `preempt` runs, once, if the foreground takes the lane back before `end(_:)`.
    func beginBackground(foregroundBusy: Bool, preempt: @escaping @MainActor () -> Void) -> UUID? {
        guard !foregroundBusy, holder == nil else { return nil }
        let id = UUID()
        holder = (id, preempt)
        return id
    }

    /// Releases a background claim. Ignores a stale token.
    func end(_ id: UUID) {
        if holder?.id == id { holder = nil }
    }

    /// The foreground is about to generate: cancel any background work first.
    func preemptBackground() {
        guard let holder else { return }
        self.holder = nil
        holder.preempt()
    }
}
