# CASE-ludgate-negative: case 7, The Ludgate Negative, and torn evidence in the engine

Content for the seventh campaign case (docs/DECISIONS.md D15 to D18, D33, D34), and the engine side of the new
thing it brings: an item that is **torn into pieces**. This round lands the case file, its walkthrough, the
difficulty row and the rules of torn evidence in the case file, the state and the validator. The diorama and the
on-screen side of torn evidence land in a later round; until then the case is bundled but hidden
(`DioramaCatalog.hasDiorama` is false, so `availableCases()` leaves it out and starting it throws `noDiorama`).

| File | What |
|---|---|
| `content/cases/ludgate-negative.py` | The case module. |
| `Alibi/Resources/Cases/ludgate-negative.json` | Generated case file. |
| `Alibi/Resources/Walkthroughs/ludgate-negative-walkthrough.json` | Generated walkthrough and staging. |
| `Alibi/Contracts/CaseModels.swift` | `Evidence.pieces`, `EvidencePiece`, `PieceID`. |
| `Alibi/Engine/GameState.swift` | Found pieces, `collect(piece:)`, the refusal to take a torn item whole. |
| `Alibi/Engine/CaseValidator.swift` | The rules of torn evidence, and row 7. |
| `content/caselib.py` | `torn(...)`, `piece(...)`, `staging(..., piece_rooms=...)`, the same rules as lints, and row 7. |
| `AlibiTests/Engine/TornEvidenceTests.swift`, `TornEvidenceSupport.swift` | The engine tests and the test players' helper. |

## 1. Story

The Ludgate Print Works, the night of the biggest edition the *Ludgate Dispatch* has printed. This afternoon, at
half past three, the staff photographer took the picture that makes tomorrow's front page: Alderman Greaves at
the new tram depot, shaking hands with Mr Dunmore, the contractor he swore to the council he had never met. There
is one glass negative, drying on the rack in the darkroom, and one contact print, pinned to the newsroom board.
At 10:20 both are gone. The edition goes to press at 11:30, and without the picture the front page cannot run.

Clock: 9:00 to 11:30 pm (`clockStart` 1260, 150 minutes). Nobody is hurt and nothing is destroyed: the negative
is found whole, in its wooden plate holder.

**Clement Ashby**, advertising manager and the proprietor's nephew, took it. He is in the photograph himself: in
the background, in his check motoring coat, holding the door of the contractor's motor car in a pale gloved
hand. He drove the alderman to the depot and arranged the meeting, and on the front page the picture would have
finished him. He saw himself on the newsroom board at 9:40.

At ten he took the advertising dummy up to the night editor, as he does every night. At 10:05 she went down the
back stair to the stone and left him alone at her desk; in the same minutes the photographer shut herself in the
newsroom telephone box, and the darkroom stood empty. He crossed the empty newsroom, lifted the wet plate off
the rack into one of the photographer's own holders, unpinned the print on his way back, and tore it in three in
the editor's office. A whole print in one basket can be pieced together by anybody; three scraps in three rooms
are waste paper. He dropped one in her wastepaper basket, folded the dummy over the holder, and went down the
back stair: a second scrap into the box of spent type at its foot, a third behind the reels in the press hall,
and the holder into the returns hamper on the dock, which leaves with the morning van and is opened by nobody
before Friday's count. He was back in the editor's chair before she came up.

The three rooms where the scraps lie are his route, in order. The back stair is the heart of it: it lets a man
walk from the editor's office to the dock without crossing the newsroom, it comes down behind the composing
room's case racks where nobody at the stone can see it, and with the press running nobody can hear it.

## 2. Truth timeline

| Time | Where | What |
|---|---|---|
| 9:00 | darkroom | Iris Calloway hangs the depot negative on the drying rack and pins the only print to the newsroom board. |
| 9:00 on | composingRoom | Barnaby Stroud is at the stone all evening. |
| 9:00 on | pressHall | Ned Pruett is at the press, which has been running since nine. |
| 9:40 | newsroom | Clement Ashby stops at the board and sees himself in the print. |
| 9:50 | composingRoom | Stroud locks the forme of page one. |
| 10:00 | editorsOffice | Ashby brings the advertising dummy up to Augusta Thorne. Copy has closed; the reporters go home and the newsroom empties. |
| 10:05 | composingRoom | Thorne comes down the back stair to the stone and has Stroud unlock page one to re-set the headline, against the proprietor's standing order. She stays until 10:20. Ashby is alone at her desk. |
| 10:05 to 10:15 | newsroom | Calloway is shut in the telephone box, offering a duplicate print to a wire agency (the trunk call runs 10:06 to 10:14). The darkroom stands empty. |
| 10:08 | newsroom | Ashby crosses the newsroom. |
| 10:09 | darkroom | He lifts the wet plate off the rack and slides it into a plate holder from the shelf. |
| 10:11 | newsroom | He unpins the print from the board. |
| 10:12 | editorsOffice | He tears the print in three, drops one scrap in the wastepaper basket and folds the dummy over the holder. |
| 10:13 | composingRoom | He comes down the back stair behind the case racks and drops the second scrap in the box of spent type. |
| 10:13 to 10:18 | dispatchDock | Pruett is out by the hoist for air, against the rule that a foreman never leaves a running press. |
| 10:14 | pressHall | Ashby crosses behind the reels and lets the third scrap fall by the reel stand. |
| 10:15 | dispatchDock | He lifts the lid of the returns hamper and slides the holder inside. Pruett sees him. |
| 10:17, 10:18 | pressHall, composingRoom | He goes back the way he came. |
| 10:19 | editorsOffice | He is in the editor's chair with the dummy open. |
| 10:19 | composingRoom | Stroud locks page one again. |
| 10:20 | darkroom | Calloway, back since 10:15, turns to the rack and finds the plate gone. The print is gone from the board. |
| 10:21 | editorsOffice | Thorne comes up the back stair and finds Ashby where she left him. |

## 3. Suspects and the lie graph

| Suspect | Temperament | Says at first | Truth | Broken or opened by |
|---|---|---|---|---|
| `ashby` Clement Ashby, advertising manager (**culprit**) | steady | Lie: in the editor's office with the night editor from ten until half past; nowhere near the depot today. | Took the negative, tore the print, hid the holder in the returns hamper. He is in the photograph. | The office story: **only** Thorne's admission. The depot: the whole print, or Calloway's account of her plate. |
| `thorne` Augusta Thorne, night editor | yields to pressure | Withholds: "I was in my office with the edition." | Left Ashby alone at 10:05 and was at the stone until 10:20, re-setting the headline to name the alderman against the proprietor's standing order. | **Only** Stroud's admission, and it is **guarded**: rapport 2 as well. Her headline: the page one proof. |
| `stroud` Barnaby Stroud, head compositor | opens to warmth | Lie: made up page one alone; nobody has touched the forme since 9:50. | The night editor stood at the stone with him from 10:05 to 10:20. He covers for her. | The page schedule. |
| `calloway` Iris Calloway, staff photographer | yields to pressure | Lie: never left the darkroom while the plate dried. | In the newsroom telephone box from 10:05 to 10:15, offering a duplicate to a wire agency against her contract. | The trunk call docket. |
| `pruett` Ned Pruett, press foreman | opens to warmth | Lie: never left his press. | Stepped out on the dock for air at about a quarter past ten and saw Ashby at the returns hamper. | The foreman's mug on the sill by the hoist. What he saw is **guarded**. |

Every innocent has something to hide: Thorne defied the proprietor's standing order; Stroud is covering for her;
Calloway tried to sell the paper's picture; Pruett left a running press. Red herrings (innocents who lie):
Stroud, Calloway and Pruett. Thorne only withholds.

Ashby's stories:

| Memory | Says | Broken or opened by | Group |
|---|---|---|---|
| `ashby-whereabouts` | In Miss Thorne's office from ten until half past, and never left the room. | Thorne's admission only. | opportunity |
| `ashby-office` | She was at her desk the whole half hour. | Thorne's admission only. | opportunity |
| `ashby-depot` | Lunched in town, back by three, nowhere near the depot. | The whole print, or Calloway's admission. | motive |
| `ashby-darkroom` | Has not set foot in the darkroom in a year. | The kid gloves. | means |
| `ashby-dummy` | The dummy never left Miss Thorne's desk. | The advertising dummy. | means |
| `ashby-returns` | Cannot tell one hamper from another. | The returns ticket. | means |
| `ashby-hamper` | Would have told the editor if he knew where it was. | His own admission about the office, or Pruett's sighting. | none (names the hiding place) |

Guarded memories (3, of which 1 is required):

| Memory | Opens at | Needs | What it gives |
|---|---|---|---|
| `thorne-left` | rapport 2, pressing | Stroud's admission shown to her | **Required.** The only way into Ashby's office story. |
| `pruett-hamper` | rapport 3, warm | the foreman's mug shown to him | Ashby at the returns hamper at a quarter past ten, with a big folded sheet under his arm. A route to means. |
| `calloway-plate` | rapport 2, pressing | the trunk call docket shown to her | The third man on her plate is Ashby; she saw him at the depot. The second route to motive. |

The straight memories that make the route legible: Thorne ("the back stair runs from my office down to the
composing room, so that an editor can reach the stone without crossing the newsroom"), Stroud ("it comes down
behind my case racks, by the box of spent type; from there it's through the hatch to the press hall and out onto
the dock"; "from the stone you can't see the foot of that stair", "he knows this building better than the
reporters do, back stair and all") and Pruett ("composing room, press hall, dock: one floor, all in a row"; "a
man could walk behind the reels and I'd never know"). The memories that let the player recognise the man in the
print: Pruett ("the only man in the works who wears a flower to it; check motoring coat, pale gloves"), Thorne
("he came in at half past four in that check motoring coat, with a carnation in it") and Ashby himself.

Authored contradictions: Ashby's office stories against Thorne's admission; Thorne's "in my office" against
Stroud's admission; Ashby's "back by three" against Thorne, who saw him come in at half past four; his "nowhere
near the depot" against Calloway; his "one hamper from another" against Pruett.

## 4. Proof groups and routes

All three groups are needed.

| Group | Proofs | Route |
|---|---|---|
| opportunity | `ashby-whereabouts/admission`, `ashby-office/admission` | One route, chain depth 2: page schedule → Stroud → Face to Face, Stroud's statement to Thorne (pressing, rapport 2) → Face to Face, Thorne's statement to Ashby. Four questions. |
| means | `gloves`, `ashby-darkroom/admission`, `ashby-dummy/admission`, `ashby-returns/admission`, `pruett-hamper/admission` | The fixer-stained gloves found in his motoring coat, by themselves; or his admission about the gloves, the dummy or the returns hamper; or Pruett's sighting. |
| motive | `ashby-depot/admission`, `calloway-plate/admission` | The whole print shown to Ashby (one question, and all three pieces first); or Calloway, pressed, once the docket has been shown to her. |

The print by itself is in no group: it names no one. It proves motive only through what Ashby says when he is
shown it, which is the point of the mechanic (a piece cannot be shown to anybody).

Cheapest solution: 5 questions (1 with Stroud, 2 with Thorne, 2 with Ashby). Par is 22. The walkthrough uses 14:
two with Stroud, three with Thorne (one of them the confrontation), three with Ashby (one of them the
confrontation), three with Calloway and three with Pruett.

Measured row (`scripts/build_cases.py --report`): difficulty 4, suspects 5, rooms 6, genuine 9, decoys 2, red
herrings 3, chain depth 2 (one deep group), questions 8, groups 3 of 3, tell off, tutorial no, par 22, guarded 3
(1 required), concealed 3, free clock conflicts 1. No target was moved. Par was set this round: 22 sits between
case 4 (20, four suspects) and case 5 (24, five suspects and seven questions each), and is well above 1.25 times
the cheapest solution.

The one free clock conflict is Calloway "in the darkroom from nine until twenty past ten" against the trunk call
docket's 10:06 to 10:14 in the newsroom. No other item carries whereabouts, so Stroud's, Thorne's, Pruett's and
Ashby's stories show no mark until somebody admits something.

## 5. The torn item

`depot-print`, "Depot photograph": the only print, torn in three. It is one item of the nine.

| Piece | Title | Room | Concealed in | Fragment |
|---|---|---|---|---|
| `print-piece-a` | Print scrap: two men | editorsOffice (the wastepaper basket) | | Two men in overcoats shake hands in front of a brick doorway. The tear runs through the shoulder of the man on the right. |
| `print-piece-b` | Print scrap: a motor car | composingRoom | `spentTypeBox`: the box of spent type at the foot of the back stair | The bonnet and front door of a motor car, and on the handle a hand in a pale glove. The arm is torn off at a cuff of check cloth. |
| `print-piece-c` | Print scrap: a turned head | pressHall (by the reel stand) | | The head and shoulders of a tall man, turned away from the camera, with a flower in his buttonhole. |

Whole: "The three scraps fit along their tears: a contact print of this afternoon's plate. Before the new tram
depot the alderman and the contractor shake hands. Behind them a tall man in a check motoring coat, a flower in
his buttonhole, holds the door of the contractor's motor car in a pale gloved hand, his face half turned from the
camera." It names no one. A test (`theLudgatePrintIsThreeScrapsThatNameNoOne`) holds every fragment and the whole
to that.

Each fragment shows part of the scene and proves nothing alone. Shown whole to Ashby, it breaks "nowhere near the
depot". The piece order in the file (a, b, c) is the order of his walk.

## 6. Staging

| Item | Kind | Room | Concealed in | Suggested form |
|---|---|---|---|---|
| `drying-rack` Drying rack | genuine | darkroom | | bespoke: a bar of five spring clips over the sink, four with plates, the fifth closed and empty; a shelf of wooden plate holders with one gap |
| `depot-print` Depot photograph | genuine, torn | (pieces, section 5) | (piece b) | `photo`, in three torn thirds |
| `page-schedule` Page schedule | genuine | composingRoom | | `clipboard`, on the stone |
| `stone-proof` Page one proof | genuine | editorsOffice | `editorsDrawer`: the top drawer of the night editor's desk | `memo`, folded small |
| `trunk-docket` Trunk call docket | genuine | newsroom | | `ticket`, on the shelf of the telephone box |
| `foreman-mug` Foreman's mug | genuine | dispatchDock | | bespoke: an enamel mug on the sill by the hoist |
| `gloves` Kid gloves | genuine | newsroom | `motoringCoat`: the pocket of the check motoring coat on the coat stand | bespoke: a pair of pale gloves, the right fingertips brown |
| `ad-dummy` Advertising dummy | genuine | editorsOffice | | `ledger` or bespoke: a large sheet of pasted pages, open on the desk, creased across the middle |
| `returns-ticket` Returns ticket | genuine | dispatchDock | | `label`, wired to the returns hamper |
| `ad-contract` Advertising contract | decoy | newsroom | | `envelope`, on the advertising desk |
| `newsprint-scrap` Scrap of newsprint | decoy | pressHall | | bespoke: a blank scrap under the folder |

Concealed: three, of which one is a piece (`gloves`, `stone-proof`, `print-piece-b`). In the staging a concealed
piece is listed in `concealed` and `containers` under its own piece ID, beside the concealed items; `pieceRooms`
gives the room of every piece.

Prize: the Ludgate negative, a half-plate glass negative in a wooden plate holder. Home: the fifth clip of the
drying rack in the darkroom (`darkroom`). Hidden: the returns hamper on the dispatch dock, under the unsold
copies (`dispatchDock`, container `returnsHamper`). The drying rack is both an item and the prize's home, as the
travelling case is in case 6. `returns-ticket` hangs on the outside of the hamper; the hamper itself opens only
in the reveal.

The blank scrap of newsprint is a decoy on purpose: it lies in the same room as the third piece and looks like a
fourth. It is a whole item, not a piece, and it reads as blank.

## 7. Figures

Build, coat and hair differ across the five. Suggested looks:

| Suspect | Stands in | Build | Coat | Hair | Accessory | Hand prop | Habit |
|---|---|---|---|---|---|---|---|
| `ashby` | newsroom, by the board where the print was pinned | tall, 1.04 | `coat4` | slick | shirtAndBowTie | none | bowTie |
| `thorne` | editorsOffice, behind her desk | slight, 0.97 | `coat3` | bun | collarAndGlasses | clipboard | checkWatch |
| `stroud` | composingRoom, at the stone | stout | `coat5` | bald | apron | tray | wringHands |
| `calloway` | darkroom, by the drying rack | short, 0.94 | `coat8` | bob | scarf | none | smoothHair |
| `pruett` | pressHall, at the folder end of the press | broad, 1.02 | `coat2` | flatCap | beltAndKeys | none | keys |

Ashby stands in his shirt and bow tie: his check motoring coat hangs on the newsroom coat stand with a carnation
in its buttonhole and the gloves in its pocket, and it must read as the coat in the print. A flower on his own
lapel as well would be right. Pruett's hand is empty: his mug is on the dock, and a mug in his hand would
give it away. Stroud's tray is a galley.

## 8. Notes for the diorama

- **Silhouette.** One wide wing, two storeys of three, cut through its long side. Upper, left to right:
  `editorsOffice` (study; glass-walled, so the newsroom can be seen through it), `newsroom` (hall), `darkroom`
  (vault). Lower: `composingRoom` (service), `pressHall` (machinery), `dispatchDock` (outdoors). The room IDs are
  binding.
- **The back stair.** A narrow stair from the back of the editor's office down to the composing room, arriving
  behind a row of tall case racks that hide it from the stone. The box of spent type stands at its foot. It is
  the one thing in the building the story cannot do without, so it should be visible in the cut.
- **The hatch and the dock doors.** A hatch between the composing room and the press hall (formes go through
  it), and wide doors from the press hall onto the dock: composing room, press hall and dock read as one floor
  in a row.
- **The turning press.** A rotary press that turns, with a reel stand at the dock end and a folder at the
  composing room end. Pruett stands at the folder with his back to the reels. The third scrap lies by the reel
  stand; the blank scrap of newsprint lies under the folder.
- **Type cases and the stone.** Case racks, a flat imposing stone with the forme of page one on it (a hole six
  inches by four where the block should go), and the schedule on a clip beside it.
- **The glass office.** Glazed partitions, a desk with a top drawer that opens (`editorsDrawer`), the dummy open
  on the desk, a wastepaper basket (open-topped: the first scrap is found in it, not concealed), the
  proprietor's standing order framed on the wall.
- **The newsroom.** News desks, the pinboard with four empty pins, a telephone box with a door that shuts, the
  advertising desk, and a coat stand with the check motoring coat (`motoringCoat`).
- **The red darkroom.** Lit by a red safelight, not a dark room in the sense of D26: it is lit from the first
  second. A sink, a bench, the drying rack, the shelf of plate holders. Its door opens onto the newsroom, three
  steps from the telephone box.
- **The dock.** Outdoors, at night: bundles of papers, a hoist with a sill beside it (the mug), the morning van
  backed up to the dock, and the returns hamper with its ticket (`returnsHamper`).
- **Things that open.** `editorsDrawer` (editorsOffice), `motoringCoat` (newsroom), `spentTypeBox`
  (composingRoom), `returnsHamper` (dispatchDock; the prize's hiding place).
- **No dark rooms.** Nothing here asks for D26.

## 9. Rooms that should adjoin

`RoomAdjacency` pairs suspects whose rooms touch, and each pair can be overheard twice. In a grid of two storeys
by three, five pairs follow from where the five stand:

| Rooms | Pair | Topics they share |
|---|---|---|
| `editorsOffice` above `composingRoom` | Thorne and Stroud | Where they were, the glass negative, the depot picture, the stone and page one, the standing order, the back stair, the people of the Works |
| `composingRoom` beside `pressHall` | Stroud and Pruett | Where they were, the glass negative, the back stair, the press, the people of the Works |
| `newsroom` beside `darkroom` | Ashby and Calloway | Where they were, the glass negative, the depot picture, the darkroom, the coat and the gloves, tonight's edition, the people of the Works |
| `editorsOffice` beside `newsroom` | Thorne and Ashby | Where they were, the glass negative, the depot picture, the darkroom, the advertising dummy, the standing order, tonight's edition, the people of the Works |
| `newsroom` above `pressHall` | Ashby and Pruett | Where they were, the glass negative, the dispatch dock, the coat and the gloves, tonight's edition, the people of the Works |

The first three should adjoin: Thorne and Stroud share the secret the case turns on, and the back stair joins
their rooms; Stroud and Pruett are the lower floor; Ashby and Calloway share the darkroom door. Each speaker uses
only their own memory in its current state, so no pair gives anything away early.

Five pairs is a lot of whispering for one case (case 6 has two). If the count is to come down, drop **Ashby and
Pruett** first (a deeper slab over the press hall, which wants the height anyway), then **Thorne and Ashby**
(the glass partition set back behind a corridor). What must not happen: `editorsOffice` must not touch
`darkroom`, and `composingRoom` must not touch `dispatchDock`. The story needs the newsroom between the office
and the darkroom, and the press hall between the composing room and the dock.

## 10. What the on-screen side of torn evidence will need from the case

All of it is in the two generated files already.

- **Per piece**: its ID, a short title and a fragment (`Evidence.pieces` in the case file); its room
  (`staging.pieceRooms`); and, for a concealed piece, its container and the container's description
  (`staging.containers` and `staging.concealed`, keyed by the piece ID). In this case one piece of three is
  concealed.
- **Per torn item**: its whole title and detail, shown only once every piece is found, and the order of its
  pieces. `GameState` answers `isTorn`, `pieces(of:)`, `missingPieces(of:)`, `hasFound(_:)`, `item(of:)` and
  `foundPieces` (in the order found), and `collect(piece:)` returns a `PieceFind` whose `whole` is the notebook
  entry when the piece was the last.
- **The Pieces strip** (D33) reads `foundPieces` and each piece's title and fragment from the case file. A piece
  has no notebook entry and no UUID: there is nothing to drag onto a suspect, into a comparison or into an
  accusation, by construction.
- **The evidence count** on the scene needs no change: it counts notebook entries against `caseFile.evidence`,
  so the print counts once, when it is whole (9 genuine and 2 decoys here, 11 on the chip).
- **Three props, not one.** The diorama needs a placement per piece: a glint and a tap target each, in three
  rooms, one of them inside a container. `EvidencePlacement` is keyed by `EvidenceID` today; it needs a piece
  form of itself, or a piece ID beside the evidence ID. The item `depot-print` has no prop of its own.
- **Taking.** The scene's take action must call `collect(piece:)` for a piece. `GameState.collect(_:)` refuses a
  torn item and refuses a piece's ID, so a wrong call adds nothing.
- **The moment of joining.** `PieceFind.whole` is the hook for the animation and the line "the pieces fit".
- **Hints, the planner, the walkthrough console.** See section 12.
- **Saves.** Found pieces are in `GameState` and therefore in the save. Opened containers are kept as before
  (`SavedGame.opened`), which covers `spentTypeBox`.

## 11. Torn evidence in the engine, as built

**Case file.** `Evidence` gains `pieces: [EvidencePiece]?`. An `EvidencePiece` has an `id` (`PieceID`), a `title`
and a `detail`. The field is absent from every file without a torn item; the generator leaves it out, the
decoder reads its absence as nil and the encoder writes nothing for nil, so the six earlier files decode and
encode to what they were (`bundledFilesDecodeAndEncodeUnchanged`) and their generated JSON did not change by a
byte (`scripts/build_cases.py --check`).

**State.** `GameState` keeps two optional values: the case's torn items with their piece IDs, taken from the
case file when the game starts, and the pieces found so far, in the order found. Both are absent from the saved
state of a case with no torn item, so those saves are written exactly as before, and a save made before this
change loads with no pieces found.

- `collect(piece:)` records a piece and returns a `PieceFind`. Taking the last piece of an item adds the whole
  item to the notebook exactly as `collect(_:)` adds any item, and returns that entry in `whole`. Taking a piece
  twice, or a piece of nothing, returns nil and changes nothing.
- `collect(_:)` refuses a torn item, and refuses an ID that is a piece's. A torn item marked as in hand at the
  start is left out of the starting notebook (the validator rejects such a file anyway).
- A found piece is not a notebook entry, and `NotebookEntry.Content` has no new case.

One consequence to know: the state learns which items are torn when the game starts. A case that **gains** a
torn item must raise its `meta.revision`, which discards its saves, as any change to a case's IDs already
requires.

**Rules that follow.** Only whole items are entries, so a piece cannot be presented, compared or cited. The tests
show it three ways: the notebook holds nothing for a found piece; a piece's ID shown to the suspect it would open
changes nothing; a piece's ID cited by hand proves no group. `Scoring` counts the item once, found only when
whole. The Evening Clock reads a torn item's whereabouts only when it is whole.

**Validator.** `CaseValidator.checkTorn`: two to four pieces; piece IDs unique in the case and distinct from
evidence IDs; a decoy is never torn; at most two torn items; a torn item is never available at the start; every
piece has a title and its own fragment, no two fragments of an item are the same, and no fragment contains the
whole item's detail. A proof that names a piece is an unknown-evidence error, as before. Fragments go through
the vocabulary rules. Finding stays free: for reachability, the cheapest solution and the measured row, a
discoverable torn item counts as whole from the first second (`CaseValidator.reachable` strips the pieces from
the copy it measures).

**Authoring.** `torn(id, title, detail, [piece(id, title, fragment), ...])` in a case module. `staging` takes
`piece_rooms={pieceID: room}` and accepts a piece ID in `concealed`. The lints mirror the validator and add the
staging rules: every piece has a room and nothing else does, the pieces of one item lie in different rooms, a
torn item is never concealed itself, and (the stopgap) `evidenceRooms` lists a torn item under the room of its
last piece. The walkthrough takes pieces by ID with `take(...)`; taking the torn item itself is a lint error.
`CaseCatalogTests.stagingPlacesEveryPieceOfATornItem` is the binding copy of the staging rules.

## 12. The stopgap, and what replaces it

`Engine/SolutionPlanner.swift` and `Engine/Monologue/**` were not touched this round. They still see a torn item
as one item, found in one room.

- **In the staging**, `evidenceRooms` lists `depot-print` under `pressHall`, the room of its last piece, so the
  planner has a room for it. The lint and the catalog test hold that line.
- **The planner** therefore emits one step, `search(room: "pressHall")`, for the print. Its cost and the
  validator's cheapest solution are right (finding is free); its steps are one find where the player makes three.
- **The Sergeant** (`HintRoute`) emits `search(depot-print)` and would say "search the press hall", which finds
  one piece of three.
- **The test-side players** take every piece when they are asked to take a torn item: `EngineHarness.take(_:)`
  in `AlibiTests/Catalog/CatalogHarness.swift` (used by the plan executor) and `SergeantDriver`, both through
  `GameState.collectWhole(_:)` in `AlibiTests/Engine/TornEvidenceSupport.swift`. The helper is test code; the
  app has no way to take a torn item in one step.

What replaces it, in the round that builds the diorama:

1. `PlanStep` gains a way to name a piece's room and container (one `search` or `open` per piece), and
   `SolutionPlanner.plan` takes the piece rooms and containers beside the item rooms. `evidenceRooms` then stops
   listing the torn item, and the lint and test line that require it are removed.
2. `HintRoute` gains a step for a piece, and the Sergeant's words for it ("there is more of that photograph to
   find" as a nudge; the room as a direction; the piece's title as an answer). A torn item with pieces missing is
   not "found" for the purposes of a hint.
3. `CatalogPlayer.execute` and `SergeantDriver` take the piece each step names; `collectWhole` is deleted.
4. `Alibi/UI/Shell/ShellWalkthrough.swift` (the walkthrough console) learns that a `take` move may name a piece.
   It already opens `staging.containers[id]` for the ID it is given, which is right for `print-piece-b`.

## 13. What the diorama author must extend

Catalog:

- `Alibi/Scene/Kit/Diorama/DioramaCatalog.swift`: add `"ludgate-negative"` to `caseIDs` and to `spec(for:)`.
- New files, by the pattern of the other cases: `Scene/Dioramas/LudgateNegative.swift`,
  `Scene/Kit/Props/LudgateNegativeProps.swift`, `Scene/Kit/Envelopes/LudgateNegativeEnvelope.swift`,
  `Scene/Kit/Palette+LudgateNegative.swift`, `AlibiTests/Dioramas/LudgateNegativeTests.swift`.
- A placement for each of the three pieces (section 10).

Tests whose lists were left alone this round because they need a playable case:

- `AlibiTests/Core/SaveResumeWalkthroughTests.swift`: `cases`.
- `AlibiTests/UI/UIFixtures.swift`: `campaignIDs`. With it, the tests that treat case 6 as the last card:
  `FrontDeskTests` (`browse(by: 9)` ends on `fairweather-cup`; `nextCase(after: "fairweather-cup")` is nil) and
  `CaseCardsTests` (card numbers 1 to 6, the lock lines).
- `AlibiTests/Scene/**` and `AlibiTests/Dioramas/**`: whatever lists every diorama.

Already extended this round (they need only the bundled file): `CaseCatalogTests.campaign`,
`CampaignContractTests.campaign` and its orders, the order list and `nextCase` in `SaveStoreTests.swift`, the two
lists in `HeadlineTests` and a test that the masthead is *The Ludgate Dispatch*, and `SergeantCases.ids`.

Things in the app that become visible once case 7 is playable:

- `CaseSelectView` and the store screenshots will want a seventh card.
- `GameStore.collect` calls `GameState.collect(_:)`, which refuses the print. Until the scene takes pieces, the
  print cannot be collected in the app at all, and with it neither the motive's first route nor three stars.

One name to know about: "Calloway" is the photographer's surname here, as the brief sets it. No suspect in cases
1 to 6 has it, but case 4 has a company called Calloway Nurseries.
