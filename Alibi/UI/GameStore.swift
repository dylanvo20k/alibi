import Foundation
import Observation

/// The single source of UI state. Views read it from the environment and call its methods;
/// it owns the engine state and talks to the AI layer only through `AIProvider`.
///
/// Split by concern: this file holds the state, a case's moves and the turn pipeline; `+Campaign` the
/// campaign (play, resume, results, reopen); `+Saving` autosave and resume; `+Lifecycle` the app's
/// lifecycle and the provider upgrade; `+Scene` the bridge to the diorama.
@MainActor @Observable
final class GameStore {
    /// Where the player is. `title` and `cabinet` are outside a case (PLAN-GAME 1.1).
    enum Phase: Hashable, Sendable {
        case title, cabinet, briefing, investigation, verdict

        /// No case is open: the title screen or the case select.
        var isOutsideCase: Bool { self == .title || self == .cabinet }
    }
    enum BoardTab: Hashable, Sendable { case talk, notebook, people }
    enum CaseError: Error, Equatable {
        case noDiorama(String)
        case locked(String)
        case unknown(String)
        /// Modifiers are for replaying a case already closed.
        case modifiersLocked(String)
        case noSave
    }

    static let draftLimit = 200
    static let theoryLimit = 200
    static let citeRange = 1...4

    // MARK: Published state (PLAN 8 signature)

    internal(set) var mode: AIMode
    internal(set) var caseFile: CaseFile?
    internal(set) var state: GameState?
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

    /// Every change is announced once as `phaseChanged`.
    internal(set) var phase: Phase = .title {
        didSet { if phase != oldValue { emit(.phaseChanged) } }
    }
    var boardTab: BoardTab = .people
    private(set) var answeringSuspect: SuspectID?
    /// The move being answered; recorded in `GameState` only when the reply completes.
    private(set) var pendingMove: PlayerMove?
    private(set) var isJudging = false
    private(set) var lastFinding: ContradictionFinding?
    internal(set) var lastAccusation: Accusation?
    private(set) var deflectionStreak: [SuspectID: Int] = [:]

    /// Pressure and rapport per suspect (Features/Pressure). Changes voice and posture, never disclosure.
    internal(set) var pressure: PressureTracker

    /// The in-flight turn. Internal so tests can await it.
    var activeTurn: Task<Void, Never>?

    // MARK: Campaign (PLAN-GAME 8.2, store surface)

    /// Every bundled case in campaign order, playable or not.
    internal(set) var catalog: [CaseFile] = []
    internal(set) var progress: ProgressState
    /// The case the cabinet's pager shows.
    internal(set) var browsingCaseID: String?
    /// The result of the case closed last; the results screen reads it.
    internal(set) var lastResult: CaseResult?
    internal(set) var activeWing: WingID?
    /// Containers standing open in the diorama.
    internal(set) var opened: Set<String> = []
    /// A wrong culprit was named and the player has not yet chosen to reopen or see the solution (D4).
    internal(set) var pendingWrongVerdict = false
    /// The app is inactive or in the background: the stage is frozen and nothing generates.
    internal(set) var isSuspended = false
    /// One line about saving trouble (a full disk), or nil.
    internal(set) var saveNotice: String?
    /// Reopened, modifiers, solution shown: what this game carries besides `GameState`.
    internal(set) var record = PlayRecord()
    /// What the save of each campaign case looks like, for the cards and Continue.
    internal(set) var saveStatuses: [String: SaveStatus] = [:]
    /// True while a cold case (SF5) is being played; it is never saved or counted in progress.
    internal(set) var isGeneratedCase = false
    /// The diorama of the cold case being played.
    internal(set) var generatedDiorama: DioramaSpec?

    var modifiers: CaseModifiers { record.modifiers }
    /// Hints may be taken in this game (the Alone modifier turns them off).
    var hintsAllowed: Bool { !record.modifiers.contains(.alone) }

    /// Settings (PLAN-GAME 1.5), persisted by `settingsStore`.
    var settings: GameSettings {
        get { settingsStore.value }
        set { settingsStore.value = newValue }
    }
    let settingsStore: SettingsStore

    // MARK: Scene state (PLAN-3D 7.1)

    /// The evidence whose close-up is open. Examining never collects; `take(_:)` does.
    internal(set) var examining: EvidenceID?
    /// The last torn item that became whole in this sitting (D33): the piece that completed it, the item, and
    /// the item's new notebook entry. Nil until a last piece is taken, and after a resume.
    internal(set) var lastJoin: PieceFind?
    internal(set) var focusedRoom: RoomID?
    internal(set) var revealBeat: RevealBeat?
    /// True once the last reveal beat has played (or was skipped); the verdict panel shows then.
    internal(set) var isRevealComplete = false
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
    let features: FeatureHub
    let revealBeatDuration: Duration
    /// Rebuilding the minds of a resumed game. Every turn waits for it; tests await it.
    var mindsReady: Task<Void, Never>?

    // MARK: Internal plumbing (the extensions' state)

    @ObservationIgnored internal(set) var provider: any AIProvider
    @ObservationIgnored let repository: CaseRepository
    @ObservationIgnored let saves: any SaveStoring
    @ObservationIgnored let saveWriter: SaveWriter
    /// A provider that became available mid-case; adopted when no case is open (QA-18).
    @ObservationIgnored var pendingProvider: (provider: any AIProvider, apply: @MainActor (GameStore) -> Void)?
    /// The game as it stood before a wrong verdict, for reopening.
    @ObservationIgnored var preVerdictState: GameState?
    /// Features that live outside the hub and registered themselves (the merged features).
    @ObservationIgnored var registeredFeatures: [any GameFeature] = []
    @ObservationIgnored var mindsToken = UUID()
    @ObservationIgnored var saveFailures = 0

    internal(set) var minds: [SuspectID: SuspectMind] = [:]
    /// SF1: the approach the tone buttons picked. Nil: the tone reader decides, neutral when it cannot.
    var chosenApproach: Approach?
    /// SF1: what each suspect's last move did to their rapport (the meter reads it).
    internal(set) var rapportChanges: [SuspectID: RapportChange] = [:]
    /// Each mind as it stood after its last completed turn; saves write these and resume restores them.
    @ObservationIgnored var mindSnapshots: [SuspectID: MindSnapshot] = [:]
    @ObservationIgnored var interrogators: [SuspectID: any Interrogating] = [:]
    @ObservationIgnored var judge: (any Judging)?
    @ObservationIgnored private var turnID = UUID()

    init(provider: any AIProvider, repository: CaseRepository, saves: any SaveStoring = MemorySaveStore(),
         settings: SettingsStore? = nil, revealBeatDuration: Duration = .seconds(2.6)) {
        self.provider = provider
        self.repository = repository
        self.saves = saves
        self.saveWriter = SaveWriter(saves: saves)
        self.features = FeatureHub(saves: saves)
        self.settingsStore = settings ?? SettingsStore(defaults: nil)
        self.mode = provider.mode
        self.revealBeatDuration = revealBeatDuration
        self.pressure = PressureTracker(provider: provider)
        self.progress = saves.loadProgress()
        self.catalog = loadCatalog()
        refreshSaveStatuses()
    }

    // MARK: Case lifecycle

    /// Every bundled case in campaign order (`meta.order`, then ID), playable or not.
    func catalogCases() -> [CaseFile] { catalog }

    /// Playable cases in campaign order: only those whose diorama exists, so a case never opens into another
    /// case's scene. Cases without one stay hidden until their diorama lands.
    func availableCases() -> [CaseFile] {
        catalog.filter { DioramaCatalog.hasDiorama($0.id) }
    }

    /// Starts a playable case afresh without the unlock check, replacing any save (the debug autoplay and
    /// the current home list). The campaign screens use `play(caseID:resume:modifiers:)`.
    func startCase(id: String) throws {
        try open(caseID: id, resume: false, modifiers: [], checkUnlock: false)
    }

    /// Tells every feature what happened. Each event is emitted exactly once per cause.
    func emit(_ event: GameEvent) {
        for feature in participants { feature.handle(event, store: self) }
    }

    /// Starts a fresh game of any case file (tests and fixtures; no diorama or unlock check).
    func start(_ caseFile: CaseFile, modifiers: CaseModifiers = []) {
        leaveCase()
        begin(caseFile, modifiers: modifiers)
    }

    func beginInvestigation() {
        guard state != nil, phase == .briefing else { return }
        phase = .investigation
        autosave()
    }

    /// Returns to the briefing text without losing progress.
    func reviewBriefing() {
        guard phase == .investigation else { return }
        phase = .briefing
    }

    /// Leaves the case for the title. An unfinished case is saved first.
    func restart() { backToTitle() }

    // MARK: Selection

    func select(_ suspect: SuspectID) {
        guard let caseFile, caseFile.suspects.contains(where: { $0.id == suspect }) else { return }
        if isAnswering, answeringSuspect != suspect { withdrawTurn() }
        selectedSuspect = suspect
        examining = nil
        if let room = sceneLayout?.suspectRoom[suspect] { follow(room) }
        boardTab = .talk
        if let interrogator = interrogator(for: suspect) {
            Task { await interrogator.prewarm() }
        }
        pressure.prewarm()
    }

    // MARK: Moves

    var canSendMove: Bool {
        guard phase == .investigation, !isSuspended, let suspect = selectedSuspect, let state else { return false }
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

    /// Face to Face (SF2): brings a notebook entry to `suspect`. Today it selects them and presents.
    func confront(_ suspect: SuspectID, with entry: NotebookEntry) {
        if selectedSuspect != suspect { select(suspect) }
        present(entry)
    }

    func pin(messageID: UUID) {
        guard let entry = state?.pin(messageID: messageID) else { return }
        if case .statement(let statement) = entry.content { emit(.statementPinned(statement)) }
        autosave()
    }

    /// Records an inner monologue hint in the game state. Nil when none are left, the case is closed, or
    /// the game is played Alone.
    @discardableResult
    func takeHint(_ strength: HintStrength) -> Int? {
        guard hintsAllowed, let number = state?.takeHint(strength) else { return nil }
        emit(.hintTaken(strength))
        autosave()
        return number
    }

    /// Adds a line overheard between two suspects to the notebook. Its claims come from the engine.
    func noteOverheard(_ statement: Statement) {
        guard state?.verdict == nil, state?.note(statement) != nil else { return }
        emit(.statementPinned(statement))
        autosave()
    }

    func compare(_ a: NotebookEntry, _ b: NotebookEntry) async {
        guard a.id != b.id, !isJudging, !isAnswering, let judge,
              case .statement(let sa) = a.content, case .statement(let sb) = b.content,
              state?.verdict == nil
        else { return }
        generations.preemptBackground()
        isJudging = true
        defer { isJudging = false }
        let caseID = caseFile?.id
        let finding = await judge.compare(sa, sb)
        guard state != nil, caseFile?.id == caseID else { return }
        lastFinding = finding
        if finding.relation == .contradict, !hasContradiction(a.id, b.id) {
            state?.addContradiction(finding, a: a.id, b: b.id)
            autosave()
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
        emit(.accusationSubmitted(accusation))
        let rules = VerdictRules(caseFile: caseFile).evaluate(accusation)
        let verdict = await judge.verdict(for: accusation, rules: rules)
        guard state != nil, self.caseFile?.id == caseFile.id, state?.verdict == nil else { return }
        preVerdictState = state
        state?.close(with: verdict)
        lastAccusation = accusation
        accusationOpen = false
        emit(.verdictReached(verdict))
        let wrong = verdict.rules.outcome == .wrongCulprit
        pendingWrongVerdict = wrong && !record.modifiers.contains(.oneShot)
        phase = .verdict
        startReveal()
        if pendingWrongVerdict {
            autosave()   // the pre-verdict game, marked reopened, in case the app is closed at the choice
        } else {
            closeCase()
        }
    }

    // MARK: Scene

    /// Push in to a room. Clears the suspect and the close-up; a streaming reply still lands.
    func focusRoom(_ room: RoomID) {
        guard phase == .investigation else { return }
        selectedSuspect = nil
        examining = nil
        follow(room)
    }

    /// Opens the close-up of a piece of evidence. Does not collect it (product decision 8.4.2).
    func examine(_ evidence: EvidenceID) {
        guard phase == .investigation, state?.verdict == nil,
              caseFile?.evidence.contains(where: { $0.id == evidence }) == true,
              !isInTheDark(.evidence(evidence))
        else { return }
        selectedSuspect = nil
        examining = evidence
        if let room = sceneLayout?.evidenceRoom[evidence] { follow(room) }
    }

    /// Adds the evidence to the notebook. A second take is a no-op.
    func take(_ evidence: EvidenceID) {
        guard phase == .investigation, state?.verdict == nil,
              caseFile?.evidence.contains(where: { $0.id == evidence }) == true,
              !isInTheDark(.evidence(evidence)),
              state?.collect(evidence) != nil
        else { return }
        emit(.evidenceTaken(evidence))
        autosave()
    }

    /// Takes one piece of a torn item (D33, D38). Free, and a second take is a no-op. Like an item, a piece
    /// cannot be taken while its room is dark; nor while the container it is concealed in is closed. A found
    /// piece is not a notebook entry. With its last piece the item joins the notebook exactly as a taken item
    /// does: `evidenceTaken` is emitted for the item, once, and `lastJoin` holds the find.
    func take(piece: PieceID) {
        guard phase == .investigation, state?.verdict == nil,
              !isInTheDark(piece), !isConcealed(piece),
              let find = state?.collect(piece: piece)
        else { return }
        if find.whole != nil {
            lastJoin = find
            emit(.evidenceTaken(find.item))
        }
        autosave()
    }

    func dismissExamine() {
        examining = nil
    }

    /// Shows another wing of a diorama that has several (PLAN-GAME 4.5).
    func switchWing(_ wing: WingID) {
        guard phase == .briefing || phase == .investigation, activeWing != wing else { return }
        if let layout = sceneLayout, !layout.wings.isEmpty, !layout.wings.contains(wing) { return }
        activeWing = wing
        if let room = focusedRoom, sceneLayout?.roomWing[room] != wing {
            focusedRoom = nil
            examining = nil
            selectedSuspect = nil
        }
        autosave()
    }

    /// Opens a container in the diorama (a drawer, a lid, a coat). Opening twice does nothing.
    func open(container: String) {
        guard phase == .investigation, state?.verdict == nil, !isInTheDark(.container(container)) else { return }
        if let layout = sceneLayout, !layout.containers.isEmpty, layout.containers[container] == nil { return }
        guard opened.insert(container).inserted else { return }
        if let room = sceneLayout?.containerRoom[container] { follow(room) }
        emit(.containerOpened(container))
        autosave()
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
        case .title, .cabinet, .briefing:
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
        revealBeat = pendingWrongVerdict ? .accused : .restored
        isRevealComplete = true
    }

    /// Plays the reveal from `first`. After a wrong culprit it holds at the first beat (D4).
    func startReveal(from first: RevealBeat = .accused) {
        revealTask?.cancel()
        revealBeat = first
        isRevealComplete = false
        let step = revealBeatDuration
        let beats = RevealBeat.allCases.drop { $0 != first }.dropFirst()
        revealTask = Task { [weak self] in
            if self?.pendingWrongVerdict != true {
                for beat in beats {
                    try? await Task.sleep(for: step)
                    guard let self, !Task.isCancelled, self.phase == .verdict, !self.pendingWrongVerdict else { return }
                    self.revealBeat = beat
                }
            }
            try? await Task.sleep(for: step)
            guard let self, !Task.isCancelled, self.phase == .verdict else { return }
            self.isRevealComplete = true
            self.revealTask = nil
        }
    }

    func clearScene() {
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

    /// Focuses a room and brings its wing forward.
    private func follow(_ room: RoomID) {
        focusedRoom = room
        if let wing = sceneLayout?.roomWing[room] { activeWing = wing }
    }

    // MARK: Turn pipeline

    /// The suspect's interrogator, made on first use. Nil while a resumed game's minds are being rebuilt.
    func interrogator(for suspect: SuspectID) -> (any Interrogating)? {
        if let existing = interrogators[suspect] { return existing }
        guard mindsReady == nil, let caseFile, let mind = minds[suspect],
              let profile = caseFile.suspects.first(where: { $0.id == suspect })
        else { return nil }
        let made = provider.makeInterrogator(for: profile, mind: mind, in: caseFile)
        interrogators[suspect] = made
        return made
    }

    private func run(_ move: PlayerMove, with suspect: SuspectID) {
        generations.preemptBackground()
        let id = UUID()
        turnID = id
        pendingMove = move
        answeringSuspect = suspect
        isAnswering = true
        streamingText = ""
        let pressure = pressure
        emit(.willAsk(suspect, text: Self.text(of: move)))
        activeTurn = Task { [weak self] in
            if let ready = self?.mindsReady { await ready.value }
            guard let self, self.turnID == id, !Task.isCancelled else { return }
            guard let interrogator = self.interrogator(for: suspect) else {
                self.finishTurn(id)
                return
            }
            // Read the tone and set the voice first; the engine still decides what is disclosed.
            let reading = await pressure.read(move, for: suspect)
            guard self.turnID == id, !Task.isCancelled else { return }
            await pressure.begin(reading, interrogator: interrogator)
            // SF1: rapport moves before the answer is recalled, so a memory it opens can be told now.
            let approach = self.chosenApproach ?? Self.approach(for: reading?.tone)
            if let mind = self.minds[suspect] { self.rapportChanges[suspect] = await mind.register(approach) }
            guard self.turnID == id, !Task.isCancelled else { return }
            let stream = interrogator.ask(move)
            do {
                for try await event in stream {
                    guard self.turnID == id else { return }
                    switch event {
                    case .partial(let text):
                        self.streamingText = text
                    case .final(let reply):
                        if let mind = self.minds[suspect] { self.mindSnapshots[suspect] = await mind.snapshot() }
                        guard self.turnID == id else { return }
                        self.complete(move, reply: reply, from: suspect)
                    }
                }
            } catch {
                // Cancellation or an unexpected failure: the turn is discarded and refunded.
            }
            self.finishTurn(id)
        }
    }

    /// SF1: the tone reader's four tones on the engine's three approaches.
    static func approach(for tone: QuestionTone?) -> Approach {
        switch tone {
        case .friendly?: .warm
        case .accusatory?, .threatening?: .pressing
        case .neutral?, nil: .neutral
        }
    }

    /// What `willAsk` carries: the question, or a presentation's comment (its title when there is none).
    static func text(of move: PlayerMove) -> String {
        switch move {
        case .question(let text): text
        case .present(_, let title, let comment): comment ?? title
        }
    }

    private func complete(_ move: PlayerMove, reply: SuspectReply, from suspect: SuspectID) {
        guard state != nil, state?.verdict == nil else { return }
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
        emit(.didReply(suspect, reply, move: move))
        autosave()
    }

    private func finishTurn(_ id: UUID) {
        guard turnID == id else { return }
        clearTurn()
    }

    /// The turn in flight is abandoned: the question was never recorded, so it is refunded; its text goes
    /// back into the field so it is not lost.
    func withdrawTurn() {
        guard isAnswering else { return }
        if case .question(let text)? = pendingMove, draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draft = text
        } else if case .present(_, _, let comment?)? = pendingMove, draft.isEmpty {
            draft = comment
        }
        cancelTurn()
    }

    func cancelTurn() {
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

    /// Resets every per-case value. The case itself is set by the caller.
    func resetCaseState() {
        cancelTurn()
        mindsReady?.cancel()
        mindsReady = nil
        mindsToken = UUID()
        caseFile = nil
        state = nil
        minds = [:]
        mindSnapshots = [:]
        rapportChanges = [:]
        interrogators = [:]
        judge = nil
        selectedSuspect = nil
        draft = ""
        boardTab = .people
        clearScene()
        lastJoin = nil
        isJudging = false
        lastFinding = nil
        lastAccusation = nil
        deflectionStreak = [:]
        overheard?.reset()
        pressure.reset()
        preVerdictState = nil
        pendingWrongVerdict = false
        record = PlayRecord()
        opened = []
        activeWing = nil
        isGeneratedCase = false
        generatedDiorama = nil
    }

    /// Installs a case: its (modifier-adjusted) file, state and minds. Called by every start and resume.
    func install(_ caseFile: CaseFile, state: GameState, record: PlayRecord) {
        self.caseFile = caseFile
        self.state = state
        self.record = record
        minds = Dictionary(caseFile.suspects.map { ($0.id, SuspectMind(suspect: $0, caseFile: caseFile)) },
                           uniquingKeysWith: { first, _ in first })
        mindSnapshots = [:]
        rapportChanges = [:]
        judge = provider.makeJudge(for: caseFile)
    }

    /// Replaces the minds with ones rebuilt from `snapshots` (the save's), or from the saved transcripts for
    /// a suspect without one. Turns wait for it.
    func rebuildMinds(from snapshots: [SuspectID: MindSnapshot] = [:]) {
        guard let caseFile, let state else { return }
        let token = UUID()
        mindsToken = token
        mindSnapshots = snapshots
        let suspects = caseFile.suspects
        let transcripts = state.transcripts
        mindsReady = Task { [weak self] in
            var rebuilt: [SuspectID: SuspectMind] = [:]
            for suspect in suspects {
                if let snapshot = snapshots[suspect.id] {
                    rebuilt[suspect.id] = SuspectMind(suspect: suspect, caseFile: caseFile, restoring: snapshot)
                } else {
                    rebuilt[suspect.id] = await MindArchive.restore(suspect: suspect, caseFile: caseFile,
                                                                     transcript: transcripts[suspect.id] ?? [])
                }
            }
            guard let self, self.mindsToken == token else { return }
            self.minds = rebuilt
            self.interrogators = [:]
            self.mindsReady = nil
        }
    }

    // MARK: Helpers

    /// A statement expands to several claims; present the one this suspect's story can react to.
    private func preferredProof(from proofs: [Proof], for suspect: SuspectID) -> Proof? {
        guard let profile = caseFile?.suspects.first(where: { $0.id == suspect }) else { return proofs.first }
        let reactive = Set(profile.memories.flatMap(\.breakingProofs))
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

    private func loadCatalog() -> [CaseFile] {
        repository.availableCaseIDs().compactMap { id in
            do {
                return try repository.loadCase(id: id)
            } catch {
                assertionFailure("Bundled case \(id) failed to load: \(error)")
                return nil
            }
        }
        .sorted { ($0.meta.order, $0.id) < ($1.meta.order, $1.id) }
    }
}
