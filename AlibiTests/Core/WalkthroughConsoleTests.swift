// AlibiTests/Core/WalkthroughConsoleTests.swift
// The lines the debug walkthrough prints for `scripts/device-walk.sh`: the mode and one line per reply.
#if DEBUG
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct WalkthroughConsoleTests {
    func reply(_ text: String, origin: ReplyOrigin, counts: Bool = true) -> SuspectReply {
        SuspectReply(text: text, claims: [], brokeMemories: [], origin: origin, countsAgainstLimit: counts, isPinnable: true)
    }

    @Test func theModeLineNamesTheReason() {
        #expect(ShellWalkthrough.describe(.live) == "live")
        #expect(ShellWalkthrough.describe(.scripted(.forced)) == "scripted(forced)")
        #expect(ShellWalkthrough.describe(.scripted(.modelDownloading)) == "scripted(modelDownloading)")
    }

    @Test func aReplyLineCarriesWhoHowLongWhereFromAndTheText() {
        let line = ShellWalkthrough.replyLine(kind: "ask", suspect: SuspectID(rawValue: "vance"), seconds: 2.3456,
                                              reply: reply("I was in the dome room.\nAll evening.", origin: .model))
        #expect(line == "ALIBI_REPLY kind=ask suspect=vance seconds=2.35 source=model refunded=no "
            + "text=I was in the dome room. All evening.")
    }

    @Test func fallbacksAndRefundsAreTold() {
        let fallback = ShellWalkthrough.replyLine(kind: "present", suspect: SuspectID(rawValue: "park"), seconds: 0.5,
                                                  reply: reply("I have nothing to add.", origin: .fallback(.guardrail), counts: false))
        #expect(fallback.contains(" source=fallback(guardrail) refunded=yes text=I have nothing to add."))
        let scripted = ShellWalkthrough.replyLine(kind: "confront", suspect: SuspectID(rawValue: "bell"), seconds: 0,
                                                  reply: reply("Fine.", origin: .scripted))
        #expect(scripted == "ALIBI_REPLY kind=confront suspect=bell seconds=0.00 source=scripted refunded=no text=Fine.")
        // No reply recorded: the turn was withdrawn and the question refunded.
        let none = ShellWalkthrough.replyLine(kind: "ask", suspect: SuspectID(rawValue: "vance"), seconds: 12, reply: nil)
        #expect(none == "ALIBI_REPLY kind=ask suspect=vance seconds=12.00 source=none refunded=yes text=")
    }

    @Test func theWalkthroughArgumentsAreRead() {
        #expect(ShellWalkthrough.requestedCase(["Alibi", "-AlibiWalk", "halley-lens"]) == "halley-lens")
        #expect(ShellWalkthrough.requestedCase(["Alibi", "-AlibiWalk", ShellWalkthrough.listRequest]) == "list")
        #expect(ShellWalkthrough.requestedCase(["Alibi"]) == nil)
    }
}
#endif
