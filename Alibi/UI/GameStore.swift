import Foundation
import Observation

/// The single source of UI state. Views read it from the environment and call its methods;
/// it owns the engine state and talks to the AI layer only through `AIProvider`.
@MainActor @Observable
final class GameStore {
    enum Phase: Hashable, Sendable { case home, briefing, investigation, verdict }
    enum BoardTab: Hashable, Sendable { case talk, notebook, people }
    enum CaseError: Error, Equatable { case noDiorama(String) }

    static let draftLimit = 200
    static let theoryLimit = 200
    static let citeRange = 1...4

    // MARK: Published state (PLAN 8 signature)

    private(set) var mode: AIMode
    private(set) var caseFile: CaseFile?
    private(set) var state: GameState?
    /// Cumulative partial reply for `answeringSuspect`.
    private(set) var streamingText: String?
    private(set) var isAnswering = false
    var selectedSuspect: SuspectID?
    var draft: String = "" {
        didSet {
            if draft.count > Self.draftLimit { draft = String(draft.prefix(Self.draftLimit)) }
        }
    }

    // MARK: Additions

    private(set) var phase: Phase = .home
    var boardTab: BoardTab = .people
    private(set) var answeringSuspect: SuspectID?
    /// The move being answered; recorded in `GameState` only when the reply completes.
    private(set) var pendingMove: PlayerMove?
    private(set) var isJudging = false
    private(set) var lastFinding: ContradictionFinding?
    private(set) var lastAccusation: Accusation?
    private(set) var deflectionStreak: [SuspectID: Int] = [:]

    /// Pressure and rapport per suspect (Features/Pressure). Changes voice and posture, never disclosure.
    let pressure: PressureTracker

    /// The in-flight turn. Internal so tests can await it.
    var activeTurn: Task<Void, Never>?

    // MARK: Scene state (PLAN-3D 7.1)

    /// The evidence whose close-up is open. Examining never collects; `take(_:)` does.
    private(set) var examining: EvidenceID?
    private(set) var focusedRoom: RoomID?
    private(set) var revealBeat: RevealBeat?
    /// True once the last reveal beat has played (or was skipped); the verdict panel shows then.
    private(set) var isRevealComplete = false
    /// The accusation sheet is open: the scene shows the lineup.
    var accusationOpen = false {
        didSet {
            if !accusationOpen, !isJudging, state?.verdict == nil {
                accusationCulprit = nil
                accusationCited = []
                accusationTheory = ""
            }
        }
    }
    /// The culprit picked in the accusation sheet (or by tapping a figure in the lineup).
    var accusationCulprit: SuspectID?
    /// Notebook entries cited in the open accusation sheet, and its theory. Kept here, not in the sheet,
    /// so a fold, rotation or size-class change that re-hosts the sheet does not lose them.
    var accusationCited: [UUID] = []
    var accusationTheory = ""
    /// Height of the open accusation sheet, so the lineup is framed above it.
    var accusationSheetHeight: CGFloat = 0
    /// Where things stand in the diorama, from the scene blueprint. Used to step back to a room.
    var sceneLayout: SceneLayout?
    /// Advances the reveal beats. Internal so tests can await it.
    var revealTask: Task<Void, Never>?
    /// Overheard conversations between neighbouring suspects; nil when the feature is off.
    var overheard: OverheardDesk?
    /// One generation at a time: background talk yields to suspect turns and the judge.
    let generations = GenerationLane()
    /// The models of features that live beside the store (PLAN-GAME 8.2 seams). They hear `emit(_:)`.
    let features = FeatureHub()
    let revealBeatDuration: Duration

    // MARK: Private

    private let provider: any AIProvider
    private let repository: CaseRepository
    private(set) var minds: [SuspectID: SuspectMind] = [:]
    private var interrogators: [SuspectID: any Interrogating] = [:]
    private var judge: (any Judging)?
    private var turnID = UUID()

    init(provider: any AIProvider, repository: CaseRepository, revealBeatDuration: Duration = .seconds(2.6)) {
        self.provider = provider
        self.repository = repository
        self.mode = provider.mode
        self.revealBeatDuration = revealBeatDuration
        self.pressure = PressureTracker(provider: provider)
    }

    // MARK: Case lifecycle

    /// Every bundled case in campaign order (`meta.order`, then ID), playable or not.
    func catalogCases() -> [CaseFile] {
        repository.availableCaseIDs().compactMap { try? repository.loadCase(id: $0) }
            .sorted { ($0.meta.order, $0.id) < ($1.meta.order, $1.id) }
    }

    /// Playable cases in campaign order: only those whose diorama exists, so a case never opens into another
    /// case's scene. Cases without one stay hidden until their diorama lands.
    func availableCases() -> [CaseFile] {
        catalogCases().filter { DioramaCatalog.hasDiorama($0.id) }
    }

    func startCase(id: String) throws {
        guard DioramaCatalog.hasDiorama(id) else { throw CaseError.noDiorama(id) }
        start(try repository.loadCase(id: id))
    }

    /// Tells every feature what happened. CORE emits each event exactly once per cause.
    func emit(_ event: GameEvent) {
        features.handle(event, store: self)
    }

    func start(_ caseFile: CaseFile) {
        cancelTurn()
        self.caseFile = caseFile
        state = GameState(caseFile: caseFile)
        minds = Dictionary(uniqueKeysWithValues: caseFile.suspects.map {
            ($0.id, SuspectMind(suspect: $0, caseFile: caseFile))
        })
        interrogators = [:]
        judge = provider.makeJudge(for: caseFile)
        selectedSuspect = nil
        draft = ""
        boardTab = .people
        clearScene()
        isJudging = false
        lastFinding = nil
        lastAccusation = nil
        deflectionStreak = [:]
        overheard?.reset()
        pressure.reset()
        phase = .briefing
    }

    func beginInvestigation() {
        guard state != nil, phase == .briefing else { return }
        phase = .investigation
    }

    /// Returns to the briefing text without losing progress.
    func reviewBriefing() {
        guard phase == .investigation else { return }
        phase = .briefing
    }

    func restart() {
        cancelTurn()
        caseFile = nil
        state = nil
        minds = [:]
        interrogators = [:]
        judge = nil
        selectedSuspect = nil
        draft = ""
        boardTab = .people
        clearScene()
        isJudging = false
        lastFinding = nil
        lastAccusation = nil
        deflectionStreak = [:]
        overheard?.reset()
        pressure.reset()
        phase = .home
    }

    // MARK: Selection

    func select(_ suspect: SuspectID) {
        guard let caseFile, caseFile.suspects.contains(where: { $0.id == suspect }) else { return }
        if isAnswering, answeringSuspect != suspect { withdrawTurn() }
        selectedSuspect = suspect
        examining = nil
        if let room = sceneLayout?.suspectRoom[suspect] { focusedRoom = room }
        boardTab = .talk
        let interrogator = interrogator(for: suspect)
        Task { await interrogator?.prewarm() }
        pressure.prewarm()
    }

    // MARK: Moves

    var canSendMove: Bool {
        guard phase == .investigation, let suspect = selectedSuspect, let state else { return false }
        return !isAnswering && !isJudging && state.verdict == nil && state.canAsk(suspect)
    }

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSendMove, !text.isEmpty, let suspect = selectedSuspect else { return }
        draft = ""
        run(.question(text), with: suspect)
    }

    func present(_ entry: NotebookEntry) {
        guard canSendMove, let suspect = selectedSuspect, let state else { return }
        let proofs = state.proof(for: entry)
        guard let proof = preferredProof(from: proofs, for: suspect) else { return }
        let comment = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        run(.present(proof, title: presentationTitle(for: entry), comment: comment.isEmpty ? nil : comment),
            with: suspect)
    }

    func pin(messageID: UUID) {
        _ = state?.pin(messageID: messageID)
    }

    /// Records an inner monologue hint in the game state. Nil when none are left or the case is closed.
    func takeHint(_ strength: HintStrength) -> Int? {
        state?.takeHint(strength)
    }

    /// Adds a line overheard between two suspects to the notebook. Its claims come from the engine.
    func noteOverheard(_ statement: Statement) {
        guard state?.verdict == nil else { return }
        _ = state?.note(statement)
    }

    func compare(_ a: NotebookEntry, _ b: NotebookEntry) async {
        guard a.id != b.id, !isJudging, !isAnswering, let judge,
              case .statement(let sa) = a.content, case .statement(let sb) = b.content,
              state?.verdict == nil
        else { return }
        generations.preemptBackground()
        isJudging = true
        defer { isJudging = false }
        let finding = await judge.compare(sa, sb)
        guard state != nil else { return }
        lastFinding = finding
        if finding.relation == .contradict, !hasContradiction(a.id, b.id) {
            state?.addContradiction(finding, a: a.id, b: b.id)
        }
    }

    func clearFinding() { lastFinding = nil }

    func prewarmJudge() {
        guard let judge else { return }
        Task { await judge.prewarm() }
    }

    func accuse(_ accusation: Accusation) async {
        guard let caseFile, let judge, state?.verdict == nil, !isJudging,
              Self.citeRange.contains(accusation.cited.count)
        else { return }
        cancelTurn()
        generations.preemptBackground()
        examining = nil
        accusationCulprit = accusation.culprit
        isJudging = true
        defer { isJudging = false }
        var accusation = accusation
        accusation.theory = String(accusation.theory.prefix(Self.theoryLimit))
        let rules = VerdictRules(caseFile: caseFile).evaluate(accusation)
        let verdict = await judge.verdict(for: accusation, rules: rules)
        guard state != nil, self.caseFile?.id == caseFile.id else { return }
        state?.close(with: verdict)
        lastAccusation = accusation
        accusationOpen = false
        phase = .verdict
        startReveal()
    }

    // MARK: Scene

    /// Push in to a room. Clears the suspect and the close-up; a streaming reply still lands.
    func focusRoom(_ room: RoomID) {
        guard phase == .investigation else { return }
        selectedSuspect = nil
        examining = nil
        focusedRoom = room
    }

    /// Opens the close-up of a piece of evidence. Does not collect it (product decision 8.4.2).
    func examine(_ evidence: EvidenceID) {
        guard phase == .investigation, state?.verdict == nil,
              caseFile?.evidence.contains(where: { $0.id == evidence }) == true
        else { return }
        selectedSuspect = nil
        examining = evidence
        if let room = sceneLayout?.evidenceRoom[evidence] { focusedRoom = room }
    }

    /// Adds the evidence to the notebook. A second take is a no-op.
    func take(_ evidence: EvidenceID) {
        guard phase == .investigation, state?.verdict == nil,
              caseFile?.evidence.contains(where: { $0.id == evidence }) == true
        else { return }
        _ = state?.collect(evidence)
    }

    func dismissExamine() {
        examining = nil
    }

    /// One level out: evidence -> room, suspect -> room, room -> overview. Skips the reveal.
    func stepBack() {
        switch phase {
        case .verdict:
            skipReveal()
        case .investigation:
            if examining != nil {
                dismissExamine()
            } else if selectedSuspect != nil {
                selectedSuspect = nil
            } else {
                focusedRoom = nil
            }
        case .home, .briefing:
            break
        }
    }

    var canStepBack: Bool {
        phase == .investigation && (examining != nil || selectedSuspect != nil || focusedRoom != nil)
    }

    func skipReveal() {
        guard phase == .verdict, !isRevealComplete else { return }
        revealTask?.cancel()
        revealTask = nil
        revealBeat = .restored
        isRevealComplete = true
    }

    private func startReveal() {
        revealTask?.cancel()
        revealBeat = .accused
        isRevealComplete = false
        let step = revealBeatDuration
        revealTask = Task { [weak self] in
            for beat in RevealBeat.allCases.dropFirst() {
                try? await Task.sleep(for: step)
                guard let self, !Task.isCancelled, self.phase == .verdict else { return }
                self.revealBeat = beat
            }
            try? await Task.sleep(for: step)
            guard let self, !Task.isCancelled, self.phase == .verdict else { return }
            self.isRevealComplete = true
            self.revealTask = nil
        }
    }

    private func clearScene() {
        revealTask?.cancel()
        revealTask = nil
        examining = nil
        focusedRoom = nil
        revealBeat = nil
        isRevealComplete = false
        accusationOpen = false
        accusationCulprit = nil
        accusationCited = []
        accusationTheory = ""
    }

    // MARK: Turn pipeline

    private func interrogator(for suspect: SuspectID) -> (any Interrogating)? {
        if let existing = interrogators[suspect] { return existing }
        guard let caseFile, let mind = minds[suspect],
              let profile = caseFile.suspects.first(where: { $0.id == suspect })
        else { return nil }
        let made = provider.makeInterrogator(for: profile, mind: mind, in: caseFile)
        interrogators[suspect] = made
        return made
    }

    private func run(_ move: PlayerMove, with suspect: SuspectID) {
        guard let interrogator = interrogator(for: suspect) else { return }
        generations.preemptBackground()
        let id = UUID()
        turnID = id
        pendingMove = move
        answeringSuspect = suspect
        isAnswering = true
        streamingText = ""
        let pressure = pressure
        activeTurn = Task { [weak self] in
            // Read the tone and set the voice first; the engine still decides what is disclosed.
            let reading = await pressure.read(move, for: suspect)
            guard self?.turnID == id, !Task.isCancelled else { return }
            await pressure.begin(reading, interrogator: interrogator)
            let stream = interrogator.ask(move)
            do {
                for try await event in stream {
                    guard let self, self.turnID == id else { return }
                    switch event {
                    case .partial(let text):
                        self.streamingText = text
                    case .final(let reply):
                        self.complete(move, reply: reply, from: suspect)
                    }
                }
            } catch {
                // Cancellation or an unexpected failure: the turn is discarded and refunded.
            }
            self?.finishTurn(id)
        }
    }

    private func complete(_ move: PlayerMove, reply: SuspectReply, from suspect: SuspectID) {
        guard state != nil else { return }
        _ = state?.recordPlayerMove(move, to: suspect)
        state?.recordReply(reply, from: suspect)
        pressure.commit(move, reply: reply, from: suspect)
        switch reply.origin {
        case .fallback(.guardrail), .fallback(.refusal):
            deflectionStreak[suspect, default: 0] += 1
        default:
            deflectionStreak[suspect] = 0
        }
        // The reply is recorded; drop the in-flight view of it immediately.
        pendingMove = nil
        streamingText = nil
    }

    private func finishTurn(_ id: UUID) {
        guard turnID == id else { return }
        clearTurn()
    }

    /// Switching suspects mid-answer: the question was never recorded, so it is refunded; its text goes
    /// back into the field so it is not lost.
    private func withdrawTurn() {
        if case .question(let text)? = pendingMove, draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draft = text
        } else if case .present(_, _, let comment?)? = pendingMove, draft.isEmpty {
            draft = comment
        }
        cancelTurn()
    }

    private func cancelTurn() {
        turnID = UUID()
        activeTurn?.cancel()
        clearTurn()
    }

    private func clearTurn() {
        pressure.discard()
        activeTurn = nil
        pendingMove = nil
        streamingText = nil
        answeringSuspect = nil
        isAnswering = false
    }

    // MARK: Helpers

    /// A statement expands to several claims; present the one this suspect's story can react to.
    private func preferredProof(from proofs: [Proof], for suspect: SuspectID) -> Proof? {
        guard let profile = caseFile?.suspects.first(where: { $0.id == suspect }) else { return proofs.first }
        let reactive = Set(profile.memories.flatMap { memory -> [Proof] in
            switch memory.policy {
            case .truthful: []
            case .lie(_, _, let brokenBy): brokenBy
            case .withhold(_, _, let unlockedBy): unlockedBy
            }
        })
        return proofs.first(where: reactive.contains) ?? proofs.first
    }

    private func hasContradiction(_ a: UUID, _ b: UUID) -> Bool {
        state?.notebook.contains { entry in
            if case .contradiction(let x, let y, _) = entry.content {
                return Set([x, y]) == Set([a, b])
            }
            return false
        } ?? false
    }
}
