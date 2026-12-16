# Workstream AU: adaptive audio and haptics

Owner: AU. Binding: docs/PLAN-3D.md sections 1 and 4, docs/specs/G-game.md (store surface, moods, reveal), on top of docs/PLAN.md.

Goal: a bespoke, adaptive score and sound design, synthesized entirely in code, like the diorama. No audio asset files. Warm noir chamber jazz: strings pad, upright bass, celesta, vibraphone, brushes; one leitmotif per suspect in their own timbre.

## 0. Ownership

| Path | Notes |
|---|---|
| `Alibi/Audio/**` | everything below |
| `AlibiTests/Audio/**` | tests |
| `Alibi/App/AlibiApp.swift` | one line: `.alibiAudio(environment.store)` on `RootView` |
| `docs/specs/AU-audio.md` | this file |

Derived data `build/audio`. Own simulator `Alibi-AU` (created with `simctl create`, deleted when done). No other folder is touched; settings UI is a self-contained `AudioSettingsSection` the settings redesign can embed.

## 1. Layers

```
GameStore (Observation)
   │ withObservationTracking
   ▼
AudioFrame (plain Equatable value, built on the main actor)            Audio/AudioFrame+Store.swift
   │                         │
   │ AudioCueMapper.cues(from:to:)   AudioCueMapper.mix(for:)          Audio/AudioCueMapper.swift (pure)
   ▼                         ▼
[AudioCue] ──► sounds + haptics      MusicMix (stem gains, ambience, brightness, duck, murmur voice)
   │                         │
   ▼                         ▼
AudioEngineController (@MainActor, AVAudioEngine)  HapticsPlayer (CoreHaptics)
   ▲
   │ cached buffers rendered off the main thread
SoundLibrary / MusicStems / Ambiences  (Audio/Synth, pure Swift, Foundation only, deterministic)
```

- **Synth** (`Audio/Synth/`): pure DSP on `[Float]`. No AVFoundation, no clock, seeded RNG (SplitMix64). Same input, same samples. Unit tested.
- **Mapper**: pure functions over `AudioFrame`. No device, no time. Unit tested.
- **Engine** (`Audio/Engine/`): AVAudioEngine graph, session, interruptions, route changes, scheduling and gain ramps. The graph builder is shared with an offline renderer (manual rendering mode) used by a test and by the WAV export.
- **Director** (`Audio/AudioDirector.swift`, `@MainActor`): observes the store, diffs frames, calls the engine and haptics, applies settings.

## 2. Game events (from the store)

`AudioFrame` fields and their sources:

| Field | Source |
|---|---|
| `phase` | `store.phase` |
| `focus` | `store.sceneSnapshot.focus` |
| `selectedSuspect`, `answeringSuspect`, `examining`, `focusedRoom` | store |
| `undiscoveredInFocusedRoom` | `sceneLayout.evidenceRoom` and `hasCollected` |
| `collectedCount`, `pinnedCount`, `contradictionCount` | notebook |
| `presentToken` | `sceneSnapshot.presented?.token` |
| `moods` | `sceneSnapshot.suspects[*].mood` (G's director; the audio never reads claim kinds either) |
| `broken[s]` | count of `brokeMemories` over `s`'s transcript |
| `questionsLeft`, `questionsPerSuspect` | store helpers |
| `isStreaming`, `talkPulse`, `isJudging`, `accusationOpen`, `accusationCulprit` | store |
| `findingRelation` | `store.lastFinding?.relation` |
| `revealBeat`, `outcome` | store, `state.verdict.rules.outcome` |
| `boardTab` | store (UI tap) |

## 3. Cues (`AudioCueMapper.cues(from old: AudioFrame, to new: AudioFrame) -> [AudioCue]`)

Rules, evaluated in order; several may fire on one change:

| Change | Cue | Haptic |
|---|---|---|
| home → briefing | `.caseOpen` (celesta glissando into the theme's first cell) | |
| briefing → investigation | `.whoosh(.out)` | |
| focus changes within investigation (not lineup) | `.whoosh(.in)` if deeper or sideways (overview 0 < room 1 < suspect/evidence 2), `.whoosh(.out)` when stepping back | |
| new focus is a room with undiscovered evidence | `.glint` | |
| `selectedSuspect` becomes `s` (new) | `.motif(s, .introduce)` | |
| `examining` becomes non-nil | `.examine` | |
| `collectedCount` grows | `.take` | take |
| `pinnedCount` grows | `.pin` | light tick |
| `presentToken` changes to non-nil | `.present` | |
| `broken[s]` grows | `.lieBreak(s)`: crack, then the dark quote of `s`'s motif | lie break |
| `questionsLeft[s]` drops to 2, 1 | `.questionWarning(left)`; 0 → `.questionWarning(0)` (last) | |
| `accusationOpen` false → true | `.lineupOpen` | |
| `accusationCulprit` changes to `s` while open | `.motif(s, .lineup)` | |
| `isJudging` false → true with `accusationCulprit` set | `.accusationSubmitted` | |
| `isJudging` true → false, not open, no verdict, `findingRelation` set | `.compareResult(relation)` | |
| `boardTab` changes | `.uiTap` | |
| `revealBeat` becomes `b` | `.reveal(b)`; for `.restored` also `.verdict(outcome)` | verdict (per outcome) |

First frame (no `old`) fires nothing. Restart (→ home) fires nothing; the title music returns through the mix.

`AudioCueMapper.sounds(for:) -> [ScheduledSound]` turns a cue into buffer IDs (`SoundID`) with delays and a bus (`.sfx` or `.stinger`). `haptic(for:) -> HapticPattern?`.

## 4. Adaptive score (`AudioCueMapper.mix(for:) -> MusicMix`)

One harmonic world so every layer fits every other: D minor, 72 bpm, 8-bar loop (26.67 s), progression `Dm9 | Bbmaj7#11 | Gm9 | A7b9 | Dm9 | Fmaj7/C | Em7b5 | A7b13`. All stems share the loop length and start on a common anchor, so crossfading is only gain.

Stems (`MusicStem`):

| Stem | Instrument | Role |
|---|---|---|
| `pad` | 5-voice detuned saw strings, slow attack, low-passed (stereo) | bed for everything |
| `bass` | plucked upright bass (Karplus-Strong + sine body), swung two-feel, walks in bars 4 and 8 | title, interrogation |
| `celesta` | FM celesta, sparse seeded arpeggios of chord tones | title, exploration |
| `theme` | vibraphone (1:4:10 bars, motor tremolo) doubled by celesta: the title melody | title, solved ending |
| `brushes` | brush swish on 2 and 4, swung ride (inharmonic metal + noise) | interrogation |
| `pulse` | low tremolo strings and muted piano octave ostinato on the root | rising tension |
| `lineup` | high string harmonics tremolo, timpani heartbeat | accusation, judging |

Ambience loops (`Ambience`, 8 s, independent, seamless): `observatory` (dome hum + slit wind), `gala` (distant chatter: formant-filtered noise "voices" + glass clinks), `archive` (grandfather-clock tock, paper room tone), `clock` (key nook wall-clock tick), `stairs` (draft + far chatter), `night` (overview: air + very far chatter). Room mapping: domeRoom observatory, reception gala, archive archive, keyNook clock, giftShop gala (muffled, lower), eastStairs stairs, no room night.

Mix table (gains 0…1 before settings):

| State | pad | bass | celesta | theme | brushes | pulse | lineup | ambience | brightness |
|---|---|---|---|---|---|---|---|---|---|
| home | .7 | .55 | .35 | .85 | 0 | 0 | 0 | night .5 | .55 |
| briefing | .6 | .3 | .55 | .3 | 0 | 0 | 0 | observatory .5 | .45 |
| explore (room/overview/examine) | .5 | .25 | .55 (.35 examining) | 0 | 0 | 0 | 0 | room .7 | .4 |
| interrogation, intensity i | .5 | .3+.4i | .2(1−i) | 0 | i>.15: .25+.6i | max(0,(i−.45)/.55)·.85 | 0 | suspect's room .35 | .3+.6i |
| lineup open | .45 | 0 | 0 | 0 | 0 | .6 | .9 | observatory .2 | .7 |
| judging accusation | .35 | 0 | 0 | 0 | 0 | .25 | .5 | archive .5 | .5 |
| reveal accused/archive/lensFound | .3 | 0 | 0 | 0 | 0 | 0 | .45/.25/0 | archive .4 | .5 |
| restored solved | .6 | .4 | .5 | .8 | 0 | 0 | 0 | observatory .4 | .6 |
| restored weak | .5 | .2 | .25 | 0 | 0 | 0 | 0 | observatory .4 | .35 |
| restored wrong | .35 | 0 | 0 | 0 | 0 | .3 | .2 | observatory .4 | .25 |

Interrogation intensity `i = clamp(moodBase + 0.3·(1 − left/total))`, moodBase calm .15, evasive .4, nervous .6, caught .9; uses the selected suspect.

`duck`: true while the selected or answering suspect's reply is in flight (`answeringSuspect != nil`). Music stems duck by −6 dB with a 0.25 s attack and 0.8 s release. `murmurVoice`: the answering suspect while `isStreaming`.

Brightness drives an EQ low-pass on the stem bus, 2.2 kHz (0) to 12 kHz (1), exponential. Stem gains crossfade with a 1.5 s time constant (0.4 s into the lineup and the reveal); the ambience swaps between two players with a 1.2 s crossfade.

Stingers (`.stinger` bus, music volume) duck stems further (to 35 %) for their length: lie break, reveal beats, verdict, lineup.

## 5. Leitmotifs

Each suspect gets a cell and a timbre. Unknown suspects (other cases) get a cell hashed from the ID on the celesta.

| Suspect | Timbre | Cell (introduce) |
|---|---|---|
| Dr. Vance (`vance`) | bowed cello (saw through body formants, delayed vibrato) | D4 F4 E4 A3, poised, descending |
| Theo Park (`park`) | clarinet (odd-harmonic additive, breath noise) | A4 C5 D5 C5 A4 G4, quick and nervous |
| Marcus Bell (`bell`) | vibraphone with celesta sparkle | F5 A5 C6 Bb5, champagne |

Variants: `.introduce` (on selection, soft, over a low pad dyad), `.lineup` (first three notes, tremolo, over a timpani hit), `.dark` (on a lie break: the cell an octave down, intervals bent to Phrygian, half speed, over a low piano cluster and a long reverse-swell tail). All stingers are baked through an offline FDN reverb for a convolution-like tail.

## 6. Sound effects (`SoundID`)

| ID | Design |
|---|---|
| `whooshIn`/`whooshOut` | pink-ish noise through a band-pass swept 300→2400 Hz (in) or 2400→300 (out), swelling envelope, stereo drift; 3 seeded variants |
| `glint` | 5 to 7 high pentatonic sine pings with detune and airy noise, random onsets over 0.6 s |
| `examine` | paper lift: short lowpassed noise swish plus soft wooden knock |
| `take` | wooden knock + paper swish + celesta fifth up (A5 → E6), satisfying and quick |
| `pin` | thumbtack: tiny high click, 3.1 kHz tink, paper |
| `present` | paper slide over the table, soft low felt-piano D3 |
| `uiTap` | soft wood tick, 1.2 kHz, 25 ms; 3 variants |
| `warning(n)` | muffled low tock pair (n ≥ 1) or three descending tocks with a D2 bass (n = 0) |
| `compare(rel)` | contradict: vibraphone minor second then a sharp tritone; consistent: perfect fifth; unrelated: single soft note |
| `crack` | glass/wood crack: filtered noise burst, inharmonic shards, 55 Hz thump with pitch drop |
| `caseOpen`, `lineupOpen`, `accusationSubmitted`, `reveal(b)`, `verdict(o)` | music stingers, below |

Stingers: `lineupOpen` timpani roll swell plus suspended string cluster; `accusationSubmitted` low gavel-like thump and a held fifth; `reveal(.accused)` hit + held minor ninth; `.archive` creaky low tremolo; `.lensFound` rising glass-bell arpeggio and swell; `verdict(.solved)` D major (Picardy) celesta and strings bloom; `.rightCulpritWeakCase` Gm(add9) to an unresolved Dsus4; `.wrongCulprit` low cluster, a falling minor second, timpani.

## 7. Engine (`AudioEngineController`)

Graph (built by `AudioGraph`, shared with the offline renderer):

```
stem players ×7 ─► stemMixer ─► stemEQ (low-pass, low shelf) ─┐
stinger players ×4 ─► stingerMixer ───────────────────────────┴► musicBus ─► musicReverb (large hall, 22 % wet) ─┐
sfx players ×8 ─► sfxMixer ─► sfxReverb (medium room, 12 % wet) ─────────────────────────────────────────────┤
ambience A/B ─► ambienceMixer ──────────────────────────────────────────────────────────────────────────────┤
murmur (AVAudioSourceNode) ─► murmurMixer ─────────────────────────────────────────────────────────────────┴► master ─► limiter (AU PeakLimiter) ─► mainMixer (−1.16 dB) ─► out
```

- Music volume on `musicBus`, SFX volume on `sfxMixer`, `ambienceMixer` and `murmurMixer`.
- Stems loop with `.loops` on a shared host-time anchor. A stem that starts late (or after an interruption) schedules the remainder of the loop from the current loop position, then the full buffer looping, so layers stay in phase.
- Gain ramps run in a main-actor ticker (60 Hz, one-pole toward targets), stopped when everything has converged.
- Session: `.ambient` (mixes with other audio, obeys the silent switch). iOS 27 lifecycle: `didBecomeInactiveNotification` marks the engine stopped; `resumptionRecommendationNotification` with `.shouldResume` restarts and resyncs (the older interruption notification is deprecated in iOS 27). Route change and `AVAudioEngineConfigurationChange`: restart if stopped. Media services reset: rebuild the graph. Returning to the foreground (`scenePhase == .active`) restarts a stopped engine.
- Buffers: rendered in a detached task (`SoundLibrary`, `MusicStems`, `Ambiences`, run concurrently in a task group), held in memory as `AVAudioPCMBuffer`, and stored as raw float files in `Caches/AlibiAudio/v<N>` (`AudioCache`), so synthesis runs once per install. Bump `AudioCache.version` when a sound changes. Music: mono 32 kHz (pad and brushes stereo). SFX: stereo 44.1 kHz. Stingers: stereo 32 kHz. About 45 MB in memory.
- Murmur: `AVAudioSourceNode`; control values in `Atomic`s, render state in a final class only touched on the render thread; no allocation, no locks. Syllables 55–120 ms at the suspect's pitch (Vance 196 Hz, Park 233 Hz, Bell 147 Hz), a random vowel formant per syllable, word gaps, slight falling contour, −28 dB.
- Every log line starts with `ALIBI_AUDIO` (engine start, cue fired, mix change, interruption).

## 8. Haptics (`HapticsPlayer`)

`CHHapticEngine` when `supportsHaptics`, else no-op. Patterns: `take` (crisp transient + 80 ms soft continuous), `pin` (light transient), `lieBreak` (sharp heavy transient, 90 ms later a second, then a fading rumble), `verdict(.solved)` (three rising taps and a swell), `verdict(.rightCulpritWeakCase)` (two soft taps), `verdict(.wrongCulprit)` (low 0.5 s rumble). Respects `AudioSettings.hapticsEnabled`.

## 9. Settings and API

```swift
@MainActor @Observable final class AudioSettings {
    var musicVolume: Double   // 0...1, default 0.8
    var sfxVolume: Double     // 0...1, default 0.9
    var hapticsEnabled: Bool  // default true
    var murmurEnabled: Bool   // default true
    init(defaults: UserDefaults = .standard)
}
@MainActor final class AudioDirector { init(store:settings:); func start(); func play(_ cue: AudioCue) }
extension View { func alibiAudio(_ store: GameStore) -> some View }
struct AudioSettingsSection: View   // Form section; reads the director from the environment
```

`.alibiAudio(store)` creates the director once (`@State`), starts it on appear, and puts it in the environment (`\.audioDirector`). Values persist under `alibi.audio.*`. Tests and previews pass `-AlibiAudioOff YES` (or run under XCTest) to skip the engine.

## 10. Edge cases

- Cues during home/briefing that are not listed fire nothing (no focus whoosh on the title turntable).
- A cue whose buffer is not ready yet is dropped (logged), never queued late.
- Rapid streaming updates: only `talkPulse` changes; the mapper emits nothing for it, the murmur is continuous.
- Skipping the reveal jumps straight to `.restored`: only `.reveal(.restored)` and the verdict stinger play.
- Restart during the reveal: stingers are allowed to ring out; the mix returns to the title.
- Silent switch on: `.ambient` mutes everything; haptics still play (system policy).
- Engine fails to start (no output in tests): the director stays silent and logs once.

## 11. Tests (`AlibiTests/Audio/`)

- `AudioCueMapperTests`: each row of the cue table; first frame fires nothing; deeper/shallower whoosh; glint only with undiscovered items; question warnings at 2, 1, 0 only; mix table rows (home, explore, interrogation intensity monotonic in mood and questions used, lineup, reveal per outcome); duck and murmur voice.
- `SynthTests`: envelope shape (0 at start, peak at attack end, sustain, release to 0); RNG determinism; same `SoundID` renders identical samples twice, different seeds differ; every SFX and stinger renders with peak ≤ −1 dBFS, no NaN, expected length; seamless loop (first and last samples continuous); stem lengths equal the loop length; motif per suspect differs.
- `AudioSettingsTests`: defaults, clamping, persistence round trip in a private suite.
- `AudioOfflineRenderTests`: the real graph in manual rendering mode renders a cue and the stems without a device, output finite and under the limiter ceiling.

## 12. Deviations and gaps

- Reverb: AVAudioUnitReverb on the buses plus an offline FDN baked into stingers, not true convolution (would need an impulse response asset or an FFT convolver on the render thread).
- First launch of a Debug build synthesizes slowly (unoptimized Swift); cues whose buffers are not ready are dropped and logged. Release builds render everything in a few seconds, and later launches load from the disk cache.
- UI taps: the store only exposes `boardTab`, so only tab changes tap automatically. Other controls can call `audioDirector?.play(.uiTap)` from the environment; no view outside `Audio/` was changed.

## Contract change requests

None.
