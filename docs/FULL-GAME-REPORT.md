# Alibi full-game verification report

Branch `swarm/integration`, 2026-12-17. The whole campaign was played on two simulators, one booted at a
time: an iPhone Duo (iOS 27.2, outer display) and an iPhone 16 Pro Max (iOS 27.2, portrait). Most runs used
scripted suspects (`-AlibiForceScripted YES`); the live on-device model was spot-checked on both devices.
The cases were played with the debug walkthrough player (`-AlibiWalk <case>`). The features were reached
with the autoplay and demo switches. Taps, scrolling, permissions and relaunches went through
`AlibiUITests/FullGameUITests`. Screenshots are in `docs/full-game-shots/` (20 picked, downscaled).

## Build and release checks

| Check | Result |
|---|---|
| `scripts/check.sh` (layering greps, case lint, xcodegen, build, unit tests) on the Duo | **Pass**, 1017 tests, on the final tree |
| `scripts/release.sh --dry-run` (unsigned Release archive) | **Pass**, build 248: version, build number, encryption flag, category, privacy manifest, asset catalog, no autoplay or debug launch keys in the Release binary |
| `FullGameUITests` (front of house, save and resume, settings, results and paper, orientation) | **Pass** on the 16 Pro Max (5 of 5, after a test fix) and on the Duo. On the Duo the orientation test passes only without the landscape expectation; see R1 |

## What works

- **Title screen**: the wordmark, the house opening, Cases, Settings, and Continue with the saved case and
  its question count (`duo-01-title`, `duo-05-title-continue`, `pm-17-title`).
- **Case select**: a carousel of the five cases with difficulty, counts and stars. Locked cases say
  "Close The Halley Lens to unlock" (`duo-02-case-select-locked`). Each unlocked case previews its own
  diorama (`duo-03-case-select-unlocked`). The star total reads "15 of 15 stars" once every case is closed.
- **Five cases, five dioramas**: Halley Lens (observatory), Kestrel Violin (sleeper train), Prompt Book
  (Orpheum theatre), Ghost Orchid (glasshouses), Wren Chart (Harrowgate Hall). Each opens into its own
  diorama (`duo-07-five-dioramas`). On both devices all five walkthroughs reached **solved, 3 stars**,
  with 12, 21, 19, 22 and 30 moves.
- **Progression**: closing case N unlocks case N+1. After the last case, Next Case and Play Again behave
  correctly.
- **Save and resume**: a case was stopped mid-investigation, the app was terminated and relaunched. The
  title offered Continue, and the case came back with its evidence and notebook (`duo-06-resumed`). The UI
  test also covers Pause, Save and Exit, relaunch and Continue on both devices.
- **Tutorial (case 1)**: the coach line, the "Tap anything that glints" chip and the glint on props
  (`duo-04-tutorial`).
- **Settings**: music and effects sliders, murmur, haptics, Hints, Ask Out Loud (off by default; turning
  it on asks for the microphone and, for the fallback recogniser, speech recognition), Replay Tutorial,
  Reset Progress with a confirmation, and About.
- **Face to Face** (`duo-08-face-to-face`), **pressure and rapport** with the tone read back as Threatening
  or Friendly (`duo-09-pressure`), **rewind** with the timeline and per-suspect status (`duo-10-rewind`),
  **overheard** conversations with new leads and Note it (`duo-11-overheard`), and the **Sergeant's inner
  monologue** with the Nudge, Direction and Answer strengths (`duo-12-sergeant-hint`).
- **Verdict**: the CASE CLOSED stamp, the confession (`duo-15-confession`), the detective rating with
  stars, the scoring rows, commendations, What Really Happened, the proof (`pm-18-results-stars`), Replay
  the Evening with captions and Skip (`duo-14-replay`), and the **Morning Paper** with a share button
  (`duo-16-morning-paper`).
- **Daily Cold Case**: today's file and six past days in the drawer (`duo-13-cold-case-drawer`). The case
  opens on its generated diorama ("The Aurora Cup" on the train) with the tutorial chip.
- **Live model**: on both simulators the model was available. Vance answered in her own words with the
  rapport meter moving, and an overheard exchange ran live with no prompt text leaking into the lines
  (`pm-20-live-overheard`).
- **Orientation policy**: on the 16 Pro Max a turn to landscape leaves the game upright (the UI test
  asserts it).
- **Duo split layout** (`-AlibiForceLayout split` on the outer display): the scene above, the panel below.

## Per-device findings

**iPhone Duo (outer display)**: everything above works. Notes:
- The device does not rotate in this simulator. That holds even with the app's mask forced to all
  orientations (a temporary experiment, reverted), so Duo landscape cannot be checked here (R1).
- After the campaign, the case-select card and the cold-case drawer cover most of the diorama (P3).
- The tutorial line is cut off in the collapsed panel ("…anything that g…") (P3).
- In two frames the replay caption card was partly above the top edge. That happened while a caption
  slid in from the top. A 14-frame burst later did not show it (P3, cosmetic).

**iPhone 16 Pro Max (portrait)**: everything above works. Notes:
- The generated launch screen flashed white for several seconds before the dark game appeared. Fixed.
- The cold-case drawer was missing from case select after a relaunch, although all five cases were
  closed. Fixed; see below.
- The case-select swipe in the UI test landed on the diorama, not the carousel. This was a test bug, now
  fixed.

**Both**: the moon on the title overlaps the tagline "EVERY SUSPECT HAS A STORY" (P3). On the Ghost
Orchid and the Wren Chart, the wide shots frame one wing, and the second wing is visibly cut at the right
edge. That follows the two-wing rule in PLAN-GAME 4.5, but it reads as cropping (P3).

## Fixes made (commits on `swarm/integration`)

| Commit | Fix |
|---|---|
| `e815dad` | **Cold-case drawer after a relaunch.** `ColdCaseModel.refresh` settled the unlock before the log had loaded, so a case 3 closed in an earlier launch never counted: the daily Cold Case never appeared again after a restart. The unlock is now settled after the log loads, and campaign progress also opens the drawer. A verdict recorded before the first refresh now starts from the log on disk, not an empty log, so it cannot wipe past days. Two regression tests added. |
| `b62440c` | **Dark launch screen.** `UIUserInterfaceStyle = Dark` (the game is always dark), so the generated launch screen no longer flashes white. Verified on the 16 Pro Max and in the Release archive's Info.plist. |
| `a0538d6` | Debug tooling: `-AlibiOverheardAutolisten` waits for the current reply to finish before it listens. Before, it fired once while a reply was streaming and gave up. |
| `749fa82`, `ad40175` | UI tests: an orientation-policy test (`ALIBI_EXPECT_ORIENTATION=portrait|landscape`), screenshots of the verdict while scrolling to the paper, and the case-select swipe done on the card itself so it works on tall phones. |

## Remaining issues

| Rank | Issue |
|---|---|
| P0 | None found. |
| P1 | **R1: Duo landscape is unverified.** The Duo simulator's outer display does not rotate, even when the app allows every orientation, and this runtime does not expose the inner display. The policy code is unit tested (`hasHinge` gives `.all`) and logs `ALIBI_HINGE available=true` on the Duo, but a hardware check of landscape on both Duo displays is needed before release. |
| P1 | **R2: Ask Out Loud has not run end to end.** Speech recognition cannot run on these simulators (DEV spec 1.4). The opt-in, permission prompts and toggle work. Transcription, latency and the model download need a device pass. |
| P2 | **R3: The live model was only spot-checked.** It was tried on one interrogation and one overheard exchange per device, not a full live campaign. The model text looked clean after the recent prompt-echo filters. A full live play of cases 2 to 5 and the cold case is still owed. |
| P2 | Test hygiene: unit tests that build a `GameStore` give it a real `ColdCaseModel`, which writes into the host app's Application Support. A test run overwrote the 16 Pro Max simulator's cold-case log, which is how the second half of the fix above was found. Tests should inject a temporary directory. |
| P3 | `ColdCaseModel`: a verdict recorded while a refresh is still loading can be overwritten when the refresh assigns the older log (narrow race, existed before). |
| P3 | The moon overlaps the title tagline. The case-select card covers the diorama on the Duo outer display. The tutorial line is truncated in the collapsed panel. The replay caption was briefly above the top edge during its transition. The second wing is cropped in two-wing wide shots. |
| P3 | In debug builds with forced scripted suspects, Settings > About still says "Suspects are performed by the on-device model" while the title says they follow a fixed script. Release builds cannot be scripted, so players never see this. |

## Release readiness

**Ready for TestFlight; not yet for App Store submission.** On a regular iPhone in portrait, the
campaign, the daily cold case, the features around a case, save and resume, settings, and the Release
archive all check out. Two of the bugs found were player-facing (the missing cold-case drawer and the
white launch flash), and both are fixed and covered. Before submission:
1. A hardware pass on an iPhone Duo in landscape on both displays (R1).
2. Ask Out Loud on a device (R2).
3. A full live-model playthrough (R3).
4. A signed archive with a real team (`scripts/release.sh` without `--dry-run`).
