// AlibiTests/DailyCaseTests.swift
// The daily case generator, its flavor checks, the log and the launch arguments.
import Foundation
import Testing
@testable import Alibi

struct DailyCaseDayTests {
    @Test func formatsAndParses() throws {
        let day = try #require(DailyCaseDay(string: "2026-12-16"))
        #expect(day.description == "2026-12-16")
        #expect(DailyCaseDay(string: "2026-13-01") == nil)
        #expect(DailyCaseDay(string: "nonsense") == nil)
    }

    @Test func addsDaysAcrossMonthAndYear() {
        let day = DailyCaseDay(year: 2026, month: 12, day: 31)
        #expect(day.adding(days: 1) == DailyCaseDay(year: 2027, month: 1, day: 1))
        #expect(DailyCaseDay(year: 2027, month: 3, day: 1).adding(days: -1) == DailyCaseDay(year: 2027, month: 2, day: 28))
    }

    @Test func seedsAreStableAndDistinct() {
        let day = DailyCaseDay(year: 2026, month: 12, day: 16)
        #expect(day.seed() == day.seed())
        #expect(day.seed() != day.adding(days: 1).seed())
        #expect(day.seed(salt: 0) != day.seed(salt: 1))
    }

    @Test func seededGeneratorRepeats() {
        var a = SeededGenerator(seed: 42), b = SeededGenerator(seed: 42)
        var first: [UInt64] = [], second: [UInt64] = []
        for _ in 0..<20 {
            first.append(a.next())
            second.append(b.next())
        }
        #expect(first == second)
    }
}

struct DailyCaseGeneratorTests {
    let generator = DailyCaseGenerator()
    let start = DailyCaseDay(year: 2026, month: 1, day: 1)

    private func encoded(_ file: CaseFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(file)
    }

    @Test func sameDaySameCase() throws {
        let day = DailyCaseDay(year: 2026, month: 12, day: 16)
        #expect(try encoded(generator.draft(for: day).caseFile) == encoded(generator.draft(for: day).caseFile))
        #expect(generator.draft(for: day).caseFile.id == "daily-2026-12-16")
    }

    /// The engine proves every template solvable: a full year, and several salts per day.
    @Test func everyDayOfAYearValidates() {
        for offset in 0..<366 {
            let day = start.adding(days: offset)
            for salt in 0..<2 {
                let draft = generator.draft(for: day, salt: salt)
                let problems = generator.problems(with: draft.caseFile)
                #expect(problems.isEmpty, "\(day) salt \(salt) culprit \(draft.plot.culprit): \(problems)")
            }
        }
    }

    @Test func validDraftIsOffered() throws {
        let draft = try #require(generator.validDraft(for: DailyCaseDay(year: 2026, month: 12, day: 16)))
        #expect(generator.problems(with: draft.caseFile).isEmpty)
        #expect(DailyCaseGenerator.isDaily(draft.caseFile))
    }

    @Test func daysVary() {
        let drafts = (0..<60).map { generator.draft(for: start.adding(days: $0)) }
        #expect(Set(drafts.map(\.plot.culprit)) == Set(DailySlot.allCases))
        #expect(Set(drafts.map(\.object.title)).count >= 5)
        #expect(Set(drafts.map(\.motive.memoTitle)).count == DailyGrammar.motives.count)
        #expect(Set(drafts.map { $0.caseFile.suspects.map(\.name).joined() }).count >= 50)
    }

    /// Fits the observatory diorama: its three figures and five props, nothing else.
    @Test func fitsTheDiorama() {
        for offset in 0..<30 {
            let file = generator.draft(for: start.adding(days: offset)).caseFile
            #expect(Set(file.suspects.map(\.id.rawValue)) == ["vance", "park", "bell"])
            #expect(Set(file.evidence.map(\.id.rawValue)) == ["display-case", "till-log", "key-log", "coat-ticket", "sale-memo"])
            #expect(file.evidence.allSatisfy { !$0.availableAtStart })
        }
    }

    @Test func plotRolesAreDistinctAndKeeperWitnessesWhenInnocent() {
        for offset in 0..<60 {
            let plot = generator.draft(for: start.adding(days: offset)).plot
            #expect(Set([plot.culprit, plot.witness, plot.herring]).count == 3)
            if plot.culprit != .keeper { #expect(plot.witness == .keeper) }
        }
    }

    @Test func foundEvidenceAloneNeverSolves() {
        for offset in 0..<60 {
            let file = generator.draft(for: start.adding(days: offset)).caseFile
            let cited = file.evidence.prefix(4).map { NotebookEntry(id: UUID(), content: .evidence($0.id)) }
            let all = file.evidence.map { NotebookEntry(id: UUID(), content: .evidence($0.id)) }
            let rules = VerdictRules(caseFile: file)
            #expect(rules.evaluate(Accusation(culprit: file.solution.culprit, cited: Array(cited), theory: "")).outcome != .solved)
            #expect(rules.evaluate(Accusation(culprit: file.solution.culprit, cited: all, theory: "")).outcome != .solved)
        }
    }

    /// Plays one case per culprit through the real `SuspectMind`: present clues, collect admissions, accuse.
    @Test func eachCulpritCanBeCaughtThroughTheEngine() async throws {
        var seen = Set<DailySlot>()
        for offset in 0..<40 {
            let draft = generator.draft(for: start.adding(days: offset))
            guard seen.insert(draft.plot.culprit).inserted else { continue }
            try await playToSolve(draft)
        }
        #expect(seen == Set(DailySlot.allCases))
    }

    private func playToSolve(_ draft: DailyCaseDraft) async throws {
        let file = draft.caseFile
        func mind(_ slot: DailySlot) throws -> SuspectMind {
            SuspectMind(suspect: try #require(file.suspects.first { $0.id == slot.suspectID }), caseFile: file)
        }
        let culprit = try mind(draft.plot.culprit)
        let keeper = draft.plot.culprit == .keeper ? culprit : try mind(.keeper)
        func statement(_ slot: DailySlot, _ claims: [Claim]) -> NotebookEntry {
            NotebookEntry(id: UUID(), content: .statement(Statement(
                id: UUID(), suspect: slot.suspectID, text: claims.map(\.text).joined(separator: " "), claims: claims.map(\.id))))
        }

        // The till log breaks the gift shop story.
        guard case .broke(let alibi) = await culprit.present(.evidence(EvidenceID(rawValue: "till-log"))) else {
            Issue.record("Till log did not break \(draft.plot.culprit)"); return
        }
        // The key log makes the keyholder talk.
        guard case .broke(let keys) = await keeper.present(.evidence(EvidenceID(rawValue: "key-log"))) else {
            Issue.record("Key log did not move the keeper"); return
        }
        let cited = [statement(draft.plot.culprit, alibi), statement(.keeper, keys)]
        let rules = VerdictRules(caseFile: file)
        let result = rules.evaluate(Accusation(culprit: draft.plot.culprit.suspectID, cited: cited, theory: ""))
        #expect(result.outcome == .solved, "\(draft.day) culprit \(draft.plot.culprit): \(result)")
        let wrong = rules.evaluate(Accusation(culprit: draft.plot.herring.suspectID, cited: cited, theory: ""))
        #expect(wrong.outcome == .wrongCulprit)

        // Once the key story is out, the hiding place follows.
        let keyProof = Proof.claim(try #require(keys.first).id)
        let hiding = await culprit.present(keyProof)
        if draft.plot.culprit != .keeper {
            guard case .broke(let more) = hiding else { Issue.record("Key admission did not move the culprit"); return }
            #expect(more.contains { $0.memory.rawValue.hasSuffix("-keys") })
        }
        let archive = await culprit.recall(topic: TopicID(rawValue: "archive"))
        #expect(archive.contains { $0.kind == .admission && $0.text.contains("star charts") })
    }

    @Test func narrativeNamesTheCulpritAndFitsTheLimit() {
        for offset in 0..<60 {
            let draft = generator.draft(for: start.adding(days: offset))
            let culprit = draft.characters[draft.plot.culprit]?.name ?? "?"
            #expect(draft.caseFile.solution.narrative.hasPrefix(culprit))
            #expect(TopicMatcher.tokenize(draft.caseFile.solution.narrative).count <= 80)
        }
    }
}

struct DailyFlavorTests {
    let draft = DailyCaseGenerator().draft(for: DailyCaseDay(year: 2026, month: 12, day: 16))

    @Test func briefHidesTheSolution() {
        let brief = DailyFlavorBrief(draft: draft)
        let text = "\(brief)"
        #expect(!text.contains("archive"))
        #expect(!text.contains(draft.caseFile.solution.method))
        #expect(brief.people.count == 3)
    }

    @Test func checkRejectsUnsafeLines() {
        let file = draft.caseFile
        let other = file.suspects[1]
        #expect(DailyFlavorCheck.accepts("Frost glitters on the dome as violins drift through the hall.", maxWords: 30, speaker: nil, in: file))
        #expect(!DailyFlavorCheck.accepts("Someone will lie tonight.", maxWords: 30, speaker: nil, in: file))
        #expect(!DailyFlavorCheck.accepts("At 8:45 the hall goes quiet.", maxWords: 30, speaker: nil, in: file))
        #expect(!DailyFlavorCheck.accepts("Everyone watches \(other.name) closely.", maxWords: 30, speaker: nil, in: file))
        #expect(!DailyFlavorCheck.accepts("The culprit smiles.", maxWords: 30, speaker: nil, in: file))
        #expect(!DailyFlavorCheck.accepts(String(repeating: "word ", count: 31), maxWords: 30, speaker: nil, in: file))
        #expect(!DailyFlavorCheck.accepts("   ", maxWords: 30, speaker: nil, in: file))
        // A speaker may be described with their own name, never another's.
        let own = file.suspects[0]
        #expect(DailyFlavorCheck.accepts("\(own.name) speaks softly and slowly.", maxWords: 40, speaker: own.id, in: file))
        #expect(!DailyFlavorCheck.accepts("\(other.name) speaks softly.", maxWords: 40, speaker: own.id, in: file))
    }

    @Test func applyKeepsGoodLinesAndStaysValid() {
        let file = draft.caseFile
        let flavor = DailyFlavor(
            teaser: "Frost glitters on the dome while a string quartet plays under the stars.",
            voices: [file.suspects[0].id: "She talks in long, careful sentences.",
                     file.suspects[1].id: "He murdered the conversation with dull jokes."])
        let result = DailyFlavorCheck.apply(flavor, to: file)
        #expect(result.applied == 2)
        #expect(result.caseFile.briefing.hasPrefix("Frost glitters"))
        #expect(result.caseFile.suspects[0].persona.voice == "She talks in long, careful sentences.")
        #expect(result.caseFile.suspects[1].persona.voice == file.suspects[1].persona.voice)
        #expect(DailyCaseGenerator().problems(with: result.caseFile).isEmpty)
        #expect(DailyFlavorCheck.teaser(of: result.caseFile, template: file) == flavor.teaser)
        // The truth never changes.
        #expect(result.caseFile.solution.culprit == file.solution.culprit)
        #expect(result.caseFile.suspects.map(\.memories.count) == file.suspects.map(\.memories.count))
    }

    @Test func applyWithNothingUsableReturnsTemplate() {
        let result = DailyFlavorCheck.apply(DailyFlavor(teaser: "A killer walks among us.", voices: [:]), to: draft.caseFile)
        #expect(result.applied == 0)
        #expect(result.caseFile.briefing == draft.caseFile.briefing)
        #expect(DailyFlavorCheck.teaser(of: result.caseFile, template: draft.caseFile) == nil)
    }
}

struct DailyCaseLogTests {
    let today = DailyCaseDay(year: 2026, month: 12, day: 16)

    @Test func firstVerdictCounts() {
        var log = DailyCaseLog()
        let first = log.record(.wrongCulprit, on: today)
        let second = log.record(.solved, on: today)
        #expect(first)
        #expect(!second)
        #expect(log.result(on: today) == .wrongCulprit)
    }

    @Test func streakCountsBackFromTodayOrYesterday() {
        var log = DailyCaseLog()
        for back in 1...3 { log.record(.solved, on: today.adding(days: -back)) }
        log.record(.wrongCulprit, on: today.adding(days: -4))
        log.record(.solved, on: today.adding(days: -5))
        #expect(log.streak(asOf: today) == 3)          // today not played yet
        log.record(.solved, on: today)
        #expect(log.streak(asOf: today) == 4)
        var broken = log
        broken = DailyCaseLog()
        broken.record(.rightCulpritWeakCase, on: today)
        #expect(broken.streak(asOf: today) == 0)
        #expect(log.solvedCount == 5)
    }

    @Test func roundTripsThroughJSON() throws {
        var log = DailyCaseLog()
        log.record(.solved, on: today)
        let decoded = try JSONDecoder().decode(DailyCaseLog.self, from: JSONEncoder().encode(log))
        #expect(decoded == log)
    }
}

struct DailyCaseFeatureTests {
    @Test func flagDefaultsOnAndCanBeTurnedOff() {
        #expect(DailyCaseFeature.isEnabled([]))
        #expect(DailyCaseFeature.isEnabled(["-AlibiFeaturedailycase", "YES"]))
        #expect(!DailyCaseFeature.isEnabled(["-AlibiFeaturedailycase", "NO"]))
    }

    @Test func dayOverrideAndCaseDay() throws {
        #expect(DailyCaseFeature.today(["-AlibiDailyCaseDay", "2027-02-03"]) == DailyCaseDay(year: 2027, month: 2, day: 3))
        let file = DailyCaseGenerator().draft(for: DailyCaseDay(year: 2027, month: 2, day: 3)).caseFile
        #expect(DailyCaseFeature.day(of: file) == DailyCaseDay(year: 2027, month: 2, day: 3))
        #expect(DailyCaseFeature.foundCaption(for: file) == "\(file.title), safe all along.")
        let halley = try EngineFixtures.shippedHalley()
        #expect(DailyCaseFeature.foundCaption(for: halley) == nil)
        #expect(DailyCaseFeature.day(of: halley) == nil)
    }
}
