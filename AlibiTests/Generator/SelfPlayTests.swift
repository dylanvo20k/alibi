// AlibiTests/Generator/SelfPlayTests.swift
// The engine proves each daily case: the planner's route, played move by move through the real game state,
// suspect minds and scripted interrogators, closes the case with every group, inside the cap and par.
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct SelfPlayTests {
    static let start = ColdCaseDay(year: 2026, month: 12, day: 16)

    /// Sixty consecutive days, every location in turn.
    @Test func sixtySeededDaysPlayToThreeStars() async throws {
        let factory = GeneratorFixtures.allLocations
        var locations = Set<String>()
        for offset in 0..<60 {
            let day = Self.start.adding(days: offset)
            let generated = try #require(factory.generate(day: day), "\(day): no salt passes")
            locations.insert(generated.templateID)
            #expect(generated.caseFile.id == ColdCaseID.make(day))
            #expect(generated.difficulty == day.difficulty)
            try await Self.playToThreeStars(generated.caseFile, label: "\(day) \(generated.templateID)")
        }
        #expect(locations == Set(TemplateLibrary.ids), "60 days visit every location")
    }

    /// Every location at every difficulty, also with the cheapest (fewest-groups) route.
    @Test(arguments: TemplateLibrary.ids)
    func everyLocationAtEveryDifficulty(_ id: String) async throws {
        let template = try TemplateLibrary.template(id)
        for difficulty in 1...3 {
            for seed: UInt64 in [3, 4] {
                let file = GeneratorFixtures.generate(seed, template, difficulty: difficulty).caseFile
                try await Self.playToThreeStars(file, label: "\(id) d\(difficulty) s\(seed)")
                let cheapest = try #require(ColdCaseRoute.plan(file))
                let result = try await RoutePlayer(file).play(cheapest.steps)
                #expect(result.outcome == .solved, "\(id) d\(difficulty): cheapest route \(result.outcome)")
                #expect(result.questions <= cheapest.total)
            }
        }
    }

    @Test func accusingAnInnocentIsWrongCulprit() async throws {
        let file = GeneratorFixtures.generate(9, GeneratorFixtures.templates[0], difficulty: 1).caseFile
        let route = try #require(ColdCaseRoute.plan(file))
        let innocent = try #require(file.suspects.first { $0.id != file.solution.culprit }).id
        let result = try await RoutePlayer(file).play(route.steps, accuseInstead: innocent)
        #expect(result.outcome == .wrongCulprit)
        #expect(result.caseResult?.stars == 0)
    }

    static func playToThreeStars(_ file: CaseFile, label: String) async throws {
        let route = try #require(ColdCaseRoute.plan(file, allGroups: true), "\(label): no three-star route")
        let result = try await RoutePlayer(file).play(route.steps)
        #expect(result.outcome == .solved, "\(label): \(result.outcome)")
        #expect(result.satisfied.count == file.solution.requiredProof.count, "\(label): \(result.satisfied)")
        for (suspect, used) in result.perSuspect {
            #expect(used <= file.questionsPerSuspect, "\(label): \(used) questions with \(suspect.rawValue)")
        }
        #expect(result.questions <= file.meta.parQuestions, "\(label): \(result.questions) over par \(file.meta.parQuestions)")
        #expect(result.caseResult?.stars == 3, "\(label): \(result.caseResult?.stars ?? -1) stars")
    }
}
