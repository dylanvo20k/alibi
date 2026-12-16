# Two Detectives (hotseat)

## Pitch

Two players, one case, one phone. Unfold an iPhone Duo and each detective gets a half of the display:
their own suspects to question, their own question budget, their own notebook, and their own camera on
the same diorama, with the two views meeting at the fold. First correct accusation wins. On a regular
iPhone (or the Duo's outer display) the same match runs as pass-and-play, with a curtain between turns so
neither player sees the other's notebook.

## How it works

Everything lives in `Alibi/Features/Hotseat/`.

- `HotseatMatch` (pure value type, Foundation only) holds the race rules:
  - The first accusation graded `.solved` wins immediately.
  - Any other accusation puts that detective out. Their verdict stays sealed (the solution is in it)
    until the match ends, and the rival plays on alone.
  - If both are out, the better outcome wins (right culprit with a weak case beats a wrong culprit).
    Equal outcomes are a draw.
  - In pass-and-play a turn is two answered questions or presentations. Searching the scene is free.
    Asking past the allowance borrows from your next turn, so ignoring the Pass button gains nothing.
  - The style (simultaneous or turns) can change mid-match when the device folds or unfolds. Switching to
    turns raises the curtain.
- `HotseatController` (`@Observable`, main actor) creates one `GameStore` per detective on the same
  case. Each store keeps its own budget, transcripts and notebook, and the engine stays the single
  authority for every answer and verdict. The controller only observes the two stores (answered moves
  that count against the limit, graded verdicts, phase) and folds the changes into `HotseatMatch`. It
  never grades anything itself. The blueprint is built once per match and handed to both stores.
- `HotseatRootView` wraps `GameShellView`. When a match is running it switches on horizontal size class:
  - Regular width: `HotseatSplitView` uses `ArrangementView` with the split style, so each half avoids the
    fold. Each half shows that detective's header (budget, clues, Accuse, menu), their case panel and a
    stage placed on the side nearest the fold.
  - Compact width: `HotseatTurnView` runs the ordinary shell on the active detective's store, with a turn
    bar, a handoff curtain and a score card that shows progress but not findings.
- The title card gets a "Two Detectives" button under each case (`HotseatHomeButton`).

### Shared file changes

- `Alibi/UI/RootView.swift`: `GameShellView()` becomes `HotseatRootView()`. That view falls through to
  `GameShellView()` when no match is running or the flag is off.
- `Alibi/UI/Home/HomeView.swift`: one line adds the Two Detectives button.
- `Alibi/Scene/Stage/SceneStageView.swift`: additive. A `stageSlot` environment value (default 0) selects
  an independent cached `StageCoordinator`. The process used to cache a single stage, and two
  `SceneStageView`s fought over the same entity tree, so one half rendered black. Slot 0 is still the
  single-player stage. The split view puts detective 2 on slot 1, so each half has its own camera
  following its own detective's focus.

No changes to `Alibi/Contracts/`, `SceneContracts.swift` or `Blueprint.swift`.

## How to try it

The mode is on by default. Pass `-AlibiFeaturehotseat NO` to hide it.

1. Launch the app (`-AlibiForceScripted YES` works without Apple Intelligence).
2. On the title card, tap **Two Detectives** under the case.
3. On the unfolded Duo both halves are live at once. On a narrow screen, hand the phone over when the
   turn bar says Pass.

Debug launch arguments for screenshots:

| Argument | Effect |
| --- | --- |
| `-AlibiHotseatAutostart YES` | Opens a match on launch |
| `-AlibiHotseatDemo race` | Plays a few moves for each detective first |
| `-AlibiHotseatDemo won` | Detective 1 has solved it |
| `-AlibiHotseatCurtain YES` | Leaves the handoff curtain up |
| `-AlibiForceLayout split` | Forces the split composition on a narrow display |

Tests: `AlibiTests/Hotseat/HotseatMatchTests.swift` covers the rules and
`AlibiTests/Hotseat/HotseatControllerTests.swift` covers the store wiring (separate stores, per-detective
move counting, a solved case winning, Restart leaving the match).

## Limitations

- The unfolded inner display could not be captured in the simulator: the inner display screenshot came
  out black, and there is no simctl command to unfold the device. The split composition was checked with
  `-AlibiForceLayout split` on the outer display instead. In that check both halves render their own
  diorama, and the headers fit.
- Split play renders two RealityKit scenes at once, which roughly doubles the stage's GPU and memory cost.
  This has not been profiled on hardware.
- Each detective has a separate `GameStore`, so with the live model both detectives make their own
  on-device sessions. Two players typing at once on the live model may queue. Scripted mode has no limit.
- Simultaneous play has no move limit per turn, so a faster typist has an advantage. That is the point
  of a race, but there is no handicap option.
- A match lives only in memory, like single-player games. Closing the app ends it.
