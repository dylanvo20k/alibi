# DIO-fairweather: The Fairweather Cup diorama

The diorama of case 6 (docs/DECISIONS.md D15 to D18, D25; `docs/specs/CASE-fairweather-cup.md` sections 5 to 10).
Builds on KIT's builder, evidence forms, parametric figures and openings (docs/specs/KIT.md). Room IDs, suspects,
evidence rooms, the concealed items and the prize come from content (`Resources/Cases/fairweather-cup.json`,
`Resources/Walkthroughs/fairweather-cup-walkthrough.json`) and are used verbatim.

Gull Rock Light in a storm, cut through from the front. A white tower, four rooms high, with a gallery rail and
a glazed lantern under a lead cupola; a slate-roofed kitchen and a tarred boathouse at its foot; the slip running
out of the boathouse into a block of sea at the seaward end of the plinth; rain. It is the game's first tall
diorama. Theme `lighthouse`: cold whites, sea green-black, one warm lamp colour.

## 1. Files (all owned by DIO-fairweather)

| File | Contents |
|---|---|
| `Alibi/Scene/Dioramas/FairweatherCup.swift` | `DioramaCatalog.fairweatherCup()` and `FairweatherCupDiorama`: the wing, six rooms, figures, evidence, prize, anchors, `darkRooms`. |
| `Alibi/Scene/Kit/Props/FairweatherCupProps.swift` | `FairweatherCupProps`: the station's props, the four openings' moving parts, the six bespoke items, the prize. |
| `Alibi/Scene/Kit/Envelopes/FairweatherCupEnvelope.swift` | `FairweatherCupEnvelope`: the tower's skin, gallery, lantern, cupola, optic and beam, the low roofs, sea, rock, rain, the façade. |
| `Alibi/Scene/Kit/Palette+FairweatherCup.swift` | `Palette.lighthouseRow`. |
| `Alibi/Scene/Stage/Plugins/BeaconPlugin.swift` | Turns the beam; stands still under Reduce Motion. |
| `AlibiTests/Dioramas/FairweatherCupTests.swift` | Spec, grid, adjacency, content, layout, invariants, modules, budgets, theme, shots, beacon and façade tests. |

Shared files changed for this diorama: `DioramaCatalog` (the case is listed), `Blueprint.swift` (`PaletteTheme.lighthouse`),
`Palette.swift` (its row), `DioramaBuilder` (the envelope rule, section 2), `StagePlugin.swift` (the beacon joins the
plugin list).

## 2. The grid and the envelope (one wing, `gullRock`)

```
                      ( cupola )
                    [ Lantern Room ]    storey 3 (floor 9 m), gallery round it
                    [  Watch Room  ]    storey 2 (floor 6 m)
                    [   Quarters   ]    storey 1 (floor 3 m)
 [ Boathouse ][ Kitchen ][ Lamp Store ] storey 0
  ~ sea ~
```

Columns 3.6, 3.2 and 3.4 m (10.2 m wide), four storeys of 3 m (12 m tall); origin x -5.1 so the wing is centred
on x 0. Interiors: 3.375, 3.05 and 3.175 m. The boathouse and the kitchen have one storey; only the tower column
has four.

**Decision D25, as built.** A wing fits the wide envelope (13 x 7 x 5.5 m) or the tall one (11 x 12.5 x 5.5 m).
`DioramaBuilder.envelope(for:)` returns the wide envelope when the grid fits it, else the tall one when the grid
also has at most three columns and a storey of 2.6 m or more, else nil; a wing with no envelope is a structural
problem and does not build. `DioramaBudgetTests` asserts the rule for every catalog diorama, holds the first five
(and the kit fixture) to the wide envelope by name, and checks each built wing's bounds against its own envelope.
Node, draw, triangle, material and light budgets are unchanged.

This wing uses 3 m storeys, not 2.6 m: the room shell (`RoomBuilder.height`) is 2.8 m everywhere, and four of
those with their slabs are 12 m, inside the 12.5 m limit. A storey under 3 m is allowed by the rule but cannot be
built until the shell's height follows the storey.

**Adjacency** (`RoomAdjacency`): lantern room over watch room over quarters over lamp store, lamp store beside
kitchen, kitchen beside boathouse. The kitchen and the quarters meet only at a corner. Suspects in touching
rooms: Marrow with Fane (watch room over quarters) and Calder with Tolley (kitchen beside boathouse), and no
other pair.

## 3. Rooms

| Room | Cell | Dressing | Lamp | Figure | Evidence |
|---|---|---|---|---|---|
| Lantern Room (`lanternRoom`) | c2 s3 | Lens pedestal with the drum lens in its cage, the standby burner (pressure tank, pump, gauge, feed pipe), lattice glazing on three sides, the hatch with its kerb and rail | Hand lantern on a hook, back wall | none | `heaving-line` (bespoke coil with a gilt weight), a decoy |
| Watch Room (`watchRoom`) | c2 s2 | Table, keeper's desk with pigeonholes and charts under the seaward window, stool, barometer, long glass on a tripod, ladder | Desk lamp | Silas Marrow | `travelling-case` (bespoke oak case, open and empty; the prize's home), `watch-log` (register) |
| Quarters (`quarters`) | c2 s1 | Two-tier bunks end-on (the top one unslept in, blanket folded square), the Commodore's cot, the keepers' dry oilskins on pegs, cabin trunk, valise, hat box, ladder | Sconce on the back wall | Commodore Fane | `fuse-link` (bespoke) in the instrument case on the trunk, `rider` (envelope), a decoy |
| Lamp Store (`lampStore`) | c2 s0 | Switchboard on the back wall with its door open and one fuse carrier gone, store shelves, counter, generating set, oil drum, ladder; doorway to the kitchen | Hand lantern on a hook, beside the switchboard | none | `store-ledger` (ledger) on the counter, `switchboard` (bespoke cut-out, thrown open) on the board's ledge |
| Kitchen (`kitchen`) | c1 s0 | Range with its barred firebox door and its flue to the chimney, the wet Commission oilskin on its peg with a puddle under it, table with the engineer's readings, stool, plate shelf, coal scuttle, window; the door to the boathouse, open flat against the wall | Pendant over the table | Ines Calder | `key-tag` (key tag) in the oilskin's pocket, `report` (bespoke typed sheaf) in the satchel under the table |
| Boathouse (`boathouse`) | c0 s0 | Open at its seaward end; the slip with the tender hauled out and chocked (canvas patch on her port bow, oars shipped), the winch with its handle shipped, the lifebuoy locker with a buoy on the wall above it, oars on brackets, rope, a keeper's shuttered lantern on the boards | Hand lantern on a hook, back wall | Wynn Tolley | `winch-tally` (bespoke slate) on the winch |

Every tower room below the lantern has a ladder in its back right corner and a sash window in the outer wall;
the watch room has a second window on the sea.

**Dark rooms (D26).** `FairweatherCupDiorama.darkRooms` is `[lanternRoom, lampStore, boathouse]`, and the spec
passes it on (`DioramaSpec.darkRooms`, `docs/features/dark-rooms.md`); the geometry is built as if fully lit. Each of the three has the hand
lantern (`FairweatherCupProps.handLantern`) on a hook on its back wall, 1.7 to 1.8 m up and clear of everything in
front of it, as its room lamp. Tolley stands in a dark room: his own shuttered lantern is on the boards at his
feet, with a slit of light.

## 4. Containers and the prize

- `oilskinPocket`, "the pocket of the wet oilskin": a hollow, stiff coat on the kitchen's back wall beside the
  range (darker hem, the Commission's badge, a sou'wester on the peg). Its big patch pocket is hinged at its
  bottom edge and falls forward 96 degrees; the key lies on a ledge inside.
- `surveySatchel`, "the survey satchel": standing on the floor under the front edge of the kitchen table, with a
  low front. The flap lifts 150 degrees over the back; the report stands in the satchel and shows above the
  front.
- `instrumentCase`, "the Commission instrument case": on the cabin trunk in the quarters. The tray is the shallow
  half and the lid the deep one, so what lies on the lining is in view as soon as the lid is up (108 degrees).
- `buoyLocker`, "the lifebuoy locker, under the buoys": a low oak chest on the boathouse's back wall with two
  buoys in it. It hides only the prize, so it is no tap target (KIT's rule); its lid lifts 100 degrees in the
  reveal and the cup rises clear of it.
- Prize: the Fairweather Cup, a two-handled cup on a stepped foot with a racing yacht on its lid. Its silver is
  the theme's grey; rim, handles and yacht are gilt. Home: standing on the baize of the travelling case on the
  watch room table (`PrizeSpec.home` is set so the stage's `onDisplay` offset lands its foot on the baize). The
  travelling case is both an item and the prize's home, as the display case is in case 1.

The satchel's flap, the instrument case's lid, the locker's lid and the oilskin's pocket are one material each,
so each costs one draw. The pocket's piping and button stand proud of the patch and read by their relief.

**The hero spot.** The watch room is not the top storey, and the hero spot hangs 2.5 m over the prize's home,
which is inside the lantern room. The lantern room's floor therefore has a hatch (0.72 m square) straight over
the travelling case, and the spot shines down through it. `FairweatherCupTests` casts the spot's cone against
every static mesh.

## 5. Figures (`FigureLook`)

| Suspect | Build | Height | Coat | Skin | Hair | Accessory | Hand prop | Habit |
|---|---|---|---|---|---|---|---|---|
| calder (lighting engineer) | tall | 1.02 | coat8 | mid | bun | collarAndGlasses | clipboard | glasses |
| marrow (head keeper) | broad | 1.00 | coat1 | light | peakedCap | beltAndKeys | lantern | keys |
| tolley (assistant keeper) | slight | 0.95 | coat2 | deep | curls | scarf | none | wringHands |
| fane (regatta chairman) | stout | 1.04 | coat6 | light | slick | shirtAndBowTie | rolledChart | bowTie |

All builds, coats, hairs, accessories and habits differ; every coat keeps 3:1 against the sea-green wall.
Tolley's hand is empty.

## 6. Theme `lighthouse`

| Slot | Value | Role |
|---|---|---|
| night | `070D10` | storm-black sky |
| slateDeep | `111B1E` | wet black rock, tarred boards, iron |
| slate | `1B403D` | sea green: painted walls, the sea, the kitchen's slates |
| slateLight | `A9BBB8` | weathered grey paint: rails, glazing bars, the cupola's lead, the cup's silver, the rain |
| plywood | `E6ECE8` | whitewash: the tower's skin and every cut edge |
| walnut | `5A4A3B` | salt-grey oak |
| velvet | `2B4A6B` | storm-blue serge and oilskin |
| lampWarm | `FFB454` | paraffin light, the one warm colour |
| moon | `9DB7C9` | cold light through the rain |

Floor < wall < trim in luminance, steps over 1.15 and 1.3. The walls stay dark so the coats read; the tower is
white where a lighthouse is white, on the outside: its cladding and its cut edges use the whitewash slot. Brass
stays reserved: nothing in the dressing or the envelope is brass.

## 7. Envelope

- **The tower's skin**: 0.1 m of whitewash outside the tower's landward wall, its back, and its seaward wall
  from the kitchen roof up, with the rooms' windows cut in it; a grey base course and string courses.
- **The gallery** at the lantern's floor, on three sides: a grey deck on white brackets, a rail of stanchions
  and two rails, and the grey line made fast to the seaward rail and hanging down the tower's side.
- **The lantern**: glass in its three panes, a roof plate with a cornice, the lead cupola with its ball vent
  and rod (top at about 13.7 m).
- **The optic and the beam.** The drum lens and its cage stand on the pedestal's table and do not move (a drum
  looks the same from every side). The beam is one node, `building.beacon`, on the tower's axis: the rain it
  catches, about 180 lit streaks outside the lantern's glass, thick near the tower and thinning out to sea, with
  the burner's mantle at the root; all emissive, one draw. It has no skin, because a lit transparent cone reads
  as a brown solid. It is authored out to sea (-x) over the low roofs, so it lies inside the model's width and
  does not change what the wide shots frame.
  `BeaconPlugin` turns it about its vertical axis, once in 14 seconds. With Reduce Motion it stands in the
  authored pose; while the stage is frozen (a pause, a screenshot) it stops where it is.
- **The low roofs**: sea-green slates over the kitchen with the range's whitewashed chimney; tarred boards with
  battens over the boathouse, carried at the open end on two posts and a beam, the slip door slid back. Both
  roofs are dark and stop 1.2 m short of the open front (`roofCut`), with a whitewashed cut face: the selection
  spot hangs above and in front of the figure it lights and casts no shadow, so a roof over the front of a
  ground-floor room caught a white disc of it. Calder stands far enough forward for the spot to fall into the
  kitchen.
- **Sea and rock**: a block of sea 1.75 m beyond the wing's seaward end, from the plinth's base to just under
  the boathouse floor, with swells, foam and spray; the slip's stone ramp and rails run down into it. Tumbled
  black rock either side of the slip, along the back and round the tower's foot.
- **Rain**: about 160 slanted streaks over the low roofs, behind the station and over the sea; never in front of
  the open side. They are merged into the grey batch.
- **Façade (SF6)**: two panels authored closed with their origins on the hinge lines, as `FacadePlugin` expects:
  the low front of the boathouse and the kitchen, hinged at the seaward end, and the tower's front, hinged at
  the tower's landward edge. The tower's two windows and the lantern are openings in its panel, barred like
  sashes: what shows through them is the lit rooms behind, not glowing panes of the façade's own. Two draws,
  under 300 triangles.
- No wing proxy: one wing.

## 8. Anchors (SF5)

Every room exports `figure` (clear floor, at least 0.3 m inside the walls) and `evidence0...` on their supports;
`watchRoom` adds `prize` (the baize of the travelling case), `boathouse` adds `hide` (the locker), `kitchen` adds
`hide` (the satchel). Module test: each anchor lies in its room's interior, a ray down from it lands on a static
surface within 2 cm, and each `figure` anchor is clear floor.

## 9. Budgets (PLAN-GAME 4.5, single wing: the visible row applies to the whole blueprint)

At most 350 nodes, 150 draws, 60,000 triangles, 20 materials, 10 lights (2 shadowed). Measured values are in
section 12.

## 10. Tests (`AlibiTests/Dioramas/FairweatherCupTests.swift`)

1. Spec: no structural problems; the case is listed and has a diorama; room IDs equal `meta.audio.rooms` keys
   and the staging rooms; reading order; one lamp per room; the plinth title is the case's location.
2. Grid: the wing is tall and keeps the tall rule; each room is in its cell; adjacency is exactly the five
   touching pairs, and the suspects who can be overheard are exactly Marrow with Fane and Calder with Tolley.
3. Content: every suspect has one figure in its room and the four differ; every item is placed once, in its
   staging room; concealed items sit in openings whose IDs and names match staging; open containers show what
   they hide, and nothing else in the room stands in the way; the prize's home, hiding room and container match
   staging; the case validates with the scene's items and the walkthrough's takes are all discoverable.
4. Layout: boxes inside rooms, rooms apart, guest spots on clear floor beside each figure.
5. Invariants: brass only on evidence, prize and lettering; every item shows brass and a second material in at
   most three draws; nothing floats or sinks; tap volumes cover their art and stay apart; geometry well formed and
   from the palette; no system text, sphere or rounded box.
6. Lights: one lamp a room, ten lights; the hero spot reaches the travelling case through the hatch; each dark
   room's lamp is the hand lantern, at a height a player looks at, with nothing in front of it.
7. Silhouette: the tower far above the low roofs, the gallery beyond the skin, the sea beyond the seaward end;
   what the wide shots frame is taller than it is wide.
8. Beacon: one node on the tower's axis, one emissive draw, inside the model's width; the plugin turns it, stops
   on a frozen stage and stands still under Reduce Motion.
9. Room modules (section 8). Budgets (section 9), build under 300 ms of processor time (D29), deterministic.
10. Theme: themed slots only, value steps, coats' contrast, one warm slot, white skin, distinct from the others.
11. Shots: close-ups clear the ceiling; on the Duo's outer display and two phone aspects every target is on
    screen and at least 44 pt in the overview and the whole model is in frame; in viewports wider than they are
    tall every room is itself a 44 pt target (D25; also in `ShotPlannerKitTests` for any tall wing).
12. Close-ups: no wall or furniture stands between the camera and a suspect's head, chest or shoulders, and no
    item's close-up looks through a suspect, at four aspects and three sheet heights.
13. Face to Face: the leaps between the kitchen or the boathouse and the watch room exist and stay inside the
    longest leap; every leap in the five wide dioramas keeps its curve.
14. Façade: two panels authored closed, hinged at the outer edges, one draw each, under 300 triangles.
15. The two close-up checks of item 12 are themselves checked: a wall put in front of the Commodore, the
    Commodore put back against the outer wall, and the Commodore put on the line to the rider are each caught.

## 11. Shots

`ShotPlanner` is unchanged: the tall wing passes the existing framing tests and the new D25 test as it is, so
the other five cases' shots are the same by construction. The new test in `ShotPlannerKitTests` covers every
catalog diorama that has a tall wing.

### Close-ups

Three things were moved after looking at the close-ups, and should stay where they are:

- Nobody stands on the line from the front to an item. The rider lies on the left half of the cot and the
  Commodore stands to the right of it; before that the rider's close-up looked out of the Commodore's head.
- Nothing hangs in the room where a close-up's camera backs up to: the quarters' lamp is a sconce on the wall,
  and the yard door stands open flat against the partition.
- Nothing tall stands between the front and something on the back wall: the engine's exhaust runs to the side
  wall at 1.3 m, clear of the switchboard.

## 12. Measurements

Built on the simulator test host: 222 nodes, 146 draws, 47,164 triangles, 17 materials, 10 lights (moon and hero
shadowed). The single wing is always active, so these are also the visible-at-once figures (budget 350, 150,
60,000, 20, 10). Draws were 160 in the first build. To fit: the satchel's flap and the two lids are one material
each, the boathouse uses no serge (the tender's sheer strake and the buoy's bands are sea green), the slate's
tally is gilt like its frame, the rain is merged into the grey batch, the lens and its cage are static, the beam
is one emissive mesh, and the seaward façade panel has no lit windows.

Three more draws went in the sky and wide-shots pass (149 to 146): the oilskin's pocket lost its grey piping's
own material; the tower's façade panel lost its glowing panes for openings onto the lit rooms; the range lost
the glow at its firebox door, which the engineer hides in the overview. Four draws are left.

What the 146 is made of: 56 are the four figures, 39 the six rooms (six materials each from the shell and the
room's plaque, and three more: serge in the quarters and in the kitchen, the slit of the keeper's lantern in the
boathouse), 21 the ten items, 12 the six lamps, 6 the envelope and its beam, 4 the openings, 2 the façade, 2 the
prize, 2 the plinth, 2 the sky. Nothing more can be merged without touching something a statement relies
on (the green baize, the porcelain fuse link, the slate, the keepers' lanterns) or a figure's look.

The two draws of the sky are the stars and the moon disc, which the blueprint of every case carries. Gull Rock
Light stands in a storm (decision D36): the stage draws neither, and one mesh of cloud in their place, so
what is drawn is 145. The count above would fall to 144 if the builder gave the storm its sky in the tree.

The wing's grid is 10.2 x 12 m; its built bounds are 10.32 x 12.0 x 5.08 m (tall envelope 11 x 12.5 x 5.5 m).
What the wide shots frame, with the plinth, the sea, the gallery, the cupola and the beam, is 12.67 m wide,
14.51 m tall and 6.27 m deep. A build takes about 0.17 s of processor time in a Debug build on the simulator
(limit 0.3 s).

## Contract change requests

None required. Notes for other workstreams:

- Dark rooms (D26): wired in through the spec. Tolley's lantern on the boathouse floor has an emissive slit
  and belongs to the room's static batch, so it does not dim with the room lamp; the dark-rooms stage plugin
  leaves a room's glowing statics alone on purpose, so the slit burns in the dark boathouse.
- UI: `HeadlineBrief.mastheadTitles` has five titles, so this case's paper takes the first; `CaseSelectView`
  says there are five cards at most (CASE-fairweather-cup section 10).
- The selection spot has no shadow and hangs above and in front of the figure it lights. In a storey with a room
  above, it lights a patch of that room's floor; here it made a disc on the low roofs until they were cut back.
- Face to Face: `FaceToFaceStaging.leapPush` caps how far a leap's control points rise above its ends, so a
  leap of two storeys stays inside the longest leap. A leap of one storey is unchanged.
