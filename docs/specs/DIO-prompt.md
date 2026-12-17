# DIO-prompt: The Prompt Book diorama

Phase 1 workstream DIO-prompt (docs/PLAN-GAME-DELTA.md section 5, PLAN-GAME 3 "Case 3", 4.2 to 4.6, 8.7).
Builds on KIT's builder, evidence forms, parametric figures and openings (docs/specs/KIT.md). Room IDs, suspects,
evidence rooms, the concealed items and the prize come from content (`Resources/Cases/prompt-book.json`,
`Resources/Walkthroughs/prompt-book-walkthrough.json`) and are used verbatim.

The Orpheum Theatre on opening night of *The Lantern Bride*, cut through the proscenium. The stage sits over the
trap room, with the fly tower rising above it and a lit ORPHEUM sign on top; the fly gallery and the producer's
office flank the stage; the prop store and the dressing rooms (with the stage door) flank the trap room. Theme
`theatre`: plum walls, black boards, crimson velvet, gold light.

## 1. Files (all owned by DIO-prompt)

| File | Contents |
|---|---|
| `Alibi/Scene/Dioramas/PromptBook.swift` | `DioramaCatalog.promptBook()` and `PromptBookDiorama`: the wing, six rooms, figures, evidence, prize, anchors. |
| `Alibi/Scene/Kit/Props/PromptBookProps.swift` | `extension PropBuilder`: the theatre's props, the two openings' moving parts, the prize. |
| `Alibi/Scene/Kit/Envelopes/PromptBookEnvelope.swift` | `PromptBookEnvelope`: roofs, fly tower, sign, proscenium, valance, the façade curtain. |
| `Alibi/Scene/Kit/Palette+PromptBook.swift` | `Palette.theatreRow`. |
| `AlibiTests/Dioramas/PromptBookTests.swift` | Spec, layout, content, module, budget, invariants, theme and shot tests. |

## 2. The grid (one wing, `orpheum`)

PLAN-GAME 3 draws the theatre as three storeys by two columns. A storey is 3 m and a wing may be at most 7 m tall
(PLAN-GAME 4.5, asserted by `DioramaBudgetTests`), so three storeys do not fit. **Deviation:** two storeys by three
columns, which keeps every vertical relation the case text relies on (the trap room is "below the stage"; the
office is "upstairs", Hugo "never came downstairs"; Pia looks down from the gallery at the prompt desk and across
at the office's glass door):

```
            [ ORPHEUM sign ]
            [  fly tower   ]
 [ Fly Gallery ][   Stage    ][ Producer's Office ]   storey 1 (floor 3 m)
 [ Prop Store  ][ Trap Room  ][  Dressing Rooms   ]   storey 0
```

Columns 3.4, 5.6, 3.4 m (12.4 m wide, 6 m tall); origin x -6.2 so the stage is centred on x 0. Interiors:
3.175, 5.45, 3.175 m. Marchetti's route (office, stage, prop store, trap room) is drawn: a doorway from the prop
store into the trap room, the store's back door wedged open towards the stage stairs, and a glazed door between
the stage and the office. The fly gallery's raised deck overlooks the stage through an opening in the partition.

## 3. Rooms

| Room | Cell | Dressing | Lamp | Figure | Evidence |
|---|---|---|---|---|---|
| Stage (`stage`) | c1 s1 | Painted backcloth (dusk sky, rooftops, crescent moon), lamppost set piece, park bench, trap door in the boards, footlights; partition opening to the gallery | The lamppost's lantern | Pia Lark | `prompt-desk` (bespoke desk, prize home), `ticket-stub` (ticket) |
| Fly Gallery (`flyGallery`) | c0 s1 | Raised deck with railing and ladder, pin rail with ropes, sandbags, rope coil, outer window | Sconce | none | `call-sheet` (memo) on the deck |
| Producer's Office (`producersOffice`) | c2 s1 | Desk with a fall-front drawer (container), chair, playbills, glazed door to the stage, window | Desk lamp | Hugo Marchetti | `cash-sheet` (ledger) on the desk, `cover-letter` (envelope) in the drawer |
| Prop Store (`propStore`) | c0 s0 | Prop shelves, the half-painted throne on a dust sheet, paint pots, back door wedged open, key board with an empty hook, the black overcoat on its hook (container), prop table; doorway to the trap room | Pendant | Nell Okafor | `sign-out-sheet` (clipboard) on the table, `key-tag` (key tag) in the overcoat |
| Trap Room (`trapRoom`) | c1 s0 | Trap lift under the stage trap with its hand wheel (on the left, so it never stands between the camera and the harp case), the harp case (prize container), stacked scenery flats, crates, joists | Bare pendant over the harp case | none | none |
| Dressing Rooms (`dressingRooms`) | c2 s0 | Dressing table with bulb-ringed mirrors, stools, costume rail, stage door ajar with its sign, doorkeeper's desk | Sconce | Corin Vale | `visitor-book` (register) |

Figures stand where the company gathered after the alarm, not where their stories place them (Pia waits on the
set; that gives nothing away about the gallery).

## 4. Containers and the prize

- `producersDesk`, "the producer's desk drawer": the top of the right pedestal is a compartment whose front
  panel is hinged at its bottom edge and falls forward 95 degrees. A sliding drawer would not work: concealed
  evidence is a static node that the plugin only enables, so it must be visible where it lies once the container
  is open. The cover letter lies on the compartment floor.
- `overcoat`, "the black overcoat on the prop store hook": a hollow coat (back, shoulders, sides, left front, a
  velvet pocket shelf inside); the right front swings 110 degrees about the side seam. The key tag lies on the
  pocket shelf.
- `harpCase`, "the harp case": a harp-shaped case lying on the trap room floor (hollow walls, velvet lining); the
  lid lifts 100 degrees about its back edge, and the prompt book rises clear of it in the reveal. It hides only
  the prize, so it is no tap target (KIT's rule).
- Prize: the prompt book (crimson boards, paper block, brass corners and clasp, paper cue flags). Home: on the
  prompt desk's top (`PrizeSpec.home` is set so the stage's `onDisplay` offset lands it on the boards).

## 5. Figures (`FigureLook`)

| Suspect | Build | Height | Coat | Skin | Hair | Accessory | Hand prop | Habit |
|---|---|---|---|---|---|---|---|---|
| marchetti (producer) | stout | 1.00 | coat4 periwinkle | light | bald | waistcoat | none | checkWatch |
| okafor (props master) | short | 0.97 | coat5 green | deep | headscarf | apron | brush | wringHands |
| vale (leading actor) | tall | 1.04 | coat3 rose | mid | slick | shirtAndBowTie | lantern (the Lamplighter) | bowTie |
| lark (understudy) | slight | 0.98 | coat7 spring green | light | bob | shawl | rolledChart (her script) | smoothHair |

All builds, coats and hairs differ; every coat keeps 3:1 against the plum wall.

## 6. Theme `theatre`

| Slot | Value | Role |
|---|---|---|
| night | `0C0710` | sky |
| slateDeep | `1C1419` | black stage boards, the black overcoat |
| slate | `3E2140` | plum walls |
| slateLight | `6B3F66` | mauve trim, proscenium |
| walnut | `3B2218` | mahogany furniture |
| velvet | `A3182F` | crimson house curtain and seats |
| lampWarm | `FFC35C` | gold light, footlights, the sign |
| moon | `C9B8FF` | lilac moonlight |

Plywood keeps the global value (6:1 against the wall). Floor < wall < trim in luminance, steps over 1.15 and 1.3.
Brass stays reserved: nothing in the dressing or envelope is brass; the proscenium is trim, not gilt.

## 7. Envelope

- Flat roofs over the side columns (wall slab, plywood cut edge, trim cornice, corner finials).
- **Fly tower** over the stage column, open at the front, 5.8 to 8.7 m: side and back walls with cut edges, a
  roof slab and cornice, the grid's beams, and three flown pieces on battens (a sky cloth, a street cloth and a
  velvet border) kept behind z -0.6 so the hero spot over the prompt desk is never shaded. The stage has no ceiling
  (top storey), so the tower reads as part of it.
- **The ORPHEUM sign** on the tower roof: a trim frame with emissive stroke letters, the silhouette's signature
  (no other diorama has a tower with a sign).
- **Proscenium**: trim pilasters over the two partitions, a header with a segmental arch and a medallion, a
  crimson valance with swags and a trim fringe across the top of the stage opening.
- **Façade (SF6)**: the house curtain, two pleated velvet halves (under 300 triangles together) hinged at the
  proscenium's sides. They are authored at `opening = 1` (fully open, the snapshot's default, so the stage looks
  right while `FacadePlugin` is a stub): each half is turned 90 degrees into the stage along its side wall. Closed
  pose: yaw 0 about the node's origin (the hinge), where the halves meet at x 0. `PromptBookEnvelope.facadeOpenYaw`
  documents the angle for DEV. The front of the side rooms has no panel: a theatre's curtain closes the stage only.
- No wing proxy: one wing (the builder only uses proxies with two).

## 8. Anchors (SF5)

Every room exports `figure` (clear floor, at least 0.3 m inside the walls) and `evidence0...` on their supports;
`stage` adds `prize` (the desk top), `trapRoom` adds `hide` (the harp case). Module test: each anchor lies in its
room's interior, a ray down from it lands on a static surface within 2 cm, and each `figure` anchor is clear
floor (`RoomBuilder.isClearFloor` semantics, recomputed from the blueprint's statics).

## 9. Budgets (PLAN-GAME 4.5, single wing: the visible row applies to the whole blueprint)

At most 350 nodes, 150 draws, 60,000 triangles, 20 materials, 10 lights (2 shadowed). Room statics stick to the
shell's four materials plus at most four of wood, velvet, paper, glow, glass. Measured values go in section 12.

## 10. Tests (`AlibiTests/Dioramas/PromptBookTests.swift`)

1. Spec: no structural problems; room IDs equal `meta.audio.rooms` keys and the staging rooms; titles; the
   grid fits 13 x 7 m; one lamp per room.
2. Content: every suspect has exactly one figure in its room; every item is placed exactly once, in its staging
   room; concealed items sit in openings, in the right container, inside its box; the prize's home and hiding
   room and container match staging; `layout.evidence` is the discoverable set, the case validates with it, and
   every item the walkthrough takes is discoverable.
3. Layout: rooms do not overlap; boxes inside rooms; adjacency draws the route (office-stage, stage-gallery,
   stage-trap room, trap room-prop store, trap room-dressing rooms).
4. Invariants: brass only on evidence, prize and lettering; every evidence prop shows brass and a second
   material; nothing floats or sinks; tap volumes cover their art and do not overlap (a concealed item may
   overlap its container; containers may overlap the evidence on them, picking prefers evidence); geometry well
   formed; palette materials only; no system text, sphere or rounded box.
5. Prize: starts inside the harp case; the reveal's rise clears the case; the home sits on the desk top inside the
   stage; the hero light reaches the desk.
6. Module test per room (section 8).
7. Budgets (section 9), build under 300 ms, deterministic.
8. Theme: themed slots only, value steps, coats' contrast, no brass-hued coat.
9. Shots: close-ups clear the ceiling for every item, suspect and container; on the Duo's outer display every
   target is on screen and at least 44 pt in the overview.
10. Façade: two velvet panels, under 300 triangles, authored open inside the stage, closing at yaw 0 spans the
    proscenium.

## 11. Verification

`xcodegen generate`, `scripts/check.sh --derived-data build/dio-prompt --simulator-id <own Duo>`; screenshots on
my own iPhone Duo and iPhone 16 Pro Max simulators (one booted at a time): title, overview, one close-up per
room, a container opened, the reveal. The shell does not yet read `-AlibiCase` (UI owns it), so screenshots use a
local, uncommitted launch shim.

## 12. Measurements

Built on the simulator test host: 212 nodes, 145 draws, about 40,400 triangles, 17 materials, 10 lights (moon
and hero shadowed). The single wing is always active, so these are also the visible-at-once figures (budget 350,
150, 60,000, 20, 10). Draws were 154 in the first build; to fit, room statics stay within eight materials (the
dressing-room mirrors are trim, not glass; the set's bench is walnut and trim), the openings use two materials
each, and the envelope uses six. Builds stay under the 300 ms budget (asserted) and are deterministic. Every outline is cleaned
of repeated points before extruding: a repeated point gave a zero-length edge, NaN normals, and a blueprint that
never compared equal to itself.

Screenshots (own simulators, one booted at a time, `-AlibiScene <state> -AlibiSceneFreeze YES`):
- iPhone Duo, outer display, split and default layouts: title, overview, the six rooms, examine the prompt desk,
  both containers open, the four reveal beats, a caught suspect.
- iPhone 16 Pro Max, portrait: title, overview, the six rooms, the desk drawer open, the book found.
Changes they led to: the footlights' hoods were lowered so the bulbs show; the hand wheel moved to the lift's
left; the trap room's pendant hangs over the harp case; the prop store's pendant moved over the throne so it no
longer hides the overcoat in its close-up.

## Contract change requests

None required. The branch merges `game/kit` (fast-forward at 1ee8f10) because the diorama needs KIT's builder,
evidence forms, figure looks and openings; merge KIT first. Notes for other workstreams:
- DEV: the façade halves are authored open (yaw +90 left, -90 right about their hinge, see 7).
- UI: read `-AlibiCase` in DEBUG (KIT request 3) so `scripts/shots.sh --case prompt-book` shows this diorama.
