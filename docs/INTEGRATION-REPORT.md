# Integration report: swarm/integration

Verified on 2026-12-16 against `swarm/integration` (base `cb1a0b2`, plus the fix below).

## Features merged

| Feature | Doc | What it adds |
|---|---|---|
| rewind | `docs/features/rewind.md` | Lets you scrub the evening on a clock. Pale stand-ins show what each suspect claimed; solid figures show what is established; a red stand-in marks a broken story. |
| reconstruction | `docs/features/reconstruction.md` | Replays the evening on the diorama after a solved or weak verdict, or after Show the Solution. |
| overheard | `docs/features/overheard.md` | Neighbouring suspects whisper. You can listen in and note new leads. |
| monologue | `docs/features/monologue.md` | Adds "Inner Monologue" thinking aloud in the Notebook, with lead buttons and a hint budget that feeds the star rating. |
| headline | `docs/features/headline.md` | Adds "Read the Morning Paper": a front page written from the verdict, shareable as an image. |
| pressure | `docs/features/pressure.md` | Reads the tone of each question. A pressure/rapport meter and stance change the suspect's voice and posture. |

## Checks and tests

- `scripts/check.sh --derived-data build/integ` passed on an iPhone Duo simulator (iOS 27.2 iPhone19-4
  runtime). The layering greps, xcodegen, build-for-testing and tests all passed: **453 tests in 52 suites**.
- After the fix below, the same script passed again on an iPhone 16 Pro Max simulator (iOS 27.2):
  453 tests in 52 suites.

## Screenshots reviewed

All were taken with `-AlibiForceScripted YES` plus `-AlibiAutoplay` steps and the debug flags each feature
documents. Each one was downscaled and inspected.

iPhone Duo (inner display, `--display=1`):

- Home: the diorama, the case card, and the scripted-build note.
- Rewind (`breakBell`, `-AlibiRewindMinute 98` and `110`): the clock, a scrubber with green and red ticks,
  and a line per suspect ("Says Gift shop, was Dome Room" in red for Vance). The toolbar clock button is
  present.
- Overheard (`breakVance`, `-AlibiOverheardAutolisten YES`): the "Marcus and Theo are whispering" chip,
  then the sheet with NEW LEAD lines and "Note it" buttons. The chip then becomes "Overheard 1".
- Pressure (`-AlibiPressureDemo press` / `charm`): "Cornered", heard as Threatening, with a red pressure
  bar; "Chatty", heard as Friendly, with green rapport; "At ease", Neutral, after normal play.
- Monologue (`notebook`, `-AlibiMonologueThink YES`): the Inner Monologue card with narration and an
  amber lead line.
- Verdict and replay (`verdict`): the replay caption card (time, "4 of 13", Skip, progress), with figures
  moving room to room. The rewind button is disabled while the replay runs. Afterwards the panel shows
  CASE CLOSED, "You solved it.", Motive, Means and Opportunity established, and three stars.
  "Replay the Evening" and "Read the Morning Paper" sit lower in the scroll. They were confirmed in a
  temporary local build that moved them to the top; that change was reverted and not committed.
- Morning Paper (`-AlibiHeadlineOpen YES`): The Morning Ledger front page (headline, deck, two
  columns, pull quote, Court's Notebook) with Done and Share. It opens only after the replay ends.

iPhone 16 Pro Max, portrait: rewind, pressure (Cornered), overheard sheet, monologue (with the "Go to
Dr. Imogen Vance" lead button and Think Again), replay and accusation in progress, verdict, and Morning
Paper. All looked correct, and the layouts fit the narrower width.

iPhone 16 Pro Max, landscape: **not tested**. The app has no `-AlibiOrientation` flag, `simctl ui` cannot
rotate, and Simulator.app is not installed on this machine, so the device could not be rotated.

## Findings and fixes

1. **Fixed: the sheet's 96 pt peek hid the header and tabs** (commit `f82b85d`). When the Talk tab was
   open at the peek detent, the panel was taller than the sheet. It overflowed in both directions, so
   the peek showed a clipped tab row and the pressure meter instead of the suspect's name and last line.
   The pressure meter made this worse, but the composer alone overflowed too. The overflow also made the
   measured sheet height wrong, so the stage framed the diorama very small above the peek (seen with the
   rewind open). The fix is in `CasePanel`: the tab content now gets `minHeight: 0`, top alignment and
   `.clipped()`. After the fix, the peek shows the header and tabs, and the diorama is framed at its
   normal size. The medium and large detents are unchanged.

Checked and not a bug:

- In the pressure screenshots on Duo, Vance's face seemed to be missing. The "whispering" HUD chip was
  covering it.
- The paper says "six false accounts" for three broken suspects. That count is per broken lie claim, not
  per suspect.

## Remaining issues

- Landscape on the iPhone 16 Pro Max was not checked (see above). Adding a debug `-AlibiOrientation` flag,
  or a UI test target that uses `XCUIDevice.orientation`, would make it checkable.
- On the verdict screen, the rating says "Evidence: 4 of 4 found" while the HUD and home card say 5
  clues. Scoring excludes the decoy on purpose, but the two counts can confuse a player.
- After every story is broken, the monologue's first lead can still be "Nobody's asked Vance about the
  master key". This is true, but it is a weak hint at that point.
- On the Duo inner display, the sheet content stops short of the sheet's right edge, next to the system's
  vertical toolbar strip. This was already there before the merge; it may be intended system spacing.
- While these checks ran, CoreSimulatorService restarted once, which shut down the test device. This is
  probably from other simulators running at the same time and is not an app problem. Simulators the
  verifier did not create were left alone.
