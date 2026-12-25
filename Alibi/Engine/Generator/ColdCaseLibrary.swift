// Engine/Generator/ColdCaseLibrary.swift
// The daily case end to end, without UI: which location a day gets, the seeded draft proven solvable, the
// on-disk cache that keeps every step of the model's rewording playable, and the log of results.
import Foundation

// MARK: - Factory

/// Picks a day's location and generates its case, trying a few salts until the engine proves one solvable.
struct ColdCaseFactory: Sendable {
    static let maxSalts = 8

    let templates: [LocationTemplate]
    let pools: ColdCasePools
    /// Locations the drawer may offer: those with a scene to stage them today.
    let stageable: Set<String>

    init(templates: [LocationTemplate], pools: ColdCasePools, stageable: Set<String>) {
        self.templates = templates
        self.pools = pools
        self.stageable = stageable
    }

    /// The bundled templates and pools.
    static func bundled(stageable: Set<String>) throws -> ColdCaseFactory {
        ColdCaseFactory(templates: try TemplateLibrary.templates(), pools: try TemplateLibrary.pools(), stageable: stageable)
    }

    var offered: [LocationTemplate] { templates.filter { stageable.contains($0.id) } }

    /// The day's location. Days run in cycles that visit every offered location once, in an order drawn per
    /// cycle; when a cycle would open with the location the last one closed on, its first two swap. So a
    /// location never comes twice running, and each comes back within two cycles.
    func template(for day: ColdCaseDay) -> LocationTemplate? {
        let pool = offered
        let n = pool.count
        guard n > 0 else { return nil }
        guard n > 2 else { return pool[((day.ordinal % n) + n) % n] }
        let cycle = Int((Double(day.ordinal) / Double(n)).rounded(.down))
        let position = day.ordinal - cycle * n
        func order(_ c: Int) -> [Int] {
            var rng = ColdCaseRandom(seed: ColdCaseRandom.hash("alibi-location|\(c)"))
            return rng.shuffled(Array(0..<n))
        }
        var current = order(cycle)
        if current[0] == order(cycle - 1)[n - 1] { current.swapAt(0, 1) }
        return pool[current[position]]
    }

    static func seed(_ day: ColdCaseDay, salt: Int) -> UInt64 { ColdCaseRandom.hash("alibi-cold-case|\(day)|\(salt)") }

    /// The day's case, or nil if no salt passes (tests require that this never happens).
    func generate(day: ColdCaseDay) -> GeneratedCase? {
        guard let template = template(for: day) else { return nil }
        return generate(day: day, template: template)
    }

    func generate(day: ColdCaseDay, template: LocationTemplate) -> GeneratedCase? {
        for salt in 0..<Self.maxSalts {
            let generated = CaseSkeleton.generate(seed: Self.seed(day, salt: salt), template: template, pools: pools,
                                                  caseID: ColdCaseID.make(day), difficulty: day.difficulty)
            if Self.problems(with: generated.caseFile).isEmpty { return generated }
        }
        return nil
    }

    /// Validator errors with every item discoverable in the diorama, plus the planner's verdict.
    static func problems(with caseFile: CaseFile) -> [String] {
        var problems = CaseValidator().validate(caseFile, discoverable: Set(caseFile.evidence.map(\.id)))
        if problems.isEmpty {
            if ColdCaseRoute.plan(caseFile) == nil { problems.append("No route solves the case inside the cap.") }
            if ColdCaseRoute.plan(caseFile, allGroups: true) == nil { problems.append("No route cites every group.") }
            if caseFile.meta.parQuestions <= 0 { problems.append("No par.") }
        }
        return problems
    }
}

// MARK: - Stored case

/// One day's case on disk: the template case and the written one, which is always complete and valid.
struct StoredColdCase: Codable, Sendable {
    static let schema = 1

    var schema = StoredColdCase.schema
    var generatorVersion = GeneratedCase.generatorVersion
    var day: ColdCaseDay
    var generated: GeneratedCase
    var written: CaseFile
    var writtenThrough = 0
    var total = 0
    var accepted = 0
    var finished = false

    init(day: ColdCaseDay, generated: GeneratedCase) {
        self.day = day
        self.generated = generated
        written = generated.caseFile
        total = CaseProse.slots(in: generated.caseFile).count
    }

    /// 0...1 for the drawer's typing line.
    var writingProgress: Double { finished || total == 0 ? 1 : Double(writtenThrough) / Double(total) }
}

// MARK: - Log

/// Each day's best result, the streak and the stars (PLAN-GAME 1.3: more stars, then fewer questions).
struct ColdCaseLog: Codable, Sendable, Equatable {
    struct Record: Codable, Sendable, Equatable {
        var outcome: Outcome
        var stars: Int
        var questions: Int

        var isSolved: Bool { outcome != .wrongCulprit }

        func isBetter(than other: Record) -> Bool {
            stars != other.stars ? stars > other.stars : questions < other.questions
        }
    }

    var schema = 1
    var records: [String: Record] = [:]
    /// Campaign cases (by `meta.order`) closed with the right culprit: the drawer opens after case 3.
    var closedCampaignOrders: Set<Int> = []

    func record(for day: ColdCaseDay) -> Record? { records[day.description] }

    /// Keeps the better of the old and new result. True when it changed.
    @discardableResult
    mutating func record(_ record: Record, for day: ColdCaseDay) -> Bool {
        if let old = records[day.description], !record.isBetter(than: old) { return false }
        records[day.description] = record
        return true
    }

    /// Consecutive days with the right culprit named, ending today, or yesterday while today is unplayed.
    func streak(today: ColdCaseDay) -> Int {
        var day = record(for: today)?.isSolved == true ? today : today.adding(days: -1)
        var count = 0
        while record(for: day)?.isSolved == true {
            count += 1
            day = day.adding(days: -1)
        }
        return count
    }

    var totalStars: Int { records.values.reduce(0) { $0 + $1.stars } }

    /// Both logs in one: each day's better result and every closed campaign case. Two copies of the log
    /// (the one in memory and the one just read from disk) never lose each other's verdicts this way.
    func merging(_ other: ColdCaseLog) -> ColdCaseLog {
        var merged = self
        for (key, record) in other.records {
            if let mine = merged.records[key], !record.isBetter(than: mine) { continue }
            merged.records[key] = record
        }
        merged.closedCampaignOrders.formUnion(other.closedCampaignOrders)
        return merged
    }
}

// MARK: - Store

/// `Application Support/Alibi/Generated/` (PLAN-GAME 5.4): one `cold-<day>.json` per day and `log.json`.
/// Writes are atomic. Anything unreadable, from another schema or generator version, or failing the
/// validator is treated as missing.
struct ColdCaseStore: Sendable {
    static let folderName = "Generated"

    let directory: URL

    init(directory: URL? = nil) {
        self.directory = directory ?? Self.defaultDirectory
    }

    /// Beside the saves in Application Support.
    static var defaultDirectory: URL {
        FileSaveStore.defaultDirectory.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Where a game with these saves keeps its cold cases. File saves keep them beside the saves. Any other
    /// save store keeps nothing (in memory: tests, `-AlibiSaves memory`), so its cold cases and their log
    /// go to a directory of their own under the temporary folder and Application Support is never touched.
    static func location(for saves: any SaveStoring) -> (directory: URL, isTemporary: Bool) {
        if let files = saves as? FileSaveStore {
            return (files.directory.appending(path: folderName, directoryHint: .isDirectory), false)
        }
        _ = staleScratchCleared
        let name = "\(scratchPrefix)\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
        return (FileManager.default.temporaryDirectory.appending(path: name, directoryHint: .isDirectory), true)
    }

    /// Scratch directories are named `alibi-generated-<process>-<uuid>`.
    static let scratchPrefix = "alibi-generated-"

    /// A model removes its own scratch directory when it goes, but an app that is terminated never gets
    /// to. So the first time a process needs one, those left by earlier processes are cleared.
    private static let staleScratchCleared: Bool = {
        clearStaleScratch(in: FileManager.default.temporaryDirectory, process: ProcessInfo.processInfo.processIdentifier)
        return true
    }()

    /// Removes every scratch directory in `parent` that another process made. Nothing else is touched.
    static func clearStaleScratch(in parent: URL, process: Int32) {
        let fm = FileManager.default
        let mine = "\(scratchPrefix)\(process)-"
        let names = (try? fm.contentsOfDirectory(atPath: parent.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix(scratchPrefix) && !name.hasPrefix(mine) {
            try? fm.removeItem(at: parent.appending(path: name))
        }
    }

    func url(for day: ColdCaseDay) -> URL { directory.appending(path: ColdCaseID.make(day) + ".json") }
    var logURL: URL { directory.appending(path: "log.json") }

    func load(_ day: ColdCaseDay) -> StoredColdCase? {
        guard let data = try? Data(contentsOf: url(for: day)) else { return nil }
        guard let stored = try? JSONDecoder().decode(StoredColdCase.self, from: data),
              stored.schema == StoredColdCase.schema, stored.generatorVersion == GeneratedCase.generatorVersion,
              stored.day == day, stored.written.id == ColdCaseID.make(day),
              CaseValidator().validate(stored.written, discoverable: Set(stored.written.evidence.map(\.id))).isEmpty
        else {
            try? FileManager.default.removeItem(at: url(for: day))
            return nil
        }
        return stored
    }

    func save(_ stored: StoredColdCase) throws {
        try write(JSONEncoder().encode(stored), to: url(for: stored.day))
    }

    func loadLog() -> ColdCaseLog {
        guard let data = try? Data(contentsOf: logURL), let log = try? JSONDecoder().decode(ColdCaseLog.self, from: data),
              log.schema == 1 else { return ColdCaseLog() }
        return log
    }

    func saveLog(_ log: ColdCaseLog) throws {
        try write(JSONEncoder().encode(log), to: logURL)
    }

    /// Removes cached cases for days not in `keep`. The log stays.
    func prune(keeping keep: Set<ColdCaseDay>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix(ColdCaseID.prefix) && name.hasSuffix(".json") {
            let id = String(name.dropLast(5))
            if let day = ColdCaseID.day(of: id), keep.contains(day) { continue }
            try? FileManager.default.removeItem(at: directory.appending(path: name))
        }
    }

    /// Forgets every result, the streak and the unlock. The cached cases stay.
    func removeLog() { try? FileManager.default.removeItem(at: logURL) }

    func removeAll() { try? FileManager.default.removeItem(at: directory) }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}

// MARK: - Library

/// The factory and the store together: what the drawer's model calls.
struct ColdCaseLibrary: Sendable {
    let factory: ColdCaseFactory
    let store: ColdCaseStore

    /// The day's stored case. Generates it and writes the template file first when there is none, so a case
    /// exists on disk before any model call.
    func prepare(_ day: ColdCaseDay) -> StoredColdCase? {
        if let stored = store.load(day) { return stored }
        guard let generated = factory.generate(day: day) else { return nil }
        let stored = StoredColdCase(day: day, generated: generated)
        try? store.save(stored)
        return stored
    }

    /// Rewords the day's case from where it stopped, saving after every string. `shouldContinue` is asked
    /// between strings (false when the player starts a case).
    func write(_ day: ColdCaseDay, with writer: any CaseWriting,
               shouldContinue: @escaping @Sendable () async -> Bool = { true },
               onProgress: @escaping @Sendable (StoredColdCase) async -> Void = { _ in }) async -> StoredColdCase? {
        guard var stored = prepare(day) else { return nil }
        if stored.finished { return stored }
        let store = self.store
        let start = stored
        let result = await ColdCaseDresser(writer: writer).dress(start.written, from: start.writtenThrough, accepted: start.accepted) { progress in
            var snapshot = start
            snapshot.written = progress.caseFile
            snapshot.writtenThrough = progress.done
            snapshot.total = progress.total
            snapshot.accepted = progress.accepted
            snapshot.finished = progress.done >= progress.total
            try? store.save(snapshot)
            await onProgress(snapshot)
            return await shouldContinue()
        }
        stored.written = result.caseFile
        stored.writtenThrough = result.done
        stored.total = result.total
        stored.accepted = result.accepted
        stored.finished = result.done >= result.total
        return stored
    }
}
