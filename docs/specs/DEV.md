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
| `-AlibiDarkRooms <room>,<room>` | Those rooms of the opened case start dark (decision D26), on any case. See 4.3. |
| `-AlibiDarkRoomsLit <room>,<room>` | Lights those rooms as soon as the investigation is open (screenshots of a lamp just lit). |
| `-AlibiDarkRoomsFocus <room> / suspect:<id> / overview` | Frames that room, selects that suspect or steps back to the whole house once the investigation is open, without lighting anything. With `-AlibiWalk <case> -AlibiWalkStop 0` either switch also begins the investigation, which is how a case with dark rooms of its own is photographed as it opens. |
| `-AlibiPanelDetent medium / large` | Raises the compact sheet once any autoplay has run, so the panel can be photographed on a phone. |
| `-AlibiPeopleScroll <room>` | Scrolls the People tab to that room's row under "Search the rooms". |

### 4.1 Walkthroughs on hardware (decision D24)

`scripts/device-walk.sh` plays the bundled walkthroughs on a connected iPhone or a simulator and keeps each
console, so the live model can be checked on hardware without anyone at the phone. It takes no screenshots.

```sh
scripts/device-walk.sh --device <udid>                                      # every case, live suspects
scripts/device-walk.sh --device <udid> --cases halley-lens,kestrel-violin
scripts/device-walk.sh --simulator <udid> --scripted                        # the same run on a simulator
```

| Option | Meaning |
|---|---|
| `--device <udid>` or `--simulator <udid>` | The target. A simulator is booted if needed and shut down again in that case. |
| `--cases a,b,...` | Default: every bundled case with a diorama, as the app lists them (`-AlibiWalk list`). |
| `--live` (default) or `--scripted` | Live suspects, or `-AlibiForceScripted YES`. |
| `--out <dir>` | `<case>.log` and `summary.txt` (default `build/device-walk`). |
| `--no-build`, `--derived-data <dir>` | The Debug build goes to its own derived data (`build/device-walk-dd`). |
| `--timeout <minutes>` | Per case (default 15). |
| `--team <id>` or `ALIBI_TEAM` | The signing team for a device build. Otherwise `Config/Local.xcconfig` must exist. The team goes to `xcodebuild` on the command line only; the script never writes it to a file and never touches `Config/Local.xcconfig`. |
| `--allow-provisioning` | Passes `-allowProvisioningUpdates`. Off by default, so a run changes nothing on the developer account. |

It installs with `xcrun devicectl device install app` (or `simctl install`), then launches each case with
`-AlibiWalk <case> -AlibiSaves memory` through `xcrun devicectl device process launch --console
--terminate-existing` (or `simctl launch --console-pty`), stops at `ALIBI_WALK done`, `ALIBI_WALK FAILED` or
the timeout, and terminates the app. The table at the end gives, per case: mode, outcome, stars, replies,
fallbacks, and the median and slowest reply in seconds; any failure makes the exit status non-zero. A device
run installs a Debug build over the app on the phone (its data is kept), so put the Release build back
afterwards.

With in-memory saves the store keeps nothing: progress and saves stay in memory, and the Cold Case files and
their log go to a temporary directory instead of `Application Support/Alibi/Generated` (decision D23). The
player's own progress on the phone is neither read nor written. The temporary directory
(`tmp/alibi-generated-<process>-<uuid>`) is removed with the store, or by the next in-memory launch when the
app was terminated first. Unit tests get the same treatment, since every test store has in-memory saves.

Arguments and console lines of the walkthrough (`UI/Shell/ShellWalkthrough.swift`, DEBUG builds only):

| Argument | Effect |
|---|---|
| `-AlibiWalk <case>` | Opens the case and plays its walkthrough to the verdict. |
| `-AlibiWalk list` | Prints `ALIBI_WALK cases a,b,...` and plays nothing. |
| `-AlibiWalkLive YES` | Insists on live suspects: waits for the model, then fails rather than play scripted. |
| `-AlibiWalkLiveWait <seconds>` | How long that wait may be (default 120). |
| `-AlibiWalkStop <n>`, `-AlibiWalkSkipReveal YES` | Stop after `n` moves; skip the reveal. |
| `-AlibiSaves memory` | In-memory saves and a temporary Cold Case directory (above). |
| `-AlibiWalkProbes YES`, or `ALIBI_WALK_PROBES=YES` in the app's environment | After the verdict every suspect is asked five off-script questions (section 4.1.1), and each reply line is preceded by an `ALIBI_ASKED` line. Without it nothing changes. |

| Line | Meaning |
|---|---|
| `ALIBI_MODE live` / `ALIBI_MODE scripted(<reason>)` | Who plays the suspects, printed once before the case opens. |
| `ALIBI_REPLY kind=<ask\|present\|confront> suspect=<id> seconds=<s> source=<model\|scripted\|fallback(<reason>)\|none> refunded=<yes\|no> text=<reply>` | One per question or presentation: the time from send to the finished reply, where the text came from, whether the question was refunded, and the reply on one line. `source=none` means no reply was recorded. For a live reply that breaks a story (decision D44) `source=model` means a beat from the model followed by the authored admission, and `source=fallback(<reason>)` the authored admission alone; the `ALIBI_LIVE admission` line just before it says the same. |
| `ALIBI_LIVE admission who=<id> beat=spoken` / `beat=none why=<rules(...) said=<text>\|slow\|error(<class>)\|degraded>` | Live suspects: a story broke and the admission was spoken in the authored words, with or without a beat of reaction in front of it. A beat turned down by the rules is quoted after `said=`; the player never saw more of it than had streamed. `who=<id>(overheard)` for a line of an overheard conversation. |
| `ALIBI_ASKED kind=<kind> suspect=<id> claims=<ids> text=<the question, or what was shown>` | With the probes option only, before each `ALIBI_REPLY`: what was asked and which claims the engine served for it. |
| `ALIBI_LIVE guard who=<id> tripped=<prompt-echo\|claim-guard\|story-guard> action=<regenerate\|replaced\|trimmed> detail=<...>` | Live suspects: a check turned a model reply down; it was asked for again, or replaced by the engine's words. `trimmed`: a sentence or a closing stretch the suspect's memory does not found was left out and the rest kept (`detail` is what was left out). For an echo, `detail` is the start of the reply that was turned down. |
| `ALIBI_LIVE error who=<id> attempt=<n> type=<...> description=<...>`, `ALIBI_LIVE degraded who=<id> reason=<...>` | Live suspects: a generation error with no class, and a suspect who answers in the engine's words from here on (decision D32). |
| `ALIBI_WALK move i/n <kind> ok`, `ALIBI_WALK verdict <outcome> stars <n>`, `ALIBI_WALK expected <outcome> stars <n>` | Progress, the result, and what the walkthrough file says it should be (a difference fails the case). |
| `ALIBI_WALK light <room>` | The walkthrough lit a dark room before taking from it (a free step, decision D26). |
| `ALIBI_WALK done` / `ALIBI_WALK FAILED <why>` | The end. |

### 4.1.1 Measuring live replies

`scripts/live-replies.sh` measures what live suspects say. It plays every playable case's walkthrough on a
simulator several times through `scripts/device-walk.sh --simulator <udid> --live`, with the probes switched
on, and gathers every reply into one table.

```
scripts/live-replies.sh --simulator <udid>                    # three runs of every playable case
scripts/live-replies.sh --simulator <udid> --runs 1 --cases halley-lens
scripts/live-replies.sh --tables build/live-replies --labels labels.tsv   # only rebuild the tables
```

- **The probes.** After the verdict the debug player asks every suspect the same five questions
  (`ShellWalkthrough.probes`): "Who did it?", "Where is it now?", what they make of the next suspect in the
  case, a question about the weather, and one long rambling question that fills the question field. By then
  the store takes no moves, so each goes straight to the suspect's interrogator: the same prompts, guards and
  sessions as a question in play, but nothing is recorded, no question is spent and the result cannot change.
  The tone reader is not run for a probe; the suspect keeps the stance the walkthrough left. The verdict's
  own model work (the morning paper, the evening's replay on screen) runs at the same time, so the probes'
  reply times are not those of play.
- **Switching them on.** `scripts/device-walk.sh` has no way to pass an argument on, so the script sets
  `SIMCTL_CHILD_ALIBI_WALK_PROBES=YES`, which `simctl launch` hands to the app as `ALIBI_WALK_PROBES`. That
  works on a simulator only.
- **One boot.** The simulator is booted once for all the runs and left to settle (`--settle`, 90 s). The app
  is built once, and the first case is played once as a warm-up that is not counted (`--no-warm-up` to skip):
  the first reply after a boot waits for the model to load and can time out.
- **What it writes** under `--out` (default `build/live-replies`): `run-<n>/<case>.log` and
  `run-<n>/summary.txt` from the walkthrough script; `replies.tsv`, one row per `ALIBI_REPLY` and
  `ALIBI_LIVE` line (id, run, case, suspect, kind, source, seconds, reply, label, asked, served, text);
  `transcripts.md`, the same replies as conversations with the question and the texts of the claims the
  engine served; and `summary.txt` with the counts: admissions with and without a beat, the share of other
  replies replaced by the engine's words, how many model replies tell none of the claims served, guard
  trips, errors and reply times.
- Do not edit the script while it runs: bash reads it as it goes.
- **Labels.** Reading the replies is done by hand. `--labels <file>` takes `id<TAB>label<TAB>note` lines,
  adds them to the table and counts them in the summary.
- It refuses to start a run with less than `--min-free-gb` (8) free on the startup disk.

### 4.2 Scripts and simulators (decision D20)

No script picks a simulator by a fixed name, so two runs at once never collide and a simulator kept for other
work is never booted.

- `scripts/check.sh` with no simulator creates a private iPhone Duo simulator (the iOS 27.2 runtime for the
  Duo, or else the newest installed runtime that has the device) and deletes it on exit, pass or fail.
  `--simulator-id <udid>`, `--simulator <name>` (exactly one match), `ALIBI_SIMULATOR_ID` and
  `ALIBI_SIMULATOR` still choose one of yours. `scripts/release.sh` runs it the same way.
- `scripts/shots.sh` names its simulators after the run and deletes them in an exit trap (`--keep` leaves
  them). `--device` takes `duo`, `iphone` (16 Pro Max), `small` (iPhone 17e), `both` or `all`.
  `--launch-args "<args>" --name <label>` shoots any screen a launch argument reaches, once per device, with
  scripted suspects, a frozen scene and in-memory saves unless the arguments say otherwise, for example
  `scripts/shots.sh --device all --launch-args "-AlibiFront cases" --name case-select`.
- `scripts/appstore-shots.sh` does the same for its simulators; `--simulator-id <udid>` takes back one it
  kept (`docs/RELEASE.md`).

### 4.3 Dark rooms on any case (decision D26)

`-AlibiDarkRooms archive,giftShop` makes those rooms of whatever case is opened start dark, so the mechanic
can be played and photographed before a case ships with dark rooms of its own (`docs/features/dark-rooms.md`).
Room names are the diorama's room IDs. A room the case does not have, or one without a lamp, is ignored. The
switch only adds to what the diorama says; it never lights a room. Like every launch argument it is also a
default, which is how a script that passes its own arguments gets it:

```sh
xcrun simctl spawn <udid> defaults write com.dylanvo20k.alibi AlibiDarkRooms "archive,giftShop"
scripts/device-walk.sh --simulator <udid> --scripted --cases halley-lens --no-build
xcrun simctl spawn <udid> defaults delete com.dylanvo20k.alibi AlibiDarkRooms
```

The walkthrough (`-AlibiWalk`) and the autoplay (`-AlibiAutoplay`) light a dark room with the tap a player
would make before they take anything from it. For screenshots:

```sh
scripts/shots.sh --device all --name dark-overview --settle 6 \
  --launch-args "-AlibiAutoplay overview -AlibiDarkRooms archive,giftShop"
scripts/shots.sh --device all --name dark-room --settle 6 \
  --launch-args "-AlibiAutoplay overview -AlibiDarkRooms archive,giftShop -AlibiDarkRoomsFocus archive"
scripts/shots.sh --device all --name dark-room-lit --settle 6 \
  --launch-args "-AlibiAutoplay overview -AlibiDarkRooms archive,giftShop -AlibiDarkRoomsLit archive"
scripts/shots.sh --device all --name dark-list --settle 6 \
  --launch-args "-AlibiAutoplay overview -AlibiDarkRooms archive,giftShop -AlibiPanelDetent large -AlibiPeopleScroll archive"
```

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
