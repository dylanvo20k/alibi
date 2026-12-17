// AlibiTests/Generator/SeedAndTemplateTests.swift
// The date seed, the calendar arithmetic it rests on, and the bundled location templates.
import Foundation
import Testing
@testable import Alibi

@Suite struct SeedTests {
    @Test func fnvAndSplitMixAreStable() {
        // FNV-1a 64 reference values.
        #expect(ColdCaseRandom.hash("") == 0xCBF2_9CE4_8422_2325)
        #expect(ColdCaseRandom.hash("a") == 0xAF63_DC4C_8601_EC8C)
        var a = ColdCaseRandom(seed: 7), b = ColdCaseRandom(seed: 7)
        let first = (0..<5).map { _ in a.next() }
        #expect(first == (0..<5).map { _ in b.next() })
        var c = ColdCaseRandom(seed: 8)
        #expect(first[0] != c.next())
    }

    @Test func shuffleAndPickStayInRange() {
        var rng = ColdCaseRandom(seed: 99)
        let items = Array(0..<10)
        let shuffled = rng.shuffled(items)
        #expect(shuffled.sorted() == items)
        #expect(rng.pick(items, count: 4).count == 4)
        for _ in 0..<200 { #expect((0.92...1.08).contains(rng.float(in: 0.92...1.08))) }
    }

    @Test func daysParseAndPrint() throws {
        let day = try #require(ColdCaseDay("2026-12-16"))
        #expect(day.description == "2026-12-16")
        #expect(ColdCaseDay("2026-02-30") == nil)
        #expect(ColdCaseDay("2024-02-29") != nil)
        #expect(ColdCaseDay("2025-02-29") == nil)
        #expect(ColdCaseDay("yesterday") == nil)
    }

    @Test func ordinalsRoundTripAcrossMonthsAndLeapYears() throws {
        let start = try #require(ColdCaseDay("2023-12-20"))
        var previous = start
        for offset in 1...900 {
            let day = start.adding(days: offset)
            #expect(day > previous)
            #expect(ColdCaseDay(ordinal: day.ordinal) == day)
            #expect(ColdCaseDay(day.description) == day)
            previous = day
        }
        #expect(try #require(ColdCaseDay("2024-02-28")).adding(days: 1).description == "2024-02-29")
        #expect(try #require(ColdCaseDay("2026-12-31")).adding(days: 1).description == "2027-01-01")
        #expect(ColdCaseDay(ordinal: 0).description == "1970-01-01")
    }

    @Test func weekdaysAndTheCrosswordWeek() throws {
        let wednesday = try #require(ColdCaseDay("2026-12-16"))
        #expect(wednesday.isoWeekday == 3)
        #expect(wednesday.longTitle == "Wednesday 16 December")
        #expect(wednesday.shortWeekday == "Wed")
        #expect(try #require(ColdCaseDay("2026-12-14")).difficulty == 1)  // Monday
        #expect(wednesday.difficulty == 2)
        #expect(try #require(ColdCaseDay("2026-12-20")).difficulty == 3)  // Sunday
    }

    @Test func dateConversionUsesTheGivenTimeZone() throws {
        let instant = Date(timeIntervalSince1970: 1_797_465_600)       // 2026-12-17 00:00 UTC
        #expect(ColdCaseDay(date: instant, timeZone: try #require(TimeZone(identifier: "UTC"))).description == "2026-12-17")
        #expect(ColdCaseDay(date: instant, timeZone: try #require(TimeZone(identifier: "America/Los_Angeles"))).description == "2026-12-16")
    }

    @Test func theShelfIsTodayAndTheSixDaysBefore() throws {
        let today = try #require(ColdCaseDay("2026-12-03"))
        let shelf = today.shelf()
        #expect(shelf.count == 7)
        #expect(shelf.first == today)
        #expect(shelf.last?.description == "2026-11-27")
    }

    @Test func caseIDsCarryTheDay() throws {
        let day = try #require(ColdCaseDay("2027-01-02"))
        #expect(ColdCaseID.make(day) == "cold-2027-01-02")
        #expect(ColdCaseID.day(of: "cold-2027-01-02") == day)
        #expect(ColdCaseID.day(of: "halley-lens") == nil)
        #expect(!ColdCaseID.isColdCase("halley-lens"))
    }
}

@Suite struct TemplateTests {
    @Test func fiveLocationsLoadInCampaignOrder() {
        #expect(GeneratorFixtures.templates.map(\.id) == ["observatory", "sleeper", "theatre", "glasshouse", "auction"])
    }

    @Test(arguments: TemplateLibrary.ids)
    func templateCrossReferences(_ id: String) throws {
        let template = try TemplateLibrary.template(id)
        #expect(template.problems().isEmpty, "\(template.problems())")
        #expect(PaletteTheme(rawValue: template.theme) != nil)
        for room in template.rooms {
            #expect(RoomModuleLibrary.module(for: room.id, archetype: room.archetype, in: RoomModuleLibrary.modules()) != nil,
                    "\(id): no module for \(room.id) (\(room.archetype))")
        }
        let items = [template.stand, template.access.log, template.movement.record, template.motiveRecord]
            + template.alibis.map(\.record) + template.decoys
        for item in items { #expect(EvidenceForm(rawValue: item.form) != nil, "\(id): unknown form \(item.form)") }
        // Every alibi leaves a hiding place and a room for an innocent's private matter.
        for alibi in template.alibis {
            #expect(template.hidings.contains { $0.room != alibi.room }, "\(id): \(alibi.room) leaves no hiding place")
            let free = template.hidings.filter { $0.room != alibi.room }
            for hiding in free {
                #expect(template.secretRooms.contains { $0 != alibi.room && $0 != hiding.room } || template.slots.count == 3,
                        "\(id): no room for a private matter with \(alibi.room) and \(hiding.room)")
            }
        }
        #expect(template.decoys.allSatisfy { !$0.detail.isEmpty })
    }

    @Test func theObservatoryStagesOnTheHalleyScene() throws {
        let template = try TemplateLibrary.template("observatory")
        #expect(template.stagedOn == "halley-lens")
        let halley = try CaseRepository().loadCase(id: "halley-lens")
        #expect(Set(template.slots.map(\.id)) == Set(halley.suspects.map(\.id.rawValue)))
        let items = Set([template.stand.id, template.access.log.id, template.movement.record.id, template.motiveRecord.id]
                        + template.alibis.map(\.record.id))
        #expect(items == Set(halley.evidence.map(\.id.rawValue)))
        #expect(ColdCaseStaging.isStageable(template))
    }

    @Test func poolsAreDeepEnough() {
        let pools = GeneratorFixtures.pools
        #expect(pools.names.she.count >= 20 && pools.names.he.count >= 20 && pools.names.family.count >= 30)
        #expect(Set(pools.names.family).count == pools.names.family.count)
        #expect(pools.personas.count >= 8 && pools.motives.count >= 5 && pools.errands.count >= 5 && pools.secrets.count >= 6)
        let campaign = ["vance", "park", "bell", "hale", "brandt", "fenn", "marchetti", "okafor", "vale", "lark", "reyes",
                        "webb", "osei", "quill", "sorel", "finch", "vane", "pike", "harrow"]
        #expect(!pools.names.family.contains { campaign.contains($0.lowercased()) })
        for persona in pools.personas {
            let text = [persona.voice, persona.demeanor].joined(separator: " ").lowercased()
            #expect(!text.contains("secret") && !text.contains("interrogat"))
        }
    }
}
