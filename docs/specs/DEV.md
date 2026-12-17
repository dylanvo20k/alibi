# Workstream DEV: the Duo and voice

Owner: DEV. Scope (PLAN-GAME-DELTA 5, PLAN-GAME SF6, SF7, 8.14): the house that opens with the phone,
drag-to-present across the fold, and asking questions out loud. Owned paths: `UI/Duo/`, `UI/Voice/`,
`Voice/`, `Scene/Model/Directors/DeviceDirector.swift`, `Scene/Stage/Plugins/FacadePlugin.swift`,
`AlibiTests/Device/`.

Binding decisions: D10 (voice questions ship in 1.0, opt-in, off by default; permission is asked only
when the player turns the setting on), D12 (cosmetic hinge motion is allowed; layout never depends on the
hinge), D13 and D14 (regular iPhones portrait only, the Duo every orientation).

Starting points: `proto/voice` (hold-to-speak with `SpeechAnalyzer`) and `proto/tent-mode` (hinge
reading and hysteresis). Spoken replies from `proto/voice` are dropped: PLAN-GAME SF7 rules out a system
voice for suspects (audio gives each a murmur instead).

---

## 1. SF7 Ask out loud

### 1.1 Player-facing behaviour

- **Settings.** `VoiceSettings` is a `Section` for the settings screen (UI hosts it). One toggle, "Ask
  Out Loud", off by default; absent where on-device transcription is unsupported. Turning it on prepares
  the speech model for the device language (progress under the toggle), then asks for the microphone
  (and, only for the fallback recogniser, speech recognition): the only moment the app asks. A refusal
  turns the toggle back off and offers "Allow the Microphone in Settings". Turning it off stops any
  listening at once. The footer: "Your voice is turned into text on this iPhone while you hold the
  button. Nothing is recorded, kept or sent."
- **Composer.** `VoiceButton` sits at the composer's leading edge (after Present) and exists only when
  the setting is on, permission is granted and the recogniser is ready. One gesture, three uses, each
  with a twin:
  - *Hold to talk*: press and hold; words appear in the question field as they are recognised; let go
    and the question stays in the field to review and send with the ordinary Send button.
  - *Hold and slide up to send*: while holding, slide up 56 pt (the button turns green with an arrow,
    "Release to send"); letting go there sends at once.
  - *Tap*: a short tap starts listening; the next tap stops (review). This is also the VoiceOver path:
    the button's default action toggles listening, and a named action "Stop and Send" sends.
- Text typed before speaking is kept; heard words are appended. The 200-character limit applies. A
  question mark is added when the sentence or a clause after a comma opens with a question word.
- While listening the button shows a level ring that follows the voice and a caption above it
  ("Listening · slide up to send", "Listening · tap to stop", "Release to send"). Failures show in the
  same caption for four seconds with a warning haptic; typing always still works.
- Listening stops when the suspect changes, a reply starts, the phase changes, the app leaves the
  foreground, the composer goes away, or the setting is turned off. Audio goes from the microphone
  straight into the recogniser and is never written anywhere.

### 1.2 Files

| File | Contents |
|---|---|
| `Voice/VoiceTypes.swift` | `VoiceAvailability`, `VoiceListeningState`, `VoiceFailure` (with captions), `TranscriptUpdate`, and the seams `SpeechTranscribing`, `VoicePermissions`, `VoicePreferences` (+ `DefaultsVoicePreferences`). |
| `Voice/VoiceDraft.swift` | Pure text: `VoiceTranscript` (settled + volatile), `VoiceDraft.compose/tidy/clip`, `VoiceVocabulary.terms(for:roomTitles:)` (names, evidence and room titles as contextual strings). |
| `Voice/VoiceModel.swift` | The feature model in `store.features.voice`: setting, availability, listening state, transcript, level, failure; `setEnabled`, `refreshAvailability`, `begin`, `finish`, `cancel`; `GameFeature.handle` stops listening on `suspended`, `phaseChanged`, `willAsk`, `accusationSubmitted`, `caseStarted`, `caseResumed`. `isListening` is what audio ducks on. |
| `Voice/SpeechTranscription.swift` | The live recogniser, three back ends best first: `SpeechAnalyzer` + `SpeechTranscriber`, `SpeechAnalyzer` + `DictationTranscriber`, `SFSpeechRecognizer` with `requiresOnDeviceRecognition` (where the analyzer offers no audio format). Input tap through the throwing iOS 27 tap API; level meter; DEBUG file input. |
| `Voice/ScriptedTranscription.swift` | DEBUG only: "hears" a fixed phrase word by word, for simulators. |
| `Voice/VoicePermissionsLive.swift` | Microphone (and, for the fallback, speech recognition) status and prompts. |
| `Voice/VoiceAudioSession.swift` | `playAndRecord` for the listening window, back to `ambient` after (request 3). |
| `UI/Voice/VoiceButton.swift`, `UI/Voice/VoiceSettings.swift` | The two slot views. |

### 1.3 Key algorithms

- **Availability.** Support is checked once (no prompt, no download). The button shows for
  `isEnabled && availability == .ready`. Nothing calls a permission prompt outside `setEnabled(true)`;
  `refreshAvailability` (launch when the setting was on, settings appearing, return to the foreground)
  only reads statuses.
- **Back-end choice.** `prepare` walks the candidates: installs the analyzer model if needed
  (`AssetInventory`, a player-triggered moment, which is what the SF7 kill criterion asks), and keeps
  the first back end whose model offers an audio format. Only the legacy recogniser needs the speech
  recognition permission, so it is asked for only when that back end was chosen.
- **Session lifecycle.** `begin` is idempotent and guarded by a generation token: `cancel`, or `finish`
  while still starting, invalidates the start, and a start that completes late closes itself. `finish`
  closes the tap, finalises, and returns the transcript, bounded by a 1.5 s timeout after which the
  engine is cancelled.
- **Text.** Each update re-composes the field from the text typed before speaking plus the transcript,
  so volatile words are replaced, never duplicated.

### 1.4 Spike S8 result (simulator)

On the iOS 27.2 (iPhone Duo) and 27.3 (iPhone 16 Pro Max) simulators, `SpeechTranscriber.isAvailable`
is false; `DictationTranscriber` reports its model installed but `bestAvailableAudioFormat` returns nil
(`SFSpeechErrorDomain` 4, "No available audio format among modules or model not installed"); and
`SFSpeechRecognizer` reports on-device support but fails to load its model (`kLSRErrorDomain` 300). Apple
speech recognition therefore cannot run on these simulators. The live path was verified up to that
point (support check, model status, back-end fallback, permission flow, file input); everything after
the recogniser (button, model, field, send, reply) runs end to end with `-AlibiVoiceScript`. Latency
and the model download on hardware remain for the device pass (D11).

### 1.5 Edge cases

Permission revoked in Settings while on (re-read on foreground: the button disappears); permission
reset to undetermined (button hidden until the setting is turned on again); locale unsupported (section
hidden); model download fails ("Try Again" row); microphone busy or no input route (start fails with
`.audio`); nothing heard; a reply starting while listening; backgrounding mid-sentence (cancel, nothing
sent); out of questions (button disabled with the composer).

---

## 2. SF6 The house opens with the phone

### 2.1 Opening

- `DeviceModel` (`store.features.device`) holds the latest `HingeReading` (from `onHingeChange`, used
  only in `UI/Duo/`) and whether the launch opening has played. `DevicePolicy.opening(hinge:launchOpened:)`:
  half open follows a smoothstep of the angle between 20 and 160 degrees, quantised to 1/48 so hinge
  jitter does not churn the scene; fully open is 1; no hinge (other iPhones) or folded shut (the Duo's
  outer display, which reports `closed`) is 0 until the launch beat (0.7 s) and 1 after it. Folding the
  Duo closes the house with the hinge, then the outer display opens it again after the beat.
- `DeviceModel.contribute` writes the target into `SceneInput.features.device.opening` only for the
  title and cabinet; `DeviceDirector` clamps it into `SceneSnapshot.opening` (every other phase is 1).
- `FacadePlugin` animates toward the target with a critically damped spring (about 1.2 s, no overshoot,
  sub-stepped for long frames; Reduce Motion and frozen screenshots snap). Panels rotate about their
  hinge by up to 105 degrees towards the viewer and fade over the last part of the swing (the camera
  stands to one side, so one panel always swings towards it); open and at rest they are disabled, so the
  open house is exactly the cutaway the rest of the game frames.
- **Façade nodes.** Contract for KIT's envelopes: a `.facade(left:)` node's authored transform is the
  closed pose and its origin lies on the hinge line at the house's outer edge. Until a diorama has them,
  the plugin builds a fallback pair from the layout: a slab per half over the union of the room boxes'
  front face (theme wall colour), a lit window with a brass cross and sill per room (kept inside its
  half), a brass seam and a string course per floor. Windows and brass are front-facing quads merged
  into one mesh each: three draws per panel, about 110 triangles for six rooms, under 300 for ten.
- The "lamps come up" part of SF6 is left to KIT's `LightRig` reading `snapshot.opening` (request 4).

### 2.2 Drag to present

- `NotebookDrag` makes every presentable notebook row draggable (a card preview with the entry's kind
  and title; the payload is the title as text). `onDragSessionUpdated` tells `DeviceModel` which entry
  is in flight; the entry stays claimable for two seconds after the source reports the end, because
  the drop's data can arrive after it.
- `StageDropTarget` (on the stage view) accepts the drop and hit-tests its location through the stage's
  own raycast (`StageCoordinator.pick`, the tap path). This answers spike S9: SwiftUI's drop location is
  in the stage view's coordinates, which is what `pick` expects, so no new stage API is needed. While
  the card hovers, `DeviceModel.dropTarget` is set; `DeviceDirector` turns a suspect into
  `snapshot.highlight`; `FacadePlugin` draws a pulsing brass ring at that figure's feet.
- `DropResolver.recipient` is pure: present only when the target is a suspect of the case, in the
  investigation, with no reply, judgement or lineup running, no verdict, questions left, and an entry
  that proves something. Anything else does nothing. The model consumes the entry on the first drop, so
  one drag presents at most once. The tap path (context menu, Present button, accessibility action) is
  unchanged.

### 2.3 The desk (half open)

`ArrangementView` already stacks the scene above the panel when the Duo stands half open and keeps both
off the fold. `DevicePolicy.isDeskPose` (tent-mode prototype bands: enter 35 to 155 degrees, leave
outside 25 to 165) is exposed as `DeviceModel.isDeskPose` for the shell; notebook rows are drag sources
in that pose, so a card crosses the fold onto a figure. No DEV view draws across the fold.

---

## 3. Seams used

`store.features.device` and `.voice`; `GameFeature.handle/contribute`; `DeviceSceneInput`;
`DeviceDirector.direct`; `StagePlugin` (`FacadePlugin`), `RealizedScene.facade`,
`StageCache.coordinator.pick`; UI slots `NotebookDrag`, `VoiceButton`, `VoiceSettings`; root hook
`.deviceFeatures()` (hinge, launch opening, voice lifecycle); `.stageDropTarget()` on the stage.

## 4. Debug launch arguments (DEBUG builds only)

| Argument | Effect |
|---|---|
| `-AlibiVoiceQuestions YES` | Turns the setting on for this launch (same defaults key). |
| `-AlibiVoiceScript "<phrase>"` | Uses the scripted recogniser (simulators). |
| `-AlibiVoiceInput <path>` | The live recogniser transcribes this audio file instead of the microphone (devices). |
| `-AlibiVoiceDemo YES` | Once the investigation is open: selects the first suspect, listens, prints `ALIBI_VOICE` lines; `-AlibiVoiceDemoSend YES` also sends. |
| `-AlibiVoiceSettingsDemo YES` | Presents the settings section in a sheet, until UI hosts it. |
| `-AlibiOpening <0...1>` | Pins the façade's opening. |
| `-AlibiHinge closed / half:<degrees> / open` | Pretends a hinge reading. |
| `-AlibiDropDemo <suspect>` | Shows the drop ring on that figure. |

## 5. Tests (`AlibiTests/Device/`, 47)

- `VoiceDraftTests`: compose, tidy and question marks, clipping, volatile replacement, vocabulary.
- `VoiceModelTests` (fake engine and permissions): nothing asked before turning on; prepare then ask
  once; the fallback asks for speech too; refusal turns off; unsupported hides; model failure and retry;
  revoked permission hides; listening fills the draft; nothing heard; release while starting never
  leaves the microphone open; failed start; stuck engine bounded; double begin; turning off stops;
  events stop listening; no audio files appear; the defaults setting.
- `DeviceSurfaceTests` (source-level): no audio-writing API in `Voice/` or `UI/Voice/`; no permission
  API outside `Voice/`; `onHingeChange` only in `UI/Duo/`; `setEnabled` only from the settings section.
- `DevicePolicyTests`: launch opening, hinge mapping and monotonicity, quantisation, desk hysteresis,
  debug hinge parsing, every drop rule.
- `DeviceModelTests`: the title's opening through the store, folding closes then reopens, every other
  phase open; director clamping; desk pose; hover highlight only for figures; a drop presents exactly
  once (also when the source ended first); drops elsewhere and after the verdict do nothing.
- `FacadeTests`: spring settles without overshoot and survives a long frame; fallback geometry (hinges,
  halves, a window per room inside its half, triangle budget for six and ten rooms); the plugin swings,
  disables and snaps, and places and hides the ring.

## 6. Contract change requests

1. **Info.plist (integrator).** `NSMicrophoneUsageDescription` ("Alibi listens only while you hold the
   microphone button, to turn your question into text on this iPhone. Audio is never stored or sent.")
   and `NSSpeechRecognitionUsageDescription` ("Alibi turns the question you speak into text on this
   iPhone. Nothing is sent anywhere."), the latter for the fallback recogniser. Added to `project.yml`
   in this branch because dictation cannot run without them; please keep them.
2. **UI hosts (UI).** Added in this branch as one-line hunks: `VoiceButton()` in `ComposerView` after the
   Present button, `.deviceFeatures()` in `RootView`, `.stageDropTarget()` on `SceneStageView` in
   `StageHost`. Still to host: `VoiceSettings()` in the settings `Form`. The shell may read
   `store.features.device.isDeskPose` for a desk arrangement of the notebook.
3. **Audio session (AU).** Recording needs `playAndRecord`; AU's engine runs `ambient`. DEV switches the
   category only for the listening window and restores `ambient`; AU's configuration-change handler
   restarts its engine. AU may take this over by observing `features.voice.isListening`.
4. **Lamps with the façade (KIT).** `LightRig` may scale the room lamps by `snapshot.opening`. KIT's
   envelopes supply `.facade(left:)` nodes per the contract in 2.1; a general highlight renderer may
   replace the drop ring.
5. **Settings (CORE).** When `GameSettings.voiceQuestions` lands, back `VoicePreferences` with it (today
   the `UserDefaults` key `AlibiVoiceQuestions`).
6. **Events (CORE).** `VoiceModel` and `DeviceModel` already handle `phaseChanged`, `suspended`,
   `willAsk`; until CORE emits them, the root hook and the button cover the same moments.
