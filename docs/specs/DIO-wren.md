# DIO-wren: The Wren Chart diorama

Phase 1 workstream DIO-wren (docs/PLAN-GAME-DELTA.md section 5, PLAN-GAME 3 "Case 5", 4.2 to 4.6 and 8.7).
Harrowgate Hall's auction rooms on the preview evening: two wings of five rooms joined by a portico, pitched
roofs with chimneys, oxblood walls, charcoal floors and green-shaded lamps. Built as a `DioramaSpec` through
KIT's `DioramaBuilder` (docs/specs/KIT.md); nothing here touches the stage.

## 1. Files (all owned by DIO-wren)

| File | What |
|---|---|
| `Alibi/Scene/Dioramas/WrenChart.swift` | `DioramaCatalog.wrenChart()` and `enum WrenChartDiorama`: wings, ten rooms, figures, evidence, prize, anchors. |
| `Alibi/Scene/Kit/Props/WrenChartProps.swift` | `enum WrenChartProps`: the case's furniture, its drawers and lids, the bespoke evidence (the frame, the paddles) and the prize. |
| `Alibi/Scene/Kit/Envelopes/WrenChartEnvelope.swift` | Roofs and chimneys per wing (culled with the wing), the portico, both wing proxies, the façade panels. |
| `Alibi/Scene/Kit/Palette+WrenChart.swift` | The `auction` theme row. |
| `AlibiTests/Dioramas/WrenChartTests.swift` | Everything in section 8. |

## 2. Content it must match (verbatim)

From `Resources/Cases/wren-chart.json` (`meta.audio.rooms`), the walkthrough's `staging` and PLAN-GAME case 5.

| Wing (`WingID`) | Rooms (`RoomID`, title) |
|---|---|
| `sale` "Sale Wing" | `saleroom` Saleroom, `entranceHall` Entrance Hall, `library` Library, `gallery` Gallery, `auctioneersOffice` Auctioneer's Office |
| `service` "Service Wing" | `strongroom` Strongroom, `strongroomCorridor` Strongroom Corridor, `conservationWorkshop` Conservation Workshop, `portersLodge` Porter's Lodge, `packingRoom` Packing Room |

Evidence rooms (staging `evidenceRooms`), forms and containers. Container IDs are ENG's (`staging.containers`
and `prize.containerID` on `game/eng`); the diorama uses them verbatim.

| Item | Room | Form | Where |
|---|---|---|---|
| `frame` | gallery | bespoke: the framed chart | on the display easel under the hero spot (the prize's home) |
| `watermark` | gallery | photo | under `frameBacking`, "the frame's backing board", on the examination table |
| `spare-frame-key` (decoy) | gallery | key tag | on the back window's sill |
| `paddle` | strongroomCorridor | bespoke: bidder's paddle | on the corridor floor by the strongroom door |
| `order-book` | conservationWorkshop | ledger | in `workshopBenchDrawer` |
| `deposit-receipt` | library | envelope | in `catalogueDeskDrawer` |
| `desk-diary` | library | ledger | on the catalogue desk |
| `strongroom-register` | portersLodge | register | on the lodge counter |
| `dispatch-label` | packingRoom | label | in `labelDrawer` |
| `cloakroom-register` | entranceHall | clipboard | on the cloakroom counter |
| `second-paddle` (decoy) | entranceHall | bespoke: bidder's paddle | on a hall chair |
| `bank-letter` (decoy) | auctioneersOffice | memo | on the auctioneer's desk |

Prize: "The Wren Chart", home the gallery (in front of the facsimile on the easel), hidden in `mapTube` in the
packing room, a map tube standing beside the packing bench with a carrier's label. Decoys use the same forms as
real items (the second paddle is the same bespoke paddle as the real one), so nothing is spotted by shape.

Figures (where each waits while questioned; none is in a room that decides anything):

| Suspect | Room | Build | Coat | Skin | Hair | Accessory | Hand prop | Habit |
|---|---|---|---|---|---|---|---|---|
| `sorel` cataloguer | library | slight | coat4 periwinkle | light | bob | collar and glasses | clipboard | glasses |
| `finch` head porter | portersLodge | stout | coat8 sky | mid | peaked cap | belt and keys | lantern | keys |
| `vane` dealer | saleroom | tall | coat2 orange | light | slick | waistcoat | rolled chart | smooth hair |
| `pike` conservator | conservationWorkshop | short | coat7 lime | mid | curls | apron | brush | wring hands |
| `harrow` auctioneer | auctioneersOffice | broad | coat6 violet | deep | bun | shawl | gavel | check watch |

All five builds, coats and hairs differ. Coat 3 (rose) is avoided: it sits too close in hue to the oxblood walls.

## 3. Geometry

Metres, +Y up, open front +Z, room space as `RoomBuilder` (interior z from -2.35 to 2.5, height 2.8). Both wings
have two storeys of 3 m.

- Sale wing: origin x -12.8, columns 4.0, 4.6, 3.8 (12.4 m). Ground: Saleroom (columns 0 and 1), Entrance Hall
  (column 2, beside the portico). First floor: Library, Gallery, Auctioneer's Office.
- Service wing: origin x 1.2, columns 3.8, 3.4, 4.4 (11.6 m). Ground: Porter's Lodge (beside the portico),
  Strongroom Corridor, Strongroom. First floor: Conservation Workshop (columns 0 and 1), Packing Room (above the
  strongroom, loading door and hoist beam on the gable).
- The portico fills x -0.4 to 1.2: a paved floor, four columns, an entablature and a pediment at ground-floor
  height. Doors in the Entrance Hall's right wall and the Lodge's left wall open onto it (Sorel's route at 7:36).
- The strongroom's left wall has a doorway onto the corridor with the vault door standing open; the lodge's
  counter faces the corridor's side, so Vane's sighting (door open, lodge empty) reads in the model.
- Wings fit PLAN-GAME 4.5: 12.4 and 11.6 m wide, ridge and chimneys under 7.5 m, depth 5.15 m with eaves.

Lamps: one per room (five a wing): green-shaded bankers' lamps in the Library, Office and Lodge, a pendant in
the Saleroom, Entrance Hall, Gallery and Workshop, caged bulkhead sconces in the Corridor, Strongroom and Packing
Room. With hero, selection, rim and moon that is nine lights with either wing active.

## 4. Props (`WrenChartProps`)

All built in their own space (origin at the footprint centre on the supporting surface, front +Z), from the
palette's structural materials only. **No brass outside evidence and the prize** (brass means "tap me").

Rostrum, sale chair, lot easel, wall picture, bankers' lamp (a `PropBuilder.Lamp` with a `velvet` green shade),
catalogue desk and its drawer, display easel, examination table and its backing board, cloakroom counter,
umbrella stand, partners' desk, safe, filing cabinet, lodge counter with pigeonholes and key board, runner,
sack trolley, vault door, steel rack with lot boxes, plan chest, workbench and its drawer, nipping press, drying
line, packing bench, label cabinet and its drawer, tube bin, map tube and its cap, parcel stack, paper roll,
label board, loading door, hoist beam, bulkhead sconce. Bespoke evidence: `framedChart()` (the facsimile in a
brass slip and moulding), `paddle()` (paper disc on a brass handle, the number in stroke lettering). Prize:
`wrenChart()` (a sheet with rolled top and bottom edges, ink coastlines and a brass compass rose).

Openings (`OpeningSpec`):
- **Drawers** (`catalogueDeskDrawer`, `workshopBenchDrawer`, `labelDrawer`) slide out 0.3 to 0.34 m. A concealed
  item lies in the drawer's **open** position: evidence nodes do not move with an opening, and the plugin keeps
  a concealed item disabled until its container opens, so the item appears exactly where the open drawer holds
  it. The tests check each such item lies inside its drawer's open volume and rests on the drawer's floor.
- **Lids**: `frameBacking` lifts on a back hinge (the watermark lies in the shallow tray under it); `mapTube`'s
  cap lifts and tips in the reveal (the prize rises from the tube).

## 5. Envelope (`WrenChartEnvelope`)

- `wingNodes[sale]`, `wingNodes[service]`: a ceiling slab over the first floor with a plywood front edge, a
  pitched roof prism (ridge along x) in `trim` with plywood gable cuts, a parapet cornice and two brick chimneys
  (`wall`) with pots. Culled with the wing so the inactive wing shows only its proxy.
- `nodes`: the portico (floor, steps, columns, entablature, pediment, a pair of lanterns as `glow` panes) and
  a wet forecourt strip along the plinth front (`glass` puddles; the rain is implied by the forecourt and the
  gutters, there is no particle rain in the kit).
- `proxies`: per wing, three meshes (walls with chimneys, roof and cornice, lit windows) under 1,500 triangles.
- `facade`: two closed front panels (one per wing, hinged at the outer edges), under 300 triangles together.
  **Not attached yet** (`WrenChartEnvelope.attachFacade = false`): `FacadePlugin` is a stub and the façade's
  pose convention is not written down, so closed panels would hide the rooms. See request 2.

## 6. Theme (`Palette.auctionRow`)

| Slot | Role | Value |
|---|---|---|
| night | rainy sky | deep blue-black |
| slateDeep | floor | charcoal |
| slate | wall | oxblood |
| slateLight | trim, roofs | warm stone grey |
| plywood | cut edges | pale birch |
| walnut | furniture | mahogany brown |
| velvet | baize, lamp shades, seats | bottle green |
| lampWarm | lamp light | warm |
| moon | rain light | cool grey-blue |

Floor < wall < trim in luminance; every coat the case uses has at least 3:1 against the wall; plywood 4:1.

## 7. SF5 room modules

Each room carries anchors: `figure` (a clear floor point), `evidence0`... (surfaces the case already uses),
`prize` (Gallery) and `hide` (Packing Room). The module test drops a probe figure and probe evidence at every
anchor and checks they stand on something, stay inside the room and are 44 pt targets in the wing's overview.

## 8. Tests (`AlibiTests/Dioramas/WrenChartTests.swift`)

- Spec: builds, `problems(in:)` empty, `hasDiorama("wren-chart")`; room IDs equal `meta.audio.rooms` keys and
  split into the two wings as above; titles; briefing room.
- Staging: every evidence item placed exactly once, in its staging room; concealed items exactly the staging's
  concealed set, in the expected containers (and equal to `staging.containers` when the walkthrough has it);
  the prize's home and hiding rooms and its container; every suspect has exactly one figure.
- Blueprint: layout rooms, wings and titles; evidence and suspects inside their rooms; nothing floats (visible
  items rest on statics within 1.5 cm, concealed items on their drawer or tray in its open pose); every
  concealed item lies in its container's open volume; the prize starts inside the map tube; hit boxes do not
  overlap except an item and its own container; brass only on evidence, the prize, the plinth and lettering.
- Budgets: the whole blueprint and each wing active (PLAN-GAME 4.5), proxies, lights per wing, build under
  300 ms, materials at most 20.
- Figures: distinct builds, coats and hairs; silhouettes differ; heights in range.
- Theme: contrast rules above; only themed slots set; coats used never within 25 degrees of brass hue
  (coat 2 exempt, as in `PaletteTests`).
- Shots: every target of each wing is on screen and at least 44 pt in that wing's overview on the Duo's outer
  display; close-ups of every item, suspect and container clear the ceiling.
- Walkthrough: `CaseValidator` passes with the diorama's evidence as the discoverable set, and the walkthrough
  replays to its expected verdict with evidence taken only from the diorama.
- Modules: anchors per section 7.

## 9. Deviations

- The brief's "cataloguing office" and "loading bay" are the content's Library and Packing Room (content wins).
- The watermark's container is the frame's backing board lying on an examination table beside the easel, not
  the back of the frame on the easel: a container that overlapped the frame would never win a tap (evidence is
  picked first, then the nearest snap centre).
- Concealed items in drawers sit at the drawer's open position (section 4).
- Façade panels are built and tested but not attached (section 5).

## Contract change requests

1. ENG: none needed beyond `staging.containers` and `prize.containerID` already on `game/eng`; the IDs match.
   Optional prose: the watermark's `concealed` text could read "under the frame's backing board on the
   examination table".
2. DEV and KIT: write down the façade convention (panel authored closed or open, hinge as the node's position,
   whether panels are culled with a wing in a two-wing diorama). Then set `attachFacade` to true.
3. UI: read `-AlibiCase <id>` (KIT request 3) so `scripts/shots.sh --case wren-chart` stages this case; until
   then the contact sheet was taken with a local, uncommitted autoplay change.
