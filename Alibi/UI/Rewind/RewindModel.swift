import Foundation
import Observation

/// "Rewind the evening". On by default; `-AlibiFeaturerewind NO` turns it off.
enum RewindFeature {
    static let defaultsKey = "AlibiFeaturerewind"

    static var isEnabled: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: defaultsKey) == nil ? true : defaults.bool(forKey: defaultsKey)
    }

    /// Debug: `-AlibiRewindMinute 98` opens the rewind at that minute once the shell is up.
    static var debugMinute: Int? {
        #if DEBUG
        let defaults = UserDefaults.standard
        return defaults.object(forKey: "AlibiRewindMinute") == nil ? nil : defaults.integer(forKey: "AlibiRewindMinute")
        #else
        nil
        #endif
    }

    /// What the stage draws at a minute, from what the player has learned so far. Nil when the case has
    /// no authored movements.
    static func frame(caseFile: CaseFile?, state: GameState?, minute: Int) -> RewindFrame? {
        guard let caseFile, let timeline = RewindScript.timeline(for: caseFile) else { return nil }
        return timeline.frame(at: minute, knowing: RewindKnowledge(state: state))
    }
}

/// The scrubber's state: open or not, the minute, playback.
@MainActor @Observable
final class RewindModel {
    /// Seconds for playback to cover the whole evening.
    static let playbackSeconds: Double = 18

    private(set) var isOpen = false
    /// The scrubbed minute after 19:00. The slider keeps it in range; `set(minute:)` clamps.
    var minute: Double = 90
    private(set) var isPlaying = false
    @ObservationIgnored private var playTask: Task<Void, Never>?

    var wholeMinute: Int { Int(minute.rounded()) }

    private func set(minute value: Double) {
        minute = min(max(value, Double(RewindTimeline.range.lowerBound)), Double(RewindTimeline.range.upperBound))
    }

    func open(at minute: Int? = nil) {
        if let minute { set(minute: Double(minute)) }
        isOpen = true
    }

    func close() {
        pause()
        isOpen = false
    }

    func toggle() { isOpen ? close() : open() }

    func togglePlay() { isPlaying ? pause() : play() }

    func pause() {
        playTask?.cancel()
        playTask = nil
        isPlaying = false
    }

    func play() {
        if wholeMinute >= RewindTimeline.range.upperBound { set(minute: Double(RewindTimeline.range.lowerBound)) }
        isPlaying = true
        playTask?.cancel()
        let step = 1.0 / 30
        let perStep = Double(RewindTimeline.range.count - 1) / Self.playbackSeconds * step
        playTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(step))
                guard let self, !Task.isCancelled else { return }
                self.set(minute: self.minute + perStep)
                if self.minute >= Double(RewindTimeline.range.upperBound) {
                    self.isPlaying = false
                    self.playTask = nil
                    return
                }
            }
        }
    }

    /// Jumps to the next minute where a story falls apart, wrapping to the first.
    func jump(toNextOf minutes: [Int]) {
        guard !minutes.isEmpty else { return }
        pause()
        set(minute: Double(minutes.first { $0 > wholeMinute } ?? minutes[0]))
    }
}

extension RewindFeature {
    /// The game's snapshot while rewinding: the whole house in gala light, no one picked out.
    static func snapshot(_ game: SceneSnapshot) -> SceneSnapshot {
        var s = game
        s.focus = .overview
        s.lighting = .gala
        s.presented = nil
        for id in s.suspects.keys {
            s.suspects[id]?.isSelected = false
            s.suspects[id]?.activity = .idle
        }
        return s
    }
}
