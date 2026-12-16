# Alibi 3D — Plan for the diorama edition

Status: draft v1, 2026-12-15. Scope: turn the text MVP (commit `37b1446`, 158 tests) into a 3D game. Audience: spec authors and implementers.
This document extends `docs/PLAN.md`. Everything in PLAN sections 3 to 5 (engine owns the truth, turn pipeline, context strategy, failure handling) is unchanged. Sections 6 and 7 of PLAN are superseded by sections 4 and 5 here. Section 7 below is binding for cross-workstream contracts.

How the platform facts were established (Xcode 27.3, iOS 27.3 SDK):

- **I** = read in the `.swiftinterface` files of `RealityFoundation`, `RealityKit` and `_RealityKit_SwiftUI`.
- **C** = also compiled: a throwaway probe file type-checked against the simulator SDK with `-swift-version 6`.
- **R** = also rendered: a throwaway probe app (two cone figures, a pedestal with a glass box, extruded text, three lights, particles) ran on a cloned iPhone Duo simulator and was screenshotted with `simctl io screenshot --display=1`.

Nothing was tested on hardware. Taps were compiled but not exercised. The probe is not in the repo.

---

## 1. The experience

### 1.1 What the player sees

Pinecrest Observatory as a **cutaway dollhouse on a wooden plinth**, floating in a night sky. The front wall is removed, so every room is visible at once, like a model on a table. Warm lamps inside, cool moonlight outside, a dome with an open slit and stars beyond it. A brass plate on the plinth reads "PINECREST OBSERVATORY".

Layout, seen from the front (x left to right, two storeys of 3 m, 5 m deep, footprint 12 x 5 m):

```
                     ___----- dome (cutaway, slit open) -----___
 upper   +-----------+---------------------------+---------+
         | ARCHIVE   | DOME ROOM                 | EAST    |
         | shelves,  | telescope, lectern,       | STAIRS  |
         | curator's | EMPTY DISPLAY CASE        | landing |
         | desk      | (hero spotlight)          |    /    |
 lower   +-----------+---------------------------+---/-----+
         | GIFT SHOP | RECEPTION HALL            | KEY NOOK|
         | shutter,  | coat check, gala tables,  | cabinet,|
         | till      | front doors               | stairs  |
         +-----------+---------------------------+---------+
         [=============== wooden plinth, brass title ===============]
```

Six rooms, matching the places in the case facts: Dome Room, Archive, Reception hall (with the coat check and front doors), Gift shop, Key nook, East stairs. The board room is not built; its memo sits on the curator's desk.

**Who and what is where**

| Thing | Place | Why there |
|---|---|---|
| Dr. Vance | Dome Room, by the lectern | Her gallery. She stands beside the empty case. |
| Theo Park | Key nook, at the foot of the stairs | His post. The key cabinet is at his shoulder. |
| Marcus Bell | Reception, by the coat check | A guest held at the party, flute in hand. |
| Display case (evidence) | Dome Room | The scene of the incident. |
| Till log | Gift shop, on the register | |
| Key cabinet log | Key nook, clipboard on the cabinet | |
| Coat-check ticket | Reception, on the counter spike | |
| Board sale memo | Archive, curator's desk | |
| The lens (hidden) | Archive, box of star charts | Not interactive until the verdict reveal. |

### 1.2 Camera

**Decision: authored shots with animated moves. No free orbit.** A free camera lets the player get lost inside walls, fights with tap targeting, and makes the art look worse from unplanned angles. A diorama wants a small number of good views.

- Shots: `title`, `overview`, one per room, one per suspect, one per evidence prop, `lineup`, and four reveal beats.
- Tap a room to push in. Tap a suspect or a brass object to push in further. A back control (toolbar item and a tap on empty space) pulls out one level.
- In `overview` and room shots, a horizontal drag turns the plinth, clamped to 25 degrees either way and springing back on release. This gives parallax and the "object in your hands" feeling without any risk. Pinch out is a shortcut for back.
- Moves take 0.6 s ease in-out. With Reduce Motion on, moves become a 0.2 s cross-fade and camera shake is off.
- `realityViewCameraControls` is set to `.none`; see 2.2 for why the built-in controls are not used.

### 1.3 Flow

| Phase | In 3D | 2D on top |
|---|---|---|
| Home | `title` shot: exterior at night, slow turntable, windows glowing. | Title, case card, Start, mode notice. |
| Briefing | Camera flies through the open front into the Dome Room and stops on the empty case under its spotlight. The three figures get a brief rim light in turn as their names appear. | Briefing card with the case text and three suspect chips. "Begin" pulls back to `overview`. The old "evidence on file" list is gone. |
| Explore | `overview`. Undiscovered evidence glints (brass shimmer, a slow sparkle). The HUD shows "Evidence 0/5". The first prompt is "Tap the display case". | HUD chips, toolbar. |
| Examine | Tap a brass prop: camera pushes in, the prop lifts 10 cm and turns slowly. It is added to the notebook on first examine. Afterwards it stops glinting and carries a small paper tag. | Examine card: title, detail, "Added to notebook". |
| Question | Tap a figure: suspect shot, selection spotlight on, other rooms dim to 40%. The figure listens, thinks while the model works, and bobs as text streams. | Chat (bottom sheet or the other half of the fold). |
| Present | The player picks a notebook item in the chat as today. A copy of the prop (or a paper card for a statement) pops up in front of the figure. No effect: a shrug and the evasive pose. A broken lie: the caught beat. | The reply bubble. |
| Accuse | Opening the accusation sheet moves to `lineup`: all three figures lit by separate beams, everything else dark. The culprit chosen in the sheet gets the hard beam. Tapping a figure also sets the sheet's picker. | `AccusationSheet`, unchanged in content. |
| Judging | House lights drop, the dome slit glows, slow camera drift. | A one-line caption instead of the modal overlay. |
| Verdict | The reveal, below. | Verdict panel after the last beat. |

**The reveal** is four beats, auto-advancing, skippable with a tap:

1. `accused` — hard spotlight on the accused figure.
2. `archive` — camera travels to the archive; the lid of the star-chart box lifts.
3. `lensFound` — the lens rises out of the box, brass and glass catching a warm light, with a burst of particles.
4. `restored` — cut to the Dome Room: the lens is back on its velvet stand and the true culprit stands in the spotlight in the caught pose.

Outcome changes the acting, not the facts (the solution is always revealed, as today):

- `solved`: the accused plays the caught beat in step 1; warm light through steps 3 and 4.
- `rightCulpritWeakCase`: the accused holds the evasive pose in step 1 and only slumps in step 4; light stays cool. "You were right, but you had not shown it."
- `wrongCulprit`: the accused shrugs in step 1 and their beam cuts out; in step 4 the beam lands on the real culprit.

After step 4 the verdict panel shows the outcome badge, grades, judge summary and the lie list (the existing `VerdictView` content).

### 1.4 How chat and notebook coexist with the scene

The scene is always on screen during a game. Text lives in one **case panel** with two tabs, Interrogation and Notebook. Where the panel sits depends on width (section 4): the other side of the fold when unfolded, a bottom sheet on a single display. The scene never shows long text; it shows who is speaking and how they feel. The panel never hides the speaking figure: the camera shot is re-framed into the unobscured part of the scene view.

A "People" list stays in the panel as a non-3D way to select a suspect, so VoiceOver users and anyone who dislikes tapping small figures can play.

### 1.5 Evidence collection

**Decision: all five items must be found in the scene.** None is in the notebook at the start. Finding them is the reason to look around the diorama, and it paces the opening: the player meets each room before the first interview.

Guard rails, so discovery never blocks a win:

- Every item is findable from the first second. No locks, no ordering, no item gated behind a statement.
- Undiscovered items glint, and the HUD shows the count. After two minutes with items missing, the HUD chip pulses. Opening the accusation sheet with items missing shows one line: "You have not searched everywhere."
- Examining costs nothing. Questions remain the only limited resource.

**Engine changes this implies** (all additive; `Contracts/` is untouched):

| File | Change |
|---|---|
| `Resources/Cases/halley-lens.json` and `scripts/gen_case.py` | All five evidence items get `"availableAtStart": false`. The field already exists. |
| `Engine/GameState.swift` | Add `mutating func collect(_ evidence: EvidenceID) -> NotebookEntry?` (nil when already collected) and `func hasCollected(_ evidence: EvidenceID) -> Bool`. No new stored property: the notebook is the record, so `Codable` is unchanged. `init` is unchanged and now yields an empty notebook for this case. |
| `Engine/CaseValidator.swift` | Add `func validate(_ caseFile: CaseFile, discoverable: Set<EvidenceID>) -> [String]`. Reachability starts from `availableAtStart` evidence plus `discoverable`, at zero question cost. The existing `validate(_:)` forwards with an empty set. |
| Tests | `CaseValidatorTests` pass the scene's evidence set as `discoverable`; the negative tests remove an ID from that set where they used to flip `availableAtStart`. One `GameStateTests` case changes. New: `collect` tests. |

Where each item sits is scene data, not case data. It lives in `Scene/` (the diorama is hand-built for this case anyway), and a test asserts that every evidence ID in the case file has an interactable prop. `present`, `accuse`, `VerdictRules`, `SuspectMind` and both AI paths are untouched: they already work from the notebook.

### 1.6 What the figures are allowed to show

Emotion must not become a lie detector. `Claim.kind` (cover, deflection, truth) is engine-internal until the verdict, so the scene never reads it. Moods come from signals the player could work out for themselves:

| Mood | Shown when |
|---|---|
| `calm` | Default. |
| `evasive` | The suspect's last reply was a dodge the player can already see: a fallback or deflect line, a reply with no claims, or a presented item that had no effect. |
| `nervous` | **The tell.** The notebook holds something that would break one of this suspect's stories and it has not been presented to them yet. |
| `caught` | Their latest message broke a story (`reply.brokeMemories` is not empty). Holds until the next exchange with them, then they rest in a subdued version of calm. |

The tell is a deliberate hint: it says "something you carry worries this person", not which item and not which statement. All three suspects have a secret, so it does not point at the culprit. It replaces the guesswork a small model's vague replies can cause. It is one constant (`SceneDirector.tellsEnabled`) and can become a difficulty setting later.

---

## 2. RealityKit on iOS 27: what exists

SceneKit is not used (deprecated per the brief; all 3D goes through RealityKit).

### 2.1 View and scene

| Need | API | Status |
|---|---|---|
| SwiftUI host | `RealityView(make:update:)` and `RealityView(make:update:placeholder:)`, iOS 18+. On iOS the content type is `RealityViewCameraContent`. | R |
| Non-AR camera | `content.camera = .virtual` (`.spatialTracking` is the AR one). | R |
| Our own camera | An entity with `PerspectiveCameraComponent(near:far:fieldOfViewInDegrees:)` added to the content drives the view. `fieldOfViewOrientation` exists. `OrthographicCameraComponent` also exists. | R |
| Background | `content.environment = .default` or `.skybox(EnvironmentResource)`. With the default, the SwiftUI `.background` colour showed behind the scene in the probe. | R |
| Render settings | `content.renderingEffects.antialiasing = .multisample4X`, plus `.depthOfField`, `.motionBlur`, `.cameraGrain`, `.dynamicRange`, and `customPostProcessing` (iOS 26). | C |
| Frame events | `content.subscribe(to: SceneEvents.Update.self, ...)`. | R |
| Projection and hit tests | `RealityViewCameraContent` conforms to `RealityCoordinateSpaceProjecting`: `project(point:to:)`, `ray(through:in:to:)`, `entity(at:in:)`, `entities(at:in:)`, `hitTest(point:in:query:mask:)`. | C |
| SwiftUI views inside the scene | No `ViewAttachmentComponent` or attachments API appears in any of the three iOS interfaces. | I (absent) |

Consequence of the last row: labels in the scene are 3D text; all other UI is ordinary SwiftUI layered over or beside the `RealityView`.

### 2.2 Camera control

`View.realityViewCameraControls(_:)` exists on iOS 18+ with `CameraControls.none`, `.tilt`, `.pan`, `.orbit`, `.dolly`, and `content.cameraTarget` sets what they pivot on (I, C). The interface shows no way to clamp their range or to animate them to a shot. So we pass `.none` and move our own camera entity with `Entity.move(to:relativeTo:duration:timingFunction:)`, which returns an `AnimationPlaybackController` (C). The clamped turntable drag is a plain SwiftUI `DragGesture` that rotates the diorama root.

### 2.3 Tap targeting

- `SpatialTapGesture().targetedToAnyEntity()`, `.targetedToEntity(_:)`, `.targetedToEntity(where:)` exist on iOS 18+ and deliver `EntityTargetValue` with `.entity` (C).
- A tappable entity needs `InputTargetComponent()` and a `CollisionComponent(shapes:)`. Shapes come from `ShapeResource.generateBox / generateSphere / generateCapsule / generateConvex` (C).
- Fallback if the gesture route misbehaves: a plain `SpatialTapGesture` plus `content.entity(at:in:)`.
- `GestureComponent` (iOS 26) exists but is not needed.

Collision shapes are deliberately fatter than the art: one capsule per figure, one padded box per evidence prop, one box per room. The tapped entity is walked up to the nearest ancestor carrying our `InteractableComponent`.

### 2.4 Lighting

| API | Notes | Status |
|---|---|---|
| `DirectionalLightComponent(color:intensity:)` with `DirectionalLightComponent.Shadow`, `shadowProjection = .automatic(maximumDistance:)`, `depthBias` | Moonlight. Soft shadows on the floor. | R |
| `PointLightComponent(cgColor:intensity:attenuationRadius:)`, `attenuationFalloffExponent` | Room lamps. Point light shadows are marked unavailable on iOS. | R |
| `SpotLightComponent(color:intensity:innerAngleInDegrees:outerAngleInDegrees:attenuationRadius:)` with `SpotLightComponent.Shadow()` | Hero and selection beams. | R |
| `DynamicLightShadowComponent(castsShadow:)` | Per-entity opt in or out of shadow casting. | R |
| `ImageBasedLightComponent`, `ImageBasedLightReceiverComponent`, `EnvironmentResource(equirectangular: CGImage, options:)` | Ambient fill from a gradient drawn in Core Graphics at launch, so no image file. | I |
| `BloomComponent(scope:)`, `BloomOptionsComponent` (`strength`, `threshold`, `blurRadius`), `ToneMappingComponent(exposure:...)` | New in iOS 27. Compiled and set in the probe, but no halo was visible around an emissive sphere in the simulator. Treated as optional polish. | C |
| `SpotLightComponent.ProjectiveTexture` | New in iOS 27 (a gobo). Not used. | I |
| `GroundingShadowComponent` | Exists; we use real light shadows instead. | C |

Lights, `OpacityComponent`, `Transform`, `ModelComponent`, `ParticleEmitterComponent`, bloom options and tone mapping are implicitly animatable: `Entity.animate(_ animation: SwiftUI.Animation, body:completion:)` (iOS 26) animates changes made inside the closure (C). This is how lights dim and change colour.

### 2.5 Meshes, all generated in code

| API | Status |
|---|---|
| `MeshResource.generateBox(size:cornerRadius:)`, `generateBox(width:height:depth:cornerRadius:splitFaces:)`, `generatePlane(width:depth:cornerRadius:)`, `generateSphere(radius:)`, `generateCylinder(height:radius:)`, `generateCone(height:radius:)` | R |
| `MeshResource.generateText(_:extrusionDepth:font:containerFrame:alignment:lineBreakMode:)` with a `UIFont` | R |
| `MeshResource(extruding: SwiftUI.Path, extrusionOptions:)` with `ShapeExtrusionOptions` (`extrusionMethod = .linear(depth:)`, `chamferRadius`, `chamferMode`, `materialAssignment`); also `MeshResource(extruding: AttributedString, ...)` | C |
| `MeshDescriptor` (`positions`, `normals`, `primitives = .triangles / .polygons / .trianglesAndQuads`, `materials = .allFaces / .perFace`) and `MeshResource.generate(from: [MeshDescriptor])` | C |
| `LowLevelMesh`, `MeshInstancesComponent` with `LowLevelInstanceData` (iOS 26), `TextComponent` (iOS 18) | I, not needed |

### 2.6 Materials

- **`PhysicallyBasedMaterial`** is the workhorse: `baseColor`, `roughness`, `metallic`, `emissiveColor`, `emissiveIntensity`, `clearcoat`, `blending = .transparent(opacity:)`, `faceCulling` (R: matte paint, metal text and glass all rendered).
- **`UnlitMaterial`** (`color`, `blending`) for stars, glows and anything that must ignore lighting (C).
- **`ShaderGraphMaterial` is not used.** Its initialisers load from a file, URL or `Data` (`init(named:from:in:)`, `init(materialXLabel:data:)`), which means an authored asset. iOS 27 adds `ShaderGraphMaterial.Program(descriptor:)` built from a `ShaderGraph.ShaderGraph` value, but I could not find that module's interface in the SDK's public frameworks, so it cannot be planned against.
- `CustomMaterial` needs a Metal shader file. Not used.

The style therefore comes from shape, flat colour and light, not from shaders. That is a constraint the art rules in section 3 are written for.

### 2.7 Animation

| API | Use |
|---|---|
| `Entity.move(to:relativeTo:duration:timingFunction:)` | Camera moves, prop lift, lens rise. C |
| `Entity.animate(_:body:completion:)` | Light and opacity changes, room dimming. C |
| `FromToByAnimation<Transform or Float>` with `bindTarget: .transform / .opacity`, `.repeatingForever()`, `AnimationResource.generate(with:)`, `.sequence(with:)`, `.group(with:)`, `playAnimation(_:transitionDuration:)`; `OrbitAnimation` | Title turntable, evidence turn. C |
| `System` (`init(scene:)`, `update(context:)`), `EntityQuery(where: .has(...))`, `context.entities(matching:updatingSystemWhen: .rendering)`, `registerSystem()`, `Component.registerComponent()` | Figure acting. C |
| `EntityAction` family (`SpinAction`, `EmphasizeAction`, `FromToByAction`) | Exists, not needed. I |

**Decision: figures are animated by one custom `System`, not by animation resources.** Each figure has a target pose and a set of oscillators (breathing, sway, tremble, talk bob). The system eases the current pose toward the target every frame and adds the oscillators. Mood changes can interrupt each other at any moment and always blend; the maths is pure and unit-testable.

### 2.8 Particles and accessibility

- `ParticleEmitterComponent` (iOS 18): `emitterShape`, `emitterShapeSize`, `speed`, `burstCount`, `burst()`, `isEmitting`, `mainEmitter.birthRate / lifeSpan / size / color`. With no image set, particles drew as small round dots in the simulator (R). Used for evidence sparkle, the caught burst, a sweat drop, dust in the spotlight, and the lens reveal.
- `AccessibilityComponent` (`label`, `traits`, `isAccessibilityElement`) exists from iOS 17 (C). Figures and props get labels; the People list is the guaranteed path.

### 2.9 Simulator observations from the probe

- RealityKit renders in the iPhone Duo simulator through `com.apple.metal.simulator`. Lit PBR, directional and spot shadows, transparency, extruded text and particles all appeared.
- On a freshly cloned simulator the first frame took more than 8 s (a screenshot at 8 s still showed the launch screen). Plan for a placeholder and take screenshots only after a readiness signal.
- The outer display has a status and camera housing on the right edge that overlaps full-bleed content. Scene framing and HUD must keep clear of it.
- `--display=3` (inner) returned an all-black image while the device was folded.
- I did not get a trustworthy frame rate from the probe. Performance numbers in 3.6 are budgets, not measurements.

---

## 3. The procedural art system

### 3.1 Two layers: blueprint, then entities

Builders do not create RealityKit entities. They return a **blueprint**: a tree of plain value types (`NodeSpec`) describing shape, material, transform, light and role. A small `Realizer` turns a blueprint into entities.

Why: the whole scene can be built, counted and checked in unit tests with no renderer; budgets become assertions; two workstreams can work on art and on the stage without sharing RealityKit code.

```
Palette ─┐
Lathe ───┤
PropBuilder ──┐
FigureBuilder ─┼─> RoomBuilder ─> SceneBuilder.halleyLens() ─> SceneBlueprint ─> Realizer ─> Entity tree
```

| Builder | Makes |
|---|---|
| `Palette` | Named colours and the material table. The only place a colour literal may appear. |
| `Lathe` / `MeshMath` | Pure geometry: revolve a 2D profile into triangles, extrude an outline, merge meshes, count triangles. |
| `PropBuilder` | Furniture and objects: display case, lectern, telescope, till, shutter, key cabinet, coat rack, shelves, star-chart box, lamps, the lens, the five evidence props. |
| `FigureBuilder` | A figure from a `FigureSpec` (height, body profile, accent colour, hair, accessory, prop). Emits the standard joints. |
| `RoomBuilder` | A room shell (floor slab, back wall, side walls, skirting, doorway cut-outs) plus its props, lamp and name plate. |
| `SceneBuilder` | Plinth, six rooms, dome, sky, three figures, light rig, anchors. Returns `SceneBlueprint` with its `SceneLayout`. |

### 3.2 Style rules

The look is **"museum model at night"**: a hand-made miniature with chunky bevelled forms, matte paint, a few brass accents and theatrical light.

1. **Every edge is bevelled.** Boxes use `cornerRadius` of 2 to 4 cm. Sharp default cubes are what makes primitive art look like a placeholder.
2. **Faceted rounds.** Round objects are lathed with 12 to 20 segments and flat normals, so facets are visible and consistent. System spheres are used only for heads, eyes and lamp globes.
3. **Nothing is a bare primitive.** Every prop is at least three parts with a clear silhouette: a base, a body and a detail in a second material.
4. **Thick walls and floors.** Walls are 15 cm, floors 20 cm, and the cut edge facing the camera is painted a lighter "plywood" tone, so it reads as a sliced model.
5. **Three values per room.** Floor darkest, walls mid, props lightest or accent. No two adjacent surfaces share a value.
6. **Brass means "tap me".** Brass is reserved for evidence props, the lens and the title plate. Nothing decorative is brass.
7. **Matte by default.** Roughness 0.8 to 0.9, metallic 0. Exceptions: brass (metallic 1, roughness 0.35), glass (opacity 0.18, roughness 0.05), velvet (roughness 1).
8. **Colour comes from light as much as paint.** Structure is desaturated blue; warmth comes from the lamps.
9. **No gradients, no textures.** Flat tints only. Detail is geometry: skirting boards, shelf books as small boxes, paper as thin slabs.
10. **Text is sparing.** Extruded brass capitals for the plinth title and one small name plate per room. System font, heavy weight.

### 3.3 Palette

| Name | Hex | Use |
|---|---|---|
| `night` | `#0A0D1F` | Sky, view background |
| `slateDeep` | `#1B2340` | Floors |
| `slate` | `#2B3560` | Walls |
| `slateLight` | `#46538A` | Trim, shelves, stairs |
| `plywood` | `#C9A77A` | Cut edges of walls and floors |
| `walnut` | `#4A2F22` | Plinth, furniture |
| `velvet` | `#7A1F33` | Display stand, rope, gala cloths |
| `brass` | `#D4A64A` | Evidence, lens, title |
| `paper` | `#EFE6D2` | Logs, tickets, memo, tags |
| `lampWarm` | `#FFB866` | Lamp light and globes |
| `moon` | `#AFC4FF` | Moonlight |
| `skin` (three tones) | `#F0C9A8`, `#C98F6B`, `#8A5A3C` | Heads and hands |
| `vanceTeal` | `#1F6F6B` | Dr. Vance |
| `parkMustard` | `#D9962E` | Theo Park |
| `bellBurgundy` | `#8E2A3D` | Marcus Bell |
| `alarm` | `#FF5A4A` | The caught beat only |

Park's mustard is a paint colour, not metal, and is kept clearly more orange than brass. A unit test checks that each suspect accent has a luminance contrast of at least 3:1 against `slate`.

### 3.4 Figures

Peg-doll proportions, 1.5 to 1.8 m tall at scene scale. No legs and no arms: a lathed body that reads as a coat, a large head (about 1/3.5 of the height), and two **floating hands**. Hands, brows, eyes, head and lean are the whole acting vocabulary, and they are enough.

Standard joints on every figure: `root`, `body`, `head`, `browL`, `browR`, `eyeL`, `eyeR`, `handL`, `handR`, `prop`. About 14 mesh parts each.

| | Dr. Vance | Theo Park | Marcus Bell |
|---|---|---|---|
| Silhouette | Tallest, narrow, long coat flaring at the hem | Shortest, round, wide at the middle | Medium, broad shoulders tapering down |
| Colour | Teal coat | Mustard coveralls | Burgundy jacket |
| Head detail | Grey hair in a bun, round glasses | Flat cap with a brim | Slick hair cap, bow tie |
| Prop | Rolled star chart under one arm | Key ring at the belt, torch in hand | Champagne flute, camera on a strap |
| Evasive habit | Adjusts her glasses | Looks at his keys | Straightens his bow tie |

**Emotional states**, each built from pose, motion and light so it reads even in a still screenshot:

| Mood | Pose | Motion | Light |
|---|---|---|---|
| Calm | Upright, hands low or resting on the prop, brows level | Slow breathing (0.25 Hz), blink every 4 s | Warm, soft selection beam |
| Evasive | Body turned 25 degrees from the camera, head further, leaning back 6 degrees, one hand up at the collar, brows low and flat | Glances back toward the camera every 2.5 s, then away | Beam 30% dimmer and cooler, so half the face falls into shadow |
| Nervous | Shoulders up (body squashed 4%), hands together in front, brows raised at the inner ends, eyes 15% larger | Fast shallow breathing (0.9 Hz), hands fidget in small circles, fine tremble, an occasional sweat-drop particle | Amber rim light with a slight flicker |
| Caught | Recoil: hops back 12 cm with squash and stretch, hands fly up, eyes 40% larger, brows shoot up. Then a slump: leaning forward 10 degrees, head down, hands hanging | The recoil takes 0.25 s; brass-coloured particle burst; camera punches in 8% with a short shake. Then slow, heavy breathing | Beam snaps to a hard `alarm` tint for half a second, then drains to cool white |

Activity is layered on top of mood: `listening` leans 3 degrees toward the camera; `thinking` tilts the head and lifts a hand to the chin; `talking` adds a head bob and small hand beats, pulsed each time the streamed text grows, so the figure moves in time with the words appearing.

### 3.5 Lighting rig

| Light | Type | Colour | Shadows | Notes |
|---|---|---|---|---|
| Moon | Directional, from the upper right front | `moon` | Yes | Always on. The only light in `title`. |
| Fill | Image-based light from a generated gradient | Night blue to faint warm horizon | No | Stops unlit sides going black. Fallback: the default environment. |
| Room lamps (6) | Point, radius 3.5 m | `lampWarm` | No | One per room, each with a visible emissive globe. Dimmed to 40% in rooms that are not in focus. |
| Hero | Spot on the display case | Warm white | Yes | On from the briefing onward. |
| Selection | Spot that follows the selected suspect | By mood | No | One instance, moved between figures. |
| Rim | Point behind the selected figure | By mood | No | Separates the figure from the wall. |

At most 10 lights exist, at most 2 cast shadows, and lamps in unfocused rooms are dimmed. Glows are faked with a slightly larger transparent unlit shell around each lamp globe, so the look does not depend on bloom. Where bloom works it is added on the diorama root with `BloomComponent(scope: .hierarchical)`.

The dome is a lathed hemisphere with the front quarter cut away and a slit. The sky is one merged mesh of about 300 small unlit quads on a 30 m shell, plus a moon disc. One draw call.

### 3.6 Performance budget

| Item | Budget |
|---|---|
| Entities in the scene | 350 or fewer |
| Drawn meshes (draw calls) | 150 or fewer |
| Triangles | 60,000 or fewer |
| Unique materials | 16 or fewer, all from `Palette`, cached |
| Lights | 10 or fewer, 2 with shadows |
| Particle emitters alive | 3 or fewer; steady birth rates of 30 per second or less |
| Scene build time | Under 300 ms on device; built once per app launch |
| Frame rate | 60 fps on device, 30 fps or better in the simulator |

How the budget is met: static geometry in each room is merged into one mesh per material by `MeshMath.merge` (about 6 draw calls a room); only figures, evidence props, the lens, lids and doors stay separate; lathes use 12 to 20 segments. Triangle counts of the system primitives are not documented, so a test measures them once through `MeshResource.contents` and the blueprint's estimate uses those numbers.

---

## 4. Layout on iPhone Duo and iPhone

### 4.1 Structure

One `SceneStageView` (the `RealityView`) is created once in `RootView` and stays alive across home, briefing, investigation and verdict. Phases change the snapshot it is given, never the view. This avoids rebuilding the scene and the multi-second first-frame cost.

```
Inner display, regular width                 Outer display or iPhone, compact width

+---------------------+------------------+   +----------------------+
|                     | [Talk | Notebook]|   |  toolbar (system)    |
|   3D SCENE          | Theo Park 7 left |   |                      |
|   (primary)         |                  |   |   3D SCENE           |
|                     | chat transcript  |   |   full screen        |
|   HUD: Evidence 3/5 |                  |   |   HUD chips          |
|   back, Accuse      | [present][input] |   +----------------------+
+---------------------+------------------+   | case panel (sheet)   |
     fold: ArrangementView keeps each        | peek / medium / large|
     half clear of it                        +----------------------+
```

- **Regular width**: `ArrangementView { SceneStageView } secondary: { CasePanel }` with `.arrangementViewStyle(.split)`. The scene is on one side of the fold and the panel on the other. Half open on a table, the system stacks them: scene on the upright half, panel on the flat half. This is the same container the verdict and briefing screens already use through `AdaptiveArrangement`; a sibling wrapper `StageArrangement` is added because the scene must not be put in a `ScrollView`.
- **Compact width**: the scene fills the screen. `CasePanel` is a non-modal sheet that is always present during the investigation: `.presentationDetents([.height(96), .medium, .large])`, `.presentationBackgroundInteraction(.enabled(upThrough: .medium))`, `.interactiveDismissDisabled()`. At the 96 pt peek it shows the selected suspect's name, questions left and the last line of the reply. Selecting a suspect raises it to medium; tapping the scene background lowers it.
- **`NavigationSplitView` is retired from the investigation screen.** It was right for a list-and-detail layout; a 3D stage is not a sidebar. A `NavigationStack` with a hidden toolbar background still wraps the shell, so Accuse, Back, Notebook and the overflow menu remain standard `.toolbar` items and the system can move them to the vertical strip. All the Duo rules in PLAN section 6 still apply: branch on size class only, no device or orientation checks, every toolbar item a `Label`.
- Examine card: an overlay at the bottom of the scene half in regular width; a small sheet in compact width.
- The scene view reads `GeometryProxy.reservedRegions(kind: .occlusion)` and tells the stage how much of its frame is covered (by the sheet and by reserved regions), so shots are framed in the visible part.

Folding or unfolding mid-game keeps everything, because selection, focus, draft and transcript already live in `GameStore`, and the stage view is the same instance in both arrangements.

### 4.2 How `GameStore` drives the scene

One direction only: **store state → `SceneDirector` (pure function) → `SceneSnapshot` (value) → stage applies the difference.** The stage holds no game state and sends back only taps.

```
tap on figure ─> onTap(.suspect(id)) ─> store.handleSceneTap ─> store.select(id)
                                                                      │
store fields change (Observation) ─> SceneDirector.snapshot(from:) ───┘
        └─> SceneStageView(snapshot:) ─> RealityView update: ─> StageCoordinator.apply(old, new)
```

| Store state | Snapshot field | What the stage does |
|---|---|---|
| `selectedSuspect` | `focus = .suspect(id)`, `suspects[id].isSelected` | Camera move, selection beam and rim on that figure, other rooms dim. |
| `isAnswering`, `streamingText == nil` | `activity = .thinking` | Thinking pose. |
| `streamingText` grows | `activity = .talking`, `talkPulse` increments | Talk bob, pulsed per increment. |
| A final reply with `brokeMemories` | `mood = .caught` | Recoil, burst, alarm light, camera punch. Played once on the change into `.caught`. |
| Notebook and case data | `mood = .nervous / .evasive / .calm` | Pose and light blend over 0.4 s. |
| `pendingMove` is a `.present` | `presented` | The prop copy pops up in front of the figure. |
| `examining` | `focus = .evidence(id)`, `evidence[id] = .examining` | Push in, lift and turn. |
| Notebook contains evidence | `evidence[id] = .collected` | Glint off, paper tag on. |
| Accusation sheet open | `focus = .lineup`, `lighting = .lineup` | Three beams. |
| `isJudging` | `lighting = .judging` | House lights down. |
| `phase == .verdict`, `revealBeat` | `focus = .reveal(beat)`, `lensLocation` | The reveal sequence. |

The talk pulse is derived by the store from the length of `streamingText`, so the pure director does not need time or history.

---

## 5. What stays, changes and goes

### 5.1 New folder layout

```
Alibi/Scene/
  Model/        pure Swift: Foundation and simd only
    SceneContracts.swift     the types in section 7
    SceneDirector.swift      game state -> SceneSnapshot
    ShotPlanner.swift        CameraFocus + layout + aspect -> CameraShot
    FigurePose.swift         pose values, blending, oscillators, mood tables
    Blueprint.swift          NodeSpec, ShapeSpec, MaterialSpec, LightSpec, SceneBlueprint, SceneLayout
    MeshMath.swift           lathe, extrude, merge, triangle counts
  Kit/          pure Swift builders that return blueprints
    Palette.swift, PropBuilder.swift, FigureBuilder.swift, RoomBuilder.swift, SceneBuilder.swift
  Stage/        the only folder that imports RealityKit
    Realizer.swift           blueprint -> entities
    SceneStageView.swift     RealityView host, gestures, placeholder
    StageCoordinator.swift   applies snapshot differences
    CameraRig.swift, LightRig.swift, FigureAnimationSystem.swift, StageComponents.swift, Effects.swift
    StageDebug.swift         launch-argument scene states for screenshots
AlibiTests/Scene/            tests listed in section 6
scripts/shots.sh             screenshot contact sheet
```

**Layering rules, added to `scripts/check.sh`:**

- `Scene/` never imports FoundationModels.
- `import RealityKit` appears only under `Scene/Stage/`.
- `Scene/Model/` and `Scene/Kit/` import only Foundation and simd. No SwiftUI, UIKit or RealityKit.
- `Engine/` and `Contracts/` stay Foundation-only; the existing checks are unchanged.
- `Scene/` does not reference `GameStore`. The store builds a plain `SceneInput`.
- Colour literals appear only in `Palette.swift`.

### 5.2 Existing code

| File | Fate |
|---|---|
| `Contracts/*` | Unchanged. |
| `Engine/GameState.swift`, `CaseValidator.swift`, case JSON, `gen_case.py` | Small additive changes (1.5). |
| `AI/*` | Unchanged. |
| `UI/GameStore.swift` | Extended: `collect`, `examine`, `handleSceneTap`, scene focus, reveal beats, talk pulse, `sceneInput` (section 7). Existing API and tests keep working. |
| `UI/RootView.swift` | Rewritten: persistent stage with phase overlays on top. |
| `UI/Investigation/InvestigationView.swift` | Replaced by `GameShellView` (the 4.1 structure). `JudgingOverlay` is removed. |
| `UI/Investigation/CaseBoardView.swift` | Replaced by `CasePanel` (tabs: Talk, Notebook, People). |
| `InterrogationView`, `MessageBubble`, `ComposerView`, `NotebookView`, `SuspectListView`, `EntryRow` | Kept, hosted in `CasePanel`. `SuspectListView` becomes the People tab. |
| `UI/Home/HomeView.swift`, `BriefingView.swift` | Become overlay cards on the stage. The starting-evidence list is removed from the briefing. |
| `UI/Accusation/AccusationSheet.swift` | Kept. Reports its open state and picked culprit to the store. |
| `UI/Accusation/VerdictView.swift` | Content kept. No longer a full-screen cover: it appears in the panel position after the reveal. |
| `UI/Shared/Theme.swift` | Dark, night-toned variants so panels match the scene. Scene colours stay in `Palette`. |
| `UI/Shared/AdaptiveArrangement.swift` | Kept; `StageArrangement` added beside it. |
| New in `UI/` | `Shell/GameShellView.swift`, `Shell/CasePanel.swift`, `Shell/StageArrangement.swift`, `Shell/SceneHUD.swift`, `Shell/ExamineCard.swift`. |

---

## 6. Testing

### 6.1 Unit tests (Swift Testing, no renderer needed)

**Blueprint** (`SceneBlueprintTests`)
- Every suspect ID and evidence ID in the shipped case has exactly one interactable node; every `RoomID` has one. The evidence set is the `discoverable` set given to `CaseValidator`, and the case validates with it.
- Budgets from 3.6: node count, drawn mesh count, estimated triangles, unique materials, light count, shadow-casting light count.
- Every figure has all standard joints. Every material comes from `Palette`.
- Nothing floats or sinks: each prop's bounds rest on its room's floor within 1 cm. No two interactable bounds overlap.
- Building twice gives equal blueprints (deterministic).

**Director** (`SceneDirectorTests`), table-driven over `SceneInput`:
- Each row of the table in 4.2.
- Mood rules in 1.6, including: `nervous` appears only when an unpresented breaking proof is in the notebook; a cover or deflection reply alone never changes mood (the no-lie-detector rule); `caught` holds until the next exchange.
- Reveal beats per outcome; `lensLocation` at each beat.

**Shots** (`ShotPlannerTests`)
- For portrait, landscape and near-square aspect ratios, and with 0%, 45% and 60% of the view covered: the focus target's bounds project inside the visible rectangle.
- In `overview`, every figure and evidence collision shape projects to at least 44 pt on its shorter side at 390 x 844 pt. If not, the collision shapes are padded until it does.

**Poses** (`FigurePoseTests`)
- Any two moods differ by a set threshold in at least three joints (readability as a number).
- Blending is continuous and reaches the target; oscillators are bounded; Reduce Motion halves amplitudes.

**Engine and store**
- `GameState.collect`: adds once, returns nil the second time, survives a `Codable` round trip.
- `GameStore`: tapping evidence examines (no collection) and `take` collects; tapping a suspect selects; reveal beats advance with zero delay in tests; existing send, present, pin, cancel and accuse tests still pass.
- `ScriptedPlaythroughTests`: the reference solution now collects the items it presents first.

**Realizer** (`RealizerTests`, runs in the app test host): realizing the shipped blueprint yields the expected entity count; each interactable has `InputTargetComponent` and `CollisionComponent`; triangle totals read from `MeshResource.contents` are within budget.

### 6.2 Screenshot verification in the simulator

DEBUG launch arguments make any state reachable without touching the screen:

| Argument | Effect |
|---|---|
| `-AlibiForceScripted YES` | Existing. |
| `-AlibiScene <state>` | Jump to a state: `title`, `briefing`, `overview`, `room-domeRoom` (and the other rooms), `suspect-vance-calm` / `-evasive` / `-nervous` / `-caught` (and the other suspects), `examine-till-log`, `present-hit`, `lineup`, `reveal-accused` / `-archive` / `-lensFound` / `-restored`. |
| `-AlibiSceneFreeze YES` | Oscillators at phase zero, particles in a fixed pose, camera settled. Makes images repeatable. |
| `-AlibiForceLayout split` or `stacked` | Overrides the size-class branch so both compositions can be captured on any display. |

`scripts/shots.sh` clones a simulator (never the shared ones, per `docs/specs/README-agents.md`), installs the build, and for each state launches the app, waits for the log line `ALIBI_STAGE_READY` (first frame can take many seconds), then runs:

```
xcrun simctl io <udid> screenshot --display=1 build/shots/<state>-outer.png
```

On the iPhone Duo simulator display 1 is the outer display and display 3 is the inner display. The inner display cannot be unfolded from the command line and captures black while folded. So:

- Automated: outer display with both `-AlibiForceLayout` values, plus an iPhone 17 simulator in portrait.
- Manual, once per milestone: a person unfolds the simulator in its window, then `--display=3` captures the real inner layout, fully open and half open.

Screenshots are reviewed against a rubric, by a person or by an agent reading the images. There is no pixel-diff baseline in the MVP, because simulator and device rendering differ. Rubric:

1. Each suspect is identifiable by silhouette alone (check a thresholded black and white copy).
2. The four mood screenshots of one suspect can be told apart without labels.
3. All brass evidence props are visible in `overview`.
4. Nothing interactive is under the outer display's camera housing or a panel.
5. No bare unbevelled primitive is visible; no surface is pure black.
6. The empty display case is the brightest thing in the Dome Room.

---

## 7. Workstreams and contracts

Three workstreams. The integrator first commits `Scene/Model/SceneContracts.swift` and `Blueprint.swift` verbatim from this section, plus the engine changes in 1.5 (they are small and everything depends on them). The rules in `docs/specs/README-agents.md` apply: spec first, own folders only, own derived data and simulator clone, no commits.

### 7.1 Shared contracts (verbatim)

```swift
// Scene/Model/SceneContracts.swift
import Foundation
import simd

enum RoomID: String, CaseIterable, Codable, Sendable {
    case domeRoom, archive, reception, giftShop, keyNook, eastStairs
}

enum SceneTarget: Hashable, Sendable {
    case room(RoomID)
    case suspect(SuspectID)
    case evidence(EvidenceID)
    case background
}

enum Mood: String, CaseIterable, Sendable { case calm, evasive, nervous, caught }
enum Activity: String, CaseIterable, Sendable { case idle, listening, thinking, talking }

struct SuspectVisual: Hashable, Sendable {
    var mood: Mood = .calm
    var activity: Activity = .idle
    var isSelected = false
    var isSubdued = false            // at least one story broken earlier
    var talkPulse = 0                // increments as streamed text grows
}

enum EvidenceVisual: String, Sendable { case undiscovered, examining, collected }

enum RevealBeat: Int, CaseIterable, Sendable { case accused, archive, lensFound, restored }

enum CameraFocus: Hashable, Sendable {
    case title, overview, lineup
    case room(RoomID)
    case suspect(SuspectID)
    case evidence(EvidenceID)
    case reveal(RevealBeat)
}

enum SceneLighting: Hashable, Sendable {
    case title, gala, lineup, judging
    case interrogation(SuspectID)
    case reveal(Outcome)
}

enum LensLocation: String, Sendable { case hidden, risingFromBox, onDisplay }

struct PresentedProp: Hashable, Sendable {
    var to: SuspectID
    var evidence: EvidenceID?        // nil: a statement, shown as a paper card
    var token: UUID                  // changes for each presentation
}

struct SceneSnapshot: Hashable, Sendable {
    var focus: CameraFocus = .title
    var lighting: SceneLighting = .title
    var suspects: [SuspectID: SuspectVisual] = [:]
    var evidence: [EvidenceID: EvidenceVisual] = [:]
    var presented: PresentedProp?
    var accused: SuspectID?          // lineup and reveal
    var culprit: SuspectID?          // set only from RevealBeat.restored onward
    var lens: LensLocation = .hidden
}

/// Everything the director needs, copied out of GameStore. Plain data.
struct SceneInput: Sendable {
    enum Phase: Sendable { case home, briefing, investigation, verdict }
    var phase: Phase
    var caseFile: CaseFile?
    var state: GameState?
    var selectedSuspect: SuspectID?
    var answeringSuspect: SuspectID?
    var isStreaming: Bool
    var talkPulse: Int
    var pendingMove: PlayerMove?
    var isJudging: Bool
    var examining: EvidenceID?
    var focusedRoom: RoomID?
    var accusationOpen: Bool
    var accusationCulprit: SuspectID?
    var revealBeat: RevealBeat?
}

struct SceneDirector: Sendable {
    static let tellsEnabled = true
    static func snapshot(from input: SceneInput) -> SceneSnapshot
}

struct CameraShot: Hashable, Sendable {
    var target: SIMD3<Float>
    var yaw: Float                   // radians around +Y, 0 looks along -Z
    var pitch: Float                 // radians, positive looks down
    var distance: Float
    var fieldOfViewDegrees: Float
}

struct ShotPlanner: Sendable {
    /// `covered` is the fraction of the view hidden at each edge (sheet, reserved regions).
    static func shot(for focus: CameraFocus, layout: SceneLayout, aspect: Float,
                     covered: Covered) -> CameraShot
    struct Covered: Hashable, Sendable { var top: Float = 0, bottom: Float = 0, leading: Float = 0, trailing: Float = 0 }
}
```

```swift
// Scene/Model/Blueprint.swift
import Foundation
import simd

enum FigureJoint: String, CaseIterable, Sendable {
    case root, body, head, browL, browR, eyeL, eyeR, handL, handR, prop
}

enum PaletteColor: String, CaseIterable, Sendable {
    case night, slateDeep, slate, slateLight, plywood, walnut, velvet, brass, paper,
         lampWarm, moon, skinLight, skinMid, skinDeep, vanceTeal, parkMustard, bellBurgundy, alarm
}

struct MaterialSpec: Hashable, Sendable {
    enum Finish: String, Sendable { case matte, metal, glass, velvet, emissive, unlit }
    var color: PaletteColor
    var finish: Finish
}

indirect enum ShapeSpec: Hashable, Sendable {
    case box(size: SIMD3<Float>, cornerRadius: Float)
    case sphere(radius: Float)
    case cylinder(height: Float, radius: Float)
    case cone(height: Float, radius: Float)
    case plane(width: Float, depth: Float, cornerRadius: Float)
    case lathe(profile: [SIMD2<Float>], segments: Int, sweepRadians: Float, smooth: Bool)
    case extrusion(outline: [SIMD2<Float>], depth: Float, chamfer: Float)
    case text(String, height: Float, depth: Float)
    case triangles(positions: [SIMD3<Float>], normals: [SIMD3<Float>], indices: [UInt32])
}

struct LightSpec: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case directional
        case point(radius: Float)
        case spot(innerDegrees: Float, outerDegrees: Float, radius: Float)
    }
    enum Role: Hashable, Sendable { case moon, roomLamp(RoomID), hero, selection, rim }
    var kind: Kind
    var role: Role
    var color: PaletteColor
    var intensity: Float
    var castsShadow: Bool
}

enum NodeRole: Hashable, Sendable {
    case interactable(SceneTarget, collision: ShapeSpec)
    case joint(FigureJoint)
    case figure(SuspectID)
    case evidenceProp(EvidenceID)
    case roomShell(RoomID)
    case dioramaRoot                 // what the turntable drag rotates
    case lens, lensBoxLid, domeSlit
    case lampGlow(RoomID)
}

struct NodeSpec: Hashable, Sendable {
    var name: String
    var position: SIMD3<Float> = .zero
    var rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])
    var scale: SIMD3<Float> = .one
    var shape: ShapeSpec?
    var material: MaterialSpec?
    var light: LightSpec?
    var role: NodeRole?
    var castsShadow = true
    var children: [NodeSpec] = []
}

struct SceneLayout: Hashable, Sendable {
    struct Box: Hashable, Sendable { var center: SIMD3<Float>; var size: SIMD3<Float> }
    var bounds: Box
    var rooms: [RoomID: Box]
    var suspects: [SuspectID: Box]           // figure bounds at rest
    var suspectRoom: [SuspectID: RoomID]
    var evidence: [EvidenceID: Box]
    var evidenceRoom: [EvidenceID: RoomID]
    var lensBox: Box
    var displayCase: Box
}

struct SceneBlueprint: Hashable, Sendable {
    var root: NodeSpec
    var layout: SceneLayout
    struct Stats: Hashable, Sendable { var nodes, drawnMeshes, triangles, materials, lights, shadowLights: Int }
    var stats: Stats { get }                 // implemented in MeshMath by workstream K
}

struct FigurePose: Hashable, Sendable {
    var joints: [FigureJoint: JointPose]
    struct JointPose: Hashable, Sendable {
        var offset: SIMD3<Float> = .zero     // from the rest position
        var euler: SIMD3<Float> = .zero      // radians
        var scale: SIMD3<Float> = .one
    }
    static func resting(mood: Mood, activity: Activity, suspect: SuspectID, subdued: Bool) -> FigurePose
    static func blend(_ a: FigurePose, _ b: FigurePose, t: Float) -> FigurePose
    /// Additive motion at time `t`. `talkEnergy` decays from 1 after each talk pulse.
    static func motion(mood: Mood, activity: Activity, t: Float, talkEnergy: Float, reduceMotion: Bool) -> FigurePose
}
```

```swift
// Provided by workstream K (Kit)
enum SceneBuilder { static func halleyLens(caseFile: CaseFile) -> SceneBlueprint }

// Provided by workstream S (Stage)
@MainActor enum Realizer { static func makeEntity(from blueprint: SceneBlueprint) throws -> Entity }

struct StageOptions: Hashable, Sendable {
    var covered = ShotPlanner.Covered()
    var reduceMotion = false
    var frozen = false                       // screenshots
}

struct SceneStageView: View {
    init(blueprint: SceneBlueprint, snapshot: SceneSnapshot, options: StageOptions,
         onTap: @escaping @MainActor (SceneTarget) -> Void)
}

// Provided by workstream G (Game)
extension GameState {
    mutating func collect(_ evidence: EvidenceID) -> NotebookEntry?
    func hasCollected(_ evidence: EvidenceID) -> Bool
}
extension GameStore {                        // surface only; stored properties live in the class
    var sceneInput: SceneInput { get }
    private(set) var examining: EvidenceID?
    private(set) var focusedRoom: RoomID?
    private(set) var revealBeat: RevealBeat?
    var accusationOpen: Bool { get set }
    var accusationCulprit: SuspectID? { get set }
    var evidenceProgress: (found: Int, total: Int) { get }
    func handleSceneTap(_ target: SceneTarget)
    func examine(_ evidence: EvidenceID)     // focuses and shows detail; does NOT collect
    func take(_ evidence: EvidenceID)        // collects into the notebook (decision 8.4.2)
    func dismissExamine()
    func stepBack()                          // evidence -> room -> overview; suspect -> room
    func skipReveal()
}
```

### 7.2 Workstream K — Art kit and the diorama

**Scope**: `Scene/Kit/`, plus `MeshMath.swift` and `FigurePose.swift` in `Scene/Model/`, and their tests. Pure Swift.

**Consumes**: the contracts; `CaseFile` for IDs. **Provides**: `SceneBuilder.halleyLens`, `SceneBlueprint.stats`, the `FigurePose` functions.

To see its work before S lands, K may keep a 60-line preview realizer in its own test target folder; it is deleted at integration.

**Acceptance**
- All `SceneBlueprintTests` and `FigurePoseTests` in 6.1 pass, including every budget in 3.6.
- The blueprint contains the six rooms, the dome with slit, the sky, the plinth with title text, three figures with distinct `FigureSpec`s, five evidence props, the lens and its box, and the light rig in 3.5.
- No colour literal outside `Palette.swift`; no RealityKit, SwiftUI or UIKit import in `Scene/Kit` or `Scene/Model` (grep checks).
- At integration: the six rubric points in 6.2 hold on the `overview`, four-moods and `reveal-restored` screenshots.

### 7.3 Workstream S — Stage

**Scope**: `Scene/Stage/`, `ShotPlanner.swift`, `scripts/shots.sh`, `RealizerTests`, `ShotPlannerTests`. Starts with the spikes in 8.1.

**Consumes**: the contracts. Until K lands it develops against a 30-node "test card" blueprint of its own (a floor, two figures with all joints, one evidence prop, each light role).

**Provides**: `Realizer`, `SceneStageView`, the debug launch arguments, the `ALIBI_STAGE_READY` log line.

**Acceptance**
- The stage is created once and survives phase changes and fold changes without rebuilding entities (asserted by an entity identity check in a debug counter).
- Tapping a figure, an evidence prop, a room and empty space calls `onTap` with the right `SceneTarget`, on the outer display and on an iPhone simulator.
- Every snapshot change in the 4.2 table produces the described response; changing mood mid-blend does not pop.
- The caught beat plays once per change into `.caught`, not on every update.
- Camera moves keep the focus target inside the uncovered rectangle for all `ShotPlannerTests` cases.
- `frozen` makes two consecutive screenshots of the same state identical in framing and pose.
- Reduce Motion: no shake, cross-fade instead of fly, amplitudes halved.
- `import RealityKit` only under `Scene/Stage/`.
- On a device: 60 fps in `overview` and during a streamed reply with the shipped blueprint. In the simulator: 30 fps or better.

### 7.4 Workstream G — Game integration and UI shell

**Scope**: the engine changes in 1.5 (with the integrator), `SceneDirector.swift`, `GameStore` extensions, everything under `UI/Shell/`, the changes to `RootView`, Home, Briefing, Accusation and Verdict views, `SceneDirectorTests`, store tests, the `check.sh` additions.

**Consumes**: the contracts. Until S lands, `SceneStageView` is replaced by a stub that prints the snapshot as text and offers one button per `SceneTarget`. The whole game is playable in the stub.

**Acceptance**
- `SceneDirectorTests` cover every row of 4.2 and every rule of 1.6.
- A full scripted playthrough to `solved` works by taps alone: find five items, question, present, accuse, watch the reveal. The same works through the People tab and notebook without touching the scene.
- Regular width: scene and panel sit on opposite sides of the fold; half open, neither crosses it. Compact width: the panel sheet has three detents and the scene stays interactive at peek and medium.
- Folding and unfolding mid-stream keeps suspect, draft, transcript, camera focus and sheet content.
- All existing tests pass after the planned edits, with the new ones. The layering greps in 5.1 pass.
- No use of `UIScreen`, `UIDevice`, idiom or orientation APIs. Toolbar items are standard and labelled.
- VoiceOver can finish a game.

### 7.5 Integration order

1. Integrator: contracts, engine changes, JSON, updated tests. `check.sh` green.
2. K, S (spikes first) and G in parallel.
3. Swap G's stub and S's test card for the real pieces. Run `scripts/shots.sh`, review against the rubric, fix art.
4. Manual pass on the unfolded Duo simulator, then on hardware when available.

---

## 8. Risks and scope

### 8.1 Spikes (workstream S, first two days)

1. **Taps in a virtual-camera `RealityView`.** Compiled but never exercised. Confirm `targetedToAnyEntity` fires for small entities at overview distance; otherwise switch to `content.entity(at:in:)`.
2. **Light limits.** Find out how many point and spot lights affect one mesh before RealityKit drops some, and what two shadowed lights cost. If the limit is low, merge room lamps into fewer lights or bake lamp warmth into emissive tints on nearby surfaces.
3. **Generated environment.** Build the `EnvironmentResource` from a Core Graphics gradient and check ambient fill. Fallback is the default environment, which already looked acceptable in the probe.
4. **Bloom and depth of field** on device. Polish only; the plan does not depend on them.
5. **Real frame rate** with the shipped blueprint, on device and in the simulator.

### 8.2 Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Simulator rendering differs from the device (lighting, bloom, speed) | Art tuned in the wrong place | Tune by screenshot in the simulator for shape and layout only; tune light and colour on hardware before sign-off. No pixel baselines. |
| Slow first frame | Looks like a hang at launch | Build the scene once, show the `RealityView` placeholder with the title card, keep one stage for the app's life. |
| Procedural art looks cheap | The whole point of the rewrite fails | The rules in 3.2 are testable where possible (bevels, palette, part counts), the rubric is applied to screenshots, and K's work is judged on four reference images early: `overview`, one suspect in four moods, the display case, the reveal. If the figures do not read, spend on them before any room detail. |
| Too many lights or draw calls | Dropped frames, heat | Budgets as unit tests; merged static meshes; dimmed out-of-focus rooms; two shadow casters. |
| Figures too small to tap on the outer display | Frustration | 44 pt test in `ShotPlannerTests`, fat collision capsules, room-first navigation, and the People list. |
| Moods leak the solution | The game is spoiled | Moods use only player-visible signals (1.6), enforced by director tests. The tell is one constant. |
| Evidence discovery strands a player | Unwinnable feeling | Everything findable at once, glints, HUD count, accusation reminder. |
| Bottom sheet and scene fight for touches | Mis-taps | Background interaction is enabled only up to the medium detent; at large the scene is covered anyway. |
| The stage and SwiftUI state drift apart | Wrong figure lit, stale poses | One-way flow; the snapshot is a `Hashable` value and the stage applies differences only. |
| Fold and reserved regions with a full-bleed 3D view | Content under the hinge or camera | `ArrangementView` for the split, `reservedRegions` for framing, manual check on the unfolded simulator and on hardware. |
| Scope creep | Never ships | The cut list below. |

### 8.3 MVP scope

**In**: one diorama, six rooms, three figures with four moods and four activities, five findable evidence props, authored camera shots with a clamped turntable, the lineup, the four-beat reveal, the split and sheet layouts, the screenshot script.

**Out, for later**:

- Free orbit and zoom; walking figures; figures moving between rooms.
- A replay of the evening in the reveal, with ghost figures following the fact timeline. This is the best follow-up: the data (`Fact.minute`, `Fact.place`) is already in the case file.
- Audio, haptics, mouth shapes, depth of field, custom shaders.
- Fading rooms that block the camera; a day and night cycle.
- A general case-to-diorama generator. The scene is hand-built for this case; a second case means a second `SceneBuilder` function using the same kit.
- Pixel-diff screenshot baselines.

### 8.4 Decisions for the product owner

1. **The tell** (nervous when you hold something that breaks them): on by default as planned, or off for a harder game?
2. **Auto-collect on examine**: planned as one tap. The alternative is a separate "Take" button, which is slower but more deliberate.
3. **Dark panels**: the chat and notebook move to a night-toned look to match the scene. Confirm, or keep the light "case file" style from decision 3 in PLAN.

**Resolved 2026-12-15 by the product owner:**
1. Tell **on** by default, as planned.
2. **Separate "Take" button.** Examining an item shows its close-up and detail; the item is added to the notebook only when the player taps "Take" (a standard `Label("Take", systemImage: ...)` button in the examine panel). `GameStore` gets `examine(_:)` (camera + panel, no collection) and `take(_:)` (calls `GameState.collect`). The glint stays until taken; the counter counts taken items. Tests and `ScriptedPlaythroughTests` must take before presenting.
3. **Night-toned panels** that match the scene: dark chat and notebook panels, replacing the light "case file" look.
