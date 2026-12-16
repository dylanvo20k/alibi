# Tent mode: the interrogation table

## Pitch

Stand your iPhone Duo half open, like a small laptop or a tent, and the investigation turns into an
interrogation room. The suspect sits across from you on the upright half, close up, with what they are
saying captioned under them. The flat half becomes the table: your notebook laid out as cards, ready to
slide across, and the conversation beside it. Open the device flat again and the normal case panel comes
back, with nothing lost.

## How it works

- **Signal.** `GameShellView` attaches `observesTentPose(_:)`, which uses SwiftUI's
  `onHingeChange(isEnabled:_:)` and converts each `DeviceHingeContext` into a plain `HingeReading`
  (`status`, `degrees`). A context with no hinge (every regular iPhone, the outer display) gives nil.
- **Policy** (`Alibi/UI/TentMode/TentPolicy.swift`, Foundation only, unit tested):
  - `TentPolicy.isTablePose` is true only for `partiallyOpen`, and only inside an angle band
    (enter 35 to 155 degrees, leave outside 25 to 165) so the layout does not flicker while the hinge moves.
  - `TentPolicy.showsTable` also needs the feature flag, regular width and the investigation phase.
  - `TableHand.deal` orders the cards: evidence, then the seated suspect's own words, then other
    statements, then contradictions; stable inside each group.
  - `TableCaption.line` picks the caption: thinking, live streaming text, the last reply, or an invitation.
- **Layout.** The hinge decides *which content* goes where; the geometry is still `ArrangementView`'s
  job, so each half stays clear of the fold. In table mode `StageArrangement` switches its style from
  `.split` to `.split.axes(.vertical)` (same view type, so the RealityKit stage is not rebuilt) and
  `PanelHost` shows `InterrogationTable` instead of `CasePanel`. The accusation sheet, toolbar and
  examine card are unchanged.
- **Upper half.** The stage already pushes in on the selected suspect (`focus = .suspect(id)`).
  `TableCaptionView` adds a placard and a serif subtitle at the bottom of the scene.
- **Lower half.** `InterrogationTable`: a seat bar (one button per suspect, the seated one in lamp
  amber), the card spread (tap a card to present it, the same `GameStore.present` call as the notebook),
  and the existing `InterrogationView` with its composer. With nobody seated it asks who to bring in.
- Engine truth is untouched: the mode only reads `GameStore` and calls its existing actions.

Files: `Alibi/UI/TentMode/` (new), plus small edits to `GameShellView`, `PanelHost` and
`StageArrangement`. Tests: `AlibiTests/TentPolicyTests.swift`.

## How to try it

- On a device: begin the investigation on the inner display, then fold it to a tent or laptop pose.
- In the simulator (debug builds), pretend the hinge is half open:

  ```
  xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES -AlibiTentPose 100 -AlibiAutoplay breakVance
  ```

- Turn the feature off with `-AlibiFeaturetentmode NO` (default on).

## Limitations

- The angle semantics of `DeviceHinge.angle` were taken at face value (0 closed, about 180 flat). The
  status is the main signal, so a different convention would only shift the band edges.
- Apple's guidance is not to use hinge updates for layout; this feature only uses them as a mode switch
  and keeps `ArrangementView` in charge of geometry, but a device test is still needed to confirm the
  switch feels right mid-fold.
- The simulator cannot fold, so `-AlibiTentPose` is the way to see the stacked layout on a flat display.
  The layout has not been checked visually yet (build and tests only); a screenshot pass is the next step.
- Briefing and verdict keep their normal layouts; only the investigation becomes a table.
- The caption can cover the bottom of the close-up on short halves; the stage is not told about it.
