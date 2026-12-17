# INT: SF2 Face to Face

Status: phase 1, branch `game/int`. Scope of this pass: PLAN-GAME SF2 (Face to Face) on the merged code,
integrated with the merged pressure feature. SF1 (Approach) waits for ENG's `Approach`/`register`; the
overheard generalisation is limited to pausing overheard talk while a confrontation plays (see "Not in
this pass").

Binding: PLAN-GAME SF2 and 8.10, PLAN-GAME-DELTA section 5 (INT), README-agents.

## 1. What the player sees

1. In the notebook, a pinned statement's menu has **Face to Face**: one item per other suspect ("Put to
   Marcus Bell"), plus a one-tap item for the suspect being questioned. A suspect with no questions left
   is listed but disabled. The statement's own speaker is never listed.
2. The camera pulls back to frame both figures. The speaker of the statement (the **visitor**) hops out
   of their room, leaps across the front of the diorama and lands at the challenged suspect's (the
   **host's**) guest spot, turned to face them. On phones the panel drops to its peek so the hop is seen.
3. The host's answer streams as usual. The move is an ordinary `present(.claim)`: it costs the host one
   question and the visitor none.
4. If the host's story breaks, the caught beat plays only once the visitor has arrived, then the visitor
   says one short line of their own (the **aside**), restating only the claim used. A HUD banner shows
   the line; VoiceOver announces it. If the story holds, there is no aside.
5. The visitor hops home. The player's bubble carries a small "Face to face · Theo Park" tag.

Reduce Motion: no hop. The visitor fades out at home and fades in at the guest spot (0.2 s each way);
the camera already cuts under Reduce Motion. Frozen stage (screenshots, tests): figures snap.

## 2. Rules (who decides)

Nothing new decides anything. The engine's `present` breaks the story or not, exactly as before. The
aside is not recorded in `GameState`: not pinnable, no claims served, no question spent. The aside may
contain only the claim's own terms plus the two characters' names and roles (`ClaimGuard`); anything else
falls back to an authored template built from the claim text.

`FaceToFaceRules.options(for:in:)` (pure, over `GameState` + `CaseFile`):
- only `.statement` entries; the visitor is `statement.suspect`; hosts are every other suspect;
- a host is enabled when `state.canAsk(host)`;
- the whole action is unavailable while a reply streams, the judge runs, the case is closed, or another
  confrontation is playing.

## 3. Pressure integration

Being challenged with someone else's words in front of them is pressure. `PressureTracker` gains
`stageConfrontation(host:visitor:)`, set just before the present; the reading's projected stance, and the
committed temper, use `PressureLedger.recordConfrontation`:
- host: the presentation's usual change plus `PressureTuning.confrontation` (+8) pressure;
- visitor, only when the story broke: pressure -8, rapport +6 (their word held up).
Disclosure is untouched (pressure only changes voice and posture). `discard` and a refused present clear
the staged confrontation. The aside's voice follows the visitor's stance (`PressureVoice.directive` in the
live prompt; a stance-specific lead in the template).

## 4. Files (all owned by INT)

| File | What |
|---|---|
| `UI/FaceToFace/FaceToFaceModel.swift` | `@Observable` `GameFeature`. `current: Confrontation?` (host, visitor, claim, stage, aside text, outcome), `history`, `confront(_:with:in:reduceMotion:)`, the stage task, scene contribution, save blob (history only). |
| `UI/FaceToFace/FaceToFaceRules.swift` | Pure eligibility (`options`), outcome reading from the transcript. |
| `UI/FaceToFace/ConfrontAction.swift` | The notebook slot: a `Menu` of hosts. |
| `UI/FaceToFace/FaceToFaceBanner.swift` | HUD banner per stage, VoiceOver announcements. |
| `UI/FaceToFace/FaceToFaceTag.swift` | Player bubble tag (hosted through `ToneTag`). |
| `UI/Approach/ToneTag.swift` | Shows `FaceToFaceTag` (the tone half arrives with SF1). |
| `Scene/Model/Directors/FaceToFaceDirector.swift` | `FaceToFaceSceneInput`, the pure director, and `FaceToFaceStaging` (guest spot fallback, route, clearance checks). |
| `Scene/Stage/Plugins/FigureTravelPlugin.swift` | Moves the visitor's figure along the route; fades under Reduce Motion. |
| `AI/Scripted/VisitorAside.swift` | `AsideSpeaking`, `AsideComposer` (template, allowed terms, acceptance), `ScriptedAside`. |
| `AI/Live/AsideSession.swift` | `AsideDialogue`: one-shot session under `ClaimGuard`, two attempts, deadline, fallback. No FoundationModels import (tests drive it with a fake session). |
| `AI/Live/LiveAside.swift` | `LiveAside.make(for:)`: the real model session. |
| `Features/Pressure/PressureModel.swift`, `PressureTracker.swift` | Confrontation pressure (section 3). |
| `UI/Overheard/OverheardDesk.swift` | No overheard cue while a confrontation plays. |
| `Features/Pressure/PressureDemo.swift` | Debug: `-AlibiFaceToFaceDemo <stage>` (crossing, facing, aside or play) plays one confrontation (Park's stairs statement put to Bell) and holds it at that stage. `-AlibiTravelSlowdown <n>` (plugin) slows trips for captures. |
| `AlibiTests/Interrogation/FaceToFace*Tests.swift` | Tests (section 7). |

## 5. Staging

### 5.1 Scene input and director

`FaceToFaceSceneInput { host, visitor, stage: FaceToFaceStage?, asideWords }`, filled by
`FaceToFaceModel.contribute`. `FaceToFaceStage`: `crossing, facing, aside, returning`.

`FaceToFaceDirector.direct` acts only in `.investigation`, with the accusation sheet closed, when both
suspects are in the snapshot and differ:
- visitor: `visiting = host` for crossing, facing and aside (nil while returning, which sends the figure
  home); activity `listening` while facing, `talking` (pulse = aside words) or `thinking` during the
  aside; never selected.
- host: during crossing a `caught` mood is held back as `nervous`, so the caught beat fires on arrival.
- camera: `.faceToFace(host:visitor:)` from crossing to the aside (not while a close-up of evidence is
  open), the two-shot of the host and the guest spot; while returning, the director's own focus (the
  host, selected). The visitor hops into the two-shot as the camera settles on it.
- wing: if the two rooms are in different wings, the host's wing is active.

### 5.2 Guest spot and route (pure, `FaceToFaceStaging`)

Guest spot: `layout.guestSpot[host]` when KIT provides one that is not in front of the host (more than 0.5 m towards the open front), else computed: candidate floor points beside
the host, half the host's width plus 0.42 m from their feet (towards the room centre first, then the other
side, then the same 0.3 m further back, then the front diagonals; never straight in front, where the
visitor would hide the host), kept 0.22 m inside the room's walls, whose visitor-sized footprint
(0.5 x 0.5 m) overlaps no other figure, evidence box, container, the prize home or the hiding place.

Route from A to B (feet points, rooms known from the layout):
- same room: one hop, lift 0.32 m;
- different rooms: hop to A's front lip (0.25 m inside the open front), a leap to B's front lip, a hop to
  B. The leap is a cubic Bezier pushed out in front of the façade plane (`bulge`), its peak 0.6 m above
  the higher lip. `clearRoute` samples every leg (48 samples): each point must be inside the start or end
  room, or in front of the façade plane; and never inside another figure's hit box. If a leap fails, the
  bulge grows (0.9, 1.4, 2.0 m); the plugin uses a fade when none passes.
Durations: hop 0.32 s, leap 0.55 to 1.0 s by length, slowed further on a wide building or between floors
so the figure never moves faster than 14 m/s (at most 2.6 s; past that the stage cross-fades). The model
waits `crossing` = 1.7 s, or the whole trip when it is longer (from the store's scene layout).

### 5.3 Plugin

`FigureTravelPlugin` keeps, per figure, the rest transform, home feet and the origin-to-feet offset. All
positions are converted from layout space through the diorama root's rest transform into the figure's
parent space, so the turntable never skews a trip. `apply` starts a trip when `visiting` changes
(mid-trip changes start from the live position). `update` samples the route; the heading follows the
travel direction and settles facing the host at the guest spot, or the rest orientation at home. Frozen:
snap. Reduce Motion or a failed route: opacity fade (`OpacityComponent`). Cross-wing: the visitor is
re-parented under the dioramaRoot for the visit (preserving its world transform) and put back at home.

## 6. Model timeline

`confront(host, entry)`:
1. Check `FaceToFaceRules`; `store.select(host)`; stage the confrontation pressure; `store.present(entry)`.
   If the store did not start a turn, clear the pressure stage and stop.
2. `crossing` for `timing.crossing` (0.5 s under Reduce Motion).
3. `facing`: await the turn (`store.activeTurn`). Outcome from the host's transcript: the reply after the
   presented move; `brokeMemories` non-empty is `broke`. No reply (the turn was cancelled) is `cancelled`.
4. `broke`: hold `timing.caughtBeat` (1.3 s), then `aside`: stream the visitor's line (scripted or live
   by `store.mode`), then hold for reading (0.9 s + 0.28 s per word, capped at 5 s). `held`: hold 1.2 s.
5. `returning` for `timing.crossing`, append to `history`, clear `current`.
At every await the task checks it is still the current confrontation for the same case and game state;
a new case, a restart or `caseStarted` drops it at once (no walk home: the stage is rebuilt anyway).

Events (when CORE emits them): `caseStarted`/`caseResumed` reset; `phaseChanged` leaves the director to
send the visitor home.

## 7. Tests (`AlibiTests/Interrogation/`)

- Rules: statements only; the speaker is never a host; hosts without questions are disabled; nothing
  while answering or closed.
- Model over a real `GameStore` (scripted provider, Halley, zero timings): a confrontation that breaks
  (Park's stairs statement to Bell) costs Bell one question and Park none, records `broke`, streams an
  aside, ends with `current == nil` and one history record; one that holds has no aside; a restart in the
  middle drops it; pressure on the host exceeds a plain presentation's by `confrontation`.
- Aside: the template restates the claim and passes `ClaimGuard`; a live line with a foreign entity is
  retried strictly, then falls back; a model error falls back; cancellation throws; first-sentence
  extraction keeps "Mr. Bell" whole.
- Director: stage by stage visuals, caught held back while crossing, focus, nothing outside
  investigation or with the lineup open.
- Staging over every bundled diorama (`DioramaCatalog.blueprint`): every host has a guest spot inside its
  room, on its floor, clear of every other figure; every ordered pair's route is clear (never inside a
  wall, slab or another figure's hit box) and ends on the floor; routes are continuous.
- Pressure: confrontation projection and commit, visitor relief only on a break, discard clears.

## 8. Deviations

- **No `Interrogating.aside`.** The aside comes from its own one-shot session with the visitor's persona,
  not from the visitor's interrogation session: `Interrogating` is a frozen contract, and adding a member
  to `LiveInterrogator` now would collide with `fix/qa-round1`, which rewrites it. The aside needs only
  the claim, so it loses nothing; it never sees the visitor's memories.
- **No `GameStore.confront`.** The store is CORE's; the model drives the existing `select` and `present`
  and reads `activeTurn` and the transcript. CORE can add the one-line forwarder later.
- **Two-shot framing.** `ShotPlanner` (KIT) framed `.faceToFace` from both figures' home boxes, which is
  a wide shot when they live rooms apart, and the host's close-up cut the visitor in half on a portrait
  phone. One hunk in `ShotPlanner.composition` now frames the host and a visitor-sized box at the guest
  spot (`FaceToFaceStaging.guestSpot`, so it works before the builder fills `layout.guestSpot`).

## 9. Not in this pass

SF1 (tone mapping to `Approach`, `ToneControl`, `ToneSettings`, rapport in prompts, the evaluation set):
waits for ENG's `Approach` and `register`. Overheard across wings and per-suspect closing lines.
Hardware check of the hop on the outer display (kill criterion: keep the two-shot and the aside).

## 10. Contract change requests

1. CORE: `GameStore.confront(_:with:)` forwarding to `features.faceToFace.confront`, and route every
   `present` of a statement to a suspect other than its speaker through it (UI's "Present to" and DEV's
   drag), so every such presentation is staged.
2. KIT: keep the `.faceToFace` two-shot hunk in `ShotPlanner` (or reframe it your way), and fill
   `layout.guestSpot` in the builder (the staging test checks every bundled diorama's spots).
3. UI: host `FaceToFaceBanner` in `SceneHUD` and the peek on confrontation in `GameShellView` (done here
   and `StageHost` (done here as small hunks, listed below, for UI to keep or move); add
   `ConfrontAction`'s menu to the notebook row's accessibility actions.

Touched outside INT: `UI/Shell/SceneHUD.swift` (one line: the banner), `UI/Shell/GameShellView.swift`
(an `onChange` that drops the compact sheet to its peek while a confrontation plays),
`UI/Shell/StageHost.swift` (the HUD's height counts as covered while a confrontation plays, as the
replay caption's does, so the two-shot frames below the banner), `Scene/Model/ShotPlanner.swift` (the
`.faceToFace` case: the two-shot).
