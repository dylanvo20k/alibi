import Foundation
import Observation

/// Feature switch. On by default; `-AlibiFeatureoverheard NO` turns it off.
enum OverheardFeature {
    static let launchArgument = "-AlibiFeatureoverheard"

    static func isEnabled(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard let index = arguments.lastIndex(of: launchArgument) else { return true }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return true }
        return !["no", "false", "0"].contains(arguments[valueIndex].lowercased())
    }
}

/// Overheard conversations: while the detective questions one suspect, two others in neighbouring rooms
/// talk, and the player can listen in. The planner (Engine) decides when and what; the eavesdropper (AI)
/// performs it; this desk holds what was heard and lets the player note lines as statements.
@MainActor @Observable
final class OverheardDesk {
    private(set) var history: [OverheardRecord] = []
    /// The beat being spoken and its text so far, while a conversation plays.
    private(set) var speakingBeat: Int?
    private(set) var partialText = ""
    private(set) var isListening = false
    /// Lines whose claims the player had not heard anywhere before.
    private(set) var newLeads: Set<UUID> = []
    var isPresented = false {
        didSet { if !isPresented { stop() } }
    }

    private let makeEavesdropper: @MainActor (CaseFile) -> any Eavesdropping
    @ObservationIgnored private var eavesdropper: (caseID: String, value: any Eavesdropping)?
    @ObservationIgnored private var cachedPairs: (layout: SceneLayout, pairs: [SuspectPair])?
    @ObservationIgnored var task: Task<Void, Never>?
    /// The claim on the store's generation lane while a conversation runs.
    @ObservationIgnored private var lane: (lane: GenerationLane, id: UUID)?

    init(makeEavesdropper: @escaping @MainActor (CaseFile) -> any Eavesdropping) {
        self.makeEavesdropper = makeEavesdropper
    }

    // MARK: Availability

    func pairs(in store: GameStore) -> [SuspectPair] {
        guard let layout = store.sceneLayout, let caseFile = store.caseFile else { return [] }
        if let cachedPairs, cachedPairs.layout == layout { return cachedPairs.pairs }
        let pairs = RoomAdjacency.neighbouringSuspects(in: layout, order: caseFile.suspects.map(\.id))
        cachedPairs = (layout, pairs)
        return pairs
    }

    func planner(in store: GameStore) -> OverheardPlanner? {
        guard let caseFile = store.caseFile else { return nil }
        return OverheardPlanner(caseFile: caseFile, pairs: pairs(in: store))
    }

    /// The conversation waiting to be overheard, if any.
    func cue(in store: GameStore) -> OverheardCue? {
        guard store.phase == .investigation, let state = store.state, state.verdict == nil,
              !isListening, !store.features.faceToFace.isPlaying, let planner = planner(in: store)
        else { return nil }
        return planner.nextCue(transcripts: state.transcripts, history: history, busy: store.selectedSuspect)
    }

    var latest: OverheardRecord? { history.last }

    // MARK: Listening

    /// Starts the waiting conversation and shows it. Its generations go through the store's serial lane:
    /// it does nothing while a suspect is answering or the judge is weighing, and a new question or
    /// verdict stops it (what was heard so far stays).
    func listen(in store: GameStore) {
        guard let cue = cue(in: store), let caseFile = store.caseFile,
              let state = store.state, let planner = planner(in: store),
              let claim = store.generations.beginBackground(foregroundBusy: store.isAnswering || store.isJudging,
                                                            preempt: { [weak self] in self?.stop() })
        else { return }
        lane = (store.generations, claim)
        let heard = planner.heardMemories(transcripts: state.transcripts, history: history)
        let minds = cue.pair.members.compactMap { store.minds[$0] }
        let memories = caseFile.suspects.filter { cue.pair.contains($0.id) }.flatMap(\.memories).map(\.id)
        let eavesdropper = eavesdropper(for: caseFile)
        let counts = OverheardPlanner.replyCounts(state.transcripts)
        let closerIndex = history.count
        isListening = true
        speakingBeat = 0
        partialText = ""
        isPresented = true
        task = Task { [weak self] in
            var disclosed = Set<MemoryID>()
            for mind in minds {
                for memory in memories where await mind.isDisclosed(memory) { disclosed.insert(memory) }
            }
            guard let self, !Task.isCancelled else { return }
            let plan = planner.plan(for: cue, disclosed: disclosed, closerIndex: closerIndex)
            self.history.append(OverheardRecord(plan: plan, repliesAtStart: counts))
            let index = self.history.count - 1
            do {
                for try await event in eavesdropper.perform(plan) {
                    guard !Task.isCancelled, index < self.history.count, self.history[index].id == plan.id else { return }
                    switch event {
                    case .partial(let beat, let text):
                        self.speakingBeat = beat
                        self.partialText = text
                    case .line(let beat, let line):
                        self.history[index].lines.append(line)
                        if line.claims.contains(where: { $0.memoryID.map { !heard.contains($0) } ?? false }) {
                            self.newLeads.insert(line.id)
                        }
                        self.speakingBeat = beat + 1 < plan.beats.count ? beat + 1 : nil
                        self.partialText = ""
                    }
                }
            } catch {
                // Cancelled: what was heard so far stays in the record.
            }
            // A stopped conversation was already finished; never finish a newer one.
            if self.lane?.id == claim { self.finish() }
        }
    }

    func stop() {
        task?.cancel()
        finish()
    }

    func reset() {
        task?.cancel()
        finish()
        history = []
        newLeads = []
        eavesdropper = nil
        if isPresented { isPresented = false }
    }

    private func finish() {
        if let lane { lane.lane.end(lane.id) }
        lane = nil
        task = nil
        speakingBeat = nil
        partialText = ""
        isListening = false
    }

    private func eavesdropper(for caseFile: CaseFile) -> any Eavesdropping {
        if let eavesdropper, eavesdropper.caseID == caseFile.id { return eavesdropper.value }
        let made = makeEavesdropper(caseFile)
        eavesdropper = (caseFile.id, made)
        return made
    }

    // MARK: Notebook

    func canNote(_ line: OverheardLine, in store: GameStore) -> Bool {
        !line.claims.isEmpty && store.state?.verdict == nil && !isNoted(line, in: store)
    }

    func isNoted(_ line: OverheardLine, in store: GameStore) -> Bool {
        store.notebook.contains { entry in
            if case .statement(let s) = entry.content { return s.id == line.id }
            return false
        }
    }

    func note(_ line: OverheardLine, in store: GameStore) {
        guard canNote(line, in: store) else { return }
        store.noteOverheard(Statement(id: line.id, suspect: line.speaker, text: line.text, claims: line.claims))
    }

    // MARK: Scene

    /// The snapshot with the conversation acted out while it plays.
    func staged(_ snapshot: SceneSnapshot, in store: GameStore) -> SceneSnapshot {
        guard isListening, let record = latest, let beatIndex = speakingBeat,
              beatIndex < record.plan.beats.count
        else { return snapshot }
        let beat = record.plan.beats[beatIndex]
        let words = partialText.split(whereSeparator: \.isWhitespace).count
        return OverheardStaging.stage(snapshot, cue: .init(speaker: beat.speaker, listener: beat.listener, words: words,
                                                           room: store.sceneLayout?.suspectRoom[beat.speaker]))
    }
}
