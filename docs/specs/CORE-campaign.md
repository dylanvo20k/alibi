# CORE: campaign and store

Workstream CORE of phase 1 (`docs/PLAN-GAME-DELTA.md` section 5, PLAN-GAME 1.3 to 1.7, 6.6 and 8.5). Branch
`game/core`. This spec is written before the code and kept in step with it.

## 0. Starting point

`fix/qa-round1` was not on `master` when this workstream started. The delta says CORE starts from the merged
tree, so `game/core` begins with a merge of `fix/qa-round1` (two conflicts, both "keep both sides":
`LiveInterrogator` keeps the pressure stance and the fresh-session flag; `StageHost` passes the scene
accessibility as well as the rewind and replay options). The integrator can merge `fix/qa-round1` first and
then `game/core` with no further conflict from it.

## 1. Files

| File | What |
|---|---|
| `Engine/Scoring.swift` | `Scoring.result` is the one rating. `CaseScore` becomes the display lines of a `CaseResult`. |
| `Engine/Progress.swift` | `CaseModifiers` (+ `questionCap`, names), `CaseResult`, `PlayRecord`, `ProgressState` (+ `nextCase`, `isClosed`). |
| `Engine/SaveStore.swift` | `SavedGame` (+ `opened`, `activeWing`), `SaveLookup`, `SaveStoring.lookupGame`, `FileSaveStore`, `MemorySaveStore`. |
| `UI/GameStore.swift` | Phase rename, campaign surface, turn pipeline, events, autosave calls. |
| `UI/GameStore+Campaign.swift` | New. `play`, `continueLastGame`, `saveAndExit`, `playNextCase`, reopen, show solution, reset, results. |
| `UI/GameStore+Saving.swift` | New. Building a `SavedGame`, restoring one, feature blobs, the save writer. |
| `UI/GameStore+Lifecycle.swift` | New. Inactive, active, memory warning, the provider upgrade (QA-18). |
| `UI/GameStore+Scene.swift` | Phase mapping, `tellsEnabled`, `activeWing`, `opened`, `revealStopsAfterAccused`, wing and container taps. |
| `UI/Store/GameSettings.swift` | New. `GameSettings` and `SettingsStore` (UserDefaults; embeds `AudioSettings`). |
| `UI/Store/MindArchive.swift` | New. Snapshot and restore of `SuspectMind`, isolated so ENG's API drops in. |
| `UI/Store/SaveWriter.swift` | New. Serial, coalescing background writes with `flush()`. |
| `UI/Store/GameEvent.swift` | Unchanged contract; documented emit sites. |
| `Scene/Model/SceneDirector.swift` | Reveal holds at beat 1 when `revealStopsAfterAccused`. |
| `App/AppEnvironment.swift`, `App/AlibiApp.swift`, `App/OrientationPolicy.swift` | File saves, settings, `scenePhase` lifecycle, memory warning, debug provider upgrade. |
| `AlibiTests/Core/*` | Scoring rows, progress, file store, settings, store campaign, events, lifecycle, the walkthrough save test. |

## 2. Scoring (PLAN-GAME 1.3)

`Scoring.result(for:state:record:)` is the only place stars are computed. Rows, in order:

| Rule | Stars |
|---|---|
| Verdict `wrongCulprit` (whether the solution was then shown or not) | 0 |
| `rightCulpritWeakCase` | 1 |
| `solved` | 2 |
| `solved` and every proof group satisfied and every genuine item found and questions used at or under par (par 0 means no par) and never reopened and no answer-strength hint | 3 |
| Reopened (any outcome) | at most 2 |

Genuine evidence is `!isDecoy` (the content now marks decoys). Questions used are the spent questions summed
over suspects against the cap the game was started with (`CaseModifiers.questionCap`), so Short Leash does
not inflate the count. `CaseScore` keeps its title and lines for the existing card and gains a par line; it is
built from a `CaseResult` (`CaseScore(result:hintsUsed:)`), and `CaseScore.score(caseFile:state:)` stays as a
thin wrapper that calls `Scoring.result` with an empty record, so there is one rule set.

## 3. Progress and unlock

`ProgressState.record(_:)` keeps the better result (more stars, then fewer questions), adds the modifiers as
seals when the case was closed (1 star or more) and sets `lastPlayed`. Unlock stays linear over `meta.order`.
New helpers: `isClosed(caseID)`, `nextCase(after:in:)`. Generated cases (`meta.order == 0`) never enter
`best`; GEN keeps their tally through the `caseClosed` event.

## 4. Saves

`FileSaveStore(directory:)`: default `Application Support/Alibi/`, created on demand. `progress.json` and
`save-<caseID>.json` (case IDs are reduced to `[a-z0-9-_]`). Writes are `Data.write(options: .atomic)`.

- `loadProgress()` never throws. Missing file: fresh. Undecodable or a newer `schema`: the file is renamed to
  `progress.bad.json` (replacing an older one) and a fresh state is returned.
- `lookupGame(caseID:revision:) -> SaveLookup` is `.none`, `.game(SavedGame)` or `.discarded`. A file that
  fails to decode, has another `schema` or another `caseRevision` is deleted and reported as `.discarded`, so
  the card can say "This case was updated. Your notes were cleared." `loadGame` is `lookupGame` without the
  reason. Nothing throws on read.
- `resetAll()` deletes the directory's `progress.json`, `progress.bad.json` and every `save-*.json`.
- `MemorySaveStore` follows the same rules (it can be fed raw bytes in tests through `FileSaveStore` only).

`SavedGame` gains `opened: Set<String>` and `activeWing: WingID?` (schema 1 is new, nothing to migrate).

### Autosave

The store calls `autosave()` after: a completed turn, a take, a pin, a noted overheard line, a contradiction
added by Compare, a hint, a container opened, a wing switched, the briefing closed, a reopen, and on
`sceneDidBecomeInactive`. The verdict either deletes the save (case closed) or, for a pending wrong culprit,
writes the pre-verdict game with `record.reopened = true`, so killing the app at the reopen panel cannot dodge
the reopen cap. Building the `SavedGame` is synchronous on the main actor (minds come from cached
snapshots, section 5); encoding and writing happen on `SaveWriter`'s serial queue, newest wins. A failed
write sets `saveNotice` ("Couldn't save your progress. The game will try again.") and the next autosave
retries; a later success clears it. `flushSaves() async` waits for the queue (tests, backgrounding).

### Resume

`play(caseID:resume:true)` looks the save up; when present it restores `GameState`, `PlayRecord`,
`opened`, `activeWing`, the phase (briefing or investigation), every registered feature's blob
(`restore(from:)`), and the minds. Model sessions are created lazily by the interrogators with the engine's
recap, as today; a save made with live suspects resumes with scripted ones and the reverse.

## 5. Minds: `MindArchive`

ENG owns `SuspectMind.snapshot()` and the restoring initializer; they are not on `master` yet. The store
never touches minds directly for saving; it goes through `MindArchive` (one file, mine):

- `snapshot(of:in:state:) -> MindSnapshot`: today derived purely from the transcript: `servedOrder` is the
  memories of every reply's claims in order; `disclosed` and `presentedText` replay the presented proofs
  through `Memory.breakingProofs` and the case's titles, exactly as `SuspectMind.present` does. The store
  caches one snapshot per suspect after every completed turn.
- `restore(suspect:caseFile:snapshot:transcript:) async -> SuspectMind`: today a fresh mind that replays
  the transcript's presentations (exact disclosure and presented text) and re-serves the served memories'
  topics (`recall(topic:)`). `recall` depends only on disclosure, so its results are identical; `saidSoFar`
  may include a sibling memory of a topic that was capped, which affects only the live guard's allowed terms.
  Rapport is not restored until ENG lands it.
- When ENG lands `snapshot()` and `init(suspect:caseFile:restoring:)`, both bodies become one line each.

Restoring is async (actor calls). `play` stays synchronous: it installs the restored state at once and keeps
`mindsReady: Task`, which every turn awaits before it asks; tests await it too.

## 6. Store surface

`GameStore.Phase` is `title, cabinet, briefing, investigation, verdict` (`.home` becomes `.title`). Each
change emits `phaseChanged` once. The surface of PLAN-GAME 8.2, as built:

```swift
init(provider:repository:saves: = MemorySaveStore(), settings: = SettingsStore(defaults: nil), revealBeatDuration:)
private(set) var catalog: [CaseFile]          // every bundled case in meta.order (catalogCases())
private(set) var progress: ProgressState
var settings: GameSettings                    // forwards to settingsStore, persisted
let settingsStore: SettingsStore              // .audio is the shared AudioSettings
private(set) var browsingCaseID, lastResult, activeWing, opened, pendingWrongVerdict, isSuspended, saveNotice
private(set) var modifiers: CaseModifiers; var record: PlayRecord { get }
var continueSummary: SaveSummary?             // the newest save: case, title, questions used, date
func saveStatus(_ caseID) -> SaveStatus       // .none, .saved(SaveSummary), .discarded
func openCabinet(); func browse(caseID:); func backToTitle()
func isUnlocked(_:) -> Bool; func hasSave(_:) -> Bool
func play(caseID:resume:modifiers:) throws    // CaseError.noDiorama, .locked, .unknown
func play(generated:diorama:)                 // SF5: never in progress or saves
func continueLastGame() throws; func saveAndExit(); func playNextCase() throws
func reopenCase(); func showSolution()
func switchWing(_:); func open(container:); func confront(_:with:)
func takeHint(_:) -> Int?                     // records the hint (SGT's monologue calls it), emits hintTaken
func resetProgress()
func sceneDidBecomeInactive(); func sceneDidBecomeActive(); func handleMemoryWarning()
func register(_ feature: any GameFeature)     // merged features that live outside the hub
```

Kept for the current UI until UI moves over: `availableCases()`, `startCase(id:)` (a fresh start without the
unlock check, replacing any save, so the debug autoplay stays deterministic), `restart()` (= `backToTitle()`).
Also: `resumeSave(of:)` resumes any case file from its save without the campaign checks (tests, and a later
path for generated cases), `lastScore` (the display card of the one rating, including a reopen),
`hintsAllowed`, `tellsEnabled`, `participants`, `flushSaves()`.

`send(approach:)` waits for ENG's `Approach`; INT adds the parameter at the call site of `run`.

### Wrong culprit (D4)

`accuse` closes the state with the verdict. For `wrongCulprit` without One Shot: `pendingWrongVerdict = true`,
the reveal stops after `accused` (`SceneInput.revealStopsAfterAccused`, and the store's beat task stops), the
pre-verdict state is kept, and the save is rewritten as described in 4. `reopenCase()` restores the
pre-verdict state, sets `record.reopened`, returns to investigation, clears the reveal and emits
`phaseChanged`. `showSolution()` sets `record.sawSolutionAfterWrongCulprit`, clears the pending flag (the full
reveal plays from beat 2), records the 0-star result and closes the case. With One Shot a wrong culprit closes
at once. `solved` and `rightCulpritWeakCase` close at once. Closing: `lastResult`, `progress.record`, save
progress, delete the game save, emit `caseClosed` once.

### Modifiers

`shortLeash`: the state is built with `questionCap` (cap minus 3, at least 1). `noTell`: `tellsEnabled` is
false. `alone`: `takeHint` returns nil. `oneShot`: no reopen. They are part of `PlayRecord` and the result.

### Settings

`GameSettings { hints, readMyTone, voiceQuestions, tutorialCompleted }`, one JSON value under
`alibi.settings` in `UserDefaults`; undecodable data falls back to defaults. `SettingsStore` is observable
and also holds the `AudioSettings` instance (the shared one in the app), so the settings screen has one
object; `resetToDefaults()` resets both. `tellsEnabled = meta.tellAllowed && settings.hints &&
!modifiers.contains(.noTell)`.

### Events, exactly once per cause

| Event | Emitted by |
|---|---|
| `caseStarted` / `caseResumed` | `play` (fresh / from a save), `play(generated:)` |
| `willAsk` | `run`, once per move sent (question text, or the presentation's comment or title) |
| `didReply` | `complete`, once per recorded reply |
| `evidenceTaken` | `take`, only when newly collected |
| `containerOpened` | `open(container:)`, only when newly opened |
| `statementPinned` | `pin`, `noteOverheard`, only when a notebook entry was added |
| `hintTaken` | `takeHint`, only when spent |
| `accusationSubmitted` / `verdictReached` | `accuse`, before the judge / after closing the state |
| `caseClosed` | the one close path |
| `phaseChanged` | `phase` `didSet`, only on a change |
| `suspended` / `resumed` / `memoryWarning` | lifecycle, only on a transition |

Delivery order: the hub's features, then the merged features that conform (`pressure`, `overheard`, found
by a dynamic cast, so the store never names a conformance), then registered features.

### Feature save blobs

Save participants are the same list. `SavedGame.featureData[saveKey] = encode()`; resume calls
`restore(from:)` with the blob, a fresh case calls `restore(from: nil)` (a reset). Duplicate keys assert in
Debug. The owners of pressure (INT), overheard (INT), monologue, rewind and replay (SGT) write the
conformances in their files; SGT registers the monologue with `store.register(_:)` from `RootView` or its
own model.

## 7. Lifecycle (1.7, 6.6)

`sceneDidBecomeInactive()`: if not suspended, withdraw any turn in flight (the question is refunded and its
text goes back into the field), autosave, `isSuspended = true`, emit `suspended`. `sceneDidBecomeActive()`:
`isSuspended = false`, emit `resumed`. `AlibiApp` maps `scenePhase` (`.inactive`/`.background` and `.active`).
The stage freeze and audio duck read `isSuspended` or the events (KIT, AU, UI requests).
`handleMemoryWarning()`: drop every interrogator but the selected suspect's (their sessions go with them; a
new one is made lazily with the recap), cancel background generation, emit `memoryWarning`. The app delegate
forwards `UIApplication.didReceiveMemoryWarningNotification`.

## 8. QA-18: debug launch before the model is ready

In a Debug build that fell back to scripted because the model was not ready (not forced, not a gate
preview), `AppEnvironment` watches availability (on `scenePhase` active and every 10 s while scripted). When
the model becomes available it calls `store.adoptProvider(_:)` with a live provider: applied at once when no
case is in progress, otherwise at the next case start or return to the title, so a running interview never
changes voice mid-sentence. `store.mode` follows, so the "for now" notice goes away.

### Launch switches (Debug only; Release ignores them)

`-AlibiSaves memory|file` (memory is the default under `-AlibiAutoplay`, so screenshots and UI tests start
clean), `-AlibiResetProgress YES` (wipe at launch), `-AlibiContinue YES` (open the newest save at launch, for
QA and screenshots of a resumed game until the title's Continue exists).

## 9. Scene director

`revealStopsAfterAccused`: beat `accused` holds (focus `.reveal(.accused)`, prize hidden, no culprit shown)
whatever `revealBeat` says. `activeWing` and `opened` pass through as before. The store's wing follows the
focused room's wing (`layout.roomWing`).

## 10. Tests

- `ScoringTests`: every row of section 2, decoys by `isDecoy`, par 0, Short Leash counting, the display card.
- `ProgressTests`: unlock, best result, seals only when closed, `nextCase`.
- `FileSaveStoreTests`: round trip; truncated, garbage, wrong schema and wrong revision give `.discarded`
  and remove the file; corrupt and newer progress go to `progress.bad.json`; reset; odd case IDs.
- `SettingsTests`: defaults, persistence, bad data, reset, `tellsEnabled` table.
- `CampaignStoreTests`: play, locked, resume, continue, save and exit, next case, reopen, show solution, One
  Shot, modifiers, reset, generated cases, wing and container.
- `EventTests`: a recording feature sees each event exactly once per cause through a full game, a reopen and
  the lifecycle.
- `LifecycleTests`: backgrounding during a stream cancels, refunds, puts the text back and saves; memory
  warning keeps the selected interrogator.
- `AppEnvironmentTests`: the saves switches, Release always on files, who keeps waiting for the model.
- `SaveResumeWalkthroughTests`: the five bundled walkthroughs through the store; after every move save,
  rebuild a new store from the same directory, resume, continue; compare notebook (normalised: kinds,
  evidence, claims, contradiction pairs), questions left, `recall` for every topic of every suspect, feature
  blobs (a recording feature's state) and the `CaseResult` with an uninterrupted run.

## 11. Contract change requests and requests to other owners

- UI: phase `.home` was renamed `.title` and `.cabinet` added. I made the minimal mechanical edits in
  `UI/RootView.swift`, `UI/Shell/{ShellAutoplay,PanelHost,StageHost,GameShellView}.swift` and
  `Audio/AudioFrame+Store.swift` (`.cabinet` maps where `.home` did). Owners may restyle freely.
- UI: the reopen / show-solution panel calls `store.reopenCase()` and `store.showSolution()` when
  `store.pendingWrongVerdict`; "Play Again" becomes results with `playNextCase()` and `backToTitle()`.
- SGT: `ReconstructionReplayButton`'s confirmed "Show the Solution" should call `store.showSolution()`
  (it keeps `director.requestSolution()`); the monologue should register itself with `store.register(_:)` and
  respect `store.hintsAllowed`.
- KIT, AU: the stage now freezes while `store.isSuspended` (one-word change in `UI/Shell/StageHost.swift`,
  `frozen: StageLaunch.frozen || store.isSuspended`); AU should duck or suspend on `suspended`/`resumed`.
- UI: `CaseScoreCard` (in `UI/Monologue/`, SGT) should read `store.lastScore` so a reopened case shows its
  capped stars; `CaseScore.score(caseFile:state:)` still works but scores as never reopened.
- Integrator: UI tests launch with `-AlibiSaves memory` so a save left by one test does not change the next
  (the shipped `startCase` path starts fresh anyway).
- ENG: `SuspectMind.snapshot()` / `init(suspect:caseFile:restoring:)` (then `MindArchive` switches); modifiers
  on caps are applied by the store through `CaseModifiers.questionCap` and a capped `CaseFile` copy, so
  `GameState` needs no modifier parameter; `GameState.reopen` is not needed (the store keeps the pre-verdict
  state).
- INT, SGT: `GameFeature` conformances for `PressureTracker`, `OverheardDesk`, `DetectiveMonologue`,
  `RewindModel`, `ReconstructionDirector`.
