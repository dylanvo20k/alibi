// AlibiTests/Nemesis/NemesisTests.swift
// The recurring cast: records from real games, treatment rules, grounded callback facts, the line guard,
// the live writer's fallback, persistence and the model's once-per-verdict recording.
import Foundation
import Testing
@testable import Alibi

// MARK: - Helpers

private enum N {
    static let vance = SuspectID(rawValue: "vance")
    static let park = SuspectID(rawValue: "park")
    static let bell = SuspectID(rawValue: "bell")

    static func caseFile() throws -> CaseFile { try CaseRepository().loadCase(id: "halley-lens") }

    @MainActor
    static func solvedStore() async throws -> GameStore {
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero),
                              repository: CaseRepository(), revealBeatDuration: .zero)
        try await ShellAutoplay.run(store, through: .verdict)
        return store
    }

    static func treatment(_ id: SuspectID, _ name: String, _ t: Treatment, questions: Int = 3,
                          presentations: Int = 0, broken: Int = 0) -> SuspectTreatment {
        SuspectTreatment(id: id, name: name, role: "Guest", questions: questions, presentations: presentations,
                         liesBroken: broken, wasCulprit: t == .caught || t == .escaped,
                         wasAccused: t == .caught || t == .wronglyAccused, treatment: t)
    }

    static func record(_ outcome: Outcome, accused: SuspectID = vance, accusedName: String = "Dr. Imogen Vance",
                       suspects: [SuspectTreatment]? = nil, daysAgo: Double = 0) -> CaseRecord {
        CaseRecord(
            id: UUID(), caseID: "halley-lens", caseTitle: "The Halley Lens",
            closedAt: Date(timeIntervalSince1970: 1_000_000 - daysAgo * 86_400), outcome: outcome,
            accused: accused, accusedName: accusedName, culprit: vance, culpritName: "Dr. Imogen Vance",
            liesBroken: 2, liesTotal: 5, cluesFound: 4, cluesTotal: 5,
            suspects: suspects ?? [
                treatment(vance, "Dr. Imogen Vance", outcome == .wrongCulprit ? .escaped : .caught),
                treatment(park, "Theo Park", accused == park ? .wronglyAccused : .cracked, broken: 1),
                treatment(bell, "Marcus Bell", accused == bell ? .wronglyAccused : .ignored, questions: 0),
            ])
    }

    static func profile(_ outcomes: [Outcome]) -> DetectiveProfile {
        var p = DetectiveProfile()
        for (i, o) in outcomes.enumerated() {
            p.append(record(o, accused: o == .wrongCulprit ? bell : vance,
                            accusedName: o == .wrongCulprit ? "Marcus Bell" : "Dr. Imogen Vance",
                            daysAgo: Double(outcomes.count - i)))
        }
        return p
    }

    static let known = ["Dr. Imogen Vance", "Theo Park", "Marcus Bell"]
}

private struct StubDriver: CallbackDriving {
    var replies: [String]
    let calls = Counter()

    func prewarm(instructions: String) async {}
    func line(instructions: String, prompt: String) async throws -> String {
        let n = calls.next()
        guard n < replies.count else { throw CancellationError() }
        return replies[n]
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int { lock.withLock { defer { value += 1 }; return value } }
    var count: Int { lock.withLock { value } }
}

// MARK: - Records

@MainActor
struct NemesisRecordTests {
    @Test func aSolvedGameRecordsEngineTruth() async throws {
        let store = try await N.solvedStore()
        let caseFile = try #require(store.caseFile)
        let state = try #require(store.state)
        let accusation = try #require(store.lastAccusation)
        let verdict = try #require(state.verdict)

        let record = CaseRecordBuilder.record(caseFile: caseFile, state: state, accusation: accusation, verdict: verdict)
        #expect(record.outcome == .solved)
        #expect(record.accused == N.vance)
        #expect(record.culprit == N.vance)
        #expect(record.cluesFound == caseFile.evidence.count)
        #expect(record.liesBroken >= 3)
        #expect(record.liesBroken <= record.liesTotal)
        #expect(record.treatment(of: N.vance)?.treatment == .caught)
        #expect(record.treatment(of: N.park)?.treatment == .cracked)
        #expect(record.treatment(of: N.bell)?.treatment == .cracked)
        #expect(record.suspects.count == caseFile.suspects.count)
    }

    @Test func treatmentPriority() {
        typealias B = CaseRecordBuilder
        #expect(B.treatment(isCulprit: true, isAccused: true, broken: 0, presentations: 0, questions: 0, allowance: 10) == .caught)
        #expect(B.treatment(isCulprit: false, isAccused: true, broken: 3, presentations: 5, questions: 9, allowance: 10) == .wronglyAccused)
        #expect(B.treatment(isCulprit: true, isAccused: false, broken: 1, presentations: 0, questions: 0, allowance: 10) == .escaped)
        #expect(B.treatment(isCulprit: false, isAccused: false, broken: 1, presentations: 0, questions: 1, allowance: 10) == .cracked)
        #expect(B.treatment(isCulprit: false, isAccused: false, broken: 0, presentations: 2, questions: 0, allowance: 10) == .grilled)
        #expect(B.treatment(isCulprit: false, isAccused: false, broken: 0, presentations: 0, questions: 7, allowance: 10) == .grilled)
        #expect(B.treatment(isCulprit: false, isAccused: false, broken: 0, presentations: 0, questions: 0, allowance: 10) == .ignored)
        #expect(B.treatment(isCulprit: false, isAccused: false, broken: 0, presentations: 1, questions: 2, allowance: 10) == .heard)
        #expect(B.treatment(isCulprit: false, isAccused: false, broken: 0, presentations: 0, questions: 0, allowance: 0) == .ignored)
    }

    @Test func profileCountsStreaksAndCaps() {
        var p = N.profile([.wrongCulprit, .solved, .solved, .solved])
        #expect(p.solvedCount == 3)
        #expect(p.wrongCount == 1)
        #expect(p.solvedStreak == 3)
        p.append(N.record(.rightCulpritWeakCase))
        #expect(p.solvedStreak == 0)
        for _ in 0..<(DetectiveProfile.recordLimit + 5) { p.append(N.record(.solved)) }
        #expect(p.records.count == DetectiveProfile.recordLimit)
    }

    @Test func rivalStandingFollowsRecentResults() {
        #expect(DetectiveProfile().standing == .stranger)
        #expect(N.profile([.wrongCulprit, .wrongCulprit]).standing == .contemptuous)
        #expect(N.profile([.wrongCulprit]).standing == .needling)
        #expect(N.profile([.solved]).standing == .wary)
        #expect(N.profile([.solved, .solved, .solved]).standing == .respectful)
        // Only the last five count.
        #expect(N.profile([.wrongCulprit, .wrongCulprit, .wrongCulprit, .solved, .solved, .solved, .solved, .solved]).standing == .respectful)
    }
}

// MARK: - Planner

struct NemesisPlannerTests {
    @Test func noDossierBeforeTheFirstCase() {
        #expect(CallbackPlanner.dossier(for: DetectiveProfile()) == nil)
    }

    @Test func dossierFactsComeFromTheRecord() throws {
        let p = N.profile([.solved, .wrongCulprit])
        let request = try #require(CallbackPlanner.dossier(for: p))
        #expect(request.speaker == NemesisCast.rival)
        let text = request.facts.map(\.text).joined(separator: " ")
        #expect(text.contains("2 cases"))
        #expect(text.contains("1 solved"))
        #expect(text.contains("Marcus Bell"))
        #expect(request.fallback.contains("Marcus Bell"))
        #expect(request.allowedNames.contains("Marcus Bell"))
        #expect(CallbackGuard.accept(request.fallback, request: request, knownNames: N.known) != nil)
    }

    @Test func streakFactOnlyFromTwo() throws {
        #expect(try #require(CallbackPlanner.dossier(for: N.profile([.solved]))).facts.allSatisfy { $0.id != "streak" })
        #expect(try #require(CallbackPlanner.dossier(for: N.profile([.solved, .solved]))).facts.contains { $0.id == "streak" })
    }

    @Test func returningSuspectsRememberHowTheyWereTreated() throws {
        let caseFile = try N.caseFile()
        let p = N.profile([.wrongCulprit])
        let arrivals = CallbackPlanner.arrivals(for: caseFile, profile: p)
        #expect(arrivals.count == 3)
        let bell = try #require(arrivals.first { $0.subject == N.bell })
        #expect(bell.speaker.name == "Marcus Bell")
        #expect(bell.facts.contains { $0.id == "grudge" })
        #expect(bell.fallback.contains("wrong"))
        let vance = try #require(arrivals.first { $0.subject == N.vance })
        // Vance got away: she may name the person blamed instead.
        #expect(vance.allowedNames.contains("Marcus Bell"))
        #expect(vance.fallback.contains("Marcus Bell"))
        for request in arrivals {
            #expect(CallbackGuard.accept(request.fallback, request: request, knownNames: N.known) != nil,
                    "fallback for \(request.speaker.name) fails its own guard")
        }
    }

    @Test func anOldFalseAccusationIsNeverForgotten() throws {
        var p = N.profile([.wrongCulprit])        // Bell wrongly accused
        p.append(N.record(.solved))                // then Bell ignored
        let bell = try #require(CallbackPlanner.arrivals(for: try N.caseFile(), profile: p).first { $0.subject == N.bell })
        #expect(bell.facts.contains { $0.id == "grudge" && $0.text.contains("1 time") })
        #expect(bell.fallback.contains("keep count"))
    }

    @Test func castMembersWithTheSameTreatmentSayDifferentThings() throws {
        let suspects = [N.treatment(N.park, "Theo Park", .cracked, broken: 1),
                        N.treatment(N.bell, "Marcus Bell", .cracked, broken: 1)]
        var p = DetectiveProfile()
        p.append(N.record(.solved, suspects: suspects))
        let lines = CallbackPlanner.arrivals(for: try N.caseFile(), profile: p).map(\.fallback)
        #expect(lines.count == 2)
        #expect(Set(lines).count == 2)
    }

    @Test func strangersHaveNoArrivals() throws {
        #expect(CallbackPlanner.arrivals(for: try N.caseFile(), profile: DetectiveProfile()).isEmpty)
    }

    @Test func epilogueHasRivalAndFixerGroundedOnTheRecord() throws {
        var p = N.profile([.solved])
        let record = N.record(.wrongCulprit, accused: N.park, accusedName: "Theo Park")
        p.append(record)
        let requests = CallbackPlanner.epilogue(for: record, profile: p)
        #expect(requests.map(\.slot) == [.rival, .fixer])
        let rival = requests[0], fixer = requests[1]
        #expect(rival.facts.contains { $0.id == "previous" })
        #expect(rival.fallback.contains("Theo Park"))
        #expect(fixer.subject == N.park)
        #expect(fixer.fallback.contains("Theo Park"))
        #expect(fixer.facts.contains { $0.text.contains("Theo Park") && $0.text.contains("innocent") })
        for request in requests {
            #expect(CallbackGuard.accept(request.fallback, request: request, knownNames: N.known) != nil)
        }
    }

    @Test func everyTreatmentHasAFateAndFallbacksPassTheGuard() throws {
        for t in Treatment.allCases {
            let suspects = [N.treatment(N.park, "Theo Park", t, presentations: 2, broken: 1)]
            let record = N.record(.solved, suspects: suspects)
            var p = DetectiveProfile()
            p.append(record)
            let fates = CallbackPlanner.fates(for: record)
            #expect(fates.count == 1)
            #expect(fates[0].text.hasPrefix("Theo Park"))
            for request in CallbackPlanner.epilogue(for: record, profile: p) {
                #expect(CallbackGuard.accept(request.fallback, request: request, knownNames: N.known) != nil,
                        "\(t) \(request.slot) fallback fails its guard")
            }
            for request in CallbackPlanner.arrivals(for: try N.caseFile(), profile: p) {
                #expect(CallbackGuard.accept(request.fallback, request: request, knownNames: N.known) != nil,
                        "\(t) arrival fallback fails its guard")
            }
        }
    }
}

// MARK: - Guard and writer

struct NemesisGuardTests {
    private var request: CallbackRequest {
        CallbackRequest(
            id: "r", slot: .rival, speaker: NemesisCast.rival, subject: nil,
            facts: [CallbackFact(id: "lies", text: "The detective broke 3 of the 5 lies told in the case.")],
            fallback: "Well done.", allowedNames: [NemesisCast.rival.name, "Dr. Imogen Vance"])
    }

    @Test func acceptsAGroundedLine() {
        #expect(CallbackGuard.accept("  \"Three of five lies, and Vance in cuffs. Not bad.\" ", request: request, knownNames: N.known)
                == "Three of five lies, and Vance in cuffs. Not bad.")
    }

    @Test func rejectsNamesItWasNotGiven() {
        #expect(CallbackGuard.check("Park did it, you fool.", request: request, knownNames: N.known) == .failure(.foreignName("park")))
        #expect(CallbackGuard.check("Ask Crane how he cleaned up.", request: request, knownNames: N.known) == .failure(.foreignName("crane")))
    }

    @Test func rejectsUngroundedNumbers() {
        #expect(CallbackGuard.check("You broke 4 lies. Impressive.", request: request, knownNames: N.known) == .failure(.ungroundedNumber("4")))
        #expect(CallbackGuard.check("Nine questions? Really?", request: request, knownNames: N.known) == .failure(.ungroundedNumber("9")))
        #expect(CallbackGuard.accept("No one breaks 3 lies by luck.", request: request, knownNames: N.known) != nil)
    }

    @Test func rejectsEmptyLongAndOutOfCharacter() {
        #expect(CallbackGuard.check(" \"\" ", request: request, knownNames: N.known) == .failure(.empty))
        #expect(CallbackGuard.check(String(repeating: "word ", count: 80), request: request, knownNames: N.known) == .failure(.tooLong))
        #expect(CallbackGuard.check("As an AI language model I cannot.", request: request, knownNames: N.known) == .failure(.breaksCharacter))
    }

    @Test func liveWriterRetriesThenFallsBack() async {
        let bad = StubDriver(replies: ["Park did it.", "Nice work, detective. 3 of 5."])
        let line = await LiveCallbackWriter(driver: bad).write(request, knownNames: N.known)
        #expect(line == CallbackLine(text: "Nice work, detective. 3 of 5.", isModelWritten: true))
        #expect(bad.calls.count == 2)

        let worse = StubDriver(replies: ["Park did it.", "Crane says hello."])
        let fallback = await LiveCallbackWriter(driver: worse).write(request, knownNames: N.known)
        #expect(fallback == CallbackLine(text: "Well done.", isModelWritten: false))

        let failing = StubDriver(replies: [])
        #expect(await LiveCallbackWriter(driver: failing).write(request, knownNames: N.known).isModelWritten == false)
    }

    @Test func promptCarriesOnlyTheFacts() {
        let prompt = LiveCallbackWriter.prompt(for: request)
        #expect(prompt.contains("broke 3 of the 5 lies"))
        #expect(!prompt.contains("Well done."))
        #expect(LiveCallbackWriter.instructions(for: NemesisCast.rival).contains(NemesisCast.rival.name))
    }
}

// MARK: - Storage and model

@MainActor
struct NemesisModelTests {
    @Test func fileStorageRoundTrips() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "nemesis-\(UUID().uuidString)/profile.json")
        let storage = FileProfileStorage(url: url)
        #expect(storage.load().isEmpty)
        var p = N.profile([.solved, .wrongCulprit])
        p.setEpilogue("Again.", slot: "rival", for: p.records[0].id)
        storage.save(p)
        #expect(storage.load() == p)
        let json = try String(contentsOf: url, encoding: .utf8)
        #expect(json.contains("\"accused\":\"bell\""))
        storage.reset()
        #expect(storage.load().isEmpty)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func corruptFileLoadsEmpty() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "nemesis-\(UUID().uuidString).json")
        try Data("not json".utf8).write(to: url)
        #expect(FileProfileStorage(url: url).load().isEmpty)
        try? FileManager.default.removeItem(at: url)
    }

    @Test func recordsOncePerVerdictAndWritesTheEpilogue() async throws {
        let storage = MemoryProfileStorage()
        let model = NemesisModel(storage: storage, writer: ScriptedCallbackWriter())
        let store = try await N.solvedStore()

        model.observeVerdict(caseFile: store.caseFile, state: store.state, accusation: store.lastAccusation)
        model.observeVerdict(caseFile: store.caseFile, state: store.state, accusation: store.lastAccusation)
        #expect(model.profile.records.count == 1)
        let record = try #require(model.currentRecord)
        #expect(record.outcome == .solved)

        // Lines are written asynchronously, then stored with the record.
        for _ in 0..<50 where storage.load().records.first?.epilogue.count != 2 { try await Task.sleep(for: .milliseconds(10)) }
        let saved = try #require(storage.load().records.first)
        #expect(saved.epilogue["rival"] != nil)
        #expect(saved.epilogue["fixer"] != nil)
        for request in CallbackPlanner.epilogue(for: record, profile: model.profile) {
            #expect(model.line(for: request) != nil)
        }

        // A new game clears the current record; its verdict records a second case.
        store.restart()
        model.observeVerdict(caseFile: store.caseFile, state: store.state, accusation: store.lastAccusation)
        #expect(model.currentRecord == nil)
        try await ShellAutoplay.run(store, through: .verdict)
        model.observeVerdict(caseFile: store.caseFile, state: store.state, accusation: store.lastAccusation)
        #expect(model.profile.records.count == 2)
        #expect(model.profile.solvedStreak == 2)

        // The next briefing has every suspect remembering the detective.
        let arrivals = CallbackPlanner.arrivals(for: try #require(store.caseFile), profile: model.profile)
        #expect(arrivals.count == 3)
    }

    @Test func featureFlagDefaultsOn() {
        #expect(NemesisModel.isEnabled([]))
        #expect(NemesisModel.isEnabled(["-AlibiFeaturenemesis", "YES"]))
        #expect(!NemesisModel.isEnabled(["-AlibiFeaturenemesis", "NO"]))
        #expect(NemesisModel.flag("-AlibiNemesisReset", in: ["-AlibiNemesisReset"]) == true)
        #expect(NemesisModel.flag("-AlibiNemesisReset", in: []) == nil)
    }

    @Test func sampleProfileIsConsistent() throws {
        let p = NemesisSamples.profile(for: try N.caseFile())
        #expect(p.records.map(\.outcome) == [.wrongCulprit, .solved])
        #expect(p.records.allSatisfy { $0.epilogue.count == 2 })
        #expect(CallbackPlanner.arrivals(for: try N.caseFile(), profile: p).count == 3)
    }
}
