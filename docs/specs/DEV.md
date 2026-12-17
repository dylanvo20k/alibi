# Workstream DEV: the Duo and voice

Owner: DEV. Scope (PLAN-GAME-DELTA 5, PLAN-GAME SF6, SF7, 8.14): the house that opens with the phone,
drag-to-present across the fold, and asking questions out loud. Owned paths: `UI/Duo/`, `UI/Voice/`,
`Voice/`, `Scene/Model/Directors/DeviceDirector.swift`, `Scene/Stage/Plugins/FacadePlugin.swift`,
`AlibiTests/Device/`.

Binding decisions: D10 (voice questions ship in 1.0, opt-in, off by default; microphone permission is
asked only when the player turns the setting on), D12 (cosmetic hinge motion is allowed; layout never
depends on the hinge), D13 and D14 (regular iPhones portrait only, the Duo every orientation).

Starting points: `proto/voice` (hold-to-speak with `SpeechAnalyzer`) and `proto/tent-mode` (hinge
reading and hysteresis). Spoken replies from `proto/voice` are dropped: PLAN-GAME SF7 rules out a system
voice for suspects (audio gives each a murmur instead).

---

## 1. SF7 Ask out loud

### 1.1 Player-facing behaviour

- **Settings.** `VoiceSettings` is a `Section` for the settings screen (UI hosts it). One toggle, "Ask
  Out Loud", off by default. The section is absent where on-device transcription is unsupported.
  Turning it on asks for the microphone (the only moment the app asks), then prepares the speech model
  for the device language. Progress shows under the toggle. If permission is refused the toggle falls
  back to off and the footer offers "Open Settings". Turning it off stops any listening at once.
- **Composer.** `VoiceButton` sits at the composer's leading edge, and exists only when the setting is
  on, permission is granted and transcription is ready. Three ways to use it, each with a twin:
  - *Hold to talk*: press and hold; words appear in the question field as they are recognised; let go
    and the question stays in the field to review and send with the ordinary Send button.
  - *Hold and slide up to send*: while holding, slide up past a threshold (the button shows an arrow
    and "Release to send"); letting go there sends at once.
  - *Tap*: a short tap starts listening; a second tap stops (review). This is also the VoiceOver path:
    the button's action toggles listening and an accessibility action "Stop and Send" sends.
- Anything typed before speaking is kept; the heard words are appended after it. The field's 200
  character limit applies. A trailing question mark is added when the words read as a question.
- While listening the button shows a level ring that follows the voice, and a small caption above it
  ("Listening… let go to review" or "Release to send"). Failures show for a few seconds in the same
  caption ("Didn't catch that", "Microphone is in use", ...) and typing always still works.
- Listening stops when the suspect changes, the phase changes, a reply starts, the app leaves the
  foreground, or the setting is turned off. Nothing is recorded or kept: audio goes from the
  microphone straight into the analyzer and is never written anywhere.

### 1.2 Files

| File | Contents |
|---|---|
| `Voice/VoiceTypes.swift` | `VoiceAvailability` (unknown, unsupported, needsPermission, denied, preparing(progress), ready), `VoiceListeningState` (idle, starting, listening, finishing), `VoiceFailure`, `TranscriptUpdate` (finalized, volatile, level), and the seams `SpeechTranscribing`, `VoicePermissions`, `VoicePreferences`. |
| `Voice/VoiceDraft.swift` | Pure text: `VoiceTranscript` (finalized + volatile, joined), `VoiceDraft.compose(typed:heard:limit:)`, `tidy` (spacing, first capital, question mark for question words), `VoiceVocabulary.terms(for:)` (suspect names, evidence titles, room titles: contextual strings that help recognition of the case's proper nouns). |
| `Voice/VoiceModel.swift` | `@Observable` feature model in `store.features.voice`: setting, availability, listening state, live text, level, last failure; `setEnabled(_:)`, `refreshAvailability()`, `begin(typed:vocabulary:onText:)`, `finish() -> String`, `cancel()`. Hears `GameEvent`s and stops listening on `.suspended`, `.phaseChanged`, `.willAsk`. `isListening` is the observable audio reads to duck (PLAN-GAME 7). |
| `Voice/SpeechTranscription.swift` | The live `SpeechTranscribing`: `SpeechTranscriber` (or `DictationTranscriber` where the former is unavailable, which includes the simulator) inside a `SpeechAnalyzer`, fed by an `AVAudioEngine` input tap through `AnalyzerInputConverter`. Results stream volatile and final text; the tap measures an RMS level. DEBUG: `-AlibiVoiceInput <file>` feeds an audio file instead of the microphone, so dictation runs end to end on a simulator without a microphone. |
| `Voice/VoicePermissionsLive.swift` | `AVAudioApplication` record permission. |
| `Voice/VoiceAudioSession.swift` | Switches the shared session to `playAndRecord` (mixing, default to speaker) for the listening window and back to `ambient` afterwards. See contract request 3. |
| `UI/Voice/VoiceButton.swift` | The composer button (hold, slide-to-send, tap, VoiceOver), caption and level ring. |
| `UI/Voice/VoiceSettings.swift` | The settings section. |

### 1.3 Key algorithms

- **Availability.** `unsupported` when no supported locale is equivalent to the current one (checked
  once, cached); `needsPermission` when the record permission is undetermined; `denied` when refused;
  `preparing` while `AssetInventory` installs the model; `ready` otherwise. The button shows only for
  `enabled && ready`. Nothing calls a permission API before `setEnabled(true)`.
- **Session lifecycle.** `begin` is idempotent and guarded by a generation token: a `cancel` or a second
  `begin` while the first is starting invalidates the first, so a late start never leaves the
  microphone open. `finish` stops the tap, finalises through the end of input and returns the text;
  it is bounded by a 1.5 s timeout so a stuck analyzer can never hold the composer.
- **Text.** `VoiceTranscript` keeps finalized text and the current volatile segment; each update
  re-composes the draft from the text typed before speaking plus the transcript, so volatile words are
  replaced, never duplicated.
- **Model download.** `AssetInventory.assetInstallationRequest(supporting:)` runs when the setting is
  turned on (a player-triggered moment, which is what the SF7 kill criterion asks), never at launch.

### 1.4 Edge cases

Permission revoked in Settings while on (re-checked on foreground: the button disappears); locale
unsupported (section hidden); the microphone busy (a call): start fails with `.audio`, caption says so;
empty result (caption "Didn't catch that", draft unchanged); the reply arrives while listening (cancel:
the composer is disabled anyway); backgrounding mid-sentence (cancel, nothing sent); the question limit
reached (button disabled with the composer).

---

## 2. SF6 The house opens with the phone

### 2.1 Opening

- `DeviceModel` (`store.features.device`) holds the latest `HingeReading` (from `onHingeChange`, only
  in `UI/Duo/`) and whether the launch opening has played. `DevicePolicy.opening(hinge:launchOpened:)`
  gives the façade's target: with a hinge, `closed` 0, `fullyOpen` 1, `partiallyOpen` a smoothstep of
  the angle between 20 and 160 degrees, quantised to 1/48 so small hinge jitter does not churn the
  scene; with no hinge reading (every other iPhone, the Duo's outer display), 0 until the launch beat
  and 1 after it, so the opening plays once per launch.
- `DeviceModel.contribute` writes the target into `SceneInput.features.device.opening` only for the
  title and cabinet phases; `DeviceDirector` copies it into `SceneSnapshot.opening` (nil leaves 1).
- `FacadePlugin` animates the panels toward the snapshot's value with a critically damped spring
  (about 1.2 s from closed to open; Reduce Motion snaps). The two panels rotate about their hinge (the
  node's origin, at the outer edge) by up to 105 degrees towards the viewer; once fully open and at
  rest they are disabled, so the cutaway is exactly today's scene.
- **Façade nodes.** KIT's envelopes supply `.facade(left:)` nodes (PLAN-GAME 4.6). Until a diorama has
  them, the plugin builds a fallback pair from the layout: one slab per half over the union of the
  room boxes' front face, in the theme's wall colour, with a lit window per room and a brass seam. It
  is under 200 triangles and four materials, and is replaced automatically when real nodes exist.
- The "lamps come up" part of SF6 is left to KIT's `LightRig` reading `snapshot.opening` (request 4).

### 2.2 Drag to present

- `NotebookDrag` makes every presentable notebook row draggable (a card-shaped preview with the
  entry's title). `onDragSessionUpdated` tells `DeviceModel` which entry is in flight.
- `StageDropTarget` (a modifier on the stage view) accepts the drop, hit-tests the point through the
  stage's own raycast (`StageCoordinator.pick`, the same path as a tap, which answers spike S9 without
  a new stage API) and, while the card hovers, sets `DeviceModel.dropTarget`; `DeviceDirector` turns a
  suspect target into `snapshot.highlight` and `FacadePlugin` draws a brass ring at that figure's feet.
- `DropResolver.action(target:entry:context:)` is pure: a drop presents only when the target is a
  suspect of the case, the phase is the investigation, no reply or judgement is running, the verdict is
  not in, the suspect has questions left and the entry has a proof. Anything else does nothing. The
  model consumes the in-flight entry on the first drop, so one drag presents at most once.
- The tap path (notebook context menu, Present button, accessibility action) is unchanged.

### 2.3 The desk (half open)

`ArrangementView` already stacks the scene above the panel when the Duo stands half open, keeping both
off the fold. `DevicePolicy.isDeskPose(_:wasDesk:)` (from the tent-mode prototype: partially open,
enter 35 to 155 degrees, leave outside 25 to 165) is exposed as `DeviceModel.isDeskPose` for the
shell; the notebook rows are already drag sources in that pose, so a card crosses the fold onto a
figure. Nothing interactive is drawn across the fold by DEV code.

---

## 3. Seams used

- `store.features.device`, `store.features.voice` (FeatureHub), `GameFeature.handle/contribute`.
- `DeviceSceneInput` (this workstream's group in `FeatureSceneInput`), `DeviceDirector.direct`.
- `StagePlugin` (`FacadePlugin`), `RealizedScene.facade`, `StageCache.coordinator.pick`.
- UI slots: `NotebookDrag` (hosted by `NotebookView`), `VoiceButton` (composer, leading),
  `VoiceSettings` (settings). Root hook: `.deviceFeatures()`.

## 4. Debug launch arguments (DEBUG builds only)

| Argument | Effect |
|---|---|
| `-AlibiVoiceQuestions YES` | Turns the setting on for this launch (reads the same defaults key). |
| `-AlibiVoiceInput <path>` | Transcribes this audio file instead of the microphone when listening starts. |
| `-AlibiVoiceDemo YES` | After the shell appears: selects the first suspect, starts listening, and sends what was heard (with `-AlibiVoiceInput`). |
| `-AlibiVoiceSettingsDemo YES` | Presents the settings section in a sheet, for screenshots until UI hosts it. |
| `-AlibiOpening <0...1>` | Freezes the façade at that opening on the title. |
| `-AlibiHinge <closed/half:degrees/open>` | Pretends a hinge reading. |
| `-AlibiDropDemo <suspect>` | Shows the drop-target ring on that figure. |

## 5. Tests (`AlibiTests/Device/`)

- `VoiceDraftTests`: compose keeps typed text, replaces volatile, respects the limit, tidy adds the
  capital and the question mark only for questions, vocabulary from a case.
- `VoiceModelTests` (fake transcriber and permissions): no permission call before `setEnabled(true)`;
  denied flips the setting off; button visibility matrix; begin/finish fills text and returns it;
  cancel during start never leaves a session open; events stop listening; failures surface and clear;
  a session writes no file (temporary and documents directories unchanged).
- `VoiceSurfaceTests`: no source file under `Voice/` or `UI/Voice/` uses a file-writing audio API, and
  nothing outside `Voice/` and `UI/Voice/` names a permission API.
- `DevicePolicyTests`: opening for each hinge status and angle, quantisation, launch beat; desk pose
  hysteresis.
- `DeviceDirectorTests`: opening only on title and cabinet; drop highlight only for suspects.
- `DropResolverTests` and `DeviceModelTests`: present exactly once on a figure; nothing on a room, the
  background, the wrong phase, while answering, after the verdict, with no questions left; drag state
  cleared after the drop.
- `FacadeMotionTests`: the spring reaches the target, does not overshoot, snaps with Reduce Motion;
  fallback panel geometry covers the rooms' front face and stays under the triangle budget.

## 6. Contract change requests

1. **Info.plist (integrator).** `NSMicrophoneUsageDescription`: "Alibi listens only while you hold the
   microphone button, to turn your question into text on this iPhone. Audio is never stored or sent."
   Added to `project.yml` in this branch because dictation cannot run without it; please keep it.
   `NSSpeechRecognitionUsageDescription` is not needed: `SpeechAnalyzer` asks for no speech permission.
2. **UI hosts (UI).** `VoiceButton()` at the composer's leading edge (added in this branch as a one-line
   hunk in `ComposerView`), `VoiceSettings()` in the settings screen, `.deviceFeatures()` on the root
   view (one line in `RootView`), `.stageDropTarget()` on the stage view inside `StageHost` (one line).
3. **Audio session (AU).** Recording needs `playAndRecord`; AU's engine runs `ambient`. DEV switches the
   category only for the listening window (`VoiceAudioSession`) and restores `ambient`; AU's
   configuration-change handler restarts its engine. AU may take this over by observing
   `features.voice.isListening`.
4. **Lamps with the façade (KIT).** `LightRig` may scale the room lamps by `snapshot.opening`.
5. **Settings (CORE).** When `GameSettings.voiceQuestions` lands, `VoiceModel` should read and write it
   through `VoicePreferences` (today a `UserDefaults` key `AlibiVoiceQuestions`).
