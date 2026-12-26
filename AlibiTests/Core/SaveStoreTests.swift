// AlibiTests/Core/SaveStoreTests.swift
// Progress, unlock, and the two save stores (PLAN-GAME 1.3, 1.4, 6.6). Owned by CORE.
import Foundation
import Testing
@testable import Alibi

@Suite("Progress")
struct ProgressTests {
    static let catalog: [CaseFile] = CaseRepository().availableCaseIDs()
        .compactMap { try? CaseRepository().loadCase(id: $0) }

    func result(_ id: String, stars: Int, questions: Int = 10, modifiers: CaseModifiers = []) -> CaseResult {
        CaseResult(caseID: id, outcome: stars >= 2 ? .solved : (stars == 1 ? .rightCulpritWeakCase : .wrongCulprit),
                   stars: stars, groupsSatisfied: 3, groupsTotal: 3, questionsUsed: questions, parQuestions: 14,
                   evidenceFound: 5, evidenceTotal: 5, reopened: false, strongestHint: nil, modifiers: modifiers)
    }

    @Test func unlockWalksTheCampaignInOrder() {
        var progress = ProgressState()
        let order = ProgressState.campaign(Self.catalog).map(\.id)
        #expect(order == ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup",
                          "ludgate-negative"])
        for (index, id) in order.enumerated() {
            #expect(progress.isUnlocked(id, in: Self.catalog))
            if index + 1 < order.count { #expect(!progress.isUnlocked(order[index + 1], in: Self.catalog)) }
            progress.record(result(id, stars: 1))
        }
        #expect(!progress.isUnlocked("not-a-case", in: Self.catalog))
    }

    @Test func nextCaseFollowsTheOrder() {
        let progress = ProgressState()
        #expect(progress.nextCase(after: "halley-lens", in: Self.catalog)?.id == "kestrel-violin")
        #expect(progress.nextCase(after: "fairweather-cup", in: Self.catalog)?.id == "ludgate-negative")
        #expect(progress.nextCase(after: "ludgate-negative", in: Self.catalog) == nil)
    }

    @Test func sealsNeedAClosedCase() {
        var progress = ProgressState()
        progress.record(result("halley-lens", stars: 0, modifiers: .noTell))
        #expect(progress.seals["halley-lens"] == nil)
        progress.record(result("halley-lens", stars: 2, modifiers: [.noTell, .alone]))
        progress.record(result("halley-lens", stars: 1, modifiers: .oneShot))
        #expect(progress.seals["halley-lens"] == [.noTell, .alone, .oneShot])
        #expect(progress.best["halley-lens"]?.stars == 2)
        #expect(progress.lastPlayed == "halley-lens")
        #expect(CaseModifiers([.alone, .noTell]).names == ["No Tell", "Alone"])
    }

    @Test func modifiersCutTheCap() throws {
        let file = try CoreFixtures.caseFile("wren-chart")
        #expect(CaseModifiers.shortLeash.questionCap(for: file) == file.questionsPerSuspect - 3)
        #expect(CaseModifiers.noTell.questionCap(for: file) == file.questionsPerSuspect)
        var tiny = file
        tiny.questionsPerSuspect = 2
        #expect(CaseModifiers.shortLeash.questionCap(for: tiny) == 1)
    }
}

@Suite("Save stores")
struct SaveStoreTests {
    static func game(_ id: String = CoreFixtures.halley, revision: Int = 1) throws -> SavedGame {
        let file = try CoreFixtures.caseFile(id)
        var state = GameState(caseFile: file)
        _ = state.collect(file.evidence[0].id)
        return SavedGame(caseID: id, caseRevision: revision, phase: .investigation, state: state,
                         minds: [file.suspects[0].id: MindSnapshot(disclosed: [], servedOrder: [], presentedText: ["x"])],
                         record: PlayRecord(reopened: true, modifiers: .shortLeash),
                         featureData: ["k": Data([1, 2, 3])], savedAt: Date(timeIntervalSince1970: 1_000_000),
                         opened: ["drawer"], activeWing: WingID("service"))
    }

    func withFiles(_ body: (FileSaveStore) throws -> Void) rethrows {
        let store = FileSaveStore(directory: CoreFixtures.directory())
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try body(store)
    }

    @Test func gamesRoundTrip() throws {
        try withFiles { store in
            let game = try Self.game()
            try store.saveGame(game)
            let loaded = try #require(store.loadGame(caseID: game.caseID, revision: 1))
            #expect(loaded.state.notebook == game.state.notebook)
            #expect(loaded.minds == game.minds)
            #expect(loaded.record == game.record)
            #expect(loaded.featureData == game.featureData)
            #expect(loaded.opened == ["drawer"])
            #expect(loaded.activeWing == WingID("service"))
            #expect(loaded.savedAt == game.savedAt)
        }
    }

    @Test(arguments: ["truncated", "garbage", "schema", "revision", "case"])
    func unusableSavesAreDiscarded(_ kind: String) throws {
        try withFiles { store in
            let game = try Self.game()
            let url = store.saveURL(caseID: game.caseID)
            try store.saveGame(game)
            var data = try Data(contentsOf: url)
            var revision = 1
            switch kind {
            case "truncated": data = data.prefix(data.count / 2)
            case "garbage": data = Data("not json at all".utf8)
            case "schema":
                var copy = game
                copy.schema = SavedGame.currentSchema + 1
                data = try SaveCoding.encoder().encode(copy)
            case "revision": revision = 2
            default:
                var copy = game
                copy.caseID = "someone-else"
                data = try SaveCoding.encoder().encode(copy)
            }
            try data.write(to: url)
            #expect(store.lookupGame(caseID: game.caseID, revision: revision).isDiscarded)
            #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
            if case .none = store.lookupGame(caseID: game.caseID, revision: revision) {} else {
                Issue.record("a discarded save is gone, not discarded twice")
            }
        }
    }

    @Test func progressRoundTripsAndBadFilesAreSetAside() throws {
        try withFiles { store in
            #expect(store.loadProgress() == ProgressState())
            var progress = ProgressState()
            progress.record(ProgressTests().result("halley-lens", stars: 3))
            try store.saveProgress(progress)
            #expect(store.loadProgress() == progress)

            try Data("{\"schema\": 1, \"best\": 7".utf8).write(to: store.progressURL)
            #expect(store.loadProgress() == ProgressState())
            #expect(FileManager.default.fileExists(atPath: store.badProgressURL.path(percentEncoded: false)))
            #expect(!FileManager.default.fileExists(atPath: store.progressURL.path(percentEncoded: false)))

            var newer = progress
            newer.schema = ProgressState.currentSchema + 1
            try SaveCoding.encoder().encode(newer).write(to: store.progressURL)
            #expect(store.loadProgress() == ProgressState())
        }
    }

    @Test func resetRemovesEverything() throws {
        try withFiles { store in
            try store.saveGame(try Self.game())
            try store.saveGame(try Self.game("wren-chart"))
            try store.saveProgress(ProgressState(lastPlayed: "wren-chart"))
            try Data("keep".utf8).write(to: store.directory.appending(path: "notes.txt"))
            store.resetAll()
            #expect(store.loadGame(caseID: CoreFixtures.halley, revision: 1) == nil)
            #expect(store.loadProgress() == ProgressState())
            let left = try FileManager.default.contentsOfDirectory(atPath: store.directory.path(percentEncoded: false))
            #expect(left == ["notes.txt"])
        }
    }

    @Test func caseIDsMakeSafeFileNames() {
        #expect(FileSaveStore.fileSafe("halley-lens") == "halley-lens")
        #expect(FileSaveStore.fileSafe("../Cold Case/7") == "___cold_case_7")
        #expect(FileSaveStore.fileSafe("") == "_")
        let store = FileSaveStore(directory: URL(filePath: "/tmp/x"))
        #expect(store.saveURL(caseID: "a/b").lastPathComponent == "save-a_b.json")
    }

    @Test func defaultDirectoryIsApplicationSupport() {
        #expect(FileSaveStore().directory.lastPathComponent == "Alibi")
        let base = URL.applicationSupportDirectory.path(percentEncoded: false)
        #expect(FileSaveStore().directory.path(percentEncoded: false).hasPrefix(base))
    }

    @Test func memoryStoreFollowsTheSameRules() throws {
        let store = MemorySaveStore()
        let game = try Self.game()
        try store.saveGame(game)
        #expect(store.loadGame(caseID: game.caseID, revision: 1) != nil)
        #expect(store.lookupGame(caseID: game.caseID, revision: 2).isDiscarded)
        #expect(store.loadGame(caseID: game.caseID, revision: 1) == nil)
        store.setRawGame(Data("{".utf8), caseID: game.caseID)
        #expect(store.lookupGame(caseID: game.caseID, revision: 1).isDiscarded)
        store.failsWrites = true
        #expect(throws: (any Error).self) { try store.saveGame(game) }
        #expect(throws: (any Error).self) { try store.saveProgress(ProgressState()) }
    }
}
