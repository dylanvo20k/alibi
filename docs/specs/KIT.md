# KIT: the art kit and the stage for every diorama

Phase 1 workstream KIT (docs/PLAN-GAME-DELTA.md section 5, PLAN-GAME 4.2 to 4.7 and 8.6). Builds on the
phase 3D kit (docs/specs/K-kit.md) and stage (docs/specs/S-stage.md); their conventions still hold (metres,
+Y up, open front +Z, lights along local -Z, layout computed from the tree).

Order of delivery, as the delta asks: (1) builder and the Halley port behind a golden test, so DIO is
unblocked; (2) parametric figures; (3) evidence forms, themed materials, stroke title; (4) openings, wings,
proxies, wing camera, guest spots, containers, façade hooks; (5) blueprint swap; (6) Halley names out of the
stage, QA-8.

## 1. The builder

`DioramaBuilder.blueprint(for: DioramaSpec, caseFile: CaseFile) -> SceneBlueprint?` (Scene/Kit/Diorama).
Pure, deterministic, no global state except the rig registry (section 3). Returns nil only when
`DioramaBuilder.problems(in:)` is not empty (structural errors: no wing or more than two, more than six rooms
in a wing, a room outside its wing's grid or two rooms on one cell, duplicate room IDs, a figure or evidence
in an unknown room, a concealed item or the prize hidden in an unknown container, the briefing or prize room
unknown). Content mismatches (a suspect without a figure) are not structural: the case simply shows fewer
things, the way the hand-built scene did with an empty case; DIO's tests catch them.

Steps:
1. **Grid.** Per wing, column boundaries are `origin.x + cumsum(columnWidths)`; storey `k` has its floor at
   `origin.y + k * storeyHeight`. A room spanning columns `c ..< c + span` gets an interior from the left
   boundary plus a full wall (outer column) or half a wall (partition) to the right boundary minus the same.
   Room space is RoomBuilder's: origin on the floor at the interior's x centre, z 0. Helper
   `WingSpec.interior(column:span:)` gives authors the interior's x range and width so specs can compute
   positions near walls without magic numbers.
2. **Rooms.** `RoomBuilder` unchanged in spirit: shell from `ShellSpec`; the rightmost column always gets a
   right wall (authors cannot forget it); props merged per material; `opening` props split into a static part
   and a moving node; lamp; figures; evidence; the stroke name plate; the room hit box.
3. **Plinth and title.** Generic: two walnut tiers 0.3 m and 0.5 m proud of the wings' union, brass rules and
   studs either side of the title, and `plinthTitle` in brass stroke capitals (section 5). No system text.
4. **Envelope.** `envelope.nodes` (shared, under the diorama root), `envelope.wingNodes[wing]` (new, defaulted:
   bespoke geometry that belongs to one wing and is culled with it), `envelope.facade` (under the diorama root,
   roles `.facade`), `envelope.proxies[wing]` or a generated proxy (section 6).
5. **Prize.** Built from `PrizeSpec.parts` at the centre of its hiding container's fixed part, role `.prize`,
   starting hidden. `prizeHome` is a box centred on `home` with size `PrizeSpec.display` (new, defaulted to the
   prize's bounds grown by half).
6. **Lights.** Sky and moon (generic, `Scene/Kit/Sky.swift`), hero spot over the prize home, selection spot and
   rim (re-aimed by `LightRig`), one lamp per room. Wings keep at most 6 lamps; ten lights at once.
7. **Layout**, from the tree: rooms, suspects, evidence, bounds as before; and the delta's fields: `roomOrder`
   (wings, then rooms in spec order), `roomTitles`, `wings`, `wingBounds` (union of the wing's room interiors
   and its wing nodes), `wingTitles`, `roomWing`, `guestSpot` (section 7), `evidenceContainer`, `containers`
   (world bounds of a container's prop, moving part included), `containerRoom`, `hidingContainer`, `hidingPlace`
   (= its container box), `prizeHome`, `prizeRoom`, `hidingRoom`, `briefingRoom`.

Tree:
```
scene
  sky, light.moon
  diorama (.dioramaRoot)
    plinth.<material>, plinth.title
    <envelope nodes>, facade panels (.facade)
    wing.<id> (.wing)                 one per wing; disabled when inactive
      <wing envelope nodes>
      room.<id> (.roomShell) > statics, hit, lamp, figures, evidence, openings (.opening(id)), container hits
    wingProxy.<id> (.wingProxy)       only for dioramas with two wings; hit box `.wing(id)`
    prize (.prize)
    light.hero, light.selection, light.rim
```

Spec additions (all additive with defaults, so DIO specs written against phase 0 still compile):
`PrizeSpec.display`, `EvidencePlacement.scale` (bespoke parts default to 1:1, forms to `evidenceScale`),
`DioramaEnvelope.wingNodes`, and the `WingSpec` helpers `boundaries`, `interior(column:span:)`, `floor(storey:)`,
`roomOrigin(_:)`.

Caching: `DioramaCatalog.blueprint(for:)` caches one blueprint per case ID and case revision for the life of
the process (lock-protected; builds are about 20 ms on a Mac).

## 2. Halley port and golden test

`Scene/Dioramas/HalleyLens.swift` is the observatory as a spec: one wing "observatory" with columns
3.5, 5.5, 3 m and two storeys, the six rooms with the props, lamps and positions of the hand-built builder,
bespoke evidence parts (the five Halley props), the star-chart box as the prize's container with its lid as an
opening, the lens, and `Scene/Kit/Envelopes/HalleyLensEnvelope.swift` (roofs, dome, slit and its stars).

Golden test (`HalleyPortTests`): the hand-built layout was recorded into `AlibiTests/Scene/HalleyGolden.swift`
before `SceneBuilder.halleyLens` was deleted (bounds, rooms, suspects, evidence, hiding place, prize home,
room titles, stats). The spec-built layout matches every box within 1 cm, and nodes, draws, triangles,
materials and lights are no worse. The plinth title drops from 7,978 triangles to a few hundred.

`SceneBuilder.halleyLens(caseFile:)` stays as a one-line forward to the catalog only because four test files
owned by CORE, INT and SGT call it (contract change request 1). The `RoomID` statics stay: Rewind,
Reconstruction, Audio and UI still name them (request 2).

## 3. Figures from a look

`FigureSpec(look:)` maps a `FigureLook` to geometry and a `FigureRig`:
- **Build** gives the coat profile and the rig's proportions: `tall` (Vance's), `short` (Park's), `broad`
  (Bell's), `slight` (narrow, straight, 1.74 m), `stout` (barrel, 1.56 m). `heightScale` (clamped 0.92 to
  1.08) scales the profile and every rig length.
- **Carry** follows the hand prop: under the arm (rolled chart, clipboard), in the hand (torch, lantern,
  watering can, gavel, brush), raised (flute, tray), or nothing. It fixes the prop hand and `propRest`; the
  three Halley figures come out exactly as hand-built.
- **Hair** 8, **accessory** 8, **hand prop** 10, **habit** 6, all built in the kit's own faceted meshes with
  absolute sizes replaced by fractions of the rig so every build wears every option.
- **Habit** is the evasive gesture in `FigurePose.resting`: glasses, keys, bow tie, wring hands, check watch,
  smooth hair.

`FigurePose.resting(mood:activity:rig:subdued:)` is the pose table; the old `suspect:` overload forwards via
`FigureRig.rig(for:)`. The realizer needs each figure's rig but the blueprint carries only the tree, so the
builder registers rigs in `FigureRigs` (lock-protected, keyed by case ID and suspect; rigs are a pure function
of the look, so a repeated registration writes the same value). `FigureComponent` stores its rig at realize
time; the animation system never looks it up per frame.

Distinctness (tested per diorama): any two figures in a case differ in build, coat and hair, and their
silhouettes (coat radius at eight heights, scaled) differ by at least 4 cm somewhere.

## 4. Evidence forms

`Scene/Kit/Props/EvidenceForms.swift`: `PropBuilder.evidence(_ form: EvidenceForm) -> Parts` for the twelve
forms (ledger, ticket, memo, clipboard, key tag, photo, envelope, tool, label, register, tube, display case).
Each is brass plus exactly one other material (two draws), built at 1:1 with its base on y 0, under 600
triangles (display case under 1,500), and recognisable by outline at overview distance. Decoys use the same
forms. Bespoke `parts` still win when a placement gives them.

## 5. Palette themes, materials, the stroke title

- `Palette.materials` adds coats 4 to 8 (21 entries); `Palette.coat(_:)` returns a coat's matte material.
  Per blueprint at most 20 are used (tested).
- `StageMaterials(theme:)` builds colours with `Palette.rgb(_:theme:)`; the realizer, light rig and effects use
  the blueprint's theme. `RealizedScene.theme` carries it. `StageMaterials.uiColor(_:theme:)` for callers.
- `Lettering` gains the full alphabet, digits and `& ' - . ,`; the plinth title uses it in brass at cap height
  0.17 m. An unknown character is a gap, never a crash.

## 6. Wings, proxies, culling and the wing camera

- One wing is active: `ShotPlanner.activeWing(for: snapshot, layout:)` = the wing of the focused room,
  suspect, evidence or container when the focus names one (the reveal beats name the accused's, the hiding
  room's and the prize room's wings), else `snapshot.wing`, else the first wing. Pure.
- `WingStage` (Scene/Stage): inactive wings' subtrees are disabled (figures, lamps, hit targets go with them),
  their proxies enabled; with one wing nothing changes. A switch lands at the midpoint of the camera's move
  (at once when the stage cuts: first apply, frozen, Reduce Motion).
- Picking: suspects and evidence first, then the snap disc (which now includes containers, so a container
  is a 44 pt target on the Duo's outer display), then containers, the other wing's proxy, rooms.
- `LightRig.levels` gives lamps only for the active wing; other lamps are switched off.
- `ShotPlanner.shot(for:layout:aspect:covered:wing:)`: `overview` and `title` frame the active wing when there
  are two (the title keeps the whole model when there is one). Lineup frames the active wing's suspects.
- Generated proxy, when the envelope gives none: the wing's outer box in `wall`, a roof slab in `trim`, and a
  lit window quad per room in `glow`. Three meshes, under 200 triangles. A `.wing(id)` hit box covers it.
- Budget helper: `SceneBlueprint.stats(activeWing:)` counts what is visible with one wing active (the other
  wings' subtrees replaced by their proxies).

## 7. Openings, containers, guest spots, façade

- `OpeningSpec` on a `PropPlacement`: the prop's static part merges into the room; the moving part becomes a
  node at `placement + rotated pivot`, role `.opening(id)`, its mesh offset by `-pivot`. The open pose
  (pivot plus `openOffset`, turned by `openEulerDegrees`, all in the prop's space) is written into the tree as
  an empty sibling node `opening.<id>.open`, because the layout has no field for it; the plugin reads it.
- A container that conceals evidence gets a `.container(id)` hit box over its bounds; the prize's container
  does not (it opens in the reveal only).
- `OpeningsPlugin`: records rest transforms at attach; a container is open when it is in `snapshot.opened`,
  or it is the hiding container and the prize is out or the reveal is at `hidingPlace` or later. Moves in
  0.5 s (cuts when frozen or under Reduce Motion). Concealed evidence stays disabled (no glint, no tap) until
  its container opens. `Effects` no longer moves the Halley lid.
- Guest spot: for each figure, the first clear point 0.85 m to its right, then left, then in front, that stays
  0.35 m inside the room interior and 0.75 m from other figures and evidence. Tested clear.
- Façade: `envelope.facade` nodes are placed under the diorama root with role `.facade(left:)` and indexed by
  the realizer. DEV's `FacadePlugin` drives them.

## 8. Blueprint swap (S2)

`SceneStageView` takes a different blueprint: `StageHolder` keeps the host anchor, fades to night over 0.15 s,
removes the old coordinator's root and camera, builds and adopts a coordinator for the newest requested
blueprint (requests during the fade coalesce to the last), then fades in over 0.15 s. Rewind, replay and
plugins are rebuilt with the coordinator; the camera starts at the new title shot. `StageCache` keeps one
coordinator. Test: cycling six blueprints three times leaves one scene root under the anchor and the same
entity count each time a blueprint returns.

S3 (do disabled or out-of-range lights count against the eight-light limit?): cannot be measured in the
simulator; the wing rule keeps enabled lights at seven per wing either way. Left for the device pass.

## 9. Stage without Halley names

`LightRig` and `Effects` say prize, not lens; the hiding lid comes from the openings. `StageDebug` states and
snapshots come from a layout (`allStates(layout:)`, `snapshot(for:layout:culprit:)`); the old defaults remain
for the debug launch path. `StageTestCard` uses its own room IDs. `scripts/shots.sh --case <id>` passes
`-AlibiCase <id>` so DIO can take contact sheets (UI reads it; until then the default case shows).

QA-8 (close-up framing): the key-log and coat-ticket close-ups put the camera at or above the upper floor's
slab (28 degree pitch from in front of a lower-storey room), so the shot showed the slab's plywood edge or the
room above. `ShotPlanner.shot` now lowers the pitch in 2 degree steps, for any focus inside a room, until the
camera is under the ceiling or its line of sight crosses the room's open front at least 12 cm under it
(`clearsCeiling`). Shots that were already clear do not change.

## 10. Authoring a diorama (for DIO and GEN)

- Return a `DioramaSpec` from `DioramaCatalog.<case>()`; `HalleyLens.swift` and `AlibiTests/Scene/KitFixtures.swift`
  (two wings, every evidence form, concealed items, every build) are the worked examples.
- Grid: a wing's `origin` is its left outer wall face at floor level; `columnWidths` are wall to wall; rooms
  sit on `(column, storey)` cells, `columnSpan` to merge columns. Use `wing.interior(column:span:)` for widths
  and `wing.roomOrigin(room)` to convert. Interior z runs from `RoomBuilder.backFace` (-2.35) to
  `RoomBuilder.front` (2.5); y from 0 to `RoomBuilder.height` (2.8). The top storey has no ceiling: the
  envelope supplies the roof.
- Room IDs, suspects, evidence rooms and the prize come from content, verbatim. Every prop is in room space
  with its base on the surface it stands on (`PropBuilder.deskTop`, `counterTop`, `cabinetTop`).
- Evidence: give a `form`; `parts` only for a bespoke prop (then `scale` defaults to 1). Concealed items set
  `concealedIn` to an `OpeningSpec.id` and sit inside that prop; the prize's `hiddenIn` names one too.
- Figures: a `FigureLook` per suspect, all builds, coats and hairs different within the case. `heightScale`
  within 0.92 to 1.08.
- Envelope: shared `nodes` (sky-line pieces over everything), `wingNodes` per wing (culled with it), two
  `facade` panels for DEV, and `proxies` per wing when the generated box is not good enough (at most 3 meshes,
  1,500 triangles). Name envelope nodes `building.*` (brass is allowed there only for lettering and plaques).
- Lights: one `lamp` per room; at most six rooms per wing keep the ten-light rule.
- Check with `DioramaBuilder.problems(in:)`, then the shared tests (`DioramaBuilderTests`, `DioramaBudgetTests`,
  `FigureLookTests`, `ShotPlannerKitTests` all iterate the catalog), then `scripts/shots.sh --case <id>`.

## 11. Tests (AlibiTests/Scene)

- `HalleyPortTests`: golden layout within 1 cm, stats no worse, rigs of the three figures equal the hand-built
  rigs, room titles.
- `DioramaBuilderTests`: grid maths, right wall forced, problems reported, determinism, every catalog spec
  builds and `hasDiorama` is true exactly for those, no `.text`, `.sphere` or rounded `.box` in any blueprint,
  openings, containers, concealed evidence, guest spots clear, prize inside its container, wings and proxies,
  a synthetic two-wing spec end to end.
- `DioramaBudgetTests`: both rows of PLAN-GAME 4.5 for every buildable spec and the synthetic two-wing spec,
  six rooms a wing, wing envelope 13 x 7 x 5.5 m, proxies at most 3 meshes and 1,500 triangles, build time.
- `FigureLookTests`: every option builds with all ten joints; Halley looks reproduce the old rigs; distinct
  silhouettes; habits pose the free hand; heights stay in range.
- `EvidenceFormTests`: two materials, brass, base on 0, triangle cap.
- `PaletteTests`: themed materials differ per theme; coats in the table.
- `StageKitTests` (RealityKit): openings open and reveal concealed items, the hiding place opens for the
  reveal, one wing shown and the other proxied, the switch at the midpoint, plugin order, idle plugins move
  nothing, six blueprints swapped three times, themed materials, picking order, rigs on figures.
- `ShotPlannerKitTests`: close-ups clear the ceiling (QA-8), wide shots frame the active wing, every wing's
  targets and guest spots at 44 pt on the Duo outer display.
- Existing `SceneBlueprintTests`, `RealizerTests`, `FigurePoseTests`, `MeshMathTests` run on the spec-built
  Halley.

## 12. Deviations

- `SceneBuilder.halleyLens` survives as a forward (see 2); the room statics survive (see 2).
- Rigs reach the stage through a registry instead of the blueprint (the delta leaves `figureRigs` out of
  `SceneLayout`); open poses travel as marker nodes in the tree for the same reason.
- The hiding place's box is computed (box plus lid) and is 4.5 cm taller than the typed one; the golden
  test holds its footprint and floor to 1 cm and documents the difference.
- `StageDebug.snapshot(for:)` without a layout keeps The Halley Lens's IDs for the existing launch path;
  `snapshot(for:layout:culprit:)` and `allStates(layout:)` serve every case.
- Two-wing dioramas show the active wing's suspects in the lineup; showing everyone needs the director's call.

## Contract change requests

1. CORE (`SceneDirectorTests`, `Core/CampaignContractTests`), INT (`Overheard/OverheardTests`), SGT
   (`Scene/RewindTimelineTests`): replace `SceneBuilder.halleyLens(caseFile:)` with
   `DioramaCatalog.blueprint(for:)!`; then KIT deletes the forward.
2. SGT (Rewind, Reconstruction), AU (Audio), UI (`RoomNames`, `StageStub`), CORE (`GameStoreSceneTests`):
   read rooms from the layout or the case so KIT can delete the `RoomID` statics.
3. UI: build the shell's blueprint per case (`DioramaCatalog.blueprint(for:)`); the stage swaps by itself.
   Read `-AlibiCase <id>` in DEBUG for `scripts/shots.sh --case`.
4. CORE/UI: route `SceneTarget.wing` to `switchWing` and `SceneTarget.container` to `open(container:)`.
