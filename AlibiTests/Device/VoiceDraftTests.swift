import Foundation
import Testing
@testable import Alibi

@Suite("Voice draft text")
struct VoiceDraftTests {
    @Test func composeKeepsTypedTextAndAppendsTheHeardWords() {
        #expect(VoiceDraft.compose(typed: "", heard: "where were you at nine", limit: 200) == "Where were you at nine?")
        #expect(VoiceDraft.compose(typed: "About the lens.", heard: "who had the key", limit: 200)
                == "About the lens. Who had the key?")
        #expect(VoiceDraft.compose(typed: "  spaced  ", heard: "", limit: 200) == "spaced")
    }

    @Test func tidyCapitalisesAndAddsAQuestionMarkOnlyToQuestions() {
        #expect(VoiceDraft.tidy("did you see Park") == "Did you see Park?")
        #expect(VoiceDraft.tidy("tell me about the dome") == "Tell me about the dome")
        #expect(VoiceDraft.tidy("why.") == "Why.")
        #expect(VoiceDraft.tidy("Where were you?") == "Where were you?")
        #expect(VoiceDraft.tidy("   ") == "")
        #expect(VoiceDraft.tidy("so,   what   happened") == "So, what happened?")
        #expect(VoiceDraft.tidy("so   it   happened") == "So it happened")
        #expect(VoiceDraft.readsAsQuestion("Wasn't it locked"))
        #expect(!VoiceDraft.readsAsQuestion("The till log says nine"))
        #expect(VoiceDraft.tidy("Mr Bell, who gave you the coat ticket") == "Mr Bell, who gave you the coat ticket?")
        #expect(!VoiceDraft.readsAsQuestion("I know who did it"))
    }

    @Test func clipRespectsTheLimitAtAWordBoundary() {
        let long = Array(repeating: "word", count: 80).joined(separator: " ")
        let clipped = VoiceDraft.compose(typed: "", heard: long, limit: 200)
        #expect(clipped.count <= 200)
        #expect(!clipped.hasSuffix(" "))
        #expect(clipped.hasSuffix("word") || clipped.hasSuffix("word?"))
        // One unbroken run is cut at the limit itself.
        #expect(VoiceDraft.clip(String(repeating: "a", count: 300), to: 200).count == 200)
    }

    @Test func volatileWordsAreReplacedNotDuplicated() {
        var transcript = VoiceTranscript()
        transcript.apply(TranscriptUpdate(kind: .volatile("where")))
        transcript.apply(TranscriptUpdate(kind: .volatile("where were")))
        #expect(transcript.text == "where were")
        transcript.apply(TranscriptUpdate(kind: .final("Where were you")))
        transcript.apply(TranscriptUpdate(kind: .volatile("at")))
        transcript.apply(TranscriptUpdate(kind: .level(0.8)))
        #expect(transcript.text == "Where were you at")
        transcript.apply(TranscriptUpdate(kind: .final("at nine")))
        #expect(transcript.text == "Where were you at nine")
        transcript.reset()
        #expect(transcript.isEmpty)
    }

    @Test func vocabularyComesFromWhatThePlayerCanSee() throws {
        let caseFile = try EngineFixtures.shippedHalley()
        let terms = VoiceVocabulary.terms(for: caseFile, roomTitles: ["Dome Room", "Reception"])
        for suspect in caseFile.suspects { #expect(terms.contains(suspect.name)) }
        #expect(terms.contains("Dome Room"))
        #expect(terms.contains(caseFile.title))
        #expect(terms.count <= VoiceVocabulary.limit)
        #expect(Set(terms.map { $0.lowercased() }).count == terms.count)
        // Nothing hidden: no ground-truth text.
        let hidden = caseFile.facts.map(\.text)
        #expect(terms.allSatisfy { term in !hidden.contains(term) })
        #expect(VoiceVocabulary.terms(for: nil).isEmpty)
    }

    @Test func failuresHaveCaptions() {
        let all: [VoiceFailure] = [.permissionDenied, .unsupported, .modelUnavailable, .audio, .nothingHeard]
        #expect(Set(all.map(\.message)).count == all.count)
        #expect(all.allSatisfy { !$0.message.isEmpty && $0.message.count < 90 })
    }
}
