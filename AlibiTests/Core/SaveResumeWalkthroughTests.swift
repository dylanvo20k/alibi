// AlibiTests/Core/SaveResumeWalkthroughTests.swift
// PLAN-GAME 8.5 acceptance: every bundled walkthrough, stopped after each move, saved, rebuilt from disk and
// finished, ends exactly like an uninterrupted run. Owned by CORE.
import Foundation
import Testing
@testable import Alibi

@MainActor @Suite("Save and resume walkthroughs", .serialized)
struct SaveResumeWalkthroughTests {
    nonisolated static let cases = ["halley-lens", "kestrel-violin", "prompt-book", "ghost-orchid", "wren-chart", "fairweather-cup"]

    struct Outcome: Equatable {
        var notebook: [String]
        var questionsLeft: [SuspectID: Int]
        var hints: MonologueBudget
        var recall: [String]
        var tally: RecordingFeature.Tally
        var result: CaseResult?
    }

    /// One run. With `interrupt`, the store is thrown away after every move and a new one resumes from disk.
    func run(_ id: String, interrupt: Bool) async throws -> Outcome {
        let walkthrough = try StoreWalkthrough.load(id)
        let file = try CoreFixtures.caseFile(id)
        let saves = FileSaveStore(directory: CoreFixtures.directory())
        defer { try? FileManager.default.removeItem(at: saves.directory) }

        var feature = RecordingFeature()
        var store = CoreFixtures.store(saves: saves)
        store.register(feature)
        store.start(file)
        store.beginInvestigation()

        for (index, move) in walkthrough.moves.enumerated() {
            let label = "\(id) move \(index + 1) (\(move.move))"
            try await StoreDriver.play(move, on: store, label: label)
            guard interrupt, move.move != "accuse" else { continue }
            await store.flushSaves()
            let before = StoreDriver.normalisedNotebook(store)
            let left = store.state?.questionsLeft
            feature = RecordingFeature()
            store = CoreFixtures.store(saves: saves)
            store.register(feature)
            #expect(store.hasSave(id) == true, "\(label): no save after the move")
            #expect(store.resumeSave(of: file), "\(label): did not resume")
            await store.mindsReady?.value
            #expect(store.phase == .investigation, "\(label)")
            #expect(StoreDriver.normalisedNotebook(store) == before, "\(label): notebook changed")
            #expect(store.state?.questionsLeft == left, "\(label): questions changed")
        }
        await store.flushSaves()
        // The closed case leaves no save behind.
        #expect(saves.loadGame(caseID: id, revision: file.meta.revision) == nil, "\(id): save left after the verdict")
        let result = store.lastResult
        let notebook = StoreDriver.normalisedNotebook(store)
        let questions = store.state?.questionsLeft ?? [:]
        let hints = store.state?.hints ?? MonologueBudget()
        // Recall after the verdict, on the minds as they ended (resumed ones were rebuilt from the transcript).
        let recall = await StoreDriver.recallTable(store)
        return Outcome(notebook: notebook, questionsLeft: questions, hints: hints, recall: recall,
                       tally: feature.tally, result: result)
    }

    @Test(arguments: cases)
    func resumingAfterEveryMoveChangesNothing(_ id: String) async throws {
        let straight = try await run(id, interrupt: false)
        let interrupted = try await run(id, interrupt: true)
        #expect(straight.notebook == interrupted.notebook)
        #expect(straight.questionsLeft == interrupted.questionsLeft)
        #expect(straight.hints == interrupted.hints)
        #expect(straight.recall == interrupted.recall)
        #expect(straight.tally == interrupted.tally)
        #expect(straight.result == interrupted.result)
        let expected = try StoreWalkthrough.load(id).expected
        #expect(straight.result?.outcome == expected.outcome, "\(id)")
        #expect(straight.result?.stars == expected.stars, "\(id)")
    }

    /// The minds rebuilt from a save recall exactly what the original minds recall, move by move.
    @Test(arguments: cases)
    func rebuiltMindsMatchTheOriginals(_ id: String) async throws {
        let walkthrough = try StoreWalkthrough.load(id)
        let file = try CoreFixtures.caseFile(id)
        let store = CoreFixtures.store()
        store.start(file)
        store.beginInvestigation()
        for (index, move) in walkthrough.moves.enumerated() where move.move != "accuse" {
            try await StoreDriver.play(move, on: store, label: "\(id) move \(index + 1)")
        }
        let saved = try #require(store.makeSavedGame())
        for suspect in file.suspects {
            let original = try #require(store.minds[suspect.id])
            let snapshot = try #require(saved.minds[suspect.id])
            let rebuilt = SuspectMind(suspect: suspect, caseFile: file, restoring: snapshot)
            #expect(await rebuilt.rapport == original.rapport, "\(id): rapport differs for \(suspect.id.rawValue)")
            for memory in suspect.memories {
                let a = await original.isDisclosed(memory.id)
                let b = await rebuilt.isDisclosed(memory.id)
                #expect(a == b, "\(id): \(memory.id.rawValue) disclosure differs")
            }
            for topic in file.topics {
                let a = await original.recall(topic: topic.id).map(\.id)
                let b = await rebuilt.recall(topic: topic.id).map(\.id)
                #expect(a == b, "\(id): recall of \(topic.id.rawValue) differs for \(suspect.id.rawValue)")
            }
            for memory in snapshot.disclosed {
                #expect(await original.isDisclosed(memory))
            }
        }
    }
}
