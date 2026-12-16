# Body language: read the tells

## Pitch

When a suspect answers, the camera moves in to their face and hands and holds there. For about a second,
their body may give them away: the eyes dart, a hand fidgets at the collar, the weight shifts. Tap
**Note Tell** (or the figure) when you catch it, and the tell goes into your notebook, filed under what
they were talking about. Tells are hunches, not proof: Dr. Vance's eyes are honest, Theo Park fidgets
with his keys whatever you ask, and Marcus Bell is smooth until his shoulders betray him. Note two
unexplained tells on someone and they stay visibly nervous in the diorama.

## How it works

The engine stays in charge. Only the final, engine-recorded reply decides whether a tell plays.

```
GameStore (unchanged) ──signal──> BodyLanguageDesk ──BodyLanguageStage──> StageOptions ──> StageCoordinator
   reply claims, questions left        │   (close-up suspect + MicroTellCue)        MicroExpressionSystem
                                       └── TellLedger (noted tells) ──> notebook "Tells" section
                                                                   └──> rattled suspects -> mood .nervous
```

- **TellEngine** (`Alibi/Features/BodyLanguage/TellEngine.swift`, pure Foundation). When a reply lands it
  reads the claims the engine served (`ClaimID` is `<memory>/<kind>`):
  - a cover story fires a tell with the suspect's authored `onCover` chance,
  - a dodge (withheld fact) with `onDeflection`,
  - anything else (truth, admissions, fallbacks, small talk) only as a false alarm (`falseAlarm`),
  - a reply that broke a story never shows a tell (the caught beat plays instead).
  Pressure (share of questions used, plus a little per presentation) raises both chances, false alarms
  more. Which tell plays is the suspect's signature most of the time on a genuine tell, less often on a
  false alarm. All rolls are deterministic hashes of the reply's message ID, so a reply always reads the
  same way.
- **TellProfile** holds the authored reliability per suspect (signature, chances).
- **TellLedger** keeps noted tells keyed by reply, drops tells from a previous game, marks a tell
  *confirmed* when a later reply from that suspect broke a story on one of its topics (something the
  player saw happen), and lists *rattled* suspects (two or more open tells). The shell's snapshot is
  passed through `TellLedger.adjust`, which turns a rattled suspect's `calm` into `nervous`; moods the
  director chose for its own reasons are left alone.
- **BodyLanguageDesk** (`@Observable`, main actor) follows the store through a small `Signal` value: while
  the selected suspect answers it asks for a close-up; when the reply lands it opens a tap window
  (`TellWindow`), sends the stage a `MicroTellCue` (kind, delay, token) and closes the window after the
  hold. Taps are judged purely: too early, noted, nothing seen, already noted.
- **Scene**: `Scene/Model/MicroExpression.swift` (pure, Foundation + simd) defines the three additive tells
  as `FigurePose` envelopes built from each figure's rig, and the head-and-shoulders close-up framed with
  `ShotPlanner.frame` in the uncovered part of the view. `Scene/Stage/MicroExpressionStage.swift` adds a
  `MicroExpressionComponent` and a `MicroExpressionSystem` that runs after `FigureAnimationSystem` and
  layers the tell on the joints it just posed. The Scene layer never sees `GameStore`.
- **UI**: `BodyLanguageOverlay` floats a "Watch closely" bar with the Note Tell button just above the
  compact sheet (or at the bottom of the scene in split layouts), shows a short feedback chip and plays a
  success haptic. `TellNotebookSection` adds a "Tells" section to the notebook. After the verdict each
  tell says whether it was real or a false alarm.

Shared files touched (small, additive):

| File | Change |
|---|---|
| `Scene/Stage/SceneStageView.swift` | `StageOptions.bodyLanguage` (defaults to off) |
| `Scene/Stage/StageCoordinator.swift` | re-frame when the close-up changes, close-up shot override, apply cues |
| `Scene/Stage/StageComponents.swift` | register the new component and system |
| `UI/Shell/StageHost.swift` | pass the snapshot, options and taps through `BodyLanguageHooks`; add the overlay |
| `UI/Investigation/NotebookView.swift` | one line: `TellNotebookSection()` |

No change to `Contracts/`, `SceneContracts.swift`, `Blueprint.swift`, the engine or the AI layer.

## How to try it

On by default. Launch arguments:

- `-AlibiFeaturebodylanguage NO` turns the feature off (overlay, close-up, tells, notebook section).
- `-AlibiTellLoop YES` (debug) repeats each tell and keeps the window open, for screenshots.
- With `-AlibiForceScripted YES -AlibiAutoplay question` the game opens on Dr. Vance answering a question.

In play: tap a suspect, ask something, watch the close-up. Ask Dr. Vance where she was after the toast (a
cover story) and her eyes will usually dart; ask her about the toast itself and she mostly holds still.

Tests: `AlibiTests/BodyLanguage/BodyLanguageTests.swift` (authored rates within tolerance over 2000
seeds, pressure, signature share, tap judging, ledger, confirmation, rattled-to-nervous, pose envelopes,
close-up framing, and the desk driven by a scripted game).

## Limitations

- Noted tells live in a notebook section, not as `NotebookEntry` values (the contract has no case for
  them), so they cannot be presented or cited in the accusation, and they are not saved with
  `GameState`. The desk is one shared instance per app run.
- The tell plays after the reply is complete (that is when the engine knows which claims were served);
  with the live model the close-up holds through the streaming answer, then the tell comes.
- Tells are a deliberate, noisy hint about cover stories. Reliability is authored so they cannot work as
  a lie detector, but it is a balance question worth playtesting, like the existing nervous tell.
- Reduce Motion plays the tell at 60% amplitude and the close-up move follows the normal camera path; no
  dedicated cross-fade for it.
- The stand-in stage (`-AlibiStageStub YES`) shows no close-up or tells.
