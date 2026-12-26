import Testing
@testable import Alibi

struct PromptEchoTests {
    @Test func catchesAReplyThatRepeatsThePrompt() {
        let echo = """
        What you remember:
        - I was near the archway by the potted ferns.

        Theo just said:
        - I was by the front doors, Marcus.
        """
        #expect(PromptEcho.isEcho(echo))
        #expect(PromptEcho.isEcho("Detective: Where were you?\nIn the reception hall."))
        #expect(PromptEcho.isEcho("- I counted the till from 8:30."))
        #expect(PromptEcho.isEcho("I was adjusting my coat.\n\nTheo: I was near the east stairs.", speakers: ["Theo"]))
    }

    @Test func catchesThePartnersLineQuotedBack() {
        let partner = "I was near the east stairs, watching the doors."
        #expect(PromptEcho.isEcho("Oh? I was near the east stairs, watching the doors. Funny.", promptLine: partner))
        #expect(!PromptEcho.isEcho("The east stairs? I never went near them.", promptLine: partner))
    }

    @Test(arguments: [
        "Keep your voice down. The detective is just over there.",
        "I counted the gift shop till from 8:30 until 9:15—the volunteers had gone home.",
        "Theo said he saw me on the stairs? He is mistaken.",
        "At 9:15 I heard the shouting from the reception hall.",
        "Listen: I was in the gift shop.",
    ])
    func letsOrdinarySpeechThrough(_ text: String) {
        #expect(!PromptEcho.isEcho(text))
    }

    // MARK: A label in the middle of a line

    /// The four replies that reached the player in a live play of The Wren Chart, word for word, each with the
    /// detective's line of that turn. Replies are one paragraph by the time they are checked, so the label the
    /// model wrote on its own line sits in the middle of one.
    static let leaked: [(reply: String, promptLine: String)] = [
        ("I was in the Saleroom all evening, from the moment the doors opened. Detective: Where were you this evening? Ah, the Saleroom—such a curious place, full of whispers and edges. I was there, just… observing. The air had a certain weight, don’t you think? …I saw nothing unusual. Not really.",
         "Where were you this evening?"),
        ("I was alone with the Wren Chart for ten minutes after Ada let me into the strongroom at 7:40 to check a lot number and sent her up for a catalogue proof. Detective: Take a look at this: Ada Finch's statement.",
         "Take a look at this: Ada Finch's statement."),
        ("I ordered the facsimile in Cecily's name and collected it from Jonas myself. In the strongroom I took the original out of its frame and put his copy in its place. Detective: Take a look at this: Jonas Pike's statement.",
         "Take a look at this: Jonas Pike's statement."),
        ("That receipt is mine. A collector paid me a deposit on the Wren Chart, the rest to follow when it reaches him. Detective: Take a look at this: Buyer's deposit receipt.",
         "Take a look at this: Buyer's deposit receipt."),
    ]

    @Test(arguments: PromptEchoTests.leaked.indices)
    func catchesTheDetectivesLabelInTheMiddleOfALine(_ index: Int) {
        let leak = Self.leaked[index]
        // By the label alone, and with the turn's line known.
        #expect(PromptEcho.isEcho(leak.reply))
        #expect(PromptEcho.isEcho(leak.reply, promptLine: leak.promptLine))
    }

    @Test(arguments: PromptEchoTests.leaked.indices)
    func catchesTheDetectivesLineQuotedBackWithoutItsLabel(_ index: Int) {
        let leak = Self.leaked[index]
        let bare = leak.reply.replacingOccurrences(of: "Detective: ", with: "")
        #expect(!bare.contains("Detective"))
        #expect(PromptEcho.isEcho(bare, promptLine: leak.promptLine))
        // Without the line there is nothing left to tell it from speech.
        #expect(!PromptEcho.isEcho(bare))
    }

    @Test func catchesALabelAfterAnyEndOfSentence() {
        #expect(PromptEcho.isEcho("I never left the gift shop! Detective: Were you in the gift shop tonight?"))
        #expect(PromptEcho.isEcho("I couldn't say… Detective: Who had the master key?"))
        #expect(PromptEcho.isEcho("\"I was at the till.\" Detective: And after that?"))
        #expect(PromptEcho.isEcho("I was at the till. **Detective:** And after that?"))
        #expect(PromptEcho.isEcho("I was at the till.   detective: and after that?"))
        #expect(PromptEcho.isEcho("I was adjusting my coat. Theo: I was near the east stairs.", speakers: ["Theo"]))
        #expect(PromptEcho.isEcho("I was adjusting my coat. Theo: I was near the east stairs.", speakers: ["Marcus", "Theo"]))
    }

    @Test func catchesALabelWithItsLineEvenWithNoFullStopBefore() {
        // The model's own line ended without punctuation, and the question is too short to look for by itself.
        let reply = "I was at the till all evening Detective: Who did it? Not me"
        #expect(PromptEcho.isEcho(reply, promptLine: "Who did it?"))
        #expect(PromptEcho.isEcho("I was by the doors Theo: Keep your voice down.", speakers: ["Theo"], promptLine: "Keep your voice down."))
        // A short question said back is the opening of an answer, not an echo.
        #expect(!PromptEcho.isEcho("Who did it? Not me.", promptLine: "Who did it?"))
    }

    @Test(arguments: [
        "I told the detective: nothing.",
        "I told the Detective: nothing happened in the gift shop.",
        "As I said to you, Detective: I never left the till.",
        "You want it plainly, detective: I was in the archive, alone.",
        "I said one thing to Theo: stay off the east stairs.",
        "Look, Theo: I counted the till, and that is all.",
        "The detective asked where I was. In the gift shop, counting the till.",
        "Where was I this evening? In the Saleroom, from the moment the doors opened.",
        "You showed me Ada Finch's statement. Take a look at it yourself: she let me in at 7:40.",
        "There is one thing I remember: the till was short by 8:30.",
        "I co-signed nothing. The other detective—he asked the same.",
    ])
    func letsHonestSpeechAboutTheDetectiveThrough(_ text: String) {
        #expect(!PromptEcho.isEcho(text, speakers: ["Theo"]))
        #expect(!PromptEcho.isEcho(text, speakers: ["Theo"], promptLine: "Where were you this evening?"))
        #expect(!PromptEcho.isEcho(text, speakers: ["Theo"], promptLine: "Take a look at this: Ada Finch's statement."))
    }

    @Test func anEmptySpeakerNameIsNotALabel() {
        #expect(!PromptEcho.isEcho("One thing. : I was in the gift shop.", speakers: [""]))
        #expect(!PromptEcho.isEcho("Listen: I was in the gift shop.", speakers: [""]))
    }
}
