// UI/FaceToFace/FaceToFaceModel.swift
// SF2 Face to Face: the confrontation in progress (host, visitor, stage of the scene) and the ones played.
// Owned by INT.
//
// A confrontation is the store's ordinary `present` of a statement to another suspect, with staging: the
// visitor crosses the diorama while the host answers, the caught beat waits for the visitor, the visitor
// says one line if the story broke, and goes home. The engine decides everything; this model only times
// the scene and speaks the aside, which is never recorded in the game state.
import Foundation
import Observation

@MainActor @Observable final class FaceToFaceModel: GameFeature {
    static let saveKey = "faceToFace"

    /// How long each part of the play lasts. Tests use `.instant`.
    struct Timing: Sendable {
        var crossing: Duration = .seconds(1.7)
        var reducedCrossing: Duration = .seconds(0.5)
        var caughtBeat: Duration = .seconds(1.3)
        var held: Duration = .seconds(1.4)
        var readBase: Duration = .seconds(1.1)
        var readPerWord: Duration = .milliseconds(280)
        var readCap: Duration = .seconds(5)
        /// A trip longer than `crossing` (a wide building) is waited out in full.
        var followsTrip = true

        static let standard = Timing()
        static let instant = Timing(crossing: .zero, reducedCrossing: .zero, caughtBeat: .zero, held: .zero,
                                    readBase: .zero, readPerWord: .zero, readCap: .zero,
                                    followsTrip: false)

        func reading(_ text: String) -> Duration {
            let words = text.split(whereSeparator: \.isWhitespace).count
            return min(readBase + readPerWord * words, readCap)
        }
    }

    struct Confrontation: Identifiable, Hashable, Sendable {
        let id: UUID
        var host: SuspectID
        var visitor: SuspectID
        var entryID: UUID
        var stage: FaceToFaceStage = .crossing
        /// The claim presented, once the host's reply is recorded.
        var claim: ClaimID?
        var outcome: FaceToFaceRules.Outcome?
        /// The visitor's line so far (empty unless the story broke).
        var aside = ""
        var asideOrigin: ReplyOrigin?
    }

    /// A confrontation that played. Saved with the game.
    struct Record: Codable, Hashable, Sendable {
        var host: SuspectID
        var visitor: SuspectID
        var claim: ClaimID?
        var outcome: FaceToFaceRules.Outcome
        var aside: String?
    }

    private(set) var current: Confrontation?
    private(set) var history: [Record] = []

    @ObservationIgnored var timing = Timing.standard
    /// Picks the aside's speaker for a case: the live model in the live edition, the authored line otherwise.
    @ObservationIgnored var makeAside: @MainActor (CaseFile, AIMode) -> any AsideSpeaking = { caseFile, mode in
        mode == .live ? LiveAside.make(for: caseFile) : ScriptedAside()
    }
    @ObservationIgnored private var speaker: (caseID: String, value: any AsideSpeaking)?
    /// The confrontation's script. Internal so tests can await it.
    @ObservationIgnored private(set) var task: Task<Void, Never>?

    var isPlaying: Bool { current != nil }

    // MARK: Choosing

    /// Everyone this entry's speaker could be brought to, with whether each can still be asked.
    func hosts(for entry: NotebookEntry, in store: GameStore) -> [FaceToFaceRules.Host] {
        FaceToFaceRules.hosts(for: entry, caseFile: store.caseFile, state: store.state)
    }

    func isBusy(in store: GameStore) -> Bool {
        current != nil || store.isAnswering || store.isJudging || store.phase != .investigation
            || store.accusationOpen
    }

    func canConfront(_ host: SuspectID, with entry: NotebookEntry, in store: GameStore) -> Bool {
        FaceToFaceRules.canConfront(host, with: entry, caseFile: store.caseFile, state: store.state,
                                    busy: isBusy(in: store))
    }

    // MARK: Playing

    /// Puts the statement to `host` with its speaker standing beside them. Returns false when it cannot be
    /// played (nothing changes then). Costs the host one question, as any presentation does.
    @discardableResult
    func confront(_ host: SuspectID, with entry: NotebookEntry, in store: GameStore, reduceMotion: Bool = false) -> Bool {
        guard canConfront(host, with: entry, in: store), let visitor = FaceToFaceRules.visitor(of: entry),
              let caseID = store.caseFile?.id
        else { return false }
        store.select(host)
        let presentedAt = store.transcript(for: host).count
        store.pressure.stageConfrontation(host: host, visitor: visitor)
        store.present(entry)
        guard store.isAnswering, store.answeringSuspect == host else {
            store.pressure.cancelConfrontation()
            return false
        }
        let confrontation = Confrontation(id: UUID(), host: host, visitor: visitor, entryID: entry.id)
        current = confrontation
        var crossing = reduceMotion ? timing.reducedCrossing : timing.crossing
        if !reduceMotion, timing.followsTrip, let layout = store.sceneLayout,
           let trip = FaceToFaceStaging.tripDuration(of: visitor, to: host, in: layout) {
            crossing = max(crossing, .milliseconds(Int(trip * 1000) + 100))
        }
        task = Task { [weak self] in
            await self?.play(confrontation.id, store: store, caseID: caseID, presentedAt: presentedAt,
                             crossing: crossing)
        }
        return true
    }

    /// Drops any confrontation at once (a new case, a restart). The visitor snaps home with the next snapshot.
    func reset() {
        task?.cancel()
        task = nil
        current = nil
    }

    private func play(_ id: UUID, store: GameStore, caseID: String, presentedAt: Int, crossing: Duration) async {
        guard await hold(crossing, id, store, caseID) else { return }
        current?.stage = .facing
        await store.activeTurn?.value
        guard let host = current?.host, isLive(id, store, caseID) else { return abandon(id) }
        let (outcome, claim) = FaceToFaceRules.outcome(in: store.transcript(for: host), presentedAt: presentedAt)
        current?.outcome = outcome
        current?.claim = claim

        switch outcome {
        case .broke:
            guard await hold(timing.caughtBeat, id, store, caseID) else { return }
            current?.stage = .aside
            await speakAside(id, store: store, caseID: caseID)
            guard isLive(id, store, caseID) else { return abandon(id) }
            guard await hold(timing.reading(current?.aside ?? ""), id, store, caseID) else { return }
        case .held:
            guard await hold(timing.held, id, store, caseID) else { return }
        case .cancelled:
            break
        }

        guard let finished = current, finished.id == id else { return }
        history.append(Record(host: finished.host, visitor: finished.visitor, claim: finished.claim,
                              outcome: outcome, aside: finished.aside.isEmpty ? nil : finished.aside))
        current?.stage = .returning
        try? await Task.sleep(for: crossing)
        if current?.id == id { current = nil }
        task = nil
    }

    private func speakAside(_ id: UUID, store: GameStore, caseID: String) async {
        guard let current, let caseFile = store.caseFile, let claimID = current.claim,
              let claim = caseFile.claim(withID: claimID),
              let visitor = store.suspect(current.visitor), let host = store.suspect(current.host)
        else { return }
        let request = AsideRequest(visitor: visitor, host: host, claim: claim,
                                   stance: store.pressure.stance(for: current.visitor))
        store.generations.preemptBackground()
        do {
            for try await event in aside(for: caseFile, mode: store.mode).aside(request) {
                guard self.current?.id == id, isLive(id, store, caseID) else { return }
                switch event {
                case .partial(let text):
                    self.current?.aside = text
                case .final(let reply):
                    self.current?.aside = reply.text
                    self.current?.asideOrigin = reply.origin
                }
            }
        } catch {
            // Cancelled: the confrontation was dropped.
        }
    }

    private func aside(for caseFile: CaseFile, mode: AIMode) -> any AsideSpeaking {
        if let speaker, speaker.caseID == caseFile.id { return speaker.value }
        let made = makeAside(caseFile, mode)
        speaker = (caseFile.id, made)
        return made
    }

    /// Waits, then reports whether this confrontation should go on.
    private func hold(_ duration: Duration, _ id: UUID, _ store: GameStore, _ caseID: String) async -> Bool {
        if duration > .zero { try? await Task.sleep(for: duration) } else { await Task.yield() }
        guard isLive(id, store, caseID) else {
            abandon(id)
            return false
        }
        return true
    }

    private func isLive(_ id: UUID, _ store: GameStore, _ caseID: String) -> Bool {
        !Task.isCancelled && current?.id == id && store.caseFile?.id == caseID
            && store.phase == .investigation && !store.accusationOpen && store.state?.verdict == nil
    }

    private func abandon(_ id: UUID) {
        guard current?.id == id else { return }
        current = nil
        task = nil
    }

    // MARK: GameFeature

    func handle(_ event: GameEvent, store: GameStore) {
        switch event {
        case .caseStarted, .caseResumed:
            reset()
            history = []
        case .phaseChanged, .accusationSubmitted:
            if store.phase != .investigation || store.accusationOpen { reset() }
        default:
            break
        }
    }

    func contribute(to input: inout SceneInput, store: GameStore) {
        guard let current else { return }
        input.features.faceToFace = FaceToFaceSceneInput(
            host: current.host, visitor: current.visitor, stage: current.stage,
            asideWords: current.aside.split(whereSeparator: \.isWhitespace).count)
    }

    func encode() -> Data? {
        history.isEmpty ? nil : try? JSONEncoder().encode(history)
    }

    func restore(from data: Data?) {
        reset()
        history = data.flatMap { try? JSONDecoder().decode([Record].self, from: $0) } ?? []
    }
}
