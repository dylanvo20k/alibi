# Voice interrogation

## Pitch

Hold the microphone, ask your question out loud, let go. The suspect thinks, then answers you in their own voice: Dr. Vance measured and precise, Theo Park plain and a little quick, Marcus Bell smooth and low. The figure in the diorama talks in time with the words. Everything runs on the device, with no network.

## How it works

All code lives in `Alibi/Features/Voice/`, behind the feature flag `VoiceFeature.isEnabled` (on by default; `-AlibiFeaturevoice NO` turns it off for a launch).

| File | Role |
| --- | --- |
| `VoiceCasting.swift` | Pure. Picks a system voice, rate and pitch for each suspect from the case text: gender from the persona's pronouns, delivery from its adjectives ("precise", "formal" slow down; "talkative", "eager" speed up; "smooth", "gruff" lower the pitch), a small stable per-suspect jitter, and a distinct voice per suspect while any are left (suspects that must share a voice are pushed apart in pitch). Per line: a broken story is spoken slower and higher, a dodge quicker. |
| `VoiceScript.swift` | Pure. Cleans text for speech, finds replies that have not been heard yet, joins dictation with typed text, and `VoiceStage`, the overlay applied to the scene snapshot. |
| `VoiceSpeaker.swift` | `AVSpeechSynthesizer` wrapper. Every `willSpeakRangeOfSpeechString` callback is a word, reported as a talk pulse. |
| `VoiceListener.swift` | Hold-to-speak: `AVAudioEngine` microphone tap, `AnalyzerInputConverter`, `SpeechAnalyzer` with an on-device `SpeechTranscriber` (volatile results, so the question appears in the field as you speak). |
| `VoiceDirector.swift` | `@Observable` owner: the setting, the cast for the current case, who is speaking, the dictation state. |
| `VoiceControls.swift` | The mic button, the spoken-replies toggle, the status line, and the `.voiceInterrogation()` modifier that speaks each new reply. |

### Engine truth stays authoritative

The voice layer only ever reads. It speaks the text of replies after `GameStore` has recorded them in `GameState`, so what you hear is exactly the transcript (after the claim guard, fallbacks and all). Dictation only fills `store.draft` and calls the ordinary `store.send()`, so questions go through the same limits and pipeline as typed ones.

On the stage, `VoiceStage.apply(to:)` runs after `SceneDirector` and touches only a figure's `activity` and `talkPulse`. Moods, caught beats, the tell and the camera are unchanged. While spoken replies are on, a figure whose reply is still streaming in as text is shown thinking; when the voice starts it switches to talking, and each spoken word bumps the pulse that already drives the figure's bob (`FigureAnimationSystem`'s talk energy), so the figure moves in time with the voice.

### Shared files touched

- `Alibi/UI/GameStore+Scene.swift`: `sceneSnapshot` wraps the director's snapshot in `VoiceDirector.shared.stage.apply(to:)` (one line).
- `Alibi/UI/Investigation/ComposerView.swift`: mic button beside Send, status line and spoken-replies toggle in the status row.
- `Alibi/UI/RootView.swift`: `.voiceInterrogation()` on the shell.
- `project.yml`: microphone and speech recognition usage descriptions.

Nothing in `Contracts/`, `Engine/` or `Scene/` changed.

## How to try it

1. `xcodegen generate`, run on a device or simulator.
2. Start the case, tap a suspect, and either type a question or press and hold the microphone button, speak, and let go.
3. The speaker button in the composer's status row turns spoken replies on and off (remembered across launches).
4. Quick look without touching the screen: launch with `-AlibiForceScripted YES -AlibiAutoplay question`; the autoplayed question's reply is spoken and the figure talks with it.

VoiceOver: the mic button activates once to start listening and again to stop and send.

## Limitations

- The speech model for the language is downloaded by the system the first time it is used (`AssetInventory`); after that recognition is fully offline. Without the model and without a connection, the status line says so and typing still works.
- The simulator's microphone is unreliable; dictation is best checked on a device. Speech output works in the simulator.
- Lip sync is word-level (the existing talk pulse), not phoneme visemes; the figures have no mouths to drive.
- Casting uses whatever English voices are installed. Enhanced and premium voices are preferred when present; on a device with only one or two compact voices, suspects share a voice and differ by pitch and rate.
- Spoken replies start when the full reply lands, not sentence by sentence while it streams, so the spoken line always matches the recorded transcript.
- Speech and dictation are disabled in the test host.
