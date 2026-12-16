# Corkboard deduction board

## Pitch

Every detective story ends up at the wall: cards, pushpins and red string. The corkboard replaces the notebook's
"pick two rows, press Compare" with a 3D board you handle. Everything you have taken and every statement you have
pinned is a paper card on cork. Drag cards around to group your thinking, tap one card and then another to tie
red string between them. Tie two statements that cannot both be true and the string pulls taut and glows, and the
contradiction is written into your notebook for the accusation.

## How it works

The engine stays the only source of truth. The board never decides that something is a contradiction.

- **Cards** come from the notebook (`GameStore.corkCards()`): evidence entries become manila exhibit tags with a
  brass pin; pinned statements become index cards banded in the suspect's coat colour with a red pin.
  Contradiction entries are not cards; they become strings.
- **Glowing strings** are derived from the notebook's `.contradiction` entries every frame
  (`CorkboardRules.engineThreads`), resolving statement IDs to their notebook entry. Nothing local can make a string
  glow.
- **Tying two statements** calls the existing `GameStore.compare(_:_:)`, which asks the judge (authored pairs are
  answered from case data; the live judge only runs for unauthored pairs) and records the contradiction through
  `GameState.addContradiction`. While the judge runs the string is amber and pulses; a recorded contradiction
  glows red with a light burst; "no conflict" makes the string go slack, turn grey and drop after 1.6 s.
- **Tying anything else** (evidence to a statement, evidence to evidence) puts up a plain red string: a note for
  the player, with no ruling. Tying the same pair again takes it down. Tying a glowing pair again shows its
  explanation.
- **Player state** (where cards were dragged, note strings, z-order) lives in `CorkboardDesk`, one per case for the
  app's lifetime. Places are stored normalised, so the board keeps its arrangement when it reshapes (rotation,
  fold).

### Files

| Layer | File | Role |
| --- | --- | --- |
| Scene/Model (pure) | `Alibi/Scene/Model/Corkboard.swift` | `CorkCard`, `CorkThread`, `CorkboardSnapshot`, `CorkboardGesture`, `CorkboardGeometry` (board and card sizing, slots, clamping, picking, camera framing through `ShotPlanner`, view-to-board unprojection, string curves). |
| Scene/Stage (RealityKit) | `Alibi/Scene/Stage/CorkboardStageView.swift` | The 3D board: cork slab with a procedural speckle texture, walnut frame, cards with text drawn to textures, pushpins, string as cylinder segments, a shadow-casting key light, a warm lamp and per-string glow lights. Cards ease to their targets each frame; strings follow the cards. Sends taps and drags back already in board space. |
| UI | `Alibi/UI/Corkboard/CorkboardRules.swift` | Pure rules: tie decisions, engine strings, merging, z-order. |
| UI | `Alibi/UI/Corkboard/CorkboardDesk.swift` | The feature flag, the per-case desk, and the `GameStore` bridge. |
| UI | `Alibi/UI/Corkboard/CorkboardScreen.swift` | Full-screen board with header (contradiction count), message banner and a reading strip with the touched card's full text; the notebook's entry row. |
| UI (debug) | `Alibi/UI/Corkboard/CorkboardDemo.swift` | Scripted board moves for screenshots. |
| Tests | `AlibiTests/CorkboardTests.swift` | Geometry, rules, and the desk against the scripted shipped case. |

Shared file touched: `Alibi/UI/Investigation/NotebookView.swift` (a Corkboard row at the top of the notebook; the
old "Check for a Contradiction" button is hidden while the feature is on). Layering rules hold: RealityKit only in
Scene/Stage, Scene/Model imports Foundation and simd only, no colour literals (every colour is a palette colour or
a mix of two), Scene/ never sees `GameStore`.

## How to try it

- Play normally: open the Notebook tab and tap **Corkboard** at the top.
- Straight to a populated board (debug build, scripted suspects):

  ```sh
  xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES \
    -AlibiAutoplay notebook -AlibiCorkboardOpen YES
  ```

  Add `-AlibiCorkboardDemo YES` to have it pin Vance's cover story and Park's gift-shop account, tie them (the
  string glows and a contradiction is recorded), tie the till log to Vance as a note, and leave a string in hand.
- Turn the feature off: `-AlibiFeaturecorkboard NO` (the list compare comes back).

## Limitations

- The board is its own full-screen view, not a wall inside the diorama: the diorama stage is a cached, shared
  coordinator and putting a second interactive surface in it would have meant touching its contracts.
- Cards shrink (down to half size) when many are pinned and may overlap on a narrow outer display; there is no pan
  or zoom yet. The reading strip under the board always shows the touched card's full text.
- Connecting is tap, then tap. Dragging a string from pin to pin would be more tactile but fights with dragging cards.
- VoiceOver users keep the list compare (the board is spatial and touch-first); the board itself only exposes a
  summary label.
- Contradictions can be presented to suspects and cited from the notebook as before; the board does not offer
  "present" or "cite" itself.
- Checked on the iPhone Duo outer display (portrait) in the simulator only; not yet checked on iPhone 16 Pro Max
  landscape or split layout.
