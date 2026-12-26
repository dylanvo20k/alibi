# Torn evidence

## Pitch

Some evidence was torn up, and the pieces were dropped along the way. Each piece lies in a different room and
is found like anything else: it glints, it may be shut in a drawer, it may lie in a room whose lamp is out. A
piece tells you a little by itself. When the last one is in hand the pieces fit, and the whole item joins the
notebook, where it behaves like any other. Finding is free, so nothing is ever lost by looking (decisions D33
and D38). Case 7, The Ludgate Negative, is the first to use it: the only print of a photograph, in three scraps
along the route the culprit walked.

## The rules

- A case authors an item as torn into two to four pieces (`Evidence.pieces`); at most two items a case; a decoy
  is never torn. The validator and the authoring lints hold this.
- A piece is taken with one tap. It is not a notebook entry: it cannot be shown to a suspect, compared or cited,
  and it does not count as evidence found.
- When the last piece is taken the whole item is added to the notebook exactly as a taken item is.
- The evidence count on the scene counts the item once, when whole. The room list counts each piece as one
  thing to take in its own room.
- A piece in a dark room cannot be taken until the lamp is lit, and a concealed piece not until its container
  is opened: pieces obey both exactly as items do.
- The Sergeant never says what the whole will show. For a piece his pointer is a fixed line, at the strength
  asked for:
  - nudge: "Something was torn up here. One of its three pieces is in hand."
  - direction: "A piece of what was torn up is in the press hall."
  - answer: "A piece of what was torn up is in the composing room, inside the box of spent type. Open it and
    take the piece." (or "... lies in the open in the press hall. Take it.")
  If the piece lies in a room that is still dark he says the dark-room line instead, and that thought is free
  (D35).

## How it works

| Piece | Where | Role |
|---|---|---|
| `Evidence.pieces`, `EvidencePiece`, `PieceID` | `Contracts/CaseModels.swift` | The data. Absent from a case with no torn item. |
| `GameState.collect(piece:)`, `foundPieces`, `missingPieces(of:)`, `PieceFind` | `Engine/GameState.swift` | The rule: a piece is found once; the last one adds the whole item's entry. In the save. |
| `SolutionPlanner.plan(..., pieceRooms:, pieceContainers:)` | `Engine/SolutionPlanner.swift` | The planner takes the room of each piece (and its container) the way it takes `evidenceRooms`, `containers` and `darkRooms`. `search(room:)` and `open(container:room:)` take the pieces there along with the items, so there is no new kind of step. A torn item is in hand when its last piece is; a torn item is never listed in `evidenceRooms`. |
| `HintStep.piece(PieceID)`, `PieceSites`, `MonologuePlanner.tornLine`, `MonologueBrief.tornLine` | `Engine/Monologue/` | The Sergeant's route has one step per missing piece, in the case's order. The brief carries his fixed line; `settled(_:)` puts it in the thought whatever the voice made of the lead. The lead behind it is an existing one (`lookAgain`, `searchRoom`, `take` of a "torn piece"), so no voice needed a new case. |
| `staging(..., piece_rooms=...)`, the lints | `content/caselib.py` | Authoring. `evidenceRooms` must not list a torn item; `pieceRooms` places every piece; a concealed piece is listed in `concealed` under its own ID. |
| `GameStore.take(piece:)` | `UI/GameStore.swift` | The one way a piece is taken: investigation only, free, idempotent, autosaves. Refused while the piece's room is dark or its container is closed. |
| `piecesInHand`, `tornProgress`, `lastJoin`, `searchProgress(in:)`, `pieceSites` | `UI/GameStore.swift`, `GameStore+Lookup.swift`, `GameStore+Scene.swift` | What the store publishes: the pieces in hand in the order found (`PieceInHand`: id, item, title, fragment); per torn item how many of how many (`TornProgress`); the find that made an item whole; a room's taken and total with pieces counted; and where the missing pieces lie, for the Sergeant. |
| `GameEvent.evidenceTaken(item)` | `UI/Store/GameEvent.swift` | Emitted once, for the item, when its last piece is taken: every feature hears a whole item exactly as it hears a taken one. A piece alone emits nothing. |
| `PiecePlacement`, `DioramaSpec.pieces` | `Scene/Kit/Diorama/DioramaSpec.swift` | The diorama's data: a prop per piece, in its room, optionally concealed. |
| `DioramaBuilder.problems(in:caseFile:)` | `Scene/Kit/Diorama/DioramaBuilder.swift` | Builds each piece's prop with its own tap target, and checks the placements against the case: every piece of every torn item placed exactly once, the pieces of one item in different rooms, the torn item itself not placed. |
| `SceneLayout.pieces`, `pieceRoom`, `pieceContainer`, `containerTitles` | `Scene/Model/Blueprint.swift` | Read back from the built tree, like the rest of the layout. |
| `SceneTarget.piece`, `SceneSnapshot.pieces`, `NodeRole.pieceProp` | `Scene/Model/` | A piece on the stage: it glints until taken and then carries a tag like a taken item, its tap takes it, VoiceOver reads its title, a concealed one is hidden until its container opens, and the dark-rooms director gates it like an item. |

## For a diorama author

A torn item has no `EvidencePlacement`. Each of its pieces has a `PiecePlacement` in `DioramaSpec.pieces`:

```swift
pieces: [
    PiecePlacement(id: PieceID(rawValue: "print-piece-a"), form: .photo, room: editorsOffice, at: [0.9, 0.31, 0.4]),
    PiecePlacement(id: PieceID(rawValue: "print-piece-b"), form: .photo, room: composingRoom, at: [-1.2, 0.12, -1.0],
                   concealedIn: spentTypeBox),
    PiecePlacement(id: PieceID(rawValue: "print-piece-c"), form: .photo, room: pressHall, at: [1.4, 0, 0.8], yawDegrees: 30),
]
```

`parts:` takes a bespoke prop in place of the form, and `scale:` its size, as for `EvidencePlacement`.
`DioramaBuilder.problems(in: spec, caseFile: file)` must be empty; a spec that misplaces a piece does not build.

## How to try it

- Tests: `AlibiTests/Engine/TornEvidenceTests.swift` (file, state, save, validator),
  `AlibiTests/Engine/TornEvidencePlannerTests.swift` (planner and Sergeant),
  `AlibiTests/Core/TornEvidenceStoreTests.swift` (the store, on case 7 with a layout made from its staging),
  `AlibiTests/Scene/TornEvidenceDioramaTests.swift` (the builder, the stage and a whole game on a fixture: The
  Halley Lens with its sale memo torn in three, one piece in a chest and one in a dark room).
  `AlibiTests/Scene/PlayableDioramasUnchangedTests.swift` holds the six playable dioramas to the tree and the
  stats they had before the builder could place pieces.
- The walkthrough console: a `take` move may name a piece (`-AlibiWalk <case>`), once a case with torn evidence
  has a diorama.
- Debug scene states: a diorama with pieces lists `piece-<piece id>` among its states (`-AlibiListStates YES`).
  It frames the piece's room with its container standing open; a piece has no close-up of its own yet.

## Limitations

- Nothing on screen is specific to a piece yet: no Pieces strip in the notebook, no card for a piece (a tap
  takes it at once), no moment when the pieces fit. The room list still shows the numbers it works out for
  itself from the layout; `GameStore.searchProgress(in:)` is the number it should show.
- The whole torn item has no prop of its own, so when it is shown to a suspect the stage holds up the plain
  paper card it uses for a statement.
- Taking a piece makes no sound of its own; the take sound plays when the item becomes whole, as for any item.
- The state learns which items are torn when the game starts: a case that gains a torn item must raise its
  `meta.revision`.
