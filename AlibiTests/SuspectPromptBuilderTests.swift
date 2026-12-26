import Foundation
import Testing
@testable import Alibi

struct SuspectPromptBuilderTests {
    static func shippedCase() throws -> CaseFile {
        let repo = CaseRepository()
        let id = repo.availableCaseIDs().contains("halley-lens") ? "halley-lens" : try #require(repo.availableCaseIDs().first)
        return try repo.loadCase(id: id)
    }

    static func memoryTexts(_ memory: Memory) -> [String] {
        switch memory.policy {
        case .truthful(let text): [text]
        case .lie(let cover, let admission, _): [cover, admission]
        case .withhold(let deflection, let admission, _): [deflection, admission]
        }
    }

    /// Instructions must never carry memories, facts or the solution: there is nothing to leak.
    static func assertNoSecrets(in caseFile: CaseFile) {
        for suspect in caseFile.suspects {
            let instructions = SuspectPromptBuilder(suspect: suspect, caseFile: caseFile).instructions()
            for other in caseFile.suspects {
                for memory in other.memories {
                    for text in memoryTexts(memory) {
                        #expect(!instructions.contains(text), "\(suspect.id.rawValue) instructions contain memory \(memory.id.rawValue)")
                    }
                }
            }
            for fact in caseFile.facts {
                #expect(!instructions.contains(fact.text), "\(suspect.id.rawValue) instructions contain fact \(fact.id.rawValue)")
            }
            for secret in [caseFile.solution.narrative, caseFile.solution.motive, caseFile.solution.method] where !secret.isEmpty {
                #expect(!instructions.contains(secret), "\(suspect.id.rawValue) instructions contain solution text")
            }
            #expect(instructions.contains(suspect.name))
            #expect(instructions.contains(caseFile.setting))
            #expect(instructions.contains("mystery party game"))
            #expect(instructions.contains("1 to 3 short sentences"))
            #expect(instructions.contains("Never invent times, places or names"))
            let lower = instructions.lowercased()
            for banned in ["murder", "kill", "victim", "crime scene", "weapon", "interrogat", " lie ", "deceive", "secret"] {
                #expect(!lower.contains(banned), "instructions contain '\(banned)'")
            }
        }
    }

    @Test func shippedCaseInstructionsHoldNoSecrets() throws {
        Self.assertNoSecrets(in: try Self.shippedCase())
    }

    @Test func fixtureInstructionsHoldNoSecrets() {
        Self.assertNoSecrets(in: LiveTestFixture.caseFile)
    }

    @Test func shippedInstructionsAreShort() throws {
        // Spike 2: ~950 characters measured 219 tokens. Keep well under the 15% budget of a 4096 window (614).
        let caseFile = try Self.shippedCase()
        for suspect in caseFile.suspects {
            let n = SuspectPromptBuilder(suspect: suspect, caseFile: caseFile).instructions().count
            #expect(n < 2000, "\(suspect.id.rawValue) instructions are \(n) characters")
        }
    }

    @Test func recapDeduplicatesCapsAndIncludesLastExchange() {
        let suspect = LiveTestFixture.ada
        let claims = (0..<12).map { i in
            Claim(id: ClaimID(rawValue: "m\(i)/truth"), suspect: suspect.id, memory: MemoryID(rawValue: "m\(i)"),
                  topic: TopicID(rawValue: "t"), kind: .truth, text: "Statement \(i % 10).")
        }
        let recap = SuspectPromptBuilder.recap(said: claims, lastExchange: .init(detective: "Where were you?", reply: "In the hall."))
        #expect(recap.said.count == 8)
        #expect(Set(recap.said).count == 8)
        #expect(recap.said.last == "Statement 9.")
        let text = SuspectPromptBuilder(suspect: suspect, caseFile: LiveTestFixture.caseFile).instructions(recap: recap)
        #expect(text.contains("Earlier in this conversation you told the detective:"))
        #expect(text.contains("Detective: Where were you?"))
        #expect(text.contains("You: In the hall."))
    }

    @Test func questionPromptCapsClaimsAndSuggestsDontKnow() {
        let builder = SuspectPromptBuilder(suspect: LiveTestFixture.ada, caseFile: LiveTestFixture.caseFile)
        let claims = (0..<5).map { i in
            Claim(id: ClaimID(rawValue: "m\(i)/truth"), suspect: LiveTestFixture.ada.id, memory: MemoryID(rawValue: "m\(i)"),
                  topic: TopicID(rawValue: "t"), kind: .truth, text: "Memory line \(i).")
        }
        let prompt = builder.questionPrompt("Where\nwere you?", claims: claims)
        #expect(prompt.hasPrefix(LiveTuning.promptPrefix))
        #expect(prompt.contains("Memory line 2."))
        #expect(!prompt.contains("Memory line 3."))
        #expect(prompt.hasSuffix("Detective: Where were you?"))

        let empty = builder.questionPrompt("Anything?", claims: [])
        #expect(empty.contains("Nothing comes to mind"))
        #expect(empty.contains(LiveTestFixture.ada.fallbackLines.dontKnow))
        #expect(!empty.contains(SuspectPromptBuilder.strictEmptyLine))
        #expect(builder.questionPrompt("Anything?", claims: [], strict: true).contains(SuspectPromptBuilder.strictEmptyLine))
        // With claims the direction heads them, so the prompt still ends on the detective's line: placed
        // after the claims it made the model say that line back.
        let lines = prompt.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(lines[0] == LiveTuning.promptPrefix && lines[1] == SuspectPromptBuilder.tellLine)
        #expect(lines[2] == "- Memory line 0.")
        let again = builder.questionPrompt("Where were you?", claims: claims, strict: true)
        #expect(again.contains(SuspectPromptBuilder.strictLine) && !again.contains(SuspectPromptBuilder.tellLine))

        let long = String(repeating: "a", count: 500)
        #expect(builder.questionPrompt(long, claims: []).hasSuffix("Detective: " + String(repeating: "a", count: 200)))
    }

    @Test func presentationPrompts() {
        let builder = SuspectPromptBuilder(suspect: LiveTestFixture.ada, caseFile: LiveTestFixture.caseFile)
        let admission = Claim(id: ClaimID(rawValue: "ada-where/admission"), suspect: LiveTestFixture.ada.id,
                              memory: MemoryID(rawValue: "ada-where"), topic: TopicID(rawValue: "whereabouts"),
                              kind: .admission, text: "Fine, I stayed in the Dome Room.")
        // Decision D44: a broken story asks for a beat of reaction only. The admission is spoken in the
        // authored words, so neither it nor what was shown goes to the model.
        let broke = builder.presentationPrompt(title: "Till log", comment: "Explain this.", result: .broke([admission]))
        #expect(broke == builder.beatPrompt())
        #expect(broke.hasPrefix(LiveTuning.promptPrefix))
        #expect(broke.contains(SuspectPromptBuilder.beatSituation) && broke.contains(SuspectPromptBuilder.beatLine))
        #expect(!broke.contains("Dome Room") && !broke.contains("Till log") && !broke.contains("Explain this."))
        #expect(broke.hasSuffix("Detective: Take a look at this."))
        #expect(builder.beatPrompt(stance: .cornered).contains("reluctant"))
        for word in ["murder", "crime", "interrogat", " lie ", "deceive", "secret"] {
            #expect(!broke.lowercased().contains(word))
        }

        let none = builder.presentationPrompt(title: "Coat ticket", comment: "Explain this.", result: .noEffect)
        #expect(none.contains("This does not change anything for you."))
        #expect(none.contains(LiveTestFixture.ada.fallbackLines.noEffect))
        #expect(none.hasSuffix("Detective: Explain this."))
    }

    @Test func caseEntitiesCoverNamesEvidenceAndPlaces() {
        let e = SuspectPromptBuilder.caseEntities(in: LiveTestFixture.caseFile)
        #expect(e.contains("Ada Quill"))
        #expect(e.contains("Quill"))
        #expect(e.contains("Ben Stone"))
        #expect(e.contains("Till log"))
        #expect(e.contains("Archive"))
        #expect(!e.contains("Dr."))
    }
}
