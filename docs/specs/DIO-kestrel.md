# DIO-kestrel: The Kestrel Violin diorama

Phase 1 workstream DIO-kestrel (docs/PLAN-GAME-DELTA.md section 5, PLAN-GAME 3 "Case 2", 4.2 to 4.6, 8.7).
Built on KIT's builder (docs/specs/KIT.md); this branch starts from `game/kit`, which the integrator merges
before any DIO branch. Conventions are KIT's: metres, +Y up, open front +Z, room space centred on the floor.

## 1. The picture

The Aurora Limited, one sleeping car sliced lengthwise and standing on its bogies on a snowed-in track at
Halvard Pass. The roof is lifted off and floats above the car like a dollhouse lid, snow on its back. Five
rooms in a row, left to right: Luggage Van, Galley, Dining Saloon, Compartments (Compartment 3 behind its
corridor), Conductor's Cabin. At the left end of the plinth, beside the rails, stands the points lamp the
conductor was chipping ice off; at the right end the drift that stopped the train buries the rails. A few
flakes hang in the air over the roof and behind the windows. Theme `sleeper`: teal panelling, cream trim,
claret upholstery, amber lamps, a cold blue moon.

Silhouette at thumbnail size: a long, low box on wheels under a separate arched lid, a post with a lamp at one
end and a white mound at the other. None of the other four cases (observatory dome, proscenium, glass ribs,
pitched roofs with chimneys) is long, low and lidded.

## 2. Files (all owned by DIO-kestrel)

| File | What |
|---|---|
| `Alibi/Scene/Dioramas/KestrelViolin.swift` | `DioramaCatalog.kestrelViolin()` and `enum KestrelViolinDiorama`: the wing, five rooms, figures, evidence, prize, anchors. |
| `Alibi/Scene/Kit/Props/KestrelViolinProps.swift` | `enum KestrelViolinProps`: furniture, lamps, two containers with their moving parts, three bespoke evidence props, the violin. |
| `Alibi/Scene/Kit/Envelopes/KestrelViolinEnvelope.swift` | `enum KestrelViolinEnvelope`: track, bogies, underframe, ends, the floating roof, the points lamp, the drift, snow, the façade panels and the wing proxy. |
| `Alibi/Scene/Kit/Palette+KestrelViolin.swift` | `Palette.sleeperRow`. |
| `AlibiTests/Dioramas/KestrelViolinTests.swift` | Spec and blueprint tests (section 7). |

Props and the envelope live in their own namespaces, not in `extension PropBuilder`, so no name can collide
with another diorama author's.

## 3. The grid

One wing, `aurora` ("The Aurora Limited"), origin `[-6.5, 0, 0]`, columns `0.6, 2.3, 2.45, 2.6, 2.5, 2.0,
0.54` (12.99 m, inside the 13 m wing limit), two storeys of 1.0 m. **The rooms all sit on storey 1; storey 0 and the two
end columns are left empty on purpose.** The builder puts the plinth under the lowest floor (`origin.y`), so
the empty storey is the metre of air under the car where the bogies, wheels and rails go, and the empty end
columns widen the plinth for the points lamp and the drift. The car floor is at y = 1.0, its walls reach 3.8.
`wing.height` reads 2 m; the real height with the lid is under 5.2 m, well inside the 7 m envelope.

| Column | Room (content ID) | Title | Interior width |
|---|---|---|---|
| 1 | `luggageVan` | Luggage Van | 2.15 |
| 2 | `galley` | Galley | 2.30 |
| 3 | `diningSaloon` | Dining Saloon | 2.45 |
| 4 | `compartments` | Compartments | 2.35 |
| 5 | `conductorCabin` | Conductor's Cabin | 1.85 (right wall set by hand: column 6 is empty) |

Every room is on the top storey, so none has a ceiling: lamps are wall sconces and a table lamp, never
pendants. Each back wall carries the car's windows (frames from `PropBuilder.window`), so the night sky and
a few flakes show through them.

## 4. Rooms

- **Luggage Van.** Sliding van door half open in the back wall, a luggage rack, stacked trunks, mail sacks,
  Trunk 7 (Fenn's music trunk) in the middle, the tag desk with the **tag book** (`register`). No figure.
- **Galley.** Doorway to the van in the left wall; the steward's locker in the back corner (container
  `stewardsLocker`, its door swings out from the right, hides the **telegram** draft, `memo` at 1:1 so it
  fits the shelf); the **key hook** (bespoke, on the back wall between the locker and the counter, facing the
  camera so its CARRIAGE KEY plate reads in the examine shot); the counter with its sink, the **order
  slips** (`ticket`) on it, and the bread bin (container `breadBin`, lid lifts, the prize's hiding place);
  the window over the counter with a shelf of cups above it. **Rufus Hale** in front of the locker, clear of
  the counter.
  (First tried on the left wall beside the doorway: the examine camera looks along -Z, so it saw the plate
  edge-on. Moved.)
- **Dining Saloon.** Upright piano and stool, a table under the window with two banquettes, cocoa cups and
  the room's table lamp, curtains, a rug. **Odile Fenn** in the middle of the rug, between piano and table, so
  she hides neither. Supplies the recital (`f-recital`).
- **Compartments.** Compartment 3 behind a glazed corridor partition, its sliding door run back to the left so the
  doorway frames the berth
  with the **violin case** (bespoke, lying open; the prize's home), the folded upper berth, a window with
  curtains, the corner of Compartment 4 behind a cross partition with its door shut. The corridor in front
  with a carpet runner and the **grey glove** (bespoke, decoy) on it. Briefing room.
- **Conductor's Cabin.** Flap desk beside the window, with pigeonholes and the **punch card** (`clipboard`),
  a stove with its pipe, a greatcoat on hooks, the box of stray gloves Brandt mentions. **Ansel Brandt**.

Evidence uses forms where a form tells the story (slips on a spike, a book, a card, a pad) and bespoke props
where the thing is a fixture or must be recognised (the hook, the case) and for the decoy glove, so a decoy
cannot be told apart by being the only bespoke or the only generic shape. Bespoke props keep to two or three
materials, with brass for the parts the eye should go to.

## 5. People, prize, theme

| Suspect | Build | Coat | Skin | Hair | Accessory | Hand prop | Habit | Room |
|---|---|---|---|---|---|---|---|---|
| `hale` steward | stout, 0.98 | coat3 (rose) | mid | slick | shirt and bow tie | tray | bow tie | galley |
| `brandt` conductor | tall, 1.04 | coat4 (blue) | light | peaked cap | uniform buttons | lantern | check watch | cabin |
| `fenn` accompanist | slight, 1.0 | coat6 (lilac) | deep | bun | shawl | rolled chart (music) | smooth hair | saloon |

Builds, coats and hairs all differ; coat2 (orange, next to brass) is not used.

**Prize.** The violin, built lying flat and rolled 20 degrees toward the camera so its top reads as it rises
from the bin and as it lies back in its case (honey top in `plywood`, neck, scroll, pegs and tailpiece in `walnut`,
strings in `paper`), about 0.6 m long. Home: the violin case on the berth (`prizeRoom = compartments`,
`display` sized to the case's well so the restored violin lies in it). Hidden: the bread bin
(`hidingRoom = galley`, `hiddenIn = breadBin`). The bin is the prize's container only, so it gets no tap box.

**Theme row** (`sleeper`): night `0x0C1526`, floor `0x112A2B`, wall `0x173D3F` (teal), trim `0xD2CBAE`
(cream), plywood `0xC29C68`, walnut `0x5C3322`, velvet `0x86283B` (claret), lampWarm `0xFFB35C`, moon
`0xB5C9F2`. Checked by test: floor < wall < trim in luminance with the same steps the observatory keeps; the
three coats have 3:1 against the themed wall; plywood has 4:1 against it; the cream trim is far less
saturated than brass, so trim never reads as a tap target.

## 6. Envelope

All in `envelope.nodes` (one wing, so nothing needs culling): merged per material, about ten draws.
- Snow blanket on the plinth top, drifts along the front edge and against the wheels; the big drift over the
  rails at the right end.
- Track: two rails with sleepers half buried, a set of points diverging at the left end.
- Two bogies (two axles, four wheels a side each), side frames and springs, solebars, truss rods, a battery
  box, headstocks with buffers and couplings, gangway bellows and footsteps at both ends.
- The lid: an arched roof with a clerestory, extruded along the car, floating 0.45 m above the walls, with a
  snow cap and torpedo vents.
- The points lamp at the left end: post, lamp case with a glowing lens (emissive only: no light, so the ten
  light rule holds), snow cap, a ground lever.
- Falling snow: about 60 paper flakes above the lid and just behind the car, where the windows show them.
  None hangs in front of the open side, so close-ups stay clean.
- **Façade** (SF6): two panels in the car's livery (teal below, cream window band, lit windows), hinged at
  the car's outer ends, node origin on the hinge, built closed, under 300 triangles together. **Not put in
  `envelope.facade` yet** (`KestrelViolinEnvelope.includesFacade = false`): until DEV's `FacadePlugin` drives
  them the realizer would draw them closed over the cutaway. They are built and tested so the switch is one
  line.
- **Proxy** for the cabinet (and for any future second wing): car body, lid and lit window band, three meshes,
  under 1,500 triangles, in `envelope.proxies[aurora]` (the builder ignores proxies for one-wing dioramas).

## 7. Tests (`AlibiTests/Dioramas/KestrelViolinTests.swift`)

Spec level (no builder needed):
- `DioramaBuilder.problems(in:)` is empty; room IDs and order equal the content's `meta.audio.rooms` keys in
  the plan's order; titles; one wing with at most six rooms inside 13 x 7 x 5.5 m.
- Every case evidence ID is placed exactly once, in its staging room (`evidenceRooms` from the walkthrough);
  no placement names an unknown item; the concealed item sits in a container in its staging room; the prize's
  home and hiding rooms match staging; every suspect has exactly one figure.
- Figure distinctness (build, coat, hair, silhouette), height scales in range, no coat2.
- Theme: values step floor < wall < trim, coat and plywood contrast, trim saturation, only themed slots.
- Anchors: every room has a `figure` anchor or a figure, at least one `evidence` anchor; `prize` and `hide`
  are where the prize's home and the bread bin are.
- Envelope: no brass outside lettering, façade panels at most 300 triangles with origins at the car's ends,
  proxy at most 3 meshes and 1,500 triangles, flakes not in front of the open side.

Blueprint level (through `DioramaCatalog.blueprint(for:)` with the bundled case):
- Builds; `hasDiorama` is true; layout rooms, titles, wing; budgets of PLAN-GAME 4.5 (visible and whole).
- Evidence boxes inside their rooms and not overlapping each other; every evidence prop rests on a surface
  (a ray down from just above its base hits static geometry) except the key hook, which touches the wall.
- The telegram is inside the locker's container box; the prize starts inside the bread bin; `prizeHome` lies
  in the compartments and overlaps the violin case.
- Figures stand on clear floor; guest spots are clear floor beside their host, inside the margins.
- Module test per room (SF5): a figure fits at every figure anchor, every evidence anchor rests on a surface.
- Tap targets: every suspect, evidence and container is on screen and at least 44 pt in the overview on the
  Duo's outer display (466 x 678 pt) and in portrait on the 16 Pro Max; close-ups stay under the ceiling.
- No system text, sphere or rounded box; the plinth title letters fully; the build takes under 300 ms.
- The validator gives the same result with the diorama's discoverable evidence as with all evidence, and
  every item the walkthrough takes is in the diorama.

## 8. Deviations

- **Empty storey and end columns** (section 3). The builder allows empty cells; nothing reads storey 0.
- **Façade built but not wired** until DEV's plugin exists (section 6).
- The room the plan calls "Compartment 3 with its corridor" is the content's `compartments`, titled
  "Compartments"; Compartment 3 is drawn in it with a slice of Compartment 4.
- No sergeant figure, no ghosts: the delta dropped both.

## Contract change requests

1. UI: the shell picks the first available case; `-AlibiCase <id>` (KIT request 3) is still needed for
   `scripts/shots.sh --case kestrel-violin`. Screenshots for this branch were taken with a local, uncommitted
   change to `GameShellView` that reads it.
2. DEV: when `FacadePlugin` drives panels, ask the integrator to flip `KestrelViolinEnvelope.includesFacade`
   (or have KIT skip `.facade` nodes until a plugin claims them, which fixes every diorama at once).
