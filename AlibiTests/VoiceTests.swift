// AlibiTests/VoiceTests.swift
// The voice layer's pure logic: casting, spoken text, unheard replies and the stage overlay.
import Foundation
import Testing
@testable import Alibi

fileprivate enum VoiceFixture {
    static func suspect(_ id: String, voice: String, demeanor: String = "Calm.", role: String = "Guest") -> Suspect {
        Suspect(id: SuspectID(rawValue: id), name: id.capitalized, role: role,
                persona: Persona(voice: voice, demeanor: demeanor, openers: []), memories: [],
                fallbackLines: FallbackLines(dontKnow: "No idea.", deflect: "Next.", noEffect: "So?"))
    }

    static let vance = suspect("vance", voice: "Precise and a little formal. She speaks with obvious love.",
                               demeanor: "Composed and polite.")
    static let park = suspect("park", voice: "Plain-spoken and practical, with short sentences. He knows every door.",
                              demeanor: "Friendly and eager to help, a little nervous.")
    static let bell = suspect("bell", voice: "Smooth and talkative. He sounds like a man used to getting his way.",
                              demeanor: "Charming and confident.")

    static let voices = [
        VoiceCandidate(id: "f1", name: "Ava", language: "en-US", gender: .female, quality: 1),
        VoiceCandidate(id: "f2", name: "Kate", language: "en-GB", gender: .female, quality: 2),
        VoiceCandidate(id: "m1", name: "Fred", language: "en-US", gender: .male, quality: 1),
        VoiceCandidate(id: "m2", name: "Daniel", language: "en-GB", gender: .male, quality: 3),
        VoiceCandidate(id: "x1", name: "Thomas", language: "fr-FR", gender: .male, quality: 3),
    ]

    static func reply(broke: Bool = false, origin: ReplyOrigin = .scripted) -> SuspectReply {
        SuspectReply(text: "Hm.", claims: [], brokeMemories: broke ? [MemoryID(rawValue: "m")] : [],
                     origin: origin, countsAgainstLimit: true, isPinnable: true)
    }
}

struct VoiceCastingTests {
    @Test func readsGenderFromPersonaPronouns() {
        #expect(VoiceCasting.genderHint(for: VoiceFixture.vance) == .female)
        #expect(VoiceCasting.genderHint(for: VoiceFixture.park) == .male)
        #expect(VoiceCasting.genderHint(for: VoiceFixture.suspect("x", voice: "Brisk.")) == .unspecified)
    }

    @Test func castsDistinctVoicesMatchingGenderInTheCaseLanguage() {
        let cast = VoiceCasting.cast([VoiceFixture.vance, VoiceFixture.park, VoiceFixture.bell],
                                     voices: VoiceFixture.voices, language: "en-US")
        let vance = cast[VoiceFixture.vance.id], park = cast[VoiceFixture.park.id], bell = cast[VoiceFixture.bell.id]
        #expect(vance?.voiceID == "f2")                      // the better female English voice
        #expect(park?.voiceID == "m2")                       // first male gets the premium voice
        #expect(bell?.voiceID == "m1")                       // never the French one, never a repeat
        #expect(Set([vance?.voiceID, park?.voiceID, bell?.voiceID]).count == 3)
    }

    @Test func castingIsDeterministic() {
        let suspects = [VoiceFixture.vance, VoiceFixture.park, VoiceFixture.bell]
        #expect(VoiceCasting.cast(suspects, voices: VoiceFixture.voices)
                == VoiceCasting.cast(suspects, voices: VoiceFixture.voices.reversed()))
    }

    @Test func personaAdjectivesShapeTheDelivery() {
        let vance = VoiceCasting.baseDelivery(for: VoiceFixture.vance)
        let park = VoiceCasting.baseDelivery(for: VoiceFixture.park)
        let bell = VoiceCasting.baseDelivery(for: VoiceFixture.bell)
        #expect(vance.rate < VoiceCasting.defaultRate)       // precise, formal, composed
        #expect(bell.pitch < 1)                              // smooth
        #expect(bell.rate > vance.rate)                      // talkative
        for d in [vance, park, bell] {
            #expect(VoiceCasting.rateRange.contains(d.rate))
            #expect(VoiceCasting.pitchRange.contains(d.pitch))
        }
    }

    @Test func sharedVoicesAreSeparatedInPitch() {
        let suspects = [VoiceFixture.suspect("a", voice: "Brisk."), VoiceFixture.suspect("b", voice: "Brisk."),
                        VoiceFixture.suspect("c", voice: "Brisk.")]
        let one = [VoiceFixture.voices[0]]
        let cast = VoiceCasting.cast(suspects, voices: one)
        let pitches = suspects.compactMap { cast[$0.id]?.pitch }
        #expect(pitches.count == 3)
        for i in pitches.indices { for j in pitches.indices where j > i {
            #expect(abs(pitches[i] - pitches[j]) >= 0.05)
        } }
        #expect(suspects.allSatisfy { cast[$0.id]?.voiceID == "f1" })
    }

    @Test func castsEvenWithNoVoicesInstalled() {
        let cast = VoiceCasting.cast([VoiceFixture.vance, VoiceFixture.park], voices: [], language: "en-GB")
        #expect(cast[VoiceFixture.vance.id]?.voiceID == nil)
        #expect(cast[VoiceFixture.vance.id]?.language == "en-GB")
        #expect(cast[VoiceFixture.vance.id]?.pitch != cast[VoiceFixture.park.id]?.pitch)
    }

    @Test func caughtLinesSlowDownAndDodgesSpeedUp() {
        let base = VoiceProfile(voiceID: "f1", language: "en-US", rate: 0.5, pitch: 1)
        let caught = VoiceCasting.delivery(base, for: VoiceFixture.reply(broke: true))
        let dodge = VoiceCasting.delivery(base, for: VoiceFixture.reply(origin: .fallback(.guardrail)))
        #expect(caught.rate < base.rate && caught.pitch > base.pitch)
        #expect(dodge.rate > base.rate)
        #expect(VoiceCasting.delivery(base, for: VoiceFixture.reply()) == base)
        #expect(VoiceCasting.delivery(base, for: nil) == base)
    }

    @Test func stableUnitIsStableAndBounded() {
        #expect(VoiceCasting.stableUnit("vance") == VoiceCasting.stableUnit("vance"))
        for s in ["", "a", "vance", "park", "bell", "a much longer identifier"] {
            #expect((-1...1).contains(VoiceCasting.stableUnit(s)))
        }
        #expect(VoiceCasting.languageCode("en_GB") == "en")
        #expect(VoiceCasting.languageCode("EN-us") == "en")
    }
}

struct VoiceScriptTests {
    @Test func spokenTextDropsMarkupAndReadsDashesAsPauses() {
        #expect(VoiceScript.spokenText("*Fine.*  I was \u{201C}there\u{201D}\u{2014}honestly.")
                == "Fine. I was there, honestly.")
        #expect(VoiceScript.spokenText("   ") == "")
    }

    @Test func findsOnlyUnheardSuspectReplies() {
        let a = SuspectID(rawValue: "a")
        let old = ChatMessage(id: UUID(), author: .suspect(a), text: "Old.", reply: nil, presented: nil)
        let question = ChatMessage(id: UUID(), author: .player, text: "Where?", reply: nil, presented: nil)
        let new = ChatMessage(id: UUID(), author: .suspect(a), text: "New.", reply: nil, presented: nil)
        let transcripts = [a: [old, question, new]]
        let unseen = VoiceScript.unseenReplies(in: transcripts, seen: [old.id])
        #expect(unseen.map(\.1.id) == [new.id])
        #expect(VoiceScript.allIDs(in: transcripts) == [old.id, question.id, new.id])
        #expect(VoiceScript.unseenReplies(in: transcripts, seen: VoiceScript.allIDs(in: transcripts)).isEmpty)
    }

    @Test func dictationKeepsTypedTextAndRespectsTheLimit() {
        #expect(VoiceScript.draft(typed: "About the key,", heard: "where were you", limit: 200)
                == "About the key, where were you")
        #expect(VoiceScript.draft(typed: "", heard: " hello ", limit: 200) == "hello")
        #expect(VoiceScript.draft(typed: "", heard: String(repeating: "a", count: 300), limit: 200).count == 200)
        #expect(VoiceScript.joined("one", "", " two ") == "one two")
    }
}

struct VoiceStageTests {
    let a = SuspectID(rawValue: "a"), b = SuspectID(rawValue: "b")

    func snapshot(a activityA: Activity, b activityB: Activity = .idle, pulse: Int = 7) -> SceneSnapshot {
        var s = SceneSnapshot()
        s.suspects[a] = SuspectVisual(mood: .caught, activity: activityA, talkPulse: activityA == .talking ? pulse : 0)
        s.suspects[b] = SuspectVisual(activity: activityB)
        return s
    }

    @Test func idleVoiceLeavesTheSnapshotAlone() {
        let s = snapshot(a: .talking)
        #expect(VoiceStage().apply(to: s) == s)
    }

    @Test func streamingTextThinksUntilTheVoiceStarts() {
        let out = VoiceStage(holdsStreamingTalk: true).apply(to: snapshot(a: .talking))
        #expect(out.suspects[a]?.activity == .thinking)
        #expect(out.suspects[a]?.talkPulse == 0)
    }

    @Test func speakerTalksWithTheVoicePulseAndKeepsItsMood() {
        let out = VoiceStage(speaker: a, pulse: 42, holdsStreamingTalk: true).apply(to: snapshot(a: .listening))
        #expect(out.suspects[a]?.activity == .talking)
        #expect(out.suspects[a]?.talkPulse == 42)
        #expect(out.suspects[a]?.mood == .caught)              // engine-derived mood untouched
        #expect(out.suspects[b]?.activity == .idle)
    }

    @Test func aNewQuestionWinsOverTheEndOfTheLastLine() {
        let out = VoiceStage(speaker: a, pulse: 3, holdsStreamingTalk: true).apply(to: snapshot(a: .thinking))
        #expect(out.suspects[a]?.activity == .thinking)
    }

    @Test func unknownSpeakerIsIgnored() {
        let s = snapshot(a: .idle)
        #expect(VoiceStage(speaker: SuspectID(rawValue: "zed"), pulse: 1).apply(to: s) == s)
    }
}
