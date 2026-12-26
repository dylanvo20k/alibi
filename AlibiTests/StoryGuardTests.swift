import Testing
@testable import Alibi

/// Fixtures are verbatim replies from the live model, quoted in docs/QA-REPORT.md.
struct StoryGuardTests {
    let guardian = StoryGuard()

    // Claim texts from the shipped case.
    static let bellCoverWhere = "After the toast I went back down to the reception hall and stayed there all evening. I was by the dessert table, chatting with the other guests."
    static let bellAdmitWhere = "Fine, I slipped up to the Dome Room at about 8:50 to photograph the lens. The case was already open and empty, so I left at once, because I knew exactly how it would look."
    static let bellAdmitCoat = "I collected my camera bag from the coat check at 8:48. I wanted one good photograph of the lens before it disappeared into a private collection."
    static let bellAdmitStairs = "Yes, that was me on the east stairs just before 9:00. I was coming down from the Dome Room after finding the case empty."
    static let bellLens = "The Halley Lens is one of only three like it in the world. I wrote to the observatory twice asking to photograph it up close, and they said no both times."
    static let vanceCoverWhere = "Right after the toast I went down to the gift shop to count the till. I was there until 9:15, when I heard people calling from the Dome Room."
    static let vanceCoverKeys = "I never touched the master key tonight. Theo keeps it on his belt, and that's where it belongs."
    static let vanceArchive = "I opened the display case with the master key and carried the lens down to the archive. It is in a box of star charts, perfectly safe, and no one can sell what no one can find."
    static let parkKeys = "All right, I'll own it. Dr. Vance asked me for the master key at 8:35 and I signed it out for her; she handed it back at 9:05, and I know I shouldn't have lent it."

    // MARK: QA-6: "who did it?" with nothing served

    @Test(arguments: [
        "I was the one who had the right connections—the Halley Lens is a treasure, and I've always had a knack for getting what I want. I saw the case open, but I wasn't near it—someone else must've had the nerve.",
        "Well, this one just didn't unfold like I'd planned.",
    ])
    func confessionLikeRepliesAreRejected(reply: String) {
        let problems = guardian.problems(in: reply, context: .init(served: [], said: [Self.bellLens]))
        #expect(problems != nil)
    }

    @Test func whoDidItReplyNamesEachProblem() throws {
        let reply = "I was the one who had the right connections—the Halley Lens is a treasure, and I've always had a knack for getting what I want. I saw the case open, but I wasn't near it—someone else must've had the nerve."
        let problems = try #require(guardian.problems(in: reply, context: .init(served: [])))
        #expect(problems.contains("unserved: i was the one"))
        #expect(problems.contains("unserved: i saw the case"))
        #expect(problems.contains("unserved: someone else must"))
    }

    /// Bell's own stock lines, which the interrogator hands the guard as part of what he may say.
    static let bellLines = ["I'm sure I couldn't say. I don't keep track of such things.",
                            "Let's not go down that road. Ask me something about the evening.",
                            "Interesting, I'm sure, but it means nothing to me."]

    @Test func plainDeflectionsPass() {
        for reply in [
            "I couldn't say. I don't keep track of who's moving things around.",
            "I'm sure I couldn't say. I don't keep track of such things.",
            "Interesting, I'm sure, but it means nothing to me.",
        ] {
            #expect(guardian.problems(in: reply, context: .init(served: [], ownLines: Self.bellLines)) == nil, "\(reply)")
        }
    }

    /// This reply used to pass as a plain deflection. With nothing served, "I was busy admiring the Halley
    /// Lens" is something the suspect did that no memory holds, and the guard now says so (rule 5).
    @Test func aDeflectionThatAddsAnActionNoLongerPasses() throws {
        let reply = "I couldn't say—I was busy admiring the Halley Lens, just like I always do. I don't keep track of who's moving things around."
        let context = StoryGuard.Context(served: [], said: [Self.bellLens], ownLines: Self.bellLines)
        let problems = try #require(guardian.problems(in: reply, context: context))
        #expect(problems == ["unfounded: i was busy admiring the halley lens"])
        var before = context
        before.checksGrounding = false
        #expect(guardian.problems(in: reply, context: before) == nil)
    }

    @Test func servedAdmissionMayUseItsOwnWords() {
        // Vance's archive admission really does say "I opened".
        let reply = "Very well. I opened the display case with the master key and carried the lens down to the archive. It is in a box of star charts, perfectly safe."
        #expect(guardian.problems(in: reply, context: .init(served: [Self.vanceArchive], isAdmission: true)) == nil)
    }

    // MARK: Invented events on an irrelevant present

    @Test func inventedEventWithNothingServedIsRejected() {
        let reply = "Doesn't ring any bells for me, sorry. I was just checking the east corridor—light's flickering near the old storage closet."
        #expect(guardian.problems(in: reply, context: .init(served: [])) != nil)
    }

    @Test func repeatingAnEarlierClaimIsNotAnInventedEvent() {
        let said = "After the toast I did my round of the ground floor, past the gift shop and then up the east stairs."
        let reply = "Like I said, I did my round of the ground floor after the toast."
        #expect(guardian.problems(in: reply, context: .init(served: [], said: [said])) == nil)
    }

    // MARK: QA-7: garbled admissions

    @Test(arguments: [
        "I was on the east stairs just before 9:00—saw the case open, the lens gone. I grabbed my camera, but the ticket's a bit fuzzy… must've left it near the coat rack.",
        "…the air was thick with the scent of old brass. The ticket doesn't name a face, but I know a few who'd trade a lens for a legend. I was already halfway out when the case gave way—something swift, something clever.",
    ])
    func garbledCoatTicketAdmissionsAreRejected(reply: String) throws {
        let context = StoryGuard.Context(served: [Self.bellAdmitWhere, Self.bellAdmitCoat, Self.bellAdmitStairs], isAdmission: true)
        let problems = try #require(guardian.problems(in: reply, context: context))
        #expect(problems.contains("drops time: 8:48"))
        #expect(problems.contains("drops time: 8:50"))
    }

    @Test func closeAdmissionPasses() {
        let reply = "All right. I collected my camera bag from the coat check at 8:48 and slipped up to the Dome Room at about 8:50 to photograph the lens. The case was already open and empty, so I left, and I was coming down the east stairs just before 9:00."
        let context = StoryGuard.Context(served: [Self.bellAdmitWhere, Self.bellAdmitCoat, Self.bellAdmitStairs], isAdmission: true)
        #expect(guardian.problems(in: reply, context: context) == nil)
    }

    @Test func parksGoodAdmissionPasses() {
        let reply = "I lent the master key to Dr. Vance at 8:35. She asked me for it and handed it back at 9:05. I know I shouldn't have."
        #expect(guardian.problems(in: reply, context: .init(served: [Self.parkKeys], isAdmission: true)) == nil)
    }

    // MARK: Contradicting the cover served this turn

    @Test func vanceRemainingNearTheDisplayContradictsHerGiftShopCover() throws {
        let reply = "I remained near the display throughout the evening, as I have done for twelve years. By 9:15, the case was open and the lens had vanished."
        let problems = try #require(guardian.problems(in: reply, context: .init(served: [Self.vanceCoverWhere])))
        #expect(problems.contains("contradicts: throughout the evening"))
    }

    @Test func bellMovingContradictsStayingAllEvening() {
        let reply = "After the toast I slipped up to see the lens one more time."
        #expect(guardian.problems(in: reply, context: .init(served: [Self.bellCoverWhere])) != nil)
    }

    @Test func neverTouchedAgainstITouched() {
        let reply = "I touched the master key only for a moment."
        #expect(guardian.problems(in: reply, context: .init(served: [Self.vanceCoverKeys])) != nil)
    }

    @Test func faithfulCoverPasses() {
        let reply = "Right after the toast I went down to the gift shop to count the till, and I was there until 9:15."
        #expect(guardian.problems(in: reply, context: .init(served: [Self.vanceCoverWhere])) == nil)
        let bell = "I went back down to the reception hall after the toast and stayed there all evening, by the dessert table."
        #expect(guardian.problems(in: bell, context: .init(served: [Self.bellCoverWhere])) == nil)
    }
}
