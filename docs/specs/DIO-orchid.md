# DIO-orchid: The Ghost Orchid diorama

Phase 1 workstream DIO-orchid (docs/PLAN-GAME-DELTA.md section 5, PLAN-GAME 3 case 4, 4.2 to 4.6 and 8.7).
Case 4: Thornfield Botanic Garden on the eve of the Midsummer Show. The favourite for Best in Show has been
switched on its bench for a common lookalike; the true orchid, under a bell jar, is in the potting-shed cold frame.

Built on KIT's builder (docs/specs/KIT.md, branch `game/kit`, merged into this branch so the diorama can be built,
tested and photographed). Conventions are KIT's: metres, +Y up, open front +Z, room space from `RoomBuilder`.

## 1. Files (all owned by DIO-orchid)

| File | What |
|---|---|
| `Scene/Dioramas/GhostOrchid.swift` | `DioramaCatalog.ghostOrchid()` and `GhostOrchidDiorama`: wings, rooms, props, lamps, anchors, figures, evidence, prize. |
| `Scene/Kit/Props/GhostOrchidProps.swift` | `enum GhostOrchidProps`: the case's furniture, plants, containers and the prize (a namespace of its own so no other diorama's `PropBuilder` extension can collide). |
| `Scene/Kit/Envelopes/GhostOrchidEnvelope.swift` | The arched glass roofs, the boiler chimney, the lodge roof and chimneys, the glazed link between the wings, the wing proxies and the façade panels. |
| `Scene/Kit/Palette+GhostOrchid.swift` | The `glasshouse` theme row. |
| `AlibiTests/Dioramas/GhostOrchidTests.swift` | Spec, content, layout, module, budget, theme, shot and walkthrough checks for this diorama. |

## 2. Content it must match (verbatim)

From `Resources/Cases/ghost-orchid.json` and `Resources/Walkthroughs/ghost-orchid-walkthrough.json` (staging):

- Rooms (`meta.audio.rooms`): glasshouse wing `palmHouse, orchidRoom, fernery, gallery, boilerRoom`; lodge wing
  `pottingShed, seedOffice, judgesRoom`.
- Suspects: `reyes` (judge, culprit), `webb` (apprentice), `osei` (head gardener), `quill` (rival exhibitor).
- Evidence rooms: `bench-label` orchidRoom; `boiler-log` boilerRoom; `share-cert`, `key-register`,
  `scoring-sheets` judgesRoom; `pass-stub` palmHouse; `pot-ring` pottingShed; `pen` and `trowel` gallery;
  `seed-packet` fernery.
- Concealed (container IDs from ENG's staging `containers`): `share-cert` in `judgesCoat` (Dr. Reyes's coat on the
  judges' coat stand), `pen` in `galleryPlanter` (the moss of a gallery planter), `pot-ring` in `pottingSack`
  (under a sack on the potting bench).
- Prize: the ghost orchid under its bell jar. Home `orchidRoom` (the Best in Show stand), hidden in `coldFrame`
  in `pottingShed`.

## 3. Layout

Two wings side by side on one plinth, joined at the upper storey by a short glazed link (Dr. Reyes's route:
judges' pass key 2 opens "the gallery door from the lodge").

```
 x -12.4                                  -0.4  1.0                      8.4
  ┌──────────╮ arch   ╭──── low arch ─────╮      ┌── slate roof, 2 chimneys ─┐
  │ Palm     │        │ Gallery (span 2)  │══════│ Judges' Room (span 2)     │  storey 1 (y 3)
  ├──────────┼────────┼───────────────────┤ link ├─────────────┬─────────────┤
  │ Boiler   │ Orchid Room  │ Fernery     │      │ Potting Shed│ Seed Office │  storey 0 (y 0)
  └──────────┴──────────────┴─────────────┘      └─────────────┴─────────────┘
   chimney behind the boiler room
```

- Glasshouse wing `glasshouse` ("The Glasshouses"): origin (-12.4, 0, 0), columns 4.3, 4.1, 3.6 m, two storeys.
  The Boiler Room sits under the Palm House, as the boilers did at Kew; the Gallery is the walkway above the
  Orchid Room and the Fernery. Spec order (and so `roomOrder`) is the content's: palmHouse, orchidRoom, fernery,
  gallery, boilerRoom.
- Lodge wing `lodge` ("The Lodge"): origin (1.0, 0, 0), columns 4.0, 3.4 m, two storeys: Potting Shed and Seed
  Office below, the Judges' Room across both columns above. Order: pottingShed, seedOffice, judgesRoom.
- Each wing is under 13 m wide; the tallest wing node (palm-house finial) stays under y 7.25 so the wing box,
  slab included, is under 7.5 m; the chimney stands 0.28 m behind the back wall so the wing stays 5.3 m deep.
- Briefing room: the Orchid Room (the scene of the switch).

## 4. Rooms (props, lamp, figure, evidence)

Every glasshouse room has glazed back openings (`glazing`: slim trim bars and one glass sheet) over a low dado,
and the Victorian hot-water pipes on brackets along the back wall. Positions are room space.

| Room | Dressing | Lamp | Figure | Evidence |
|---|---|---|---|---|
| Palm House | a tall palm in a teak tub reaching into the arch, a second palm, a fan palm on a stand, a slatted bench | floor lamp among the palms | Quill | `pass-stub` (ticket) on the bench |
| Orchid Room | tiered staging of orchids in blue show pots along the back, the Best in Show stand at centre with its velvet cloth, rope posts, the lookalike in a plain pot set aside on the stand's lower step | pendant | none (the empty stand under the hero spot) | `bench-label` (label) on the stand's step beside the lookalike |
| Fernery | a tree fern, fern clumps on rockwork, a slatted fernery bench, a misting can | pendant | Webb | `seed-packet` (envelope, decoy) on the bench |
| Gallery | iron railing along the front edge, the long moss planter (`galleryPlanter`), hanging baskets, a cracked pane with a shard (the pane Tansy broke), the door to the lodge link in the right wall | two sconces' worth: one pendant | none | `trowel` (tool, decoy) on the floor; `pen` (tool) in the planter |
| Boiler Room | the boiler on its brick setting with a glowing fire door, gauge and valve wheel, flue to the chimney, the speaking tube, a coal heap, a log desk | caged bulkhead sconce | Osei | `boiler-log` (ledger) on the log desk |
| Potting Shed | potting bench with backboard and pots, compost, the sack (`pottingSack`), the cold frame (`coldFrame`, glazed lid hinged at the back) on the floor, tools on the wall | pendant | none | `pot-ring` (bespoke: a brass ring pressed in compost) under the sack |
| Seed Office | seed cabinet of drawers, a clerk's desk and chair, drying bunches | desk lamp | none | none |
| Judges' Room | long judges' table with chairs and papers, the fireplace, the coat stand with Dr. Reyes's coat (`judgesCoat`, its front swings open), a side table, the rosette board, the door to the link in the left wall | pendant | Reyes | `scoring-sheets` (clipboard) on the table, `key-register` (register) on the side table, `share-cert` (envelope) inside the coat |

Forms over bespoke parts: every item but the pot ring uses a generic form, so decoys and genuine items share
shapes (the trowel and the pen are both `tool`; the seed packet and the certificate both `envelope`). The pot ring
has no fitting form; it is brass plus one material like the forms.

Containers: each is a `PropPlacement` with an `OpeningSpec` whose id is the content's. Concealed items sit inside
the container's box (tested). The cold frame's fixed part is tall enough that the prize, centred in it, stays
under the lid.

## 5. Figures

| Suspect | Build | Height | Coat | Skin | Hair | Accessory | Hand prop | Habit |
|---|---|---|---|---|---|---|---|---|
| reyes | tall | 1.04 | coat6 (plum) | light | slick | waistcoat | clipboard | checkWatch |
| webb | slight | 0.96 | coat2 (orange smock) | mid | headscarf | apron | wateringCan | wringHands |
| osei | broad | 1.0 | coat1 (teal overalls) | deep | flatCap | beltAndKeys (he keeps the key on him) | lantern | keys |
| quill | stout | 1.0 | coat3 (rose) | light | bun | shawl | none | smoothHair |

Dr. Reyes's hanging coat is coat6 too, so the coat on the stand reads as his.

## 6. Envelope

- Palm house: an elliptical arch (half-width 2.15 m, rise 1.32 m) springing from the wall tops at y 5.8; five
  trim ribs front to back, purlins, glass on the back two bays and a glass back gable with fan bars, a ridge
  lantern and a finial.
- Gallery: a low segmental arch (rise 0.8 m) over both columns with the same ribs and back glazing.
- Boiler chimney: a slender brick stack behind the boiler room with a trim cap, its top under y 7.25.
- Lodge: a slate roof (ridge along x, rise 1.25 m) with trim ridge cap and bargeboards, triangular gables, two
  chimney stacks with terracotta pots, plywood cut edges at the front.
- Link: a glazed walkway between the gallery and the judges' room (floor, posts, a small pitched glass roof),
  and two clipped bay cones in pots on the ground between the wings. Shared nodes (never culled).
- Proxies (one per wing, each three meshes: wall, trim, glow, under 1,500 triangles): the wing's body, its own
  roof silhouette (arches and chimney, or the slate roof and stacks) and a lit window per room, so the inactive
  wing still reads as a glasshouse or a lodge.
- Façade panels: `GhostOrchidEnvelope.facadePanels()` builds the two front panels (glazing for the glasshouse,
  boarding for the lodge), hinged at the outer edges, under 300 triangles together. **Not yet in
  `envelope.facade`**: with the stub `FacadePlugin`, a panel at rest would either cover the rooms (closed) or
  widen `layout.bounds` and the title shot (open). See contract change request 2.

## 7. Theme `glasshouse`

Green-black night, misty moonlight, lamp pools among leaves. Floor (stone flags) darker than walls (bottle-green
painted brick) darker than trim (pale verdigris glazing bars); plywood stays warm; walnut becomes weathered teak;
velvet becomes leaf green (foliage and the stand's cloth); lamps slightly yellower; the moon cool and misty.
Coats 5 (bright leaf) and 8 (show-pot blue) are used for dressing only, never by a figure here. Terracotta uses the
mid skin material. Materials in the blueprint: 19 of 20.

## 8. Room anchors (SF5)

Every room exports `figure` (clear floor) and `evidence0` (a surface). Rooms with more surfaces add `evidence1`,
`evidence2`; the Orchid Room adds `prize` (the stand), the Potting Shed `hide` (the cold frame). Anchors are
checked by the module test (section 9).

## 9. Tests (`AlibiTests/Dioramas/GhostOrchidTests.swift`)

- Content: every spec room ID equals the content's rooms, in two wings as in section 2; titles; wings of at most
  six rooms; the spec has no structural problems and the case has a diorama.
- Staging: every case item is placed exactly once, in its staging room; every concealed item is in the
  container ENG names (and the walkthrough's `containers` when present), inside that container's box; the prize's
  home room, hiding room and container match staging; the prize starts inside the hiding place; every suspect has
  one figure, in the room of section 4.
- Layout: room boxes inside their wing; evidence and figures inside their rooms; nothing floats (each item's base
  rests on geometry); every evidence tap box clear of the others.
- Module test per room: every anchor exists, `figure` is clear floor, evidence anchors rest on a surface, items
  placed at every anchor build and fit inside the room.
- Budgets: both rows of PLAN-GAME 4.5 for each wing active and the whole blueprint (also in KIT's catalog tests);
  proxies and façade panels within their triangle and mesh caps; build under 300 ms.
- Figures: distinct builds, coats and hairs; silhouettes apart (KIT's catalog test covers it too).
- Theme: floor < wall < trim, the contrasts of PaletteTests under this theme, every coat used has 3:1 against the
  theme's wall, the row only re-tints structural slots.
- Shots: every target of each wing on screen and at least 44 pt in its overview on the Duo's outer display; guest
  spots on screen and clear; close-ups of every item, figure and container stay under their room's ceiling.
- Walkthrough: the validator passes with the scene's evidence as the discoverable set, and every item the
  walkthrough takes is in the scene.
- Envelope: nothing of a wing node reaches past the wing envelope; the chimney and roofs stay inside the plinth's
  depth.

## 10. Deviations

- Rooms follow the content (eight rooms, the delta's table), not the workstream brief's shorthand ("show hall,
  propagation house, office"): the Orchid Room is the show hall, the Palm House and Fernery the propagation
  houses, the Seed Office the office.
- Façade panels are built and tested but not wired into `envelope.facade` (section 6).
- `game/kit` is merged into this branch because the builder is needed to build and photograph the diorama.

## Contract change requests

1. UI: build the shell's blueprint per case (KIT request 3). Until then the shell keeps the first diorama it built
   for the whole launch, so starting The Ghost Orchid from Home stages it in the observatory. Merge this branch
   after UI's per-case blueprint (or with it). For screenshots I patched `GameShellView.prepareLayout` and
   `StageLaunch.snapshot` locally to honour `-AlibiCase`; those edits are not committed.
2. DEV and KIT: decide the façade panels' rest pose and whether `layout.bounds` includes them. Proposal: authored
   closed, hinged at the outer edges, excluded from the layout bounds and wing bounds, hidden by the plugin when
   `opening == 1`. Then this diorama sets `envelope.facade = GhostOrchidEnvelope.facadePanels()`.
3. ENG: the walkthrough staging on `master` still has prose only; the container IDs used here (`judgesCoat`,
   `galleryPlanter`, `pottingSack`, `coldFrame`) are the ones on `game/eng`. The test reads `containers` when
   present.
