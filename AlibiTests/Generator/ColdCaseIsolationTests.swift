// AlibiTests/Generator/ColdCaseIsolationTests.swift
// Where the cold cases and their log are kept: beside file saves, and in a scratch directory of its own for a
// store whose saves are in memory, so a test run or a `-AlibiSaves memory` launch never reads or writes
// `Application Support/Alibi/Generated`.
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct ColdCaseIsolationTests {
    /// The log in Application Support as it stands: its bytes, or nil when there is none.
    func realLog() -> Data? { try? Data(contentsOf: ColdCaseStore().logURL) }

    func isInside(_ url: URL, _ parent: URL) -> Bool {
        let child = url.standardizedFileURL.path(percentEncoded: false)
        var root = parent.standardizedFileURL.path(percentEncoded: false)
        if !root.hasSuffix("/") { root += "/" }
        return child.hasPrefix(root)
    }

    @Test func aDefaultStoreTakenToAVerdictLeavesApplicationSupportAlone() async throws {
        let before = realLog()
        let store = GameStore(provider: ScriptedAIProvider(reason: .forced, wordDelay: .zero), repository: CaseRepository(),
                              revealBeatDuration: .zero)
        let model = store.features.coldCases
        let directory = try #require(model.directory, "a store with in-memory saves names its own directory")
        #expect(!isInside(directory, URL.applicationSupportDirectory))
        #expect(isInside(directory, FileManager.default.temporaryDirectory))
        #expect(directory != ColdCaseStore.defaultDirectory)

        // The shelf (seven generated files), then a campaign case closed with the right culprit (the log).
        await model.refresh(store: store)
        #expect(model.status == .ready)
        try store.startCase(id: CoreFixtures.halley)
        store.beginInvestigation()
        let file = try #require(store.caseFile)
        store.take(try #require(file.evidence.first).id)
        let entry = try #require(store.state?.notebook.first)
        await store.accuse(Accusation(culprit: file.solution.culprit, cited: [entry], theory: ""))
        #expect(store.state?.verdict != nil)
        #expect(model.log.closedCampaignOrders.contains(file.meta.order))

        // Everything went to the scratch directory, and the real log is byte for byte what it was.
        let scratch = ColdCaseStore(directory: directory)
        #expect(scratch.loadLog() == model.log)
        #expect(FileManager.default.fileExists(atPath: scratch.url(for: model.todayDay).path(percentEncoded: false)))
        #expect(realLog() == before)
    }

    @Test func coldCasesSitBesideFileSavesAndNowhereNearThemOtherwise() {
        let saves = CoreFixtures.directory()
        defer { try? FileManager.default.removeItem(at: saves) }
        let beside = ColdCaseStore.location(for: FileSaveStore(directory: saves))
        #expect(beside.directory == saves.appending(path: "Generated", directoryHint: .isDirectory))
        #expect(!beside.isTemporary)

        // The shipped layout is unchanged: Application Support/Alibi/Generated.
        let shipped = ColdCaseStore.location(for: FileSaveStore())
        #expect(shipped.directory == ColdCaseStore.defaultDirectory)
        #expect(shipped.directory == ColdCaseStore().directory)
        #expect(!shipped.isTemporary)

        let first = ColdCaseStore.location(for: MemorySaveStore())
        let second = ColdCaseStore.location(for: MemorySaveStore())
        #expect(first.isTemporary && second.isTemporary)
        #expect(first.directory != second.directory, "every in-memory store gets a directory of its own")
        #expect(isInside(first.directory, FileManager.default.temporaryDirectory))
    }

    @Test func theDebugMemorySavesArgumentAlsoMovesTheColdCases() {
        let memory = AppEnvironment.saveStore(["Alibi", "-AlibiSaves", "memory"], isDebugBuild: true)
        #expect(ColdCaseStore.location(for: memory).isTemporary)
        let walk = AppEnvironment.saveStore(["Alibi", "-AlibiWalk", "halley-lens", "-AlibiSaves", "memory"], isDebugBuild: true)
        #expect(ColdCaseStore.location(for: walk).isTemporary)
        // A Release build ignores the argument and keeps the player's files.
        let release = AppEnvironment.saveStore(["Alibi", "-AlibiSaves", "memory"], isDebugBuild: false)
        #expect(!ColdCaseStore.location(for: release).isTemporary)
    }

    @Test func aScratchDirectoryGoesWithItsModel() throws {
        var model: ColdCaseModel? = ColdCaseModel(saves: MemorySaveStore())
        let directory = try #require(model?.directory)
        var campaign = try CaseRepository().loadCase(id: CoreFixtures.halley)
        campaign.meta.order = 3
        model?.record(CaseResult(caseID: campaign.id, outcome: .solved, stars: 3, groupsSatisfied: 3, groupsTotal: 3,
                                 questionsUsed: 10, parQuestions: 14, evidenceFound: 5, evidenceTotal: 5, reopened: false,
                                 strongestHint: nil, modifiers: []), caseFile: campaign)
        #expect(FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)))
        model = nil
        #expect(!FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)))
    }

    /// A terminated app leaves its scratch directory behind; the next process clears it, and only it.
    @Test func scratchDirectoriesOfEarlierProcessesAreCleared() throws {
        let parent = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: parent) }
        let fm = FileManager.default
        let names = ["alibi-generated-41-A", "alibi-generated-4-B", "alibi-generated-42-C", "alibi-generated-D", "cold-cases-E", "Generated"]
        for name in names {
            try fm.createDirectory(at: parent.appending(path: name).appending(path: "inner"), withIntermediateDirectories: true)
        }
        ColdCaseStore.clearStaleScratch(in: parent, process: 42)
        let left = Set(try fm.contentsOfDirectory(atPath: parent.path(percentEncoded: false)))
        #expect(left == ["alibi-generated-42-C", "cold-cases-E", "Generated"])

        // A scratch directory made now carries this process, so a sweep in this process leaves it alone.
        let scratch = ColdCaseStore.location(for: MemorySaveStore()).directory
        let mine = "\(ColdCaseStore.scratchPrefix)\(ProcessInfo.processInfo.processIdentifier)-"
        #expect(scratch.lastPathComponent.hasPrefix(mine))
    }

    @Test func aGivenDirectoryIsNeverRemovedWithItsModel() throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var model: ColdCaseModel? = ColdCaseModel(saves: FileSaveStore(directory: directory))
        let generated = try #require(model?.directory)
        var log = ColdCaseLog()
        log.closedCampaignOrders = [1]
        try ColdCaseStore(directory: generated).saveLog(log)
        model = nil
        #expect(ColdCaseStore(directory: generated).loadLog() == log)
    }
}
