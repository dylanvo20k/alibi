// Audio/Engine/AudioEngineController.swift
// The live engine: session, graph, cached buffers, phase-locked stem loops, gain ramps,
// one-shot voices, and recovery from interruptions and route changes.
import AVFoundation
import Foundation

@MainActor
final class AudioEngineController {
    private(set) var isRunning = false
    private var engine = AVAudioEngine()
    private var graph: AudioGraph?
    private let murmur: MurmurSynth
    private let mixRate: Double

    // Cached buffers.
    private var sounds: [SoundID: AVAudioPCMBuffer] = [:]
    private var stems: [MusicStem: AVAudioPCMBuffer] = [:]
    private var ambiences: [Ambience: AVAudioPCMBuffer] = [:]
    private var requested: Set<String> = []

    // Mix state.
    private var target = MusicMix()
    private var stemGain: [MusicStem: Float] = [:]
    private var ambienceSlots: [(ambience: Ambience?, gain: Float)] = [(nil, 0), (nil, 0)]
    private var activeAmbienceSlot = 0
    private var duckGain: Float = 1
    private var cutoff: Float = 6000
    private var stingerDuckUntil: Double = 0
    private var musicVolume: Float = 1
    private var sfxVolume: Float = 1
    private var murmurEnabled = true

    // Loop clock: host time of bar 1 of the stems.
    private var anchorHostTime: UInt64?
    private var nextSFX = 0
    private var nextStinger = 0
    private var ticker: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    init() {
        #if os(iOS)
        let rate = AVAudioSession.sharedInstance().sampleRate
        mixRate = rate > 0 ? rate : 48_000
        #else
        mixRate = 48_000
        #endif
        murmur = MurmurSynth(sampleRate: mixRate)
    }

    // MARK: Lifecycle

    func start() {
        guard graph == nil else { return }
        configureSession()
        buildGraph()
        observeSystem()
        startEngine(reason: "launch")
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        engine.stop()
        isRunning = false
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers = []
    }

    /// Back in the foreground: make sure the engine is running (the system may have stopped it).
    func ensureRunning() {
        guard graph != nil, !engine.isRunning else { return }
        configureSession()
        startEngine(reason: "foreground")
    }

    private func configureSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            // Ambient: mixes with other audio and respects the silent switch.
            try session.setCategory(.ambient, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            AudioLog.info("session error \(error.localizedDescription)")
        }
        #endif
    }

    private func buildGraph() {
        graph = AudioGraph(engine: engine, murmur: murmur, mixRate: mixRate)
        engine.prepare()
    }

    private func startEngine(reason: String) {
        do {
            try engine.start()
            isRunning = true
            AudioLog.info("engine started (\(reason)) rate=\(Int(mixRate)) stems=\(stems.count) sounds=\(sounds.count)")
            resyncStems()
            restartAmbience()
            applyVolumes()
            kickTicker()
        } catch {
            isRunning = false
            AudioLog.info("engine failed to start (\(reason)): \(error.localizedDescription)")
        }
    }

    private func observeSystem() {
        let center = NotificationCenter.default
        #if os(iOS)
        // iOS 27 session lifecycle: inactive (an interruption), then a resumption recommendation.
        observers.append(center.addObserver(forName: AVAudioSession.didBecomeInactiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleInterruption(began: true) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.resumptionRecommendationNotification, object: nil, queue: .main) { [weak self] note in
            let context = note.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext
            let resume = context.map { $0.recommendation == .shouldResume } ?? true
            MainActor.assumeIsolated { if resume { self?.handleInterruption(began: false) } }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) ?? 0
            MainActor.assumeIsolated { self?.handleRouteChange(reason: reason) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildAfterReset() }
        })
        #endif
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleConfigurationChange() }
        })
    }

    private func handleInterruption(began: Bool) {
        AudioLog.info("interruption \(began ? "began" : "ended")")
        if began {
            isRunning = false
        } else {
            configureSession()
            startEngine(reason: "interruption ended")
        }
    }

    private func handleRouteChange(reason: UInt) {
        AudioLog.info("route change reason=\(reason)")
        if !engine.isRunning { startEngine(reason: "route change") }
    }

    private func handleConfigurationChange() {
        AudioLog.info("engine configuration change")
        if !engine.isRunning { startEngine(reason: "configuration change") }
    }

    private func rebuildAfterReset() {
        AudioLog.info("media services reset: rebuilding")
        engine.stop()
        engine = AVAudioEngine()
        graph = nil
        anchorHostTime = nil
        ambienceSlots = [(nil, 0), (nil, 0)]
        configureSession()
        buildGraph()
        startEngine(reason: "media reset")
    }

    // MARK: Buffers

    func install(_ id: SoundID, _ clip: AudioClip) {
        guard let buffer = AVAudioPCMBuffer.make(clip) else { return }
        sounds[id] = buffer
    }

    func install(_ stem: MusicStem, _ clip: AudioClip) {
        guard let buffer = AVAudioPCMBuffer.make(clip) else { return }
        stems[stem] = buffer
        startStem(stem)
    }

    func install(_ ambience: Ambience, _ clip: AudioClip) {
        guard let buffer = AVAudioPCMBuffer.make(clip) else { return }
        ambiences[ambience] = buffer
        if target.ambience == ambience { switchAmbience(to: ambience) }
    }

    func hasSound(_ id: SoundID) -> Bool { sounds[id] != nil }

    /// Renders everything not yet cached, off the main thread, most urgent first.
    func prepare(motifsFor suspects: [SuspectID]) {
        var soundIDs = SoundID.common + SoundID.motifs(for: suspects)
        soundIDs.removeAll { requested.contains($0.key) }
        let stemList = MusicStem.allCases.filter { !requested.contains("stem." + $0.rawValue) }
        let ambienceList = Ambience.allCases.filter { !requested.contains("ambience." + $0.rawValue) }
        for id in soundIDs { requested.insert(id.key) }
        for s in stemList { requested.insert("stem." + s.rawValue) }
        for a in ambienceList { requested.insert("ambience." + a.rawValue) }
        guard !soundIDs.isEmpty || !stemList.isEmpty || !ambienceList.isEmpty else { return }

        // Urgency: short effects first, then the stems and rooms heard right away, then stingers.
        let stingers = soundIDs.filter { $0.bus == .stinger }
        let effects = soundIDs.filter { $0.bus == .sfx }
        let firstStems: [MusicStem] = [.pad, .theme, .bass, .celesta]
        let stemOrder = stemList.sorted { (firstStems.firstIndex(of: $0) ?? 9) < (firstStems.firstIndex(of: $1) ?? 9) }
        var jobs: [RenderJob] = effects.map { .sound($0) }
        jobs += stemOrder.prefix { firstStems.contains($0) }.map { .stem($0) }
        jobs += ambienceList.map { .ambience($0) }
        jobs += stingers.map { .sound($0) }
        jobs += stemOrder.drop { firstStems.contains($0) }.map { .stem($0) }

        let queue = jobs
        let started = Date()
        let cache = AudioCache.standard
        // A few workers at utility priority, so synthesis never competes with the frame.
        let workers = max(1, min(3, ProcessInfo.processInfo.activeProcessorCount - 2))
        Task.detached(priority: .utility) { [weak self] in
            await withTaskGroup(of: RenderedItem.self) { group in
                var pending = queue[...]
                for _ in 0..<workers {
                    guard let job = pending.popFirst() else { break }
                    group.addTask { job.run(cache) }
                }
                for await item in group {
                    await self?.install(item)
                    if let job = pending.popFirst() { group.addTask { job.run(cache) } }
                }
            }
            let seconds = Date().timeIntervalSince(started)
            await AudioLog.info(String(format: "buffers ready in %.1f s (%d sounds, %d stems, %d ambiences, %d workers)",
                                       seconds, soundIDs.count, stemList.count, ambienceList.count, workers))
        }
    }

    private func install(_ item: RenderedItem) {
        switch item {
        case .sound(let id, let clip): install(id, clip)
        case .stem(let stem, let clip): install(stem, clip)
        case .ambience(let ambience, let clip): install(ambience, clip)
        }
    }

    // MARK: Stems

    private func nowHost() -> UInt64 { mach_absolute_time() }

    /// Starts a looping stem in phase with the shared anchor: if the loop is already running,
    /// play the rest of the current pass first, then loop the whole buffer.
    private func startStem(_ stem: MusicStem) {
        guard isRunning, let graph, let buffer = stems[stem], let player = graph.stemPlayers[stem] else { return }
        player.stop()
        let lead = AVAudioTime.hostTime(forSeconds: 0.08)
        let when = nowHost() + lead
        let sr = buffer.format.sampleRate
        let length = Double(buffer.frameLength)
        if anchorHostTime == nil { anchorHostTime = when }
        let elapsed = AVAudioTime.seconds(forHostTime: when - anchorHostTime!) * sr
        let position = AVAudioFrameCount(elapsed.truncatingRemainder(dividingBy: length))
        let start = AVAudioTime(hostTime: when)
        if position > 0, let rest = buffer.tail(from: position) {
            player.scheduleBuffer(rest, at: start, options: [], completionHandler: nil)
            player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        } else {
            player.scheduleBuffer(buffer, at: start, options: .loops, completionHandler: nil)
        }
        player.volume = stemGain[stem] ?? 0
        player.start()
    }

    private func resyncStems() {
        for stem in stems.keys { startStem(stem) }
    }

    // MARK: Ambience

    /// Crossfades to a new room tone on the idle player; the old one fades out in `step`.
    /// If the buffer is not rendered yet, nothing changes until `install` brings it.
    private func switchAmbience(to ambience: Ambience?) {
        let current = ambienceSlots[activeAmbienceSlot].ambience
        guard current != ambience, let ambience, let graph, let buffer = ambiences[ambience] else { return }
        let next = current == nil ? activeAmbienceSlot : 1 - activeAmbienceSlot
        let player = graph.ambiencePlayers[next]
        player.stop()
        player.volume = 0
        ambienceSlots[next] = (ambience, 0)
        if isRunning {
            player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            player.start()
        }
        activeAmbienceSlot = next
    }

    private func restartAmbience() {
        guard let graph else { return }
        for (k, slot) in ambienceSlots.enumerated() {
            guard let a = slot.ambience, let buffer = ambiences[a] else { continue }
            let player = graph.ambiencePlayers[k]
            player.stop()
            player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            player.volume = slot.gain
            player.start()
        }
    }

    // MARK: Mix

    func apply(_ mix: MusicMix) {
        if mix.stems != target.stems || mix.ambience != target.ambience || mix.duck != target.duck {
            AudioLog.info("mix " + mix.stems.filter { $0.value > 0 }.sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.key.rawValue)=\(String(format: "%.2f", $0.value))" }.joined(separator: " ")
                + " ambience=\(mix.ambience?.rawValue ?? "none") duck=\(mix.duck)")
        }
        target = mix
        if mix.ambience != ambienceSlots[activeAmbienceSlot].ambience { switchAmbience(to: mix.ambience) }
        let voice = murmurEnabled ? mix.murmurVoice : nil
        murmur.setVoice(pitch: voice.map(MurmurSynth.pitch(for:)), level: sfxVolume * 0.05)
        kickTicker()
    }

    func setVolumes(music: Float, sfx: Float, murmur enabled: Bool) {
        musicVolume = music
        sfxVolume = sfx
        murmurEnabled = enabled
        applyVolumes()
        apply(target)
    }

    private func applyVolumes() {
        guard let graph else { return }
        graph.musicBus.outputVolume = musicVolume
        graph.sfxMixer.outputVolume = sfxVolume
        graph.ambienceMixer.outputVolume = 0.6 * sfxVolume
    }

    /// Holds the stems down under a stinger.
    func duckForStinger(seconds: Double) {
        guard seconds > 0 else { return }
        stingerDuckUntil = max(stingerDuckUntil, ProcessInfo.processInfo.systemUptime + seconds)
        kickTicker()
    }

    private func kickTicker() {
        guard ticker == nil, isRunning else { return }
        ticker = Task { [weak self] in
            var last = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                let settled = self.step(dt: now - last, now: now)
                last = now
                if settled { self.ticker = nil; return }
            }
        }
    }

    /// One ramp step. Returns true when everything has reached its target.
    private func step(dt: Double, now: Double) -> Bool {
        guard let graph else { return true }
        var settled = true
        func approach(_ value: Float, _ goal: Float, _ tau: Double) -> Float {
            let k = Float(1 - exp(-dt / max(tau, 0.01)))
            let next = value + (goal - value) * k
            if abs(goal - next) < 0.002 { return goal }
            settled = false
            return next
        }
        for stem in MusicStem.allCases {
            let goal = target.gain(stem)
            let value = approach(stemGain[stem] ?? 0, goal, target.fade)
            stemGain[stem] = value
            graph.stemPlayers[stem]?.volume = value
        }
        let stingerDucking = now < stingerDuckUntil
        if stingerDucking { settled = false }
        let duckGoal: Float = (target.duck ? 0.5 : 1) * (stingerDucking ? 0.35 : 1)
        duckGain = approach(duckGain, duckGoal, duckGoal < duckGain ? 0.25 : 0.8)
        graph.stemMixer.outputVolume = duckGain
        let cutoffGoal = AudioGraph.cutoff(brightness: target.brightness)
        cutoff = approach(cutoff / 12_000, cutoffGoal / 12_000, 1.2) * 12_000
        graph.stemEQ.bands[0].frequency = cutoff
        for k in 0..<2 {
            let goal: Float = k == activeAmbienceSlot ? target.ambienceGain : 0
            let value = approach(ambienceSlots[k].gain, goal, 1.2)
            ambienceSlots[k].gain = value
            graph.ambiencePlayers[k].volume = value
            if value == 0, k != activeAmbienceSlot, ambienceSlots[k].ambience != nil {
                graph.ambiencePlayers[k].stop()
                ambienceSlots[k].ambience = nil
            }
        }
        return settled
    }

    // MARK: One-shots

    /// Plays a cached sound after `delay`. Returns false if the buffer is not ready (dropped).
    @discardableResult
    func play(_ scheduled: ScheduledSound) -> Bool {
        guard isRunning, let graph, let buffer = sounds[scheduled.sound] else { return false }
        let player: AVAudioPlayerNode
        switch scheduled.sound.bus {
        case .sfx:
            player = graph.sfxPlayers[nextSFX]
            nextSFX = (nextSFX + 1) % graph.sfxPlayers.count
        case .stinger:
            player = graph.stingerPlayers[nextStinger]
            nextStinger = (nextStinger + 1) % graph.stingerPlayers.count
        }
        player.stop()
        player.volume = scheduled.gain
        let when = AVAudioTime(hostTime: nowHost() + AVAudioTime.hostTime(forSeconds: 0.01 + scheduled.delay))
        player.scheduleBuffer(buffer, at: when, options: [], completionHandler: nil)
        player.start()
        return true
    }
}

private enum RenderJob: Sendable {
    case sound(SoundID)
    case stem(MusicStem)
    case ambience(Ambience)

    /// Loads from the disk cache, or synthesizes and stores.
    func run(_ cache: AudioCache?) -> RenderedItem {
        func cached(_ key: String, _ render: () -> AudioClip) -> AudioClip {
            cache?.clip(key, render: render) ?? render()
        }
        return switch self {
        case .sound(let id): .sound(id, cached(id.key) { SoundLibrary.render(id) })
        case .stem(let stem): .stem(stem, cached("stem." + stem.rawValue) { MusicStems.render(stem) })
        case .ambience(let a): .ambience(a, cached("ambience." + a.rawValue) { Ambiences.render(a) })
        }
    }
}

private enum RenderedItem: Sendable {
    case sound(SoundID, AudioClip)
    case stem(MusicStem, AudioClip)
    case ambience(Ambience, AudioClip)
}
