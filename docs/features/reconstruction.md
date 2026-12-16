# Reconstruction: the evening, replayed

## Pitch

You named the thief and made it stick. Now the museum shows you how it really went: the diorama dims, and
the evening of the gala plays out in miniature. Dr. Vance walks up to the Dome Room for her toast, Theo
Park slips her the master key, the lens leaves its case in her hand and disappears into a box of star charts
in the archive, and at 9:15 pm the Dome Room turns alarm red. Every caption is a fact from the case file,
with its time on the clock. Skip whenever you like.

## How it works

The replay is built from engine truth only. Nothing is written for it and nothing is generated.

- **`ReconstructionPlanner`** (`Alibi/Scene/Model/Reconstruction/`, pure Foundation + simd) turns the
  case's `facts` and the diorama's `SceneLayout` into a `ReconstructionScript`:
  - Background facts (no minute) come first as "Earlier", then the evening by minute (ties keep file order).
  - A fact's free-text `place` maps to a diorama room (the unbuilt board room is staged in the archive).
  - The suspects a fact names (surname, whole word, in order of mention) are its actors. Each walks from
    where it stands to its own mark in the fact's room: straight within a room, along the open front lane
    within a storey, and up or down the east stairs between storeys.
  - The lens follows the verbs of the theft ("takes the lens" puts it in the first actor's hand, "puts the
    lens" hides it), and whoever does it walks to the display case or the star-chart box rather than to
    their usual mark. A fact with no actor that reports the lens gone turns its room alarm red.
  - Each beat lasts long enough to read its caption and for its actors to arrive.
- **`ReconstructionScript`** is a time-indexed value: `pose(of:at:)` (feet, heading, walk bob and waddle),
  `lens(at:)`, `lidOpen(at:)`, `lighting(at:)` and `beat(at:)`. Everything is a pure function of time, so
  the stage and the captions sample the same clock and screenshots can pin any moment.
- **`ReconstructionPlayer`** (`Alibi/Scene/Stage/`, RealityKit) plays the script on the realized diorama.
  It saves every transform, figure mood, the lens, the lid and the dust it touches when playback starts and
  puts them back when it stops, then re-applies the game's snapshot lights and camera, so the verdict
  scene returns exactly as it was. Lamps light the beat's room and dim the rest, the hero light goes out
  when the lens leaves its case, a follow spot tracks the lead actor, and the camera frames the rooms each
  beat moves between.
- **`ReconstructionDirector`** (`Alibi/UI/Reconstruction/`) owns the playback handle. The shell starts it
  once, automatically, when the reveal finishes on a **solved** verdict; the verdict panel offers
  "Replay the Evening" after a solved or weak-case verdict. After a wrong accusation it offers "Show the
  Solution" instead, which asks for confirmation before replaying, so a wrong guess is never spoiled by
  accident. It stops when the script runs out, on Skip, or when the player
  leaves the verdict. `StageOptions.reconstruction` carries the handle to the stage; the stage never sees
  `GameStore`.
- **Rewind and the replay are exclusive.** Starting the replay closes the rewind, the rewind button is
  disabled while it plays, and `StageHost` drops the rewind frame whenever the replay plays. The
  coordinator applies the rewind before the replay in each update, so `RewindStage` puts the figures back
  before `ReconstructionPlayer` saves their transforms.
- **`ReconstructionCaptionOverlay`** sits at the top of the stage: the clock (red for the discovery), the
  fact's text, progress through the night and a Skip button. In compact width the panel sheet drops to its
  peek height while the replay runs so the diorama has the screen, and returns to medium afterwards.
  The card's height is reported to the stage as a covered top edge, so every beat is framed below it.

Shared files touched: `StageCoordinator` and `SceneStageView` (one stored player, one optional option, two
calls), `LightRig` (an `invalidate()` so lights re-apply after the replay), `GameShellView`, `StageHost`
and `VerdictView` (environment, overlay, auto-start, replay button). No contract files were changed.

## How to try it

- Play the case and win it: after the reveal, the replay starts by itself.
- Faster, in a Debug build: launch with `-AlibiForceScripted YES -AlibiAutoplay verdict`. The autoplay
  wins the case and skips the reveal, which starts the replay.
- Pin a moment for a screenshot: add `-AlibiReconstructionTime 30` (seconds into the replay), optionally
  with `-AlibiSceneFreeze YES`.
- Turn the feature off: `-AlibiFeaturereconstruction NO`. The verdict then behaves exactly as before.
- Tests: `AlibiTests/Reconstruction/ReconstructionPlannerTests.swift` (planner, sampling, director, flag).

## Limitations

- Fact reading is keyword based and tuned to the shipped case's wording (places, surnames, the lens verbs).
  A new case with different phrasing still replays its captions and lights, but figures or the lens may
  not move for facts it cannot read. A structured "who moved where" field on facts would make it exact.
- Unnamed people (guests, the volunteer) are not staged; their facts play as captions with the room lit.
- Figures walk through each other when two take the same lane at once; marks are spread per suspect so they
  never end on top of each other.
- Reduce Motion keeps the walking (where people go is the story) but drops the hop and waddle, snaps
  headings and the lid, cuts the camera between beats, switches lamps instead of fading and stops the dust.
- There is no sound design for the replay yet; the audio director treats it as the verdict scene.
