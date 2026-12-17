// AlibiTests/Audio/AudioCueMapperTests.swift
// The pure state-to-sound mapping: which cues fire on a change, and what the score does.
import Foundation
import Testing
@testable import Alibi

@Suite("Audio cue mapping")
struct AudioCueMapperTests {
    static let vance = SuspectID(rawValue: "vance")
    static let park = SuspectID(rawValue: "park")
    static let lens = EvidenceID(rawValue: "case")

    static func investigating(_ change: (inout AudioFrame) -> Void = { _ in }) -> AudioFrame {
        var f = AudioFrame()
        f.phase = .investigation
        f.focus = .overview
        f.suspects = [vance, park]
        f.questionsPerSuspect = 8
        f.questionsLeft = [vance: 8, park: 8]
        f.moods = [vance: .calm, park: .calm]
        change(&f)
        return f
    }

    func cues(_ old: AudioFrame, _ change: (inout AudioFrame) -> Void) -> [AudioCue] {
        var new = old
        change(&new)
        return AudioCueMapper.cues(from: old, to: new)
    }

    @Test func firstFrameFiresNothing() {
        #expect(AudioCueMapper.cues(from: nil, to: Self.investigating()).isEmpty)
    }

    @Test func unchangedFrameFiresNothing() {
        let f = Self.investigating()
        #expect(AudioCueMapper.cues(from: f, to: f).isEmpty)
    }

    @Test func phaseChanges() {
        var home = AudioFrame()
        home.phase = .home
        #expect(cues(home) { $0.phase = .briefing } == [.caseOpen])
        var briefing = AudioFrame()
        briefing.phase = .briefing
        #expect(cues(briefing) { $0.phase = .investigation; $0.focus = .overview } == [.whoosh(.out)])
        let playing = Self.investigating()
        #expect(cues(playing) { $0.phase = .home; $0.focus = .title }.isEmpty)
    }

    @Test func focusDepthPicksWhooshDirection() {
        let overview = Self.investigating()
        #expect(cues(overview) { $0.focus = .room(.archive); $0.focusedRoom = .archive } == [.whoosh(.in)])
        let room = Self.investigating { $0.focus = .room(.archive); $0.focusedRoom = .archive }
        #expect(cues(room) { $0.focus = .overview; $0.focusedRoom = nil } == [.whoosh(.out)])
        #expect(cues(room) { $0.focus = .room(.reception); $0.focusedRoom = .reception } == [.whoosh(.in)])
        let suspect = Self.investigating { $0.focus = .suspect(Self.vance); $0.selectedSuspect = Self.vance }
        #expect(cues(suspect) { $0.focus = .suspect(Self.park); $0.selectedSuspect = Self.park }
            == [.whoosh(.in), .motif(Self.park, .introduce)])
        #expect(cues(suspect) { $0.focus = .room(.domeRoom); $0.selectedSuspect = nil } == [.whoosh(.out)])
    }

    @Test func glintOnlyWhenTheRoomHidesSomething() {
        let overview = Self.investigating()
        let withItem = cues(overview) { $0.focus = .room(.giftShop); $0.focusedRoom = .giftShop; $0.undiscoveredInFocusedRoom = true }
        #expect(withItem == [.whoosh(.in), .glint])
        let empty = cues(overview) { $0.focus = .room(.giftShop); $0.focusedRoom = .giftShop }
        #expect(!empty.contains(.glint))
    }

    @Test func selectingASuspectPlaysTheirMotif() {
        let room = Self.investigating { $0.focus = .room(.domeRoom) }
        let result = cues(room) { $0.focus = .suspect(Self.vance); $0.selectedSuspect = Self.vance }
        #expect(result == [.whoosh(.in), .motif(Self.vance, .introduce)])
    }

    @Test func examineTakePinPresent() {
        let f = Self.investigating()
        #expect(cues(f) { $0.examining = Self.lens; $0.focus = .evidence(Self.lens) }.contains(.examine))
        #expect(cues(f) { $0.collectedCount = 1 } == [.take])
        #expect(cues(f) { $0.pinnedCount = 1 } == [.pin])
        #expect(cues(f) { $0.presentToken = UUID() } == [.present])
        let presenting = Self.investigating { $0.presentToken = UUID() }
        #expect(cues(presenting) { $0.presentToken = nil }.isEmpty)
    }

    @Test func lieBreakNamesTheSuspect() {
        let f = Self.investigating { $0.broken = [Self.vance: 0, Self.park: 1] }
        #expect(cues(f) { $0.broken[Self.vance] = 1 } == [.lieBreak(Self.vance)])
        #expect(AudioCueMapper.haptic(for: .lieBreak(Self.vance)) == .lieBreak)
        let sounds = AudioCueMapper.sounds(for: .lieBreak(Self.vance)).map(\.sound)
        #expect(sounds == [.crack, .motif(Self.vance, .dark)])
    }

    @Test func questionWarningsAtTwoOneAndZero() {
        func left(_ from: Int, _ to: Int) -> [AudioCue] {
            let f = Self.investigating { $0.questionsLeft[Self.park] = from }
            return cues(f) { $0.questionsLeft[Self.park] = to }
        }
        #expect(left(4, 3).isEmpty)
        #expect(left(3, 2) == [.questionWarning(left: 2)])
        #expect(left(2, 1) == [.questionWarning(left: 1)])
        #expect(left(1, 0) == [.questionWarning(left: 0)])
        #expect(left(1, 2).isEmpty)        // a refund
        #expect(AudioCueMapper.sounds(for: .questionWarning(left: 0)).first?.sound == .warning(last: true))
        #expect(AudioCueMapper.sounds(for: .questionWarning(left: 2)).first?.sound == .warning(last: false))
    }

    @Test func lineupAndAccusation() {
        let f = Self.investigating()
        let opened = cues(f) { $0.accusationOpen = true; $0.focus = .lineup }
        #expect(opened == [.lineupOpen])
        let open = Self.investigating { $0.accusationOpen = true; $0.focus = .lineup }
        #expect(cues(open) { $0.accusationCulprit = Self.park } == [.motif(Self.park, .lineup)])
        // Submitting: the sheet closes, judging starts with the culprit set.
        let picked = Self.investigating { $0.accusationOpen = true; $0.focus = .lineup; $0.accusationCulprit = Self.park }
        let submitted = cues(picked) { $0.accusationOpen = false; $0.isJudging = true }
        #expect(submitted == [.accusationSubmitted])
        // Closing the sheet without accusing is silent (no whoosh out of the lineup).
        #expect(cues(open) { $0.accusationOpen = false; $0.focus = .overview }.isEmpty)
    }

    @Test func compareResultWhenJudgingEnds() {
        let judging = Self.investigating { $0.isJudging = true }
        #expect(cues(judging) { $0.isJudging = false; $0.findingRelation = .contradict } == [.compareResult(.contradict)])
        #expect(cues(judging) { $0.isJudging = false }.isEmpty)
    }

    @Test func tabChangeTaps() {
        let f = Self.investigating()
        #expect(cues(f) { $0.tab = .notebook } == [.uiTap])
    }

    @Test func revealBeatsAndVerdict() {
        let judging = Self.investigating { $0.isJudging = true; $0.accusationCulprit = Self.vance; $0.focus = .lineup }
        let entered = cues(judging) {
            $0.phase = .verdict; $0.isJudging = false; $0.revealBeat = .accused; $0.outcome = .solved; $0.focus = .reveal(.accused)
        }
        #expect(entered == [.reveal(.accused)])
        var verdict = judging
        verdict.phase = .verdict
        verdict.revealBeat = .prizeFound
        verdict.outcome = .wrongCulprit
        #expect(cues(verdict) { $0.revealBeat = .restored } == [.reveal(.restored), .verdict(.wrongCulprit)])
        #expect(AudioCueMapper.haptic(for: .verdict(.wrongCulprit)) == .verdict(.wrongCulprit))
        // Skipping from the first beat goes straight to the end.
        verdict.revealBeat = .accused
        #expect(cues(verdict) { $0.revealBeat = .restored } == [.reveal(.restored), .verdict(.wrongCulprit)])
    }

    // MARK: Mix

    @Test func homeIsTheTitleTheme() {
        let mix = AudioCueMapper.mix(for: AudioFrame())
        #expect(mix.gain(.theme) > 0.5)
        #expect(mix.gain(.brushes) == 0)
        #expect(mix.ambience == .night)
    }

    @Test func explorationFollowsTheRoom() {
        let mix = AudioCueMapper.mix(for: Self.investigating { $0.focusedRoom = .reception; $0.focus = .room(.reception) })
        #expect(mix.ambience == .gala)
        #expect(mix.gain(.celesta) > 0.4)
        #expect(mix.gain(.theme) == 0)
        #expect(AudioCueMapper.mix(for: Self.investigating()).ambience == .night)
        #expect(Ambience.of(.archive) == .archive && Ambience.of(.keyNook) == .clock && Ambience.of(.domeRoom) == .observatory)
    }

    @Test func interrogationIntensityRisesWithMoodAndSpentQuestions() {
        func intensity(_ mood: Mood, left: Int) -> Float {
            let f = Self.investigating { $0.selectedSuspect = Self.vance; $0.moods[Self.vance] = mood; $0.questionsLeft[Self.vance] = left }
            return AudioCueMapper.intensity(for: Self.vance, in: f)
        }
        #expect(intensity(.calm, left: 8) < intensity(.evasive, left: 8))
        #expect(intensity(.evasive, left: 8) < intensity(.nervous, left: 8))
        #expect(intensity(.nervous, left: 8) < intensity(.caught, left: 8))
        #expect(intensity(.calm, left: 8) < intensity(.calm, left: 2))
        #expect(intensity(.caught, left: 0) <= 1)

        let calm = AudioCueMapper.mix(for: Self.investigating { $0.selectedSuspect = Self.vance })
        let caught = AudioCueMapper.mix(for: Self.investigating { $0.selectedSuspect = Self.vance; $0.moods[Self.vance] = .caught })
        #expect(calm.gain(.pulse) == 0)
        #expect(caught.gain(.pulse) > 0.5)
        #expect(caught.gain(.brushes) > calm.gain(.brushes))
        #expect(caught.brightness > calm.brightness)
    }

    @Test func duckAndMurmurFollowTheReply() {
        let thinking = AudioCueMapper.mix(for: Self.investigating { $0.selectedSuspect = Self.park; $0.answeringSuspect = Self.park })
        #expect(thinking.duck)
        #expect(thinking.murmurVoice == nil)
        let talking = AudioCueMapper.mix(for: Self.investigating {
            $0.selectedSuspect = Self.park; $0.answeringSuspect = Self.park; $0.isStreaming = true
        })
        #expect(talking.murmurVoice == Self.park)
        #expect(!AudioCueMapper.mix(for: Self.investigating()).duck)
    }

    @Test func lineupAndRevealMixes() {
        let lineup = AudioCueMapper.mix(for: Self.investigating { $0.accusationOpen = true })
        #expect(lineup.gain(.lineup) > 0.8)
        #expect(lineup.gain(.celesta) == 0)
        func restored(_ o: Outcome) -> MusicMix {
            var f = AudioFrame()
            f.phase = .verdict
            f.revealBeat = .restored
            f.outcome = o
            return AudioCueMapper.mix(for: f)
        }
        #expect(restored(.solved).gain(.theme) > 0.5)
        #expect(restored(.rightCulpritWeakCase).gain(.theme) == 0)
        #expect(restored(.wrongCulprit).gain(.pulse) > 0)
        #expect(restored(.solved).brightness > restored(.wrongCulprit).brightness)
    }

    @Test func soundsRotateVariantsAndRouteBuses() {
        let a = AudioCueMapper.sounds(for: .uiTap, variant: 0).first?.sound
        let b = AudioCueMapper.sounds(for: .uiTap, variant: 1).first?.sound
        #expect(a != b)
        #expect(AudioCueMapper.sounds(for: .uiTap, variant: -1).first?.sound == .tap(variant: 2))
        #expect(SoundID.motif(Self.vance, .dark).bus == .stinger)
        #expect(SoundID.take.bus == .sfx)
        #expect(Set(SoundID.common.map(\.key)).count == SoundID.common.count)
    }
}
