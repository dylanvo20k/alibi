// Audio/AudioDirector.swift
// Observes the game store and turns its changes into cues, the adaptive mix and haptics.
// All decisions are made by `AudioCueMapper` (pure); this class only wires them to devices.
import Foundation
import Observation

@MainActor
final class AudioDirector {
    let settings: AudioSettings
    private let store: GameStore
    private let engine: AudioEngineController?
    private let haptics: HapticsPlayer?
    private var lastFrame: AudioFrame?
    private var lastMix: MusicMix?
    private var preparedSuspects: [SuspectID]?
    private var variant = 0
    private var started = false

    /// Audio is off under unit tests and with `-AlibiAudioOff YES`; cue logic still runs and logs.
    static var isOutputEnabled: Bool {
        let env = ProcessInfo.processInfo.environment
        if env["XCTestConfigurationFilePath"] != nil || env["XCTestBundlePath"] != nil { return false }
        #if DEBUG && targetEnvironment(simulator)
        // Simulator debug runs are silent by default so test sessions don't play through the host Mac.
        // Pass -AlibiAudioOn YES to hear the score in the simulator.
        if !UserDefaults.standard.bool(forKey: "AlibiAudioOn") { return false }
        #endif
        return !UserDefaults.standard.bool(forKey: "AlibiAudioOff")
    }

    init(store: GameStore, settings: AudioSettings = .shared, output: Bool = AudioDirector.isOutputEnabled) {
        self.store = store
        self.settings = settings
        engine = output ? AudioEngineController() : nil
        haptics = output ? HapticsPlayer() : nil
    }

    func start() {
        guard !started else { return }
        started = true
        AudioLog.info("director start (output \(engine == nil ? "off" : "on"))")
        engine?.start()
        let known = store.suspects.isEmpty ? (store.availableCases().first?.suspects.map(\.id) ?? []) : store.suspects.map(\.id)
        engine?.prepare(motifsFor: known)
        observeSettings()
        observeStore()
    }

    func stop() {
        engine?.stop()
    }

    /// The app became active again.
    func resume() {
        engine?.ensureRunning()
    }

    // MARK: Observation

    private func observeStore() {
        let frame = withObservationTracking {
            AudioFrame(store: store)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeStore() }
        }
        handle(frame)
    }

    private func observeSettings() {
        let values = withObservationTracking {
            (settings.musicVolume, settings.sfxVolume, settings.murmurEnabled)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeSettings() }
        }
        engine?.setVolumes(music: AudioSettings.gain(values.0), sfx: AudioSettings.gain(values.1), murmur: values.2)
    }

    /// Applies a new frame: fires the cues for the change and retargets the mix.
    func handle(_ frame: AudioFrame) {
        if frame.suspects != preparedSuspects, !frame.suspects.isEmpty {
            preparedSuspects = frame.suspects
            engine?.prepare(motifsFor: frame.suspects)
        }
        let cues = AudioCueMapper.cues(from: lastFrame, to: frame)
        lastFrame = frame
        for cue in cues { play(cue) }
        let mix = AudioCueMapper.mix(for: frame)
        if mix != lastMix {
            lastMix = mix
            engine?.apply(mix)
        }
    }

    /// Plays a cue now. Views may call this for interface sounds (`.uiTap`).
    func play(_ cue: AudioCue) {
        variant += 1
        let scheduled = AudioCueMapper.sounds(for: cue, variant: variant)
        let played = scheduled.map { engine?.play($0) ?? false }
        let state = engine == nil ? "muted" : (played.allSatisfy { $0 } ? "played" : "not ready")
        AudioLog.info("cue \(Self.describe(cue)) \(state)")
        engine?.duckForStinger(seconds: AudioCueMapper.stingerDuck(for: cue))
        if settings.hapticsEnabled, let pattern = AudioCueMapper.haptic(for: cue) {
            haptics?.play(pattern)
        }
    }

    static func describe(_ cue: AudioCue) -> String {
        switch cue {
        case .motif(let s, let v): "motif(\(s.rawValue), \(v.rawValue))"
        case .lieBreak(let s): "lieBreak(\(s.rawValue))"
        default: "\(cue)".replacingOccurrences(of: "Alibi.", with: "")
        }
    }
}
