# UI — Front of house (phase 1)

Status: 2026-12-16. Workstream UI of `docs/PLAN-GAME-DELTA.md` section 5, on top of PLAN-GAME 1.1 to 1.7,
6.5 and 8.9. Owner of every file under `UI/` not claimed by another workstream, `Scene/Model/Directors/
TutorialDirector.swift`, `Scene/Shelf/`, `Scene/Kit/Palette+Cabinet.swift`, `Engine/Commendations.swift` and
`AlibiTests/UI/`.

## 1. The problem this spec solves first: the store surface does not exist yet

CORE builds the campaign surface of PLAN-GAME 8.2 (`store.progress`, `store.settings`, `lastResult`,
`continueLastGame`, `reopenCase`, `Phase.title/.cabinet` ...) in parallel. UI cannot edit `GameStore*.swift`
and must not declare any of CORE's names (a duplicate `GameSettings` or `GameStore.progress` would break the
merge). So the front of house talks to the campaign through one protocol that UI owns:

```swift
@MainActor protocol CampaignSource: AnyObject {
    var cases: [CaseFile] { get }                 // playable, in meta.order (DioramaCatalog.hasDiorama)
    var progress: ProgressState { get }
    var savedCase: SavedCaseSummary? { get }      // what Continue resumes
    func hasSave(_ caseID: String) -> Bool
    var hints: Bool { get set }                   // GameSettings.hints
    var tutorialCompleted: Bool { get set }       // GameSettings.tutorialCompleted
    var lastResult: CaseResult? { get }
    var pendingWrongVerdict: Bool { get }         // D4 panel instead of the results
    var canSaveAndExit: Bool { get }
    func play(caseID: String, resume: Bool) throws
    func continueLastGame() throws
    func playNextCase() throws
    func saveAndExit()
    func reopenCase()
    func showSolution()
    func leaveCase()                              // results -> cabinet
    func resetProgress()
}
```

- `ProvisionalCampaign` (`UI/Meta/ProvisionalCampaign.swift`) implements it over today's store: progress in
  memory, recorded from `Scoring.result` once per verdict; hints and the tutorial flag in `UserDefaults` under
  one key; no saves (`savedCase` nil, `canSaveAndExit` false, so Continue and Save and Exit stay hidden);
  `pendingWrongVerdict` false (the old full reveal still plays); `play` and `playNextCase` call `startCase`.
- **Integration step (one file):** when CORE lands, `StoreCampaign` replaces it and forwards each member to the
  store (`progress` to `store.progress`, `hints` to `store.settings.hints`, `play` to
  `store.play(caseID:resume:modifiers: [])`, `leaveCase` to `store.openCabinet()` ...). Nothing else in UI
  changes. The forwarding is listed in section 9.
- `FrontDesk` (`UI/Meta/FrontDesk.swift`, `@Observable`) is the front of house's own navigation state, which
  is UI state, not game state: the screen while the store is home (`title`, `cases`), the browsed case, and
  whether Settings or the pause menu is open. It holds the `CampaignSource`. `RootView` creates it and puts it
  in the environment.
- Scene phases `title` and `cabinet` belong to CORE's `sceneInput`. Until then the cases screen shows the title
  shot (the cabinet shelf needs KIT's proxies; section 7).

## 2. Screens

| Screen | Compact (iPhone portrait, Duo outer) | Regular (Duo inner, split) |
|---|---|---|
| Title | Scene full screen; wordmark at the top under the safe area; the menu at the bottom (reach). | Scene beside the panel; the panel holds wordmark and menu, vertically centred. |
| Cases | A floating paged card strip at the bottom; scene above. | The pager fills the panel. |
| Briefing | Unchanged sheet; QA-12 fixed; copy no longer names the observatory. | Unchanged. |
| Investigation | Coach banner in the HUD; pause in the overflow menu. | Same. |
| Verdict | Results card replaces the score card; actions Next Case / Cases. | Same. |
| Wrong culprit (D4) | Reopen / Show the Solution panel (only when `pendingWrongVerdict`). | Same. |
| Settings | Sheet, `Form` on the night panel. | Sheet. |
| Pause | Sheet at medium detent; stage frozen while open. | Sheet. |

**Title** (`UI/Title/TitleView.swift`). Wordmark "Alibi" (serif, 64 pt equivalent scaled from `.largeTitle`,
tracking), one line "Every suspect has a story." Menu: **Continue** (only when `savedCase`; second line
"The Halley Lens · 12 questions used"), **Cases** (prominent when there is no save), **Settings**. Total stars
"★ 4 of 15" when any star exists. The scripted-mode notice (DEBUG) as one footnote.

**Cases** (`UI/Cases/`). `CaseCards.make(cases:progress:hasSave:)` is pure and returns one `CaseCard` per
playable case: number ("Case 1"), title, location, tagline, difficulty (1...5 pips), suspects, clues (every
item; decoys are named only in the results), best stars, seals, and a `status`: `.open`, `.resume`, `.closed(stars)`, `.locked(line)` where the line
is "Close The Halley Lens to unlock". The view is a horizontal `ScrollView` with `.scrollTargetBehavior(
.viewAligned)` and a `ScrollPosition` kept in step with `FrontDesk.browsedCaseID` both ways, page dots, and for VoiceOver one
adjustable element per pager ("Case 2 of 5, The Kestrel Violin, locked") with increment and decrement. The
primary button is Open Case, Resume or none (locked). `ColdCaseDrawer()` sits under the pager (empty today).
DEBUG `-AlibiShowAllCases YES` lists bundled cases without a diorama as locked "Diorama in preparation", only
to review the pager with five cards; Release never shows them.

**Results** (`UI/Results/`). `ResultsSummary(result:caseFile:)` is pure: stars, title (Hard-boiled ...),
the four lines of PLAN-GAME 1.3 (Outcome, Proof "2 of 3 established", Questions "14 used, par 16" or "14
used", Evidence "6 of 6 found" plus "decoys not counted" when the case has decoys), the hint line (strongest
hint), modifiers as seals, and one VoiceOver sentence. Stars fill one by one (0.15 s apart); Reduce Motion
shows them at once with a fade. `VerdictView` keeps its order and gains: `ResultsCard` in place of
`CaseScoreCard`, `ConfessionSection()` before Replay the Evening and the Morning Paper (kept in that order),
and `ResultsActions` (Next Case when the next case is unlocked, else Cases; then Cases or Play Again).

**Wrong culprit** (`UI/Results/WrongCulpritPanel.swift`). Beat 1 has played. "Reopen the Case" (primary,
"The verdict is cleared. The best you can now earn is two stars.") and "Show the Solution" (destructive look,
confirmation "You'll see who did it. This case scores no stars and the next stays locked.").

**Settings** (`UI/Settings/SettingsView.swift`). Sections in order: Sound (`AudioSettingsSection`), Play
(Hints toggle with footer naming what it controls and that some cases never show the tell; `ToneSettings()`;
`VoiceSettings()`), Tutorial (Replay Tutorial: clears the flag, confirms in a footer line), Progress (Reset
Progress: destructive, two confirmations, then back to the title), About (version and build from the bundle,
the on-device sentence, Privacy Policy and Support links). Every row is a `Label`. Done button.

**Pause** (`UI/Settings/PauseMenu.swift`). From the toolbar overflow ("Pause", first item). Resume, Case
Briefing, Settings, Restart Case (confirmed), Save and Exit (only when `canSaveAndExit`). While open the stage
is frozen (`StageOptions.frozen`). Audio ducking is AU's (request in section 10).

## 3. Tutorial (case 1, PLAN-GAME 1.6)

`TutorialCoach` (`UI/Tutorial/TutorialCoach.swift`) is pure:

```swift
enum TutorialStep: String, CaseIterable { case lookAround, take, findRest, meetSuspect, ask, tell, present, pin, accuse }
struct TutorialFacts { examined, taken, takenTotalTarget(3), selectedSuspect, replies, nervousSuspect,
                       brokeStory, pins, accusationOpened }   // latched booleans and counts
static func step(facts:, caseFile:, enabled:) -> TutorialStep?
static func line(for:, caseFile:) -> String
static func target(for:, caseFile:, facts:) -> SceneTarget?
```

Steps are evaluated in table order; the first unmet one is current, with two exceptions from the plan: `tell`
is shown once, only while a suspect is nervous and before any story broke, and `findRest` ends at 3 taken.
Texts come from the case, never from Halley constants: `lookAround` names the first evidence item ("Tap the
display case."), `findRest` counts what is left ("Four more things are waiting."), `ask` offers two
suggestions built from `Topic.label` that fill the draft. Highlights: the first evidence item, then the next
untaken one, then the first suspect. Nothing shows when `hints` is off, the case is not `meta.isTutorial`, the
tutorial is completed, or after Skip tips. `accuse` ends at the accusation sheet and sets
`tutorialCompleted`.

`MetaModel` (in `store.features.meta`) keeps the latches (`TutorialFacts`), `skipped`, and the flag that the
investigation has begun (QA-12). It updates them from `observe(store)`, called by the coach banner on the
store's changes (and from `handle(_:)` once CORE emits events), encodes them as its save blob, and in
`contribute(to:)` writes `features.tutorial.highlight` and turns `tellsEnabled` off when Hints is off.
`TutorialDirector` copies the highlight into `snapshot.highlight` only in the investigation phase, and only
when the target exists in the layout (or no layout is given).

`CoachBanner` (`UI/Tutorial/CoachBanner.swift`) is one line in the HUD: lamp icon, text, suggestion chips for
`ask`, a "Skip tips" button. It replaces the old "Tap the display case" chip; it never blocks input; text wraps
at AX5.

## 4. Layout-driven lists and wings

- Room names: `layout.roomTitles[room]` first, then the transitional Halley names, then the raw value.
- People tab, Search the rooms: room rows show "1 of 2 taken" without expanding (polish list); with more than
  one wing, one section per wing titled from `layout.wingTitles`.
- Panel header line: "anything that glints" instead of "anything brass"; once every clue is found it says so
  (polish list).
- `WingChip` waits for CORE's `switchWing` (section 10); not built in this pass.

## 5. Shell changes (small hunks, away from `fix/qa-round1`)

- `RootView`: owns `FrontDesk`, puts it in the environment, presents Settings and Pause sheets.
- `GameShellView`: rebuilds the blueprint when the staged case changes (`DioramaCatalog.blueprint(for:)` for
  `store.caseFile ?? desk.browsedCase`); Pause first in the overflow; verdict toolbar "Cases" instead of "Play
  Again"; records the result on the verdict.
- `PanelHost`: home shows `FrontOfHouse`; verdict shows the wrong-culprit panel when pending.
- `StageHost`: compact home overlay is `FrontOfHouse(floating: true)`; frozen while paused; the examine card's
  height counts as covered in split (QA-14 on the Duo inner display).
- `SceneHUD`: the coach banner; the old "Tap the display case" chip becomes "Tap anything that glints", shown
  only with Hints on and no coach step.
- `RevealPanel`: captions from the layout and the case title (the hiding room is the layout's, else the room
  whose box holds the hiding place), not the observatory's archive.
- `BriefingView`: QA-12 (resuming once the investigation has begun), location from `meta.location`.
- `HomeView.swift` is deleted (replaced by Title and Cases).

## 6. Accessibility and layout rules

- System text styles only; every screen scrolls at AX5; the pager card uses `ViewThatFits` to drop the tagline
  before truncating. Stars and result lines read as one sentence. The pager is adjustable.
- Reduce Motion: star fill, page change and banner transitions become fades.
- No `UIScreen`, `UIDevice`, idiom or orientation API (check.sh). Compact versus regular only.
- Night theme: every sheet sets `presentationBackground(Theme.panel)`; forms use `nightPanelBackground()`.

## 7. Part (b)

- Seals on case cards from `progress.seals` (done with the pager).
- `Engine/Commendations.swift`: pure `Commendations.earned(caseFile:state:result:progress:campaign:)`, twelve
  commendations the engine can verify today (Case Closed, Hard-boiled, Under Par, Economy of Words, Thorough,
  Nothing Left Standing, Two Stories, On My Own, First Try, Under Seal, The Whole File, Spotless Record), listed
  on the results card. Recording them in `progress.commendations` is CORE's `record` path (`Commendations.new`
  filters the held ones).
- The 3D cabinet (`Scene/Shelf/ShelfBuilder`) needs KIT's per-wing proxies and the builder; not started. The
  pager is the full path, as the plan requires.
- The case postcard: not started.

## 8. Tests (`AlibiTests/UI/`)

- `CaseCardsTests`: order by `meta.order`; first open, second locked with the right line, unlocked after one
  star; resume when a save exists; closed with best stars; seals; clue count excludes decoys; difficulty clamp.
- `ResultsSummaryTests`: each outcome's lines; par and no par; decoy note; hint line; accessibility sentence.
- `TutorialCoachTests`: walks every step in order; findRest ends at three; tell once and only while nervous;
  hidden when hints off, not tutorial, completed or skipped; texts name case items; suggestions from topics.
- `TutorialDirectorTests`: highlight only in investigation; dropped when the layout lacks the target.
- `ProvisionalCampaignTests`: records once per verdict, unlock after a solve, reset clears, hints persist in
  the given defaults, next case.
- `FrontDeskTests`: screen changes, browsing clamps to the catalog, settings and pause flags.
- `CommendationsTests`.
- `FrontOfHouseRenderTests`: title, cards, results, wrong-culprit panel and coach banner laid out off screen at
  440 and 300 pt wide, at the default size and AX5, with every slot empty; `TEST_RUNNER_ALIBI_RENDER_DIR` writes
  the images for review.

## 9. Integration: `StoreCampaign` once CORE lands

Done at integration: `UI/Meta/StoreCampaign.swift` replaced `ProvisionalCampaign` (and its tests). The protocol
gained `showCases()` and `showTitle()` so the store's phase (`title`, `cabinet`) follows the desk, and
`FrontDesk.follow(isCabinet:)` keeps the desk in step when the store moves by itself. Compact height (the Duo's
outer display on its side) puts the floating front of house beside the scene, as the old home card did.

```swift
final class StoreCampaign: CampaignSource {
    unowned let store: GameStore
    var cases: [CaseFile] { store.catalog.filter { DioramaCatalog.hasDiorama($0.id) } }
    var progress: ProgressState { store.progress }
    var savedCase: SavedCaseSummary? { /* store.progress.lastPlayed where store.hasSave */ }
    func hasSave(_ id: String) -> Bool { store.hasSave(id) }
    var hints: Bool { get { store.settings.hints } set { store.settings.hints = newValue } }
    var tutorialCompleted: Bool { get { store.settings.tutorialCompleted } set { store.settings.tutorialCompleted = newValue } }
    var lastResult: CaseResult? { store.lastResult }
    var pendingWrongVerdict: Bool { store.pendingWrongVerdict }
    var canSaveAndExit: Bool { true }
    func play(caseID: String, resume: Bool) throws { try store.play(caseID: caseID, resume: resume, modifiers: []) }
    func continueLastGame() throws { try store.continueLastGame() }
    func playNextCase() throws { try store.playNextCase() }
    func saveAndExit() { store.saveAndExit() }
    func reopenCase() { store.reopenCase() }
    func showSolution() { store.showSolution() }
    func leaveCase() { store.openCabinet() }
    func resetProgress() { store.resetProgress() }
}
```

Then `RootView` makes `StoreCampaign(store:)`, `ProvisionalCampaign` and its test are deleted, and
`MetaModel.contribute` stops touching `tellsEnabled` (CORE sets it from the setting).

## 10. Contract change requests and requests to other owners

1. CORE: the members of section 9, as in PLAN-GAME 8.2; `SavedCaseSummary` needs the questions used of the
   save (`SavedGame.state.questionsLeft`), which CORE can compute from `loadGame`.
2. CORE: call `store.features.meta.observe(self)` is not needed; emitting `evidenceTaken`, `statementPinned`,
   `didReply`, `accusationSubmitted` and `phaseChanged` is enough for the tutorial latches.
3. AU: duck the score while the pause menu is open (`FrontDesk.isPaused`, or CORE's `isSuspended`).
4. KIT: render `SceneSnapshot.highlight` as a stronger glint (today nothing reads it).
5. Integrator, after `fix/qa-round1` merges: UI wires `VoiceButton` and `ToneControl` into `ComposerView`
   (that branch rewrites the composer, so it is not touched here).
