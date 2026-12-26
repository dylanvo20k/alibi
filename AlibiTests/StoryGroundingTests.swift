// AlibiTests/StoryGroundingTests.swift
// `StoryGuard` rule 5: what a suspect says they did, saw or were must come from what they remember. The
// replies are the live model's own, from the measuring runs of scripts/live-replies.sh over the shipped
// cases, each with the claims the engine had served.
import Foundation
import Testing
@testable import Alibi

struct StoryGroundingTests {
    let guardian = StoryGuard()

    /// A suspect of a shipped case and what the guard is given about them.
    struct Witness {
        let caseFile: CaseFile
        let suspect: Suspect

        init(_ caseID: String, _ suspectID: String) throws {
            caseFile = try CaseRepository().loadCase(id: caseID)
            suspect = try #require(caseFile.suspects.first { $0.id.rawValue == suspectID })
        }

        func claim(_ id: String) throws -> String {
            try #require(caseFile.allClaims.first { $0.id.rawValue == id }).text
        }

        /// `served` this turn and `said` before, as claim IDs; `asked` is the detective's line.
        func context(served: [String], said: [String] = [], asked: String = "") throws -> StoryGuard.Context {
            let lines = suspect.fallbackLines
            return StoryGuard.Context(served: try served.map(claim), said: try said.map(claim),
                                      ownLines: [lines.dontKnow, lines.deflect, lines.noEffect],
                                      background: [caseFile.setting, asked])
        }
    }

    func problems(_ reply: String, _ context: StoryGuard.Context) -> [String] {
        guardian.problems(in: reply, context: context) ?? []
    }

    // MARK: What the model added

    @Test func anActionNoMemoryHoldsIsUnfounded() throws {
        let bell = try Witness("halley-lens", "bell")
        let context = try bell.context(served: ["bell-lens/truth"], asked: "Who did it?")
        let found = problems("I was sipping champagne near the main archway when the case was open—no one else seemed to notice. "
            + "The Halley Lens was gone, just like I’ve seen rare instruments vanish before. "
            + "I only spoke to the curator briefly, and he looked uneasy.", context)
        #expect(found.contains("unfounded: i sipping"))
        #expect(found.contains("unfounded: i seen"))

        let hale = try Witness("kestrel-violin", "hale")
        let admitted = ["hale-whereabouts/admission", "hale-violin/truth"]
        let where_ = try hale.context(served: admitted, said: ["hale-bread-bin/admission"], asked: "Where is it now?")
        #expect(problems("I found it in the bread bin, wrapped in a tablecloth under the rolls—not a scratch on it.", where_)
            .contains("unfounded: i found"))
    }

    @Test func aPlaceNoMemoryHoldsIsUnfounded() throws {
        let vale = try Witness("prompt-book", "vale")
        let context = try vale.context(served: ["vale-whereabouts/cover"], asked: "Where were you after a quarter to seven?")
        let found = problems("I was backstage, adjusting my mask—the lights were humming, and the clock kept mocking me. "
            + "I heard Maud’s voice near the prompt desk, but I didn’t look.", context)
        #expect(found.contains("unfounded: i was backstage"))
        #expect(found.contains("unfounded: i heard"))
        // His own cover, in his own words, stands.
        #expect(problems("I've been in make-up since a quarter to seven, and you don't rush a face like this.", context).isEmpty)
    }

    @Test func aDenialNoMemoryMakesIsUnfounded() throws {
        let vance = try Witness("halley-lens", "vance")
        let who = try vance.context(served: ["vance-lens/truth"], asked: "Who did it?")
        #expect(problems("I have looked after the Halley Lens for twelve years. I would know it anywhere. "
            + "I did not see anyone near the display case after the toast.", who)
            == ["denies: i did not see anyone near the display case"])

        // The sentence that took an admission back in the earlier evidence.
        let hale = try Witness("kestrel-violin", "hale")
        let after = try hale.context(served: ["hale-violin/truth"],
                                     said: ["hale-whereabouts/admission", "hale-keys/admission", "hale-bread-bin/admission"],
                                     asked: "Who did it?")
        let found = problems("I didn’t see anyone near Compartment 3 after the bell, and I didn’t touch the case.", after)
        #expect(found.contains("denies: i didn't see anyone near compartment 3"))
        #expect(found.contains("denies: i didn't touch the case"))
    }

    @Test func aSentenceFromNowhereIsUnfounded() throws {
        let hale = try Witness("kestrel-violin", "hale")
        let context = try hale.context(served: ["hale-whereabouts/cover", "hale-violin/truth"],
                                       asked: "Where were you between eleven and midnight?")
        let reply = "I was in the galley, polishing glasses from eleven till midnight, just as Miss Moraes called out. "
            + "I never set foot outside it. The air was thick with steam and the smell of burnt sugar."
        #expect(problems(reply, context) == ["unfounded sentence: The air was thick with steam and the smell of burnt sugar."])

        let okafor = try Witness("prompt-book", "okafor")
        let store = try okafor.context(served: ["okafor-store/deflection"], asked: "Did anyone come through the prop store tonight?")
        let found = problems("I locked the door tight—same as always—and didn’t see a soul pass by. "
            + "The velvet curtains stayed put, the lanterns didn’t flicker, and the tools hung just where I left them.", store)
        #expect(found.contains("unfounded: i left"), "the tools hung just where I left them")
        #expect(found.contains { $0.hasPrefix("denies: ") }, "and didn't see a soul pass by")
    }

    // MARK: What stands

    @Test func tellingWhatWasServedStands() throws {
        let vance = try Witness("halley-lens", "vance")
        let context = try vance.context(served: ["vance-lens/truth", "vance-whereabouts/admission"],
                                        said: ["vance-toast/truth"], asked: "Where is it now?")
        #expect(problems("I have looked after the Halley Lens for twelve years. It was in its case when I raised my glass "
            + "in the Dome Room. I went downstairs after staying alone for a while.", context).isEmpty)

        let park = try Witness("halley-lens", "park")
        let round = try park.context(served: ["park-whereabouts/truth", "park-stairs/truth"], asked: "What were you really doing tonight?")
        #expect(problems("I was doing my round of the ground floor, past the gift shop, then up the east stairs. "
            + "I stood by the front doors from 9:00 until the shouting started at 9:15. "
            + "I saw Mr. Bell coming down the stairs from the Dome Room.", round).isEmpty)
    }

    @Test func colourAroundTheMemoryStands() throws {
        let marchetti = try Witness("prompt-book", "marchetti")
        let context = try marchetti.context(served: ["marchetti-whereabouts/cover", "marchetti-curtain/truth"],
                                            asked: "Where were you between seven and the alarm?")
        #expect(problems("Ah, my dear, I was in my office, counting the advance, the door shut, the ledger open—no footfall, "
            + "no sound but the ticking of the clock. The Orpheum held its breath, waiting for the curtain’s sigh. "
            + "I never stepped downstairs—the stage remained a dream.", context).isEmpty)
    }

    @Test func notKnowingStands() throws {
        let park = try Witness("halley-lens", "park")
        let nothing = try park.context(served: [], asked: "What do you make of Marcus Bell?")
        #expect(problems(park.suspect.fallbackLines.dontKnow, nothing).isEmpty)
        #expect(problems("I couldn't say. I don't know the man.", nothing).isEmpty)
        // A habit is not a claim about the evening.
        #expect(problems("I don't gossip about the guests.", nothing).isEmpty)
        let where_ = try park.context(served: ["park-whereabouts/truth"], asked: "Where is it now?")
        #expect(problems("From 9:00 I stood by the front doors until the shouting started at 9:15. I didn't see it.", where_).isEmpty)
    }

    @Test func seeingWhatTheMemoryShowsStands() throws {
        let lark = try Witness("prompt-book", "lark")
        let context = try lark.context(served: ["lark-desk/admission"], said: ["lark-whereabouts/admission"],
                                       asked: "What did you see from up there?")
        #expect(problems("I was up in the fly gallery from five to seven until twenty-five past, running lines where nobody could hear. "
            + "From there, I saw the prompt corner at 7:08—the desk was empty and the book was gone. Maud wasn't there either.",
            context).isEmpty)
    }

    // MARK: Leaving out what was added

    @Test func anAddedSentenceIsLeftOutAndTheRestKept() throws {
        let vance = try Witness("halley-lens", "vance")
        let who = try vance.context(served: ["vance-lens/truth"], asked: "Who did it?")
        let cut = try #require(guardian.trimmed("I have looked after the Halley Lens for twelve years. I would know it anywhere. "
            + "I did not see anyone near the display case after the toast.", context: who))
        #expect(cut.text == "I have looked after the Halley Lens for twelve years. I would know it anywhere.")
        #expect(cut.dropped == ["I did not see anyone near the display case after the toast."])
        #expect(problems(cut.text, who).isEmpty)

        let hale = try Witness("kestrel-violin", "hale")
        let cover = try hale.context(served: ["hale-whereabouts/cover", "hale-violin/truth"], asked: "Where were you?")
        let steam = try #require(guardian.trimmed("I was in the galley, polishing glasses from eleven till midnight. "
            + "I never set foot outside it. The air was thick with steam and the smell of burnt sugar.", context: cover))
        #expect(steam.text == "I was in the galley, polishing glasses from eleven till midnight. I never set foot outside it.")
    }

    /// Inside a sentence the cut is made at a dash, and the sentence is closed where it was cut.
    @Test func anAddedStretchIsCutAtTheDash() throws {
        let hale = try Witness("kestrel-violin", "hale")
        let context = try hale.context(served: ["hale-whereabouts/admission", "hale-brandt/truth"], asked: "What were you doing?")
        let cut = try #require(guardian.trimmed("I went to the compartments at 11:20 and was back in the galley by 11:32—"
            + "I didn’t see anyone near Compartment 3.", context: context))
        #expect(cut.text == "I went to the compartments at 11:20 and was back in the galley by 11:32.")
        #expect(cut.dropped == ["I didn’t see anyone near Compartment 3."])

        // Only the end of a sentence is cut, never its beginning or its middle: a piece from the middle of
        // "I didn't see anyone, but the Kestrel—the one with the little bird—was found in the bread bin" was
        // once all that was left of a reply.
        let bird = try hale.context(served: ["hale-violin/truth"], said: ["hale-whereabouts/admission"], asked: "Who did it?")
        let whole = "I didn’t see anyone near Compartment 3 after the bell, but the Kestrel—the one with the little bird "
            + "carved on the scroll—was found in the bread bin."
        #expect(guardian.trimmed(whole, context: bird)?.text == nil, "its first stretch is unsound, so the sentence goes")
        let tail = try #require(guardian.trimmed("The Kestrel’s the one with the little bird carved on the scroll—"
            + "I never touched it—and Miss Moraes says it’s worth more than this whole carriage.", context: bird))
        #expect(tail.text == "The Kestrel’s the one with the little bird carved on the scroll.")
        #expect(tail.dropped == ["I never touched it—and Miss Moraes says it’s worth more than this whole carriage."])
    }

    @Test func clearingEveryoneElseIsLeftOut() throws {
        let fenn = try Witness("kestrel-violin", "fenn")
        let context = try fenn.context(served: ["fenn-violin/truth"], asked: "Who did it?")
        #expect(problems("I heard Lidia lock her door at eleven. No one else touched it.", context) == ["unserved: no one"])
        let cut = try #require(guardian.trimmed("I heard Lidia lock her door at eleven. No one else touched it.", context: context))
        #expect(cut.text == "I heard Lidia lock her door at eleven.")
        // A memory that says "nobody" may be told.
        let okafor = try Witness("prompt-book", "okafor")
        let store = try okafor.context(served: ["okafor-store/deflection"], asked: "Did anyone come through?")
        #expect(problems("The store was locked, same as every show, and nobody came through it.", store).isEmpty)
    }

    @Test func nothingIsTrimmedWhenNothingIsWrongOrNothingWouldBeLeft() throws {
        let bell = try Witness("halley-lens", "bell")
        let context = try bell.context(served: ["bell-lens/truth"], asked: "Who did it?")
        #expect(guardian.trimmed("The Halley Lens is one of only three like it in the world.", context: context)?.text == nil)
        #expect(guardian.trimmed("I was sipping champagne near the main archway. I only spoke to the curator briefly.",
                                 context: context)?.text == nil)
        var off = context
        off.checksGrounding = false
        #expect(guardian.trimmed("The Halley Lens is one of only three. I was sipping champagne near the archway.", context: off)?.text == nil)
    }

    // MARK: Telling what was served

    /// Asked where the cup is, with the boathouse claim served, he said his lantern-room admission again:
    /// nothing false, and nothing of what the engine recorded him as saying.
    @Test func aReplyThatTellsNothingServedIsTurnedDown() throws {
        let marrow = try Witness("fairweather-cup", "marrow")
        let context = try marrow.context(served: ["marrow-boathouse/truth"], said: ["marrow-watch/admission"],
                                         asked: "Where is it now?")
        let repeated = try marrow.claim("marrow-watch/admission")
        #expect(problems(repeated, context) == ["tells nothing served"])
        #expect(problems("Tolley has charge of the boathouse and the tender. The lifebuoy locker by the slip door is never locked.",
                         context).isEmpty)
        // One of several served claims is enough.
        let two = try marrow.context(served: ["marrow-boathouse/truth", "marrow-storm/truth"], asked: "Where is it now?")
        #expect(problems("Nothing has come on or off this rock since four o'clock.", two).isEmpty)
        // With nothing served there is nothing to tell.
        #expect(!guardian.toldNothing(in: "I couldn't say.", served: []))
    }

    // MARK: The parts

    @Test func firstPersonClausesAreRead() {
        let read = StoryGuard.firstPerson(in: "I never set foot outside it, and I was just by the dessert table when I heard it.")
        #expect(read.map(\.word) == ["set", "by", "heard"])
        #expect(read.map(\.negated) == [true, false, false])
        #expect(read.map(\.isBeing) == [false, true, false])
        #expect(read[1].rest == ["dessert", "tabl"])
        #expect(StoryGuard.firstPerson(in: "I did not go. I was not there. I haven't seen it.").map(\.negated) == [true, true, true])
        // A habit or an inability is not a statement about the evening.
        #expect(StoryGuard.firstPerson(in: "I don't gossip. I can't say. I won't guess.").isEmpty)
        #expect(StoryGuard.firstPerson(in: "Yes, I.").first?.word == nil)
        // The subject carries over a conjunction.
        let carried = StoryGuard.firstPerson(in: "I gave the toast and watched the stars from the roof.")
        #expect(carried.map(\.word) == ["gave", "watched"])
        #expect(carried[1].rest == ["star", "roof"])
        #expect(StoryGuard.firstPerson(in: "The Orpheum held its breath, waiting for the curtain.").isEmpty)
    }

    @Test func everyFormOfAWordHasOneLemma() {
        for forms in [["step", "steps", "stepped", "stepping"], ["leave", "leaves", "left", "leaving"],
                      ["polish", "polishes", "polished", "polishing"], ["see", "saw", "seen", "seeing"],
                      ["take", "took", "taken", "taking"], ["go", "went", "gone"], ["do", "did", "done", "doing"],
                      ["glass", "glasses"], ["call", "called", "calling"]] {
            #expect(Set(forms.map(StoryGuard.lemma)).count == 1, "\(forms)")
        }
        #expect(StoryGuard.lemma("stepped") != StoryGuard.lemma("stopped"))
    }

    @Test func textIsCutIntoSentencesAndClauses() {
        #expect(StoryGuard.sentences(of: "One. Two!  Three? Four… five") == ["One.", "Two!", "Three?", "Four…", "five"])
        #expect(StoryGuard.sentences(of: "I saw Mr. Bell. He ran.") == ["I saw Mr. Bell.", "He ran."], "a title does not end a sentence")
        #expect(StoryGuard.sentences(of: "An order signed C. Harrow. I believed it.").count == 2, "nor does an initial")
        #expect(StoryGuard.clauses(of: "I went up, and I came down—before the bell.")
                == [["i", "went", "up"], ["i", "came", "down"], ["the", "bell"]])
    }

    @Test func aShortSentenceIsNotJudgedByItsWords() {
        // Two content words at most: too little to call it an invention.
        #expect(guardian.unfounded(in: "Strange weather, that.", memory: [], background: []).isEmpty)
        #expect(guardian.unfounded(in: "Storms like this always bring a certain energy.", memory: [], background: [])
                == ["unfounded sentence: Storms like this always bring a certain energy."])
    }
}

// MARK: - In the turn

struct StoryGroundingTurnTests {
    typealias F = LiveTestFixture
    typealias T = LiveInterrogatorErrorTests

    /// A sentence the suspect added is left out; the rest is the model's reply, with no second generation.
    @Test func anAddedTailIsLeftOut() async throws {
        let h = T.make([.reply("I gave the toast in the Dome Room at 8:30. I did not see anyone near the display afterwards.")])
        let (partials, reply) = try await T.run(h.interrogator, .question("Tell me about the toast."))
        let r = try #require(reply)
        #expect(r.origin == .model)
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(r.claims == [ClaimID(rawValue: "ada-toast/truth")])
        #expect(partials.last == r.text, "the shortened reply replaces what streamed")
        #expect(h.script.prompts.count == 1 && h.script.discards == 0)
        #expect(h.script.prompts[0].contains(SuspectPromptBuilder.tellLine))
    }

    /// A reply that tells nothing of what was served is asked for again with the strict line.
    @Test func aReplyThatTellsNothingServedIsRegeneratedOnce() async throws {
        let h = T.make([.reply("I couldn't say, Detective."), .reply("I gave the toast in the Dome Room at 8:30.")])
        let r = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .model)
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(h.script.prompts.count == 2 && h.script.discards == 1)
        #expect(!h.script.prompts[0].contains(SuspectPromptBuilder.strictLine))
        #expect(h.script.prompts[1].contains(SuspectPromptBuilder.strictLine))
    }

    /// Asked to tell what it remembers, the model sometimes hands the list back. The words are the
    /// suspect's; the list markers are not speech and are dropped before anything is checked.
    @Test func aReplyHandedBackAsAListIsSpokenAsSpeech() async throws {
        #expect(LiveInterrogator.tidy("- I gave the toast.\n- It was 8:30.") == "I gave the toast. It was 8:30.")
        #expect(LiveInterrogator.tidy("\u{2022} One.\n* Two.") == "One. Two.")
        #expect(LiveInterrogator.tidy("Well - yes.") == "Well - yes.", "a dash inside a line is the model's")
        let h = T.make([.reply("- I gave the toast in the Dome Room at 8:30.")])
        let r = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .model)
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(h.script.prompts.count == 1)
    }

    @Test func theConsoleLineNamesWhatWasLeftOut() {
        #expect(LiveDiagnostics.guardLine(who: "vance", tripped: .storyGuard, action: .trimmed, detail: ["I did not see anyone."])
                == "ALIBI_LIVE guard who=vance tripped=story-guard action=trimmed detail=I did not see anyone.")
    }

    /// Twice invented: the engine's words.
    @Test func twoInventedRepliesGiveTheEnginesWords() async throws {
        let h = T.make([.reply("I gave the toast, then I wandered the east corridor for a while."),
                        .reply("I gave the toast and watched the stars from the roof.")])
        let r = try await T.ask(h.interrogator, "Tell me about the toast.")
        #expect(r.origin == .fallback(.guardFailed))
        #expect(r.text == "I gave the toast in the Dome Room at 8:30.")
        #expect(r.isPinnable && r.countsAgainstLimit)
    }

    /// The suspect's own stock line is always theirs to say.
    @Test func theSuspectsOwnLineStands() async throws {
        let h = T.make([.reply(F.ada.fallbackLines.dontKnow)])
        let r = try await T.ask(h.interrogator, "What about the weather?")
        #expect(r.origin == .model)
        #expect(r.text == F.ada.fallbackLines.dontKnow)
    }
}
