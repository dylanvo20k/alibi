# Alibi v1.0 feature tournament

Date: 2026-12-16. Twenty prototypes on `proto/<slug>` were judged for v1.0. Six ship.

## Decision

Ship these six, merged in this order:

| Order | Feature | Branch | Role in the game |
|---|---|---|---|
| 1 | Rewind the Evening | `proto/rewind` | The signature reasoning tool: lies and truth stand side by side in the diorama. |
| 2 | Reconstruction | `proto/reconstruction` | The payoff: the solved night replays in miniature from case facts. |
| 3 | Overheard conversations | `proto/overheard` | Suspects talk to each other; a new source of statements. |
| 4 | Detective inner monologue | `proto/monologue` | The hint system, in voice, with a cost. |
| 5 | The Morning Paper | `proto/headline` | The keepsake: a shareable front page for every outcome. |
| 6 | Pressure and rapport | `proto/pressure-r2` | Tone matters on every question. Last in, and the first cut if live latency is poor. |

Together they cover the whole loop: interrogate (pressure, overheard), reason (rewind), get unstuck (monologue), and end well (reconstruction, then the paper). Five of the six are on the v1.0 list in `docs/IDEAS.md` section 5; reconstruction is the addition, and it gives the verdict a 3D ending that the list lacked.

## How this was judged

- Read all 20 self-reports, `docs/IDEAS.md`, `docs/PLAN-GAME.md` and `docs/specs/README-agents.md`.
- Diffed every branch against master and read the shared-file edits of the contenders, plus key new files (overheard planner, live monologue, headline debug paths, rewind limits).
- Ran `git merge-tree` on all 190 branch pairs to find real conflicts, then simulated three merge orders of the six winners in a scratch clone and counted conflict hunks.
- Scanned every diff for TODOs, `fatalError`, forced casts, stray `print` and unchecked concurrency. All 20 are clean; the three `print` calls in headline are inside `#if DEBUG`.

Not done: no branch was built or run in this pass. Machine load was above 90 (and had been above 400), which is what crashed earlier runs. Build and test status comes from the builders' reports. The merged result has not been compiled.

Shared caveat for every winner that uses the model: no live Foundation Models path has run on a device. Each one falls back to scripted text and is guarded, but prompt quality and latency are unknown until a device pass.

## Ranking

| Rank | Slug | Score | Verdict |
|---|---|---|---|
| 1 | rewind | 9.2 | Ship. Rank 1 in IDEAS and SF3 in the plan. Shows only what the player has earned. |
| 2 | overheard | 9.0 | Ship. Most novel use of the model; claims are engine-issued and tested (29 tests). |
| 3 | reconstruction | 8.8 | Ship. Built from case facts, has real pathing, verified at four time points on screen. |
| 4 | monologue | 8.3 | Ship. A campaign needs hints; the model never sees the solution. |
| 5 | headline | 8.1 | Ship. One shared line; rendered page verified, including the share image. |
| 6 | pressure | 7.6 | Ship last, behind its flag. Polished, but it sits in the turn pipeline. Use `-r2`. |
| 7 | corkboard | 7.4 | v1.1. Lovely, but it overlaps rewind as "see the contradiction" and adds a second 3D view. |
| 8 | audio-described | 7.2 | v1.1 first in line. VoiceOver itself was never switched on. |
| 9 | photo-mode | 7.1 | v1.1. Most polished build, but a side activity; headline already covers sharing. |
| 10 | flashlight | 6.8 | Keep for a blackout case. As a global mode it removes turntable drag. |
| 11 | deduction-craft | 6.6 | v1.1. Changes verdict grading and reuses the contradiction entry shape. |
| 12 | tent-mode | 6.3 | Hold for hardware. Never seen on screen, in simulator or on a device. |
| 13 | voice | 6.2 | v1.1 as planned. Dictation never ran end to end. |
| 14 | body-language | 5.8 | Reject as built. It is close to the lie detector IDEAS warns against. |
| 15 | live-activity | 5.6 | Later. Views never seen; progress is not saved, so the activity dies on relaunch. |
| 16 | gamecenter | 5.5 | Later. The plan puts Game Center in v1.1; no entitlement or store IDs yet. |
| 17 | daily-case | 5.4 | v1.1. One plot skeleton; players will learn it in a week. |
| 18 | nemesis | 5.2 | Later. With one case, "returning suspects" are the same three people. |
| 19 | intents-widgets | 5.0 | Later. Needs app-group signing; widget and Siri never exercised for real. |
| 20 | hotseat | 4.6 | Later. Two live scenes and two model session sets, unprofiled; unfolded layout unseen. |

## The winners

### 1. Rewind (`proto/rewind`)

Why: it turns the notebook into something you see in space and time, which only a diorama game can do. True statements look the same as cover stories until backed, so it leaks nothing. Knowledge is read straight from `GameState`.

Integration:
- Keep everything. Shared edits are small: one `StageOptions` field, four lines in `StageCoordinator`, the bar and coverage in `StageHost`, toolbar and close handlers in `GameShellView`.
- Movements are hand-written for The Halley Lens only. For the campaign, add structured place and minute to memories (the plan's `Whereabouts`) and generate `RewindScript`.
- Figures glide through walls. Reuse reconstruction's lane-and-stairs routing for the walks.
- The full `check.sh` run hung under load; stages were run separately (323 passed). Rerun the whole script after merging.

### 2. Reconstruction (`proto/reconstruction`)

Why: the best ending on offer. Every caption is a case fact with its clock time, and the replay is one pure time-indexed value shared by stage and captions.

Integration:
- Merging after rewind gives 8 small hunks in `SceneStageView`, `StageCoordinator`, `StageHost` and `GameShellView`. All are adjacent additions; keep both sides.
- Rewind is also offered after the verdict. Make the two exclusive: close rewind before a replay starts, so `RewindStage.restore` runs before the player saves figure transforms.
- "Replay the Evening" is offered for any outcome. Gate it to solved, weak-case, or an explicit "Show the Solution", to match plan section 1.3 (a wrong accusation must not spoil the case).
- The planner keys on the shipped case's wording (surnames, "takes the lens"). Later cases need structured fact fields.
- Check Skip mid-walk and the 9:15 alarm beat on screen; neither was seen. Add a Reduce Motion path.
- The first commit is titled "Work in progress" and is already on origin; squash on merge.

### 3. Overheard (`proto/overheard`)

Why: suspects speaking to each other is new, and who you question decides who gets to whisper. Each speaker gets only its own claims in its current disclosure state, so covers stay covers.

Integration:
- One hunk in `StageHost` after rewind: overheard swaps `store.sceneSnapshot` for `store.stagedSceneSnapshot`, and rewind wraps the same call. Chain them: director, then overheard staging, then the rewind override.
- `GameStore.minds` becomes `private(set)`. Acceptable; keep reads inside the desk.
- It hands out some truthful proofs for free. Playtest balance, and consider counting a listen against par.
- Up to three extra generations per conversation. Run them through the serial queue (IDEAS finding F4).

### 4. Monologue (`proto/monologue`)

Why: the plan's Sergeant (SF4) in a cheaper form. A deterministic planner picks the lead; the model only phrases it, with no tools and a guard on names, times and accusing words.

Integration:
- One hunk in `GameShellView` (overflow menu). Corkboard is not shipping, so `NotebookView` is clean.
- Move the hint budget from the UI into `GameState` so it survives save and resume.
- Fold `DetectiveRating` into the plan's star rules rather than showing a second rating.
- The lead order is tuned to one case; retest per case.

### 5. Headline (`proto/headline`)

Why: cheap, charming and shareable. For a wrong accusation the real culprit's name is forbidden in the copy.

Integration:
- One hunk in `VerdictView`, next to the replay button. Order the panel: grades, Replay the Evening, Morning Paper, Play Again.
- Cache the generated page per verdict instead of regenerating each time the sheet opens.
- Show the paper only after the replay finishes or is skipped, so the two endings do not compete.

### 6. Pressure (`proto/pressure-r2`)

Why: it improves every single question, and the figure's posture answers in the diorama. Disclosure is untouched. `-r2` is the same work rebased on current master plus one extra test.

Integration:
- Three hunks: two in `GameStore` (next to overheard's property and resets), one debug line in `GameShellView`.
- It moves stream creation in `GameStore.run()` behind an `await` and can add up to 2 seconds before a live reply. Run the keyword reader first and call the model only when that is neutral, or cut the timeout to under a second.
- Keep the posture wrap inside `sceneSnapshot`, before overheard and rewind.
- Cut it if the device pass shows slow replies or guardrail trips on hostile questions. Nothing else depends on it.

## Merge order and conflicts

Order: `proto/rewind`, `proto/reconstruction`, `proto/overheard`, `proto/monologue`, `proto/headline`, `proto/pressure-r2`.

The total is 14 conflict hunks in every order tried, so the order is chosen by who should resolve what. The two stage features go first while the tree is simple. Pressure goes last because it is the most invasive and the one most likely to be cut.

| Step | Hunks | Files |
|---|---|---|
| rewind | 0 | |
| reconstruction | 8 | `SceneStageView` 1, `StageCoordinator` 3, `StageHost` 3, `GameShellView` 1 |
| overheard | 1 | `StageHost` |
| monologue | 1 | `GameShellView` |
| headline | 1 | `VerdictView` |
| pressure-r2 | 3 | `GameStore` 2, `GameShellView` 1 |

Four of the winners are 8 commits behind master (the audio work). They merge cleanly against it. Run `xcodegen generate` and the full `scripts/check.sh` after each step.

## Honorable mentions for v1.1

- **audio-described**: the accessibility layer projects element frames with the real camera maths. It touches only `StageHost`. Ship once someone has used it with VoiceOver on. IDEAS wanted this baseline in v1.0, so it is the first follow-up.
- **corkboard** (use `-r2`, same content rebased): the 3D string board is the best-looking reasoning UI. Mount it as a wall in the diorama rather than a second full-screen 3D view.
- **photo-mode**: polished and safe. Its polaroid pairs well with the Morning Paper as a second keepsake.
- **flashlight**: make it the mechanic of one blackout case (IDEAS idea 20), where losing the turntable drag is a fair trade.
- **deduction-craft**: the authored-deduction validator and warm/cold feedback are good. Needs its own notebook entry type instead of borrowing `.contradiction`.
- **tent-mode**: the most Duo-specific idea. Revive the moment a hardware Duo is available.
- **voice**: already planned for v1.1. The casting from persona text is worth keeping.
- **gamecenter**: keep the brass trophy shelf for the plan's case-select cabinet, even before Game Center itself.
- **nemesis**: the per-suspect treatment record becomes valuable once the campaign has recurring characters.
- **body-language**: keep the micro-expression animation system as pure acting; drop the "note a tell" scoring.
- **daily-case, live-activity, intents-widgets, hotseat**: each needs infrastructure v1.0 lacks (several plot grammars, saved progress, app-group signing, hardware profiling). If both widget branches return, merge them into one extension target.
