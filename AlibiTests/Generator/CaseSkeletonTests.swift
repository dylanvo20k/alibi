// AlibiTests/Generator/CaseSkeletonTests.swift
// Layer 1 of SF5: every seed gives a complete, fair, solvable case, the same one every time.
import Foundation
import Testing
@testable import Alibi

@Suite struct CaseSkeletonTests {
    /// 100 seeds per location, 500 in all, at every difficulty (PLAN-GAME 8.13).
    static let sweep: [(UInt64, Int)] = (0..<UInt64(100)).flatMap { seed in
        GeneratorFixtures.templates.indices.map { (seed, $0) }
    }

    @Test func sameSeedSameCase() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for template in GeneratorFixtures.templates {
            for seed: UInt64 in [0, 1, 0xFEED_FACE] {
                let a = GeneratorFixtures.generate(seed, template, difficulty: 2)
                let b = GeneratorFixtures.generate(seed, template, difficulty: 2)
                #expect(try encoder.encode(a.caseFile) == encoder.encode(b.caseFile))
                #expect(a.plot == b.plot && a.staging == b.staging)
            }
        }
        let a = GeneratorFixtures.generate(1, GeneratorFixtures.templates[0], difficulty: 1).caseFile
        let b = GeneratorFixtures.generate(2, GeneratorFixtures.templates[0], difficulty: 1).caseFile
        #expect(try encoder.encode(a) != encoder.encode(b))
    }

    @Test func theContractSignatureGivesTheSameCase() throws {
        let template = GeneratorFixtures.templates[1]
        let file = CaseSkeleton.make(seed: 77, template: template)
        let generated = CaseSkeleton.generate(seed: 77, template: template, pools: GeneratorFixtures.pools)
        #expect(try JSONEncoder().encode(file.suspects.map(\.name)) == JSONEncoder().encode(generated.caseFile.suspects.map(\.name)))
    }

    @Test func fiveHundredSeedsPassTheValidatorAndThePlanner() {
        var failures: [String] = []
        for (seed, index) in Self.sweep {
            let template = GeneratorFixtures.templates[index]
            let generated = GeneratorFixtures.generate(seed, template, difficulty: Int(seed % 3) + 1)
            let problems = ColdCaseFactory.problems(with: generated.caseFile)
            if !problems.isEmpty { failures.append("\(template.id) seed \(seed): \(problems.prefix(2))") }
        }
        #expect(failures.isEmpty, "\(failures.count) failures, first: \(failures.prefix(3))")
    }

    @Test func authoringRulesHoldAcrossTheSweep() {
        for (seed, index) in Self.sweep where seed % 4 == 0 {
            let template = GeneratorFixtures.templates[index]
            let file = GeneratorFixtures.generate(seed, template, difficulty: Int(seed % 3) + 1).caseFile
            let label = "\(template.id) seed \(seed)"
            Self.checkAuthoringRules(file, label: label)
        }
    }

    /// PLAN-GAME 5.3 and `docs/specs/CASE-cases.md` section 2, applied to a generated case.
    static func checkAuthoringRules(_ file: CaseFile, label: String) {
        func words(_ text: String) -> Int { TopicMatcher.tokenize(text).count }
        #expect(words(file.setting) <= 60, "\(label): setting is \(words(file.setting)) words")
        #expect(words(file.solution.narrative) <= 80, "\(label): narrative is \(words(file.solution.narrative)) words")
        #expect(words(file.solution.confession) <= 60, "\(label): confession too long")
        #expect(file.meta.tagline.count <= 60, "\(label): tagline too long")
        for claim in file.allClaims {
            #expect(words(claim.text) <= 45, "\(label): claim \(claim.id.rawValue) is \(words(claim.text)) words")
        }
        for text in [file.setting] + file.suspects.flatMap({ [$0.persona.voice, $0.persona.demeanor] }) {
            #expect(!text.lowercased().contains("secret") && !text.lowercased().contains("interrogat"), "\(label): \(text)")
        }
        // Every innocent has something to hide.
        for suspect in file.suspects where suspect.id != file.solution.culprit {
            #expect(suspect.memories.contains { $0.isDisclosable }, "\(label): \(suspect.id.rawValue) hides nothing")
        }
        // Genuine items all earn their place; decoys break and prove nothing.
        let genuine = Set(CaseScore.genuineEvidence(in: file))
        for item in file.evidence {
            #expect(genuine.contains(item.id) == !item.isDecoy, "\(label): \(item.id.rawValue) decoy flag disagrees with its use")
        }
        // No keyword is shared by more than two topics.
        var owners: [String: Int] = [:]
        for topic in file.topics { for keyword in Set(topic.keywords) { owners[keyword, default: 0] += 1 } }
        for (keyword, count) in owners where count > 2 { Issue.record("\(label): '\(keyword)' in \(count) topics") }
        // Taking every item alone never solves.
        var state = GameState(caseFile: file)
        let cited = file.evidence.compactMap { state.collect($0.id) }.prefix(4)
        let rules = VerdictRules(caseFile: file).evaluate(Accusation(culprit: file.solution.culprit, cited: Array(cited), theory: ""))
        #expect(rules.outcome != .solved, "\(label): the items alone solve the case")
        // Par: at least 1.25 times the cheapest solution, at most the cap, and the three-star route fits.
        let cheapest = ColdCaseRoute.plan(file)?.total ?? .max
        let full = ColdCaseRoute.plan(file, allGroups: true)?.total ?? .max
        let par = file.meta.parQuestions
        #expect(Double(par) >= Double(cheapest) * 1.25, "\(label): par \(par), cheapest \(cheapest)")
        #expect(par <= file.questionsPerSuspect * file.suspects.count && full <= par, "\(label): par \(par), full route \(full)")
        checkTruthTimeline(file, label: label)
    }

    /// The truth (facts, genuine items, memories' truth places) never puts one person in two rooms at once.
    static func checkTruthTimeline(_ file: CaseFile, label: String) {
        struct Span { var room: String; var range: Range<Int> }
        var spans: [SuspectID: [Span]] = [:]
        func add(_ who: SuspectID, _ room: String, _ from: Int, _ to: Int) {
            spans[who, default: []].append(Span(room: room, range: from..<(to > from ? to : from + 1)))
        }
        for fact in file.facts { if let minute = fact.minute, let room = fact.room { fact.who.forEach { add($0, room, minute, minute) } } }
        for item in file.evidence where !item.isDecoy { item.whereabouts.forEach { add($0.who, $0.room, $0.from, $0.to) } }
        for memory in file.suspects.flatMap(\.memories) { memory.truthPlaces.forEach { add($0.who, $0.room, $0.from, $0.to) } }
        for (who, list) in spans {
            for (i, a) in list.enumerated() {
                for b in list[(i + 1)...] where a.room != b.room && a.range.overlaps(b.range) {
                    Issue.record("\(label): \(who.rawValue) in \(a.room) \(a.range) and \(b.room) \(b.range)")
                }
            }
        }
    }

    @Test func everyCaseUsesItsLocationsRoomsAndCarriesTheNewFields() {
        for template in GeneratorFixtures.templates {
            let generated = GeneratorFixtures.generate(5, template, difficulty: 3)
            let file = generated.caseFile
            let rooms = Set(template.rooms.map(\.id))
            #expect(Set(file.meta.audio.rooms.keys) == rooms)
            #expect(Set(file.meta.audio.voices.keys) == Set(file.suspects.map(\.id.rawValue)))
            #expect(file.meta.order == 0 && file.meta.difficulty == 3 && !file.meta.tellAllowed)
            #expect(file.questionsPerSuspect == 8 && file.solution.groupsNeededToSolve == 3)
            #expect(file.facts.compactMap(\.room).allSatisfy(rooms.contains))
            #expect(file.suspects.flatMap(\.memories).flatMap(\.truthPlaces).allSatisfy { rooms.contains($0.room) })
            #expect(Set(generated.staging.evidenceRooms.keys) == Set(file.evidence.map(\.id.rawValue)))
            #expect(generated.staging.evidenceRooms.values.allSatisfy(rooms.contains))
            #expect(file.evidence.filter(\.isDecoy).count == min(2, template.decoys.count))
            #expect(!file.solution.confession.isEmpty && !file.solution.nonConfession.isEmpty)
            #expect(file.evidence.allSatisfy { !$0.availableAtStart })
        }
    }

    @Test func instructionsHoldNoSecrets() {
        for template in GeneratorFixtures.templates {
            let file = GeneratorFixtures.generate(11, template, difficulty: 2).caseFile
            SuspectPromptBuilderTests.assertNoSecrets(in: file)
            for suspect in file.suspects {
                #expect(SuspectPromptBuilder(suspect: suspect, caseFile: file).instructions().count < 2000)
            }
        }
    }

    @Test func plotsVaryAcrossDays() {
        let template = GeneratorFixtures.templates[0]
        let plots = (0..<UInt64(40)).map { GeneratorFixtures.generate($0, template, difficulty: 1) }
        #expect(Set(plots.map(\.plot.culprit)).count == template.slots.count, "every slot is a culprit some day")
        #expect(Set(plots.map(\.caseFile.title)).count >= 4)
        #expect(Set(plots.map(\.plot.eventMinute)).count >= 4)
        #expect(plots.contains { $0.plot.culprit == $0.plot.keyholder } && plots.contains { $0.plot.culprit != $0.plot.keyholder })
    }
}
