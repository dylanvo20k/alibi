import Testing
@testable import Alibi

struct ClaimGuardTests {
    let guardian = ClaimGuard()
    let entities: Set<String> = ["Dr. Imogen Vance", "Imogen", "Vance", "Theo Park", "Theo", "Park",
                                 "Marcus Bell", "Marcus", "Bell", "Dome Room", "Archive", "Gift shop till log"]

    @Test func cleanTextPasses() {
        #expect(guardian.violations(in: "I was standing near the back, enjoying the evening.", allowed: [], caseEntities: entities) == nil)
    }

    @Test func unknownEntityIsFlagged() {
        let v = guardian.violations(in: "I saw Theo Park near the archive.", allowed: ["Dome Room"], caseEntities: entities)
        #expect(v == ["archive", "theo park"])
    }

    @Test func allowedEntityPassesCaseInsensitivelyWithArticles() {
        let allowed: Set<String> = ["I gave the toast in the Dome Room at 8:30."]
        #expect(guardian.violations(in: "The dome room was crowded.", allowed: allowed, caseEntities: entities) == nil)
    }

    @Test func partialNamePassesWhenFullNameAllowed() {
        #expect(guardian.violations(in: "Theo was at the door.", allowed: ["theo park"], caseEntities: entities) == nil)
    }

    @Test func fullNamePassesWhenPartialNameAllowedAsEntity() {
        #expect(guardian.violations(in: "Theo Park was at the door.", allowed: ["Theo"], caseEntities: entities) == nil)
    }

    @Test func honorificsAreIgnored() {
        #expect(guardian.violations(in: "Dr. Vance was upset.", allowed: ["Imogen Vance"], caseEntities: entities) == nil)
    }

    @Test func noSubstringFalsePositives() {
        #expect(guardian.violations(in: "Mr. Bellamy rang the parking attendant.", allowed: [], caseEntities: entities) == nil)
    }

    @Test(arguments: [
        ("8:30", "8:30"), ("20:30", "8:30"), ("8:30 pm", "8:30"), ("8.30", "8:30"), ("8:30pm", "8:30"),
        ("9 pm", "9:00"), ("9 o'clock", "9:00"), ("nine o'clock", "9:00"), ("half past eight", "8:30"),
        ("quarter past nine", "9:15"), ("quarter to nine", "8:45"), ("eight thirty", "8:30"),
        ("eight forty-five", "8:45"), ("nine fifteen", "9:15"),
    ])
    func timesCanonicalize(input: String, expected: String) {
        #expect(ClaimGuard.canonicalTime("at \(input) tonight") == expected)
    }

    @Test func unservedTimeIsFlagged() {
        let v = guardian.violations(in: "I left at 8:45.", allowed: ["I was there from 8:30 until 9:15."], caseEntities: entities)
        #expect(v == ["8:45"])
    }

    @Test func timeAllowedInDifferentSpellingPasses() {
        #expect(guardian.violations(in: "It was half past eight.", allowed: ["20:30"], caseEntities: entities) == nil)
        #expect(guardian.violations(in: "Around 9 pm.", allowed: ["9:00"], caseEntities: entities) == nil)
    }

    @Test func engineStyleTermsAreAccepted() {
        // SuspectMind.allowedTerms() yields forms like "8:30" and "8 pm" and lowercase entities.
        let allowed: Set<String> = ["8:30", "10 pm", "dome room", "dr. imogen vance"]
        #expect(guardian.violations(in: "At 8:30 Dr. Vance spoke in the Dome Room; we closed at 10 pm.", allowed: allowed, caseEntities: entities) == nil)
    }

    @Test func numbersThatAreNotTimesAreIgnored() {
        #expect(guardian.violations(in: "The lens was ground in 1910 and I have 12 keys.", allowed: [], caseEntities: entities) == nil)
    }

    @Test func duplicatesAndNestedMentionsAreReportedOnce() {
        let v = guardian.violations(in: "Marcus Bell, yes, Marcus Bell. Bell again.", allowed: [], caseEntities: entities)
        #expect(v == ["marcus bell"])
    }

    @Test func mentionsFindsEntitiesAndTimes() {
        let m = guardian.mentions(in: "Theo met me in the Archive at 9:05.", caseEntities: entities)
        #expect(m == ["theo", "archive", "9:05"])
    }
}
