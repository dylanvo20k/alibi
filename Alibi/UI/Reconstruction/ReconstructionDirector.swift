import Foundation
import Observation

/// Owns the one replay of the evening that may be playing: builds the script from the case file and the
/// diorama layout, hands the stage a playback handle, and ends it when the script runs out or the player
/// skips. The stage reads `playback`; the caption overlay reads the same handle, so both share one clock.
@MainActor @Observable
final class ReconstructionDirector {
    private(set) var playback: ReconstructionPlayback?
    /// True once the replay has started on its own for the current verdict (it only does that once).
    private(set) var hasAutoPlayed = false
    /// The player chose "Show the Solution" after a wrong accusation; unlocks the replay for this verdict.
    private(set) var solutionRequested = false
    @ObservationIgnored private var endTask: Task<Void, Never>?
    @ObservationIgnored private let now: @MainActor () -> Date

    init(now: @escaping @MainActor () -> Date = { Date() }) {
        self.now = now
    }

    var isPlaying: Bool { playback != nil }

    /// Starts (or restarts) the replay. Returns false when the case has nothing to stage.
    @discardableResult
    func play(caseFile: CaseFile, layout: SceneLayout, pinnedTime: Double? = ReconstructionFeature.pinnedTime) -> Bool {
        guard let script = ReconstructionPlanner.script(caseFile: caseFile, layout: layout) else { return false }
        endTask?.cancel()
        let handle = ReconstructionPlayback(script: script, startedAt: now(), fixedTime: pinnedTime, token: UUID())
        playback = handle
        if pinnedTime == nil {
            endTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(script.duration))
                guard !Task.isCancelled, let self, self.playback?.token == handle.token else { return }
                self.stop()
            }
        }
        return true
    }

    /// Plays once per verdict, after the reveal, when the outcome calls for it.
    func playAutomaticallyIfDue(outcome: Outcome?, caseFile: CaseFile?, layout: SceneLayout?) {
        guard ReconstructionFeature.isEnabled, !hasAutoPlayed, let outcome,
              ReconstructionFeature.playsAutomatically(after: outcome), let caseFile, let layout else { return }
        hasAutoPlayed = true
        play(caseFile: caseFile, layout: layout)
    }

    /// True while the replay plays, or while it is due to start on its own for this verdict. Other verdict
    /// endings (the morning paper) wait until this is false, so they never compete with the replay.
    func holdsTheStage(outcome: Outcome?, hasLayout: Bool) -> Bool {
        if isPlaying { return true }
        guard ReconstructionFeature.isEnabled, let outcome, hasLayout else { return false }
        return !hasAutoPlayed && ReconstructionFeature.playsAutomatically(after: outcome)
    }

    /// Unlocks the replay after a wrong accusation.
    func requestSolution() {
        solutionRequested = true
    }

    func stop() {
        endTask?.cancel()
        endTask = nil
        playback = nil
    }

    /// Leaving the verdict (Play Again): stop and allow the next solved case to play again.
    func reset() {
        stop()
        hasAutoPlayed = false
        solutionRequested = false
    }

    /// The beat the captions show at `date`, with its index and the count, for the overlay.
    func caption(at date: Date) -> (beat: ReconstructionScript.Beat, index: Int, count: Int, progress: Double)? {
        guard let playback else { return nil }
        let t = playback.time(at: date)
        let script = playback.script
        guard let index = script.beatIndex(at: t) else { return nil }
        return (script.beats[index], index, script.beats.count, min(t / max(script.duration, 0.001), 1))
    }
}
