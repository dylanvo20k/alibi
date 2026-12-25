// UI/ColdCases/ColdCaseModel.swift
// SF5 Cold Cases: today's case, the six days before it, the typing progress of today's file, results and the
// streak. Owned by GEN. Generation and disk work run off the main actor; the model writes today's case on the
// store's generation lane only while no case is open, and stops between strings when one starts, leaving a
// complete, playable file (`ColdCaseLibrary`).
import Foundation
import Observation

@MainActor @Observable final class ColdCaseModel: GameFeature {
    static let saveKey = "coldCases"
    /// Today and the six days before it.
    nonisolated static let shelfLength = 7
    /// The drawer opens after this campaign case is closed (PLAN-GAME SF5).
    nonisolated static let unlockAfterCase = 3

    struct Entry: Identifiable, Sendable {
        var day: ColdCaseDay
        var stored: StoredColdCase
        var record: ColdCaseLog.Record?

        var id: String { day.description }
        var caseFile: CaseFile { stored.written }
        var location: String { stored.generated.caseFile.meta.location }
        var difficulty: Int { stored.generated.difficulty }
    }

    enum Status: Equatable, Sendable { case idle, loading, ready, unavailable }

    private(set) var status: Status = .idle
    private(set) var today: Entry?
    /// The days before today, newest first.
    private(set) var shelf: [Entry] = []
    private(set) var log = ColdCaseLog()
    /// 0...1 while today's file is being typed; nil otherwise.
    private(set) var writingProgress: Double?
    /// The cold case being played, if any.
    private(set) var activeDay: ColdCaseDay?
    /// Whether the drawer shows (see `unlockRule(playableCampaignCases:)`), settled on each refresh.
    private(set) var isUnlocked = false

    /// Where the cases and the log are kept; nil is Application Support (`ColdCaseStore`).
    @ObservationIgnored let directory: URL?
    /// The directory is this model's own scratch space (in-memory saves) and goes when the model does.
    @ObservationIgnored private let ownsDirectory: Bool
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var library: ColdCaseLibrary?
    @ObservationIgnored private var writingTask: Task<Void, Never>?
    @ObservationIgnored private var laneToken: UUID?
    /// The case ID whose verdict was last recorded, so a verdict is counted once whichever path reports it.
    @ObservationIgnored private var recordedVerdict: String?
    /// A refresh or writing start is already scheduled from `contribute`.
    @ObservationIgnored private var kickScheduled = false
    /// Raised by `resetRecords`, so a refresh that was loading the old log does not bring it back.
    @ObservationIgnored private var logEpoch = 0

    init(directory: URL? = nil, ownsDirectory: Bool = false, now: @escaping @Sendable () -> Date = { Date() }) {
        self.directory = directory
        self.ownsDirectory = ownsDirectory && directory != nil
        self.now = now
    }

    /// The model for a game with these saves: beside file saves, or in a scratch directory of its own when
    /// the saves are kept in memory (D23).
    convenience init(saves: any SaveStoring, now: @escaping @Sendable () -> Date = { Date() }) {
        let location = ColdCaseStore.location(for: saves)
        self.init(directory: location.directory, ownsDirectory: location.isTemporary, now: now)
    }

    deinit {
        if ownsDirectory, let directory { try? FileManager.default.removeItem(at: directory) }
    }

    // MARK: Days and unlock

    /// Today, or the debug override `-AlibiColdCaseDay 2027-01-02`.
    var todayDay: ColdCaseDay {
        #if DEBUG
        if let text = UserDefaults.standard.string(forKey: "AlibiColdCaseDay"), let day = ColdCaseDay(text) { return day }
        #endif
        return ColdCaseDay(date: now())
    }

    var streak: Int { log.streak(today: todayDay) }

    /// Shown once case 3 is closed; while the campaign has fewer playable cases than that, always (so the
    /// feature can be played before the other dioramas land). `-AlibiColdCases YES/NO` overrides in DEBUG.
    /// `caseThreeClosed` is the campaign's own record, so the drawer does not depend on this log alone.
    func unlockRule(playableCampaignCases: Int, caseThreeClosed: Bool = false) -> Bool {
        #if DEBUG
        if let value = UserDefaults.standard.string(forKey: "AlibiColdCases") { return value.uppercased() == "YES" }
        #endif
        if playableCampaignCases < Self.unlockAfterCase { return true }
        return caseThreeClosed || log.closedCampaignOrders.contains(Self.unlockAfterCase)
    }

    func entry(for caseID: String) -> Entry? {
        ([today].compactMap { $0 } + shelf).first { $0.caseFile.id == caseID }
    }

    // MARK: Loading

    /// Builds the shelf (generating any missing day) and, in live mode, starts typing today's file.
    func refresh(store: GameStore) async {
        guard status != .loading else { return }
        status = .loading
        settleUnlock(store: store)
        let epoch = logEpoch
        let directory = self.directory
        let day = todayDay
        let result: (entries: [Entry], log: ColdCaseLog)? = await Task.detached(priority: .utility) {
            guard let library = Self.makeLibrary(directory: directory) else { return nil }
            let store = library.store
            let days = day.shelf(length: Self.shelfLength)
            store.prune(keeping: Set(days))
            let log = store.loadLog()
            let entries = days.compactMap { d in library.prepare(d).map { Entry(day: d, stored: $0, record: nil) } }
            return (entries, log)
        }.value
        library = Self.makeLibrary(directory: directory)
        guard let result, result.entries.first?.day == day else {
            status = .unavailable
            return
        }
        // The log was read a while ago. A verdict recorded since is in `log` already: merge, never assign,
        // or the older copy would win and the next save would drop that verdict. After a reset the copy
        // read from disk is the one that was just cleared, so it is left out.
        let loaded = epoch == logEpoch ? result.log : ColdCaseLog()
        log = loaded.merging(log)
        if log != loaded { try? ColdCaseStore(directory: directory).saveLog(log) }
        // The rule reads the log, which was still empty above: a case 3 closed in an earlier launch counts now.
        settleUnlock(store: store)
        let entries = result.entries.map { entry in
            var entry = entry
            entry.record = log.record(for: entry.day)
            return entry
        }
        today = entries.first
        shelf = Array(entries.dropFirst())
        status = .ready
        #if DEBUG
        // Screenshots and play tests: `-AlibiColdCaseOpen briefing` (or `investigation`) opens today's file.
        if let step = UserDefaults.standard.string(forKey: "AlibiColdCaseOpen"), store.caseFile == nil, let first = today {
            open(first, in: store)
            if step == "investigation" { store.beginInvestigation() }
            return
        }
        #endif
        startWriting(store: store)
    }

    /// Settles whether the drawer shows, from the campaign's record and the log as they stand.
    private func settleUnlock(store: GameStore) {
        let campaign = store.availableCases().filter { $0.meta.order > 0 }
        let caseThreeClosed = campaign.first { $0.meta.order == Self.unlockAfterCase }.map { store.progress.isClosed($0.id) } ?? false
        isUnlocked = unlockRule(playableCampaignCases: campaign.count, caseThreeClosed: caseThreeClosed)
    }

    nonisolated private static func makeLibrary(directory: URL?) -> ColdCaseLibrary? {
        guard let templates = try? TemplateLibrary.templates(), let pools = try? TemplateLibrary.pools() else { return nil }
        let stageable = Set(templates.filter(ColdCaseStaging.isStageable).map(\.id))
        let factory = ColdCaseFactory(templates: templates, pools: pools, stageable: stageable)
        return ColdCaseLibrary(factory: factory, store: ColdCaseStore(directory: directory))
    }

    // MARK: Playing

    /// Opens a day's case in the store, as written so far.
    func open(_ entry: Entry, in store: GameStore) {
        stopWriting()
        activeDay = entry.day
        recordedVerdict = nil
        ColdCaseStaging.register(entry.stored.generated)
        store.start(entry.caseFile)
    }

    // MARK: Writing

    /// Types today's file in live mode, one string at a time, while the store is idle.
    func startWriting(store: GameStore) {
        guard writingTask == nil, let library, let today, !today.stored.finished, store.caseFile == nil else { return }
        let writer = ColdCaseWriters.writer(for: store.mode)
        guard case .live = store.mode else { return }
        guard let token = store.generations.beginBackground(
            foregroundBusy: store.isAnswering || store.isJudging, preempt: { [weak self] in self?.stopWriting() })
        else { return }
        laneToken = token
        writingProgress = today.stored.writingProgress
        let day = today.day
        writingTask = Task { [weak self, weak store] in
            let final = await library.write(day, with: writer, shouldContinue: { @MainActor in
                !Task.isCancelled && store?.caseFile == nil
            }, onProgress: { @MainActor stored in
                self?.apply(stored)
            })
            await MainActor.run {
                if let final { self?.apply(final) }
                self?.finishWriting(store: store)
            }
        }
    }

    private func apply(_ stored: StoredColdCase) {
        guard var entry = today, entry.day == stored.day else { return }
        entry.stored = stored
        today = entry
        writingProgress = stored.finished ? nil : stored.writingProgress
    }

    private func finishWriting(store: GameStore?) {
        if let laneToken { store?.generations.end(laneToken) }
        laneToken = nil
        writingTask = nil
        if today?.stored.finished == true { writingProgress = nil }
    }

    func stopWriting() {
        writingTask?.cancel()
        writingTask = nil
        laneToken = nil
        writingProgress = nil
    }

    // MARK: Results

    /// Records the verdict of the case in the store: a cold case's day, or a campaign case's closure (for
    /// the unlock). Counted once per verdict.
    func recordVerdict(in store: GameStore) {
        guard let caseFile = store.caseFile, let state = store.state, state.verdict != nil,
              recordedVerdict != caseFile.id,
              let result = Scoring.result(for: caseFile, state: state, record: PlayRecord()) else { return }
        recordedVerdict = caseFile.id
        record(result, caseFile: caseFile)
    }

    func record(_ result: CaseResult, caseFile: CaseFile) {
        // Until a refresh has finished the log in memory is not the whole story: start from the one on disk
        // as well, so a verdict reached early never overwrites the days and closures already recorded.
        var log = status == .ready ? self.log : self.log.merging(ColdCaseStore(directory: directory).loadLog())
        if let day = ColdCaseID.day(of: caseFile.id) {
            log.record(ColdCaseLog.Record(outcome: result.outcome, stars: result.stars, questions: result.questionsUsed), for: day)
        } else if caseFile.meta.order > 0, result.outcome != .wrongCulprit {
            log.closedCampaignOrders.insert(caseFile.meta.order)
        }
        guard log != self.log else { return }
        self.log = log
        if log.closedCampaignOrders.contains(Self.unlockAfterCase) { isUnlocked = true }
        if var today, let record = log.record(for: today.day) { today.record = record; self.today = today }
        shelf = shelf.map { entry in
            var entry = entry
            entry.record = log.record(for: entry.day)
            return entry
        }
        // A few hundred bytes, once per verdict: written at once so a quit right after cannot lose it.
        try? ColdCaseStore(directory: directory).saveLog(log)
    }

    /// Reset Progress (D22): every result, the streak and the unlock go with the campaign's progress. The
    /// generated case files stay, so today's case does not have to be written again. Call it after the
    /// store's own progress has been cleared.
    func resetRecords(store: GameStore) {
        logEpoch += 1
        log = ColdCaseLog()
        recordedVerdict = nil
        activeDay = nil
        ColdCaseStore(directory: directory).removeLog()
        today?.record = nil
        shelf = shelf.map { entry in
            var entry = entry
            entry.record = nil
            return entry
        }
        settleUnlock(store: store)
    }

    // MARK: GameFeature

    func handle(_ event: GameEvent, store: GameStore) {
        switch event {
        case .caseStarted(let file), .caseResumed(let file):
            stopWriting()
            activeDay = ColdCaseID.day(of: file.id)
            recordedVerdict = nil
        case .verdictReached:
            recordVerdict(in: store)
        case .caseClosed(let result):
            if let caseFile = store.caseFile, caseFile.id == result.caseID {
                recordedVerdict = caseFile.id
                record(result, caseFile: caseFile)
            }
        default:
            break
        }
    }

    /// The one hook the store calls on every change, so the model uses it to stay current without a host:
    /// it loads the shelf at the title (ready before the player looks), resumes typing whenever no case is
    /// open, and, until the store emits `verdictReached` (CORE), notices the verdict. Everything is deferred
    /// out of the scene update and idempotent.
    func contribute(to input: inout SceneInput, store: GameStore) {
        if input.phase == .verdict, store.state?.verdict != nil, let id = store.caseFile?.id, recordedVerdict != id {
            Task { @MainActor [weak self, weak store] in
                guard let self, let store else { return }
                self.recordVerdict(in: store)
            }
        }
        guard store.caseFile == nil, !kickScheduled else { return }
        let needsLoad = status == .idle
        let needsWriting = status == .ready && writingTask == nil && today?.stored.finished == false
            && { if case .live = store.mode { true } else { false } }()
        guard needsLoad || needsWriting else { return }
        kickScheduled = true
        Task { @MainActor [weak self, weak store] in
            guard let self, let store else { return }
            self.kickScheduled = false
            if needsLoad { await self.refresh(store: store) } else { self.startWriting(store: store) }
        }
    }
}
