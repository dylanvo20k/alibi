# Game Center and the trophy shelf

## Pitch

Every case you close can put a brass trophy on a walnut shelf along the front of the diorama:
break every lie, solve without hints, solve in a dozen questions, sweep the room for evidence in a
minute. The same feats show up as Game Center achievements, and each case has a "fewest questions"
leaderboard, so a clean, tight interrogation is something you can show off.

## What you can earn

| Trophy | Shelf model | Rule |
| --- | --- | --- |
| Case Closed | two-handled cup | Solve a case. |
| Every Lie Broken | cracked tablet | Break every lie and unlock every withheld fact in one case (no solve needed). |
| No Hints Needed | obelisk with a lamp-glass orb | Solve with no Compare and before the 120 s evidence nudge would fire. |
| Few Words | question mark on a column | Solve in 12 questions or fewer. |
| Swift Eye | hourglass | Find every piece of evidence within 60 s of starting the investigation. |
| Airtight | star on a column | Solve with motive, means and opportunity all established. |

Leaderboard: one per case, `com.dylanvo20k.alibi.fewest.<case_id>`, scored by questions spent
(solved cases only, lower is better). Achievement IDs are `com.dylanvo20k.alibi.achievement.<key>`.

## How it works

- `Alibi/Features/GameCenter/`
  - `Achievements.swift`: the `Achievement` enum and `AchievementRules`, pure functions from a
    `CaseRunRecord` to earned trophies, leaderboard score and progress.
  - `RunTracker.swift`: pure value type that follows one case (briefing, investigation start,
    evidence progress, compares, verdict) and derives the record from `CaseFile` + `GameState`
    (questions asked = limit minus questions left; broken deceptions = `brokeMemories` in transcripts
    intersected with non-truthful memories). Times are injected, never read from a clock.
  - `TrophyLedger.swift`: Codable, saved in UserDefaults. Holds earned dates, best scores per case and
    what Game Center has not acknowledged yet, so trophies earned offline are reported later.
  - `TrophyCabinet.swift`: the `@Observable` glue. Receives game events, updates the ledger, raises the
    celebration banner, flushes to Game Center and pushes the earned set to the shelf.
  - `GameCenterService.swift`: the only GameKit code. Authenticates, presents Game Center's sign-in
    screen on request, reports `GKAchievement`s and `GKLeaderboard.submitScore`, opens the dashboard.
  - `GameCenterViews.swift`: `.alibiGameCenter(store)` modifier (watches `store.phase`, evidence
    progress and judging), the Trophy Room sheet, the title-card button and the trophy banner.
- `Alibi/Scene/Kit/TrophyShelf.swift`: the shelf, pedestals and six brass trophies built from lathes,
  extrusions, tori and rods with `Palette` materials. Each trophy is its own node (`trophy.<key>`).
  Pure Foundation + simd; takes plain string keys, no GameStore.
- `Alibi/Scene/Stage/TrophyShelfStage.swift`: enables earned trophy nodes (a new one rises onto its
  pedestal) and sets a camera override that frames the shelf while the Trophy Room is open.

The engine stays authoritative: trophies are scored only from the engine's verdict (`RulesVerdict`
outcome and support levels) and `GameState`, after the fact. Nothing in the feature feeds back into play.

Shared files touched (one or two lines each): `App/AlibiApp.swift` (modifier),
`UI/Home/HomeView.swift` (Trophy Room button), `UI/Shell/GameShellView.swift` (decorates the blueprint
with the shelf), `Scene/Stage/StageCoordinator.swift` (optional `shotOverride`). The layout is not
changed, so every existing camera shot is identical.

## How to try it

- Default on. `-AlibiFeaturegamecenter NO` removes the shelf, button, banner and Game Center sign-in.
- Play a case to the verdict; the banner appears after the reveal and the trophy rises onto the shelf
  when you return to the title.
- Debug-only launch arguments for screenshots:
  `-AlibiForceScripted YES -AlibiTrophies all -AlibiTrophyRoom YES` (or a comma list of keys such as
  `caseClosed,swiftEye`).
- Tests: `AlibiTests/GameCenter/GameCenterTests.swift` (rules, tracker, ledger persistence, flag and
  identifiers, shelf budget and geometry, and an autoplayed solve through `TrophyCabinet`).

## Limitations

- The Game Center capability/entitlement and the App Store Connect achievements and leaderboards are
  not set up in this branch. Without them sign-in fails quietly, the Trophy Room footer shows the reason, and everything stays local (pending reports are kept in the ledger).
- Questions are counted as questions spent against each suspect's limit, so presentations count too.
- "No hints" means no Compare and the evidence nudge never fired; there is no other hint system yet.
- The shelf is drawn on the Halley's Lens diorama only (the one blueprint the shell builds today).
- Trophies seeded with `-AlibiTrophies` are saved with the ledger if a case is then finished in that
  session (debug builds only).
