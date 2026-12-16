# Rewind the evening

## Pitch

Scrub a clock from 7 pm to 10 pm and watch the diorama replay the gala. Pale stand-ins walk to where each
suspect *says* they were; once a story breaks, the real figure walks to where they actually were and the
stand-in it leaves behind turns red. At 8:38 Dr. Vance's pale double is still counting the till in the gift
shop while the solid Vance stands by the empty display case.

## How it works

Three layers, following the scene rules (`Scene/Model` pure, RealityKit only in `Scene/Stage`, UI owns the
store):

- `Alibi/Scene/Model/Rewind/RewindTimeline.swift` (pure). A timeline is a list of `RewindSegment`s:
  suspect, minutes `start..<end`, room, and the `RewindSource` that reveals it:
  - `.briefing`: public (the gala in the reception hall until the toast),
  - `.statement(MemoryID)`: the suspect's own account, known once any non-admission claim of that memory
    has been served,
  - `.confession(MemoryID)`: known once the admission was served (or the memory broke),
  - `.record(EvidenceID)`: known once the evidence is in the notebook.
  `RewindKnowledge(state:)` reads this from the engine's `GameState` (served `ClaimID`s, `brokeMemories`,
  notebook evidence). `frame(at:knowing:)` picks, per suspect and layer, the shortest known segment covering
  the minute and derives a status: unaccounted, claimed (ghost only), confirmed (solid), contradicted (solid
  plus red ghost).
- `Alibi/Scene/Model/Rewind/RewindScript.swift`: the authored movements for The Halley Lens. Each beat names
  the case fact it rests on; tests check every fact's minute and place against the beat, and every memory
  and evidence ID against the shipped case.
- `Alibi/Scene/Stage/RewindStage.swift`: owned by `StageCoordinator`. Moves each figure's interactable node
  to a spot in its room, fades it out when unaccounted, and shows a stand-in cloned from the figure (no
  animation, taps or shadows; one flat palette colour: paper for a claim, alarm red for a contradicted
  one). Movement and fades ease per frame; screenshots (`frozen`) settle at once. With no frame it puts
  every figure back exactly as it was.
- `Alibi/UI/Rewind/`: `RewindModel` (open, minute, playback), `RewindBar` (clock, a custom scrubber
  track with a tick for each known beat and red ticks where a story falls apart, exposed to VoiceOver as
  a standard slider; play/pause, next lie, one line per suspect), and the `RewindFeature` flag.

The model never decides where anyone was. The engine's served claims and collected evidence decide what is
known, and truthful claims look exactly like cover stories until something establishes them, so the
rewind leaks nothing about who is lying.

Shared files touched (small, additive): `StageOptions` gains `rewind: RewindFrame?`
(`SceneStageView.swift`); `StageCoordinator` creates, applies and ticks `RewindStage` (4 lines);
`StageHost` shows the bar in place of the HUD, frames the overview below it, and ignores taps while
rewinding; `GameShellView` adds the toolbar button and closes the rewind on phase, selection or
accusation changes.

## How to try it

- In an investigation, tap the clock button (Rewind the Evening) in the toolbar. Drag the slider or press
  play. It is also available after the verdict reveal.
- Debug: `-AlibiForceScripted YES -AlibiAutoplay breakBell -AlibiRewindMinute 98` opens it at 8:38 pm with
  all three stories broken: the solid Vance stands by the display case in the Dome Room while her red
  stand-in counts the till in the gift shop. Minute 110 shows the pale Vance in the gift shop and a solid
  Bell in the Dome Room.
- Off switch: `-AlibiFeaturerewind NO`.
- Tests: `AlibiTests/Scene/RewindTimelineTests.swift`.

## Limitations

- Movements are authored per case (only The Halley Lens has them). The case JSON has no structured
  "where was X at minute M", so the script maps memories to rooms by hand; a future contract could add
  `place`/`minute` to memories and generate this.
- Third-party sightings (Theo seeing Bell on the stairs) are not drawn as ghosts for the person seen.
- Figures glide in a straight line between rooms, through walls; there is no pathing.
- Stand-ins are still copies (no idle motion), and selection/rim lights stay at their usual spots.
