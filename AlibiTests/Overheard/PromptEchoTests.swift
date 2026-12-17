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
    }

    @Test(arguments: [
        "Keep your voice down. The detective is just over there.",
        "I counted the gift shop till from 8:30 until 9:15—the volunteers had gone home.",
        "Theo said he saw me on the stairs? He is mistaken.",
    ])
    func letsOrdinarySpeechThrough(_ text: String) {
        #expect(!PromptEcho.isEcho(text))
    }
}
