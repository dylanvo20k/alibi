// AlibiTests/Generator/ColdCaseStoreTests.swift
// The cache that keeps every step playable, the factory's daily pick, and the log.
import Foundation
import Testing
@testable import Alibi

private struct PrefixWriter: CaseWriting {
    func rewrite(_ original: String, kind: ProseKind, facts: [String], voice: String?) async -> String { "Well, " + original }
}

@Suite struct ColdCaseFactoryTests {
    static let day = ColdCaseDay(year: 2026, month: 12, day: 16)

    @Test func onlyStageableLocationsAreOffered() {
        let factory = ColdCaseFactory(templates: GeneratorFixtures.templates, pools: GeneratorFixtures.pools, stageable: ["observatory"])
        for offset in 0..<30 { #expect(factory.template(for: Self.day.adding(days: offset))?.id == "observatory") }
        let none = ColdCaseFactory(templates: GeneratorFixtures.templates, pools: GeneratorFixtures.pools, stageable: [])
        #expect(none.generate(day: Self.day) == nil)
    }

    @Test func theLocationNeverRepeatsTwoDaysRunning() {
        let factory = GeneratorFixtures.allLocations
        for offset in 0..<120 {
            let day = Self.day.adding(days: offset)
            #expect(factory.template(for: day)?.id != factory.template(for: day.adding(days: -1))?.id || offset == 0)
        }
    }

    @Test func aDayIsTheSameCaseOnEveryDevice() throws {
        let a = try #require(GeneratorFixtures.allLocations.generate(day: Self.day))
        let b = try #require(GeneratorFixtures.allLocations.generate(day: Self.day))
        #expect(a.seed == b.seed && a.caseFile.title == b.caseFile.title && a.plot == b.plot)
        #expect(a.caseFile.id == "cold-2026-12-16")
    }
}

@Suite struct ColdCaseStoreTests {
    static let day = ColdCaseDay(year: 2026, month: 12, day: 16)

    func library(_ directory: URL) -> ColdCaseLibrary {
        ColdCaseLibrary(factory: GeneratorFixtures.allLocations, store: ColdCaseStore(directory: directory))
    }

    @Test func theTemplateIsOnDiskBeforeAnyWriting() throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let stored = try #require(library(directory).prepare(Self.day))
        #expect(stored.writtenThrough == 0 && !stored.finished)
        let loaded = try #require(ColdCaseStore(directory: directory).load(Self.day))
        #expect(loaded.written.briefing == stored.generated.caseFile.briefing)
    }

    @Test func writingSavesEveryStepAndAKillAnywhereLeavesAPlayableCase() async throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = library(directory)
        let store = ColdCaseStore(directory: directory)
        // "Kill" after three strings: stop, then read what is on disk as a fresh launch would.
        let counter = Counter()
        _ = await library.write(Self.day, with: PrefixWriter(), shouldContinue: { counter.next() < 3 })
        let afterKill = try #require(store.load(Self.day))
        #expect(afterKill.writtenThrough == 3 && !afterKill.finished)
        #expect(ColdCaseFactory.problems(with: afterKill.written).isEmpty)
        // Resume: the rest is written from where it stopped.
        let done = try #require(await library.write(Self.day, with: PrefixWriter()))
        #expect(done.finished && done.writtenThrough == done.total)
        #expect(try #require(store.load(Self.day)).finished)
        #expect(ColdCaseFactory.problems(with: done.written).isEmpty)
        #expect(done.written.suspects[0].persona.voice.hasPrefix("Well, "))
    }

    @Test func unreadableOrStaleFilesRegenerate() throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ColdCaseStore(directory: directory)
        var stored = try #require(library(directory).prepare(Self.day))
        // Corrupt.
        try Data("{ not json".utf8).write(to: store.url(for: Self.day))
        #expect(store.load(Self.day) == nil)
        #expect(!FileManager.default.fileExists(atPath: store.url(for: Self.day).path(percentEncoded: false)))
        // Another generator version.
        stored.generatorVersion += 1
        try store.save(stored)
        #expect(store.load(Self.day) == nil)
        // Another schema.
        stored.generatorVersion = GeneratedCase.generatorVersion
        stored.schema = 99
        try store.save(stored)
        #expect(store.load(Self.day) == nil)
        // A written case that fails the validator.
        stored.schema = StoredColdCase.schema
        stored.written.suspects[0].memories = []
        try store.save(stored)
        #expect(store.load(Self.day) == nil)
        // And the library simply makes it again.
        #expect(library(directory).prepare(Self.day) != nil)
    }

    @Test func pruningKeepsTheShelfAndTheLog() throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = library(directory)
        for offset in 0..<10 { _ = library.prepare(Self.day.adding(days: -offset)) }
        try library.store.saveLog(ColdCaseLog())
        library.store.prune(keeping: Set(Self.day.shelf()))
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
        #expect(names.filter { $0.hasPrefix("cold-") }.count == 7)
        #expect(names.contains("log.json"))
    }
}

@Suite struct ColdCaseLogTests {
    static let today = ColdCaseDay(year: 2026, month: 12, day: 16)

    @Test func keepsTheBestResult() {
        var log = ColdCaseLog()
        let first = log.record(.init(outcome: .solved, stars: 2, questions: 14), for: Self.today)
        let fewerStars = log.record(.init(outcome: .rightCulpritWeakCase, stars: 1, questions: 9), for: Self.today)
        let fewerQuestions = log.record(.init(outcome: .solved, stars: 2, questions: 11), for: Self.today)
        let moreStars = log.record(.init(outcome: .solved, stars: 3, questions: 13), for: Self.today)
        #expect(first && !fewerStars && fewerQuestions && moreStars)
        #expect(log.record(for: Self.today)?.stars == 3)
        #expect(log.totalStars == 3)
    }

    @Test func theStreakCountsBackFromTodayOrYesterday() {
        var log = ColdCaseLog()
        for offset in 1...3 { log.record(.init(outcome: .solved, stars: 2, questions: 12), for: Self.today.adding(days: -offset)) }
        #expect(log.streak(today: Self.today) == 3, "today unplayed: the streak still stands")
        log.record(.init(outcome: .solved, stars: 3, questions: 10), for: Self.today)
        #expect(log.streak(today: Self.today) == 4)
        log.record(.init(outcome: .wrongCulprit, stars: 0, questions: 20), for: Self.today.adding(days: -4))
        #expect(log.streak(today: Self.today) == 4)
        #expect(log.streak(today: Self.today.adding(days: 2)) == 0, "a missed day ends it")
    }

    @Test func roundTripsThroughTheStore() throws {
        let directory = GeneratorFixtures.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ColdCaseStore(directory: directory)
        #expect(store.loadLog() == ColdCaseLog())
        var log = ColdCaseLog()
        log.record(.init(outcome: .solved, stars: 3, questions: 10), for: Self.today)
        log.closedCampaignOrders = [1, 2]
        try store.saveLog(log)
        #expect(store.loadLog() == log)
    }
}

/// A thread-safe counter for `shouldContinue`.
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int { lock.withLock { value += 1; return value } }
}
