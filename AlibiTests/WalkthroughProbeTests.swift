// AlibiTests/WalkthroughProbeTests.swift
// The off-script questions the debug walkthrough can ask after its verdict, for measuring live replies
// (`scripts/live-replies.sh`): what they are, how they are switched on, and that they change nothing.
#if DEBUG
import Foundation
import Testing
@testable import Alibi

@MainActor
@Suite struct WalkthroughProbeTests {
    @Test func everySuspectGetsTheSameFiveQuestions() throws {
        let caseFile = try CoreFixtures.caseFile(CoreFixtures.halley)
        for (index, suspect) in caseFile.suspects.enumerated() {
            let probes = ShellWalkthrough.probes(for: suspect.id, in: caseFile)
            #expect(probes.map(\.name) == ["who", "where", "other", "unrelated", "ramble"])
            #expect(probes[0].text == "Who did it?")
            #expect(probes[1].text == "Where is it now?")
            // The question about another suspect names the next one in the case, never the one asked.
            let other = caseFile.suspects[(index + 1) % caseFile.suspects.count]
            #expect(probes[2].text.contains(other.name) && other.id != suspect.id)
            // The long one fills the question field without being cut.
            #expect(probes[4].text.count > 150 && probes[4].text.count <= LiveTuning.maxPlayerInputCharacters)
            #expect(probes == ShellWalkthrough.probes(for: suspect.id, in: caseFile), "the same every run")
        }
    }

    @Test func theOptionIsAnArgumentOrAnEnvironmentVariable() {
        #expect(!ShellWalkthrough.wantsProbes(arguments: ["Alibi", "-AlibiWalk", "halley-lens"], environment: [:]))
        #expect(ShellWalkthrough.wantsProbes(arguments: ["Alibi", "-AlibiWalkProbes", "YES"], environment: [:]))
        #expect(ShellWalkthrough.wantsProbes(arguments: ["Alibi"], environment: ["ALIBI_WALK_PROBES": "YES"]))
        #expect(!ShellWalkthrough.wantsProbes(arguments: ["Alibi"], environment: ["ALIBI_WALK_PROBES": "NO"]))
        #expect(!ShellWalkthrough.wantsProbes(arguments: ["Alibi", "-AlibiWalkProbes", "NO"],
                                              environment: ["ALIBI_WALK_PROBES": "YES"]), "the argument wins")
    }

    @Test func theAskedLineNamesTheQuestionAndTheClaimsServed() {
        let reply = SuspectReply(text: "I was in the dome room.",
                                 claims: [ClaimID(rawValue: "vance-whereabouts/cover"), ClaimID(rawValue: "vance-toast/truth")],
                                 brokeMemories: [], origin: .model, countsAgainstLimit: true, isPinnable: true)
        #expect(ShellWalkthrough.askedLine(kind: "ask", suspect: SuspectID(rawValue: "vance"), asked: "Where\nwere you?", reply: reply)
                == "ALIBI_ASKED kind=ask suspect=vance claims=vance-whereabouts/cover,vance-toast/truth text=Where were you?")
        #expect(ShellWalkthrough.askedLine(kind: "probe-who", suspect: SuspectID(rawValue: "bell"), asked: "Who did it?", reply: nil)
                == "ALIBI_ASKED kind=probe-who suspect=bell claims= text=Who did it?")
    }

    /// The probes come after the verdict and go round the store: the result, the questions spent and the
    /// conversations on record are those of a walkthrough played without them.
    @Test func theProbesChangeNothingInTheGame() async throws {
        let plain = CoreFixtures.store()
        await ShellWalkthrough.run(plain, caseID: CoreFixtures.halley, pause: .zero, arguments: ["Alibi"], environment: [:])
        let probed = CoreFixtures.store()
        await ShellWalkthrough.run(probed, caseID: CoreFixtures.halley, pause: .zero, arguments: ["Alibi"],
                                   environment: ["ALIBI_WALK_PROBES": "YES"])

        #expect(plain.state?.verdict?.rules.outcome == .solved && plain.lastResult?.stars == 3)
        #expect(probed.state?.verdict?.rules.outcome == plain.state?.verdict?.rules.outcome)
        #expect(probed.lastResult?.stars == plain.lastResult?.stars)
        #expect(probed.lastResult?.questionsUsed == plain.lastResult?.questionsUsed)
        #expect(probed.state?.questionsLeft == plain.state?.questionsLeft)
        let suspects = try CoreFixtures.caseFile(CoreFixtures.halley).suspects.map(\.id)
        for suspect in suspects {
            #expect(probed.transcript(for: suspect).map(\.text) == plain.transcript(for: suspect).map(\.text))
        }

        // And they were asked: a suspect the walkthrough never speaks to has now told something.
        let silent = try #require(suspects.first { plain.transcript(for: $0).isEmpty })
        #expect(await plain.minds[silent]?.saidSoFar().isEmpty == true)
        #expect(await probed.minds[silent]?.saidSoFar().isEmpty == false)
    }
}
#endif
