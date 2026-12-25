# Workstream S: Stage

Scope (PLAN-3D 7.3): `Alibi/Scene/Stage/`, `Alibi/Scene/Model/ShotPlanner.swift`, `scripts/shots.sh`,
`AlibiTests/Scene/RealizerTests.swift`, `AlibiTests/Scene/ShotPlannerTests.swift`.
`Scene/Stage/` is the only folder that imports RealityKit.

## 1. Spikes first (PLAN-3D 8.1)

All spikes run in a throwaway harness app that compiles the real `Contracts/`, `Engine/`, `Scene/Model/` and
`Scene/Stage/` sources plus a small host view, on my own simulators (an iPhone Duo created as "Alibi-S" from the
same device type and runtime as the shared one, which was booted and could not be cloned, and an iPhone 17
"Alibi-S-17"). The harness is not in the repo. Results go in section 9 of this file once measured.

1. Taps. Exercise real taps with an XCUITest in the harness against the stage, once through
   `SpatialTapGesture().targetedToAnyEntity()` and once through the route the stage ships (below).
2. Light limits. A probe state with one floor plane and N point lights in a row (N = 4, 8, 12, 16) and two shadowed
   spots; count the lit pools in the screenshot.
3. Generated environment. `EnvironmentResource(equirectangular:)` from a Core Graphics gradient, used through
   `ImageBasedLightComponent` + `ImageBasedLightReceiverComponent`; compare to the default environment.
4. Bloom and depth of field: needs hardware. Only checked that they compile and do not break the simulator.
5. Frame rate: the stage counts `SceneEvents.Update` per second and logs `ALIBI_FPS <n>` in DEBUG.

## 2. Conventions the stage assumes (for K)

- Metres; +Y up; the open front of the diorama faces +Z; the camera looks at it from +Z (`CameraShot.yaw == 0`).
- A node's `position/rotation/scale` are relative to its parent. A joint's rest transform is its `NodeSpec` transform.
- A figure is the subtree under a node with role `.figure(id)`; joints are descendants with `.joint(j)`. Figures face +Z.
- Interactables: a node with `.interactable(target, collision:)`. The collision shape is centred on that node's origin
  in its local space. It may be a parent, child or sibling of the visual node; picking uses only the target.
  Collision shape mapping: `box` → box, `sphere` → sphere, `cylinder(h, r)` → capsule (`height = max(h, 2r)`),
  anything else → box of the shape's estimated bounds.
- Pose application per joint (additive on rest): `translation = rest.translation + offset`,
  `rotation = rest.rotation * (qY(euler.y) * qX(euler.x) * qZ(euler.z))`, `scale = rest.scale * scale`.
  The resting pose and the motion pose add the same way (offsets and eulers sum, scales multiply).
- Colours: the stage reads `Palette.rgb(_ color: PaletteColor) -> SIMD3<Float>` (sRGB, 0...1) from K's
  `Palette.swift`, so no colour literal lives in `Stage/`. If K names it differently, one call site changes
  (`StageMaterials.swift`).
- Light intensities in `LightSpec` are RealityKit units (lux for directional, lumens for point and spot) and are
  used as the 100% value; the light rig scales them.

## 3. Files

### Scene/Model/ShotPlanner.swift (pure: Foundation, simd)

`struct ShotPlanner` with the contract signature and nested `Covered`. Plus pure helpers the stage and tests share:

- `static func orientation(yaw:pitch:) -> simd_quatf` = `qY(yaw) * qX(-pitch)`; forward is `orientation.act([0,0,-1])`.
- `static func cameraPosition(_ shot:) -> SIMD3<Float>` = `target - forward * distance`.
- `static func project(_ p: SIMD3<Float>, shot:, aspect:) -> SIMD2<Float>?` normalised device coordinates
  (x right, y up, both -1...1 on the full view; vertical field of view), nil behind the camera.
- `static func visibleRect(_ covered:) -> (min: SIMD2<Float>, max: SIMD2<Float>)` in NDC.
- `static func frame(_ boxes: [SceneLayout.Box], yaw:, pitch:, fov:, aspect:, covered:, margin:) -> CameraShot`.

Algorithm of `frame`: union the boxes; start at the bounding-sphere distance for the smaller visible half-angle;
put the target so the box centre lands on the centre of the visible rectangle (shift along the camera right and up
axes by the visible-centre offset times the half extents at that distance); then project the eight corners and grow
the distance by 4% steps (at most 60) until every corner is inside the visible rectangle shrunk by `margin`.
Deterministic and closed under all aspects. Covered fractions are clamped so at least 15% of each axis stays visible.

Per focus (angles in degrees, fov vertical):

| Focus | Boxes | yaw | pitch | fov |
|---|---|---|---|---|
| title | bounds | 24 | 8 | 34 |
| overview | bounds | 0 | 12 | 34 |
| room(r) | rooms[r] | 0 | 10 | 34 |
| suspect(s) | suspects[s] grown to at least 1.4 x 2.0 x 1.4 m, kept on its floor | 8 | 6 | 30 |
| evidence(e) | evidence[e] grown to at least 0.7 m cube | 0 | 28 | 30 |
| lineup | all suspects | 0 | 8 | 34 |
| reveal(.accused) | union of suspects (the stage narrows it to the accused, below) | 0 | 8 | 30 |
| reveal(.archive) | rooms[.archive] | -10 | 10 | 32 |
| reveal(.lensFound) | lensBox grown to 1.2 m | 0 | 18 | 30 |
| reveal(.restored) | displayCase grown to 2.4 m (the stage adds the culprit's box) | 0 | 10 | 32 |

Missing layout entries fall back to `bounds`. The stage refines two reveal beats with data the planner does not
receive: `.reveal(.accused)` frames `suspects[accused]`, `.reveal(.restored)` frames display case plus culprit.

### Stage/StageComponents.swift

- `InteractableComponent { target: SceneTarget }`.
- `FigureComponent`: suspect, rest transforms by joint, joint entities by joint, the live pose (`current`),
  target mood/activity/subdued, `talkEnergy`, `lastPulse`, `caughtStartedAt`, `phase` (own clock).
- `GlintComponent { phase }` on the sparkle children of undiscovered evidence.
- `StageClock` (static): shared `frozen`, `reduceMotion` read by the system.
- `registerAll()`: registers components and `FigureAnimationSystem` once (guarded static).

### Stage/StageMaterials.swift

`MaterialSpec → Material` with a cache keyed by `MaterialSpec` (16 at most):
matte roughness 0.85; metal metallic 1, roughness 0.35; glass transparent 0.18, roughness 0.05, clearcoat 1;
velvet roughness 1; emissive PBR with `emissiveColor` = colour, intensity 2; unlit `UnlitMaterial`.
Also `uiColor(_:)` and `swiftUIColor(_:)` from `Palette.rgb`.

### Stage/MeshFactory.swift

`ShapeSpec → MeshResource` with a cache keyed by `ShapeSpec`. System generators for box (corner radius clamped to
half the smallest side), sphere, cylinder, cone, plane. `lathe` and `triangles` go through `MeshDescriptor`;
`StageGeometry.lathe(profile:segments:sweep:smooth:)` is pure (flat normals by duplicating vertices per face
when not smooth). `extrusion` uses `MeshResource(extruding: Path, extrusionOptions:)` with `.linear(depth:)`
and `chamferRadius`, centred on z. `text` uses `generateText` with a heavy system font sized so cap height is
`height`, centred on its bounds. `estimatedBounds(_:)` for collision fallbacks.

### Stage/Realizer.swift

`@MainActor enum Realizer { static func makeEntity(from:) throws -> Entity }` (contract) and
`static func realize(_:) throws -> RealizedScene`. `RealizedScene` holds the root plus an index:
diorama root, figures by suspect, evidence props by id, interactables by target, room lamps and glows by room,
lights by role, lens, lid, slit, and counts (entities, models, lights, triangles). One recursive walk:
transform, `ModelComponent` (mesh + material, unlit if `.unlit`), lights with shadow components,
`DynamicLightShadowComponent(castsShadow: false)` where requested, `InputTargetComponent` +
`CollisionComponent` + `InteractableComponent` + `AccessibilityComponent` on interactables,
`FigureComponent` on figure roots after their subtree is built. Throws `RealizeError` for an empty text string,
a lathe profile under 2 points, or an invalid triangle list (count not a multiple of 3, index out of range).

### Stage/CameraRig.swift

Owns the camera entity (`PerspectiveCameraComponent(near: 0.05, far: 200, fieldOfViewInDegrees:)`).
`CameraShot` values are tweened by the rig itself each frame (target, yaw, pitch, distance and fov in parallel,
0.6 s smootherstep), not by `Entity.move`, so the field of view animates, the tap ray always uses the live
parameters and punch and shake add on top. Reduce Motion: no tween, the stage plays a 0.2 s cross-fade and the rig
cuts at the midpoint; no shake. Frozen: cut, no shake. `punch()` narrows the fov 8% for 0.35 s with a 0.3 s
decaying shake. `ray(through point:, viewSize:)` builds a world ray from the live shot (pure maths via ShotPlanner).

### Stage/LightRig.swift

Indexes the blueprint's lights and lamp glows, stores each light's 100% intensity, and applies `SceneLighting` +
focus with `Entity.animate(.easeInOut(duration: 0.4))` (a plain set when frozen):

| Lighting | Lamps | Hero | Selection / rim | Extra |
|---|---|---|---|---|
| title | 70% | off | off | |
| gala | 100%, rooms out of focus 40% | on | on the selected suspect if any | |
| interrogation(s) | the suspect's room 100%, others 40% | on | beam + rim on s, tinted by mood | |
| lineup | 12% | off | off | three lineup beams (stage-owned spots, enabled only here; lamps are disabled so at most 10 lights are active); the accused beam is hard and 2x |
| judging | 10% | off | off | dome slit glow up |
| reveal(outcome) | 25% | per beat | per beat | warm (`solved`) or cool beams |

Mood tint of the selection beam and rim: calm warm and soft; evasive 30% dimmer and cooler; nervous amber rim
with a 7 Hz flicker of 10%; caught `alarm` for 0.5 s, then drains to cool white over 0.8 s.

### Stage/FigureAnimationSystem.swift

`struct FigureAnimationSystem: System`, querying `FigureComponent` with `updatingSystemWhen: .rendering`. Per figure
per frame: `target = FigurePose.resting(mood, activity, suspect, subdued)`;
`current = FigurePose.blend(current, target, t: 1 - exp(-dt / 0.13))` (about 95% in 0.4 s; interrupting a blend
continues from `current`, so nothing pops); `talkEnergy` decays as `exp(-(clock - lastPulse) / 0.35)`;
`final = current + FigurePose.motion(...) + CaughtBeat.pose(at: clock - caughtStartedAt)`; joints set from rest.
Frozen: `current = target`, motion at `t = 0`, `talkEnergy = 0`, the caught beat at its end.
`CaughtBeat` (pure): 0 to 0.25 s recoil, hop back 12 cm with squash and stretch and hands up, then settles to zero by
0.6 s; the slump itself comes from K's `.caught` resting pose.

### Stage/Effects.swift

Particles (at most 3 alive): one burst emitter reused for the caught beat and the lens reveal; one sweat-drop
emitter that follows the selected nervous figure; one dust emitter in the hero beam during `gala`/`interrogation`.
Glints: an unlit sparkle child (two crossed thin boxes, brass unlit) per undiscovered evidence prop, pulsing scale
and opacity with staggered phases; collected props get a small paper tag child. Examining: the prop lifts 10 cm
and turns at 20 degrees per second; back to rest when examining ends. Presented prop: a clone of the evidence
prop (or a paper card) pops up 45 cm in front of the figure with a 0.3 s overshoot, replaced on a new token and
removed when `presented` is nil. Frozen: particles off, glints at full scale, no turning.

### Stage/StageEnvironment.swift

The ambient fill (spike 3): an equirectangular gradient drawn with Core Graphics from palette colours, turned into
an `EnvironmentResource`, set as `ImageBasedLightComponent` on the root with receivers on every model.

### Stage/StageCoordinator.swift

`@MainActor final class StageCoordinator`. Built once per `SceneStageView` identity; holds the realized scene, the
rigs, the last applied snapshot and options. `apply(snapshot, options, viewSize)` diffs against the previous one:
focus or framing input changed → new shot; lighting / suspects / focus → light rig; suspects → figure components
(mood, activity, subdued; `talkPulse` increase sets `lastPulse`; change into `.caught` starts the beat, the burst
and the punch exactly once per transition); evidence → effects; presented; lens location → lid, lens moves.
`tick(dt)` runs from the `SceneEvents.Update` subscription: camera tween, light flicker, glints, examine turn,
fps counter, readiness. `pick(point, viewSize) -> SceneTarget` (below). Counters for the debug identity check:
`StageDebug.counters.stageBuilds` and the root `ObjectIdentifier`.

### Stage/SceneStageView.swift

`struct SceneStageView: View` with the contract init. `GeometryReader` → `RealityView(make:update:placeholder:)`:
make: register components/system, realize the blueprint (once; the coordinator caches it), add root and camera,
`content.camera = .virtual`, environment default plus the generated IBL, `antialiasing = .multisample4X`,
subscribe to `SceneEvents.Update`. update: `coordinator.apply`. `.realityViewCameraControls(.none)`.
Background `Palette.rgb(.night)`. Placeholder: night colour with a small progress view.
Gestures: `SpatialTapGesture` → `onTap(coordinator.pick(...))`; horizontal `DragGesture(minimumDistance: 12)`
turns the diorama root in `overview` and room shots, clamped to ±25 degrees, springing back on release;
`MagnifyGesture` below 0.85 sends `.background` (the store maps it to back). The Reduce Motion cross-fade is a
night-coloured overlay driven by the coordinator.

`StageOptions` (contract) is declared here.

Re-hosting (fold or size-class change): `StageHolder` is per view identity, but the coordinator is cached for the
process in `StageCache`, so a new host adopts the same realized entities (`ALIBI_STAGE_REHOST`, build count stays
1). Each host adds its own anchor entity and moves the shared root under it. A camera entity that already drove one
`RealityView` is not used by the next one (measured: the re-hosted view rendered nothing, not even a new entity),
so a re-host gets a fresh camera entity that takes over the live shot.

Tap resolution (`pick`): build the world ray from the live camera; `scene.raycast` against collision shapes; walk
each hit up to the nearest `InteractableComponent`; the nearest suspect or evidence hit wins, else if no
suspect/evidence was hit, the nearest suspect or evidence whose projected collision centre is within 26 pt of
the tap wins (so small far figures still take a 44 pt-wide tap), else the nearest room hit, else `.background`.
Points under the covered edges return nil (no tap). This route does not depend on `targetedToAnyEntity`, which
cannot report taps on empty space; spike 1 records whether it fires anyway.

### Stage/StageDebug.swift (DEBUG content compiled always, inert in Release)

- `StageDebug.Launch.current`: parsed `-AlibiScene <state>`, `-AlibiSceneFreeze YES`, `-AlibiForceLayout
  split|stacked` from `UserDefaults` (arguments-domain). Release builds return an empty launch.
- `StageDebug.snapshot(for state: String, culprit: SuspectID = "vance") -> SceneSnapshot?` for every state name in
  PLAN-3D 6.2: `title`, `briefing`, `overview`, `room-<RoomID>`, `suspect-<id>-<mood>`, `examine-<evidenceID>`,
  `present-hit`, `lineup`, `reveal-accused|archive|lensFound|restored`. `StageDebug.allStates(...)` lists them
  for `shots.sh`.
- `ALIBI_STAGE_READY` is printed (stdout, flushed, and `os.Logger`) by the coordinator once: three frames after the
  scene was added and the first shot was applied, and, when frozen, after the camera has settled.
- `ALIBI_FPS <n>` once per second in DEBUG; `ALIBI_TAP <target>` on every resolved tap in DEBUG.

How G uses it: in DEBUG, when `StageDebug.Launch.current.scene` is set, `RootView` passes
`StageDebug.snapshot(for:)` to `SceneStageView` instead of the director's snapshot and `frozen` from the launch;
`-AlibiForceLayout` is read by `StageArrangement`.

### Stage/StageTestCard.swift

`enum StageTestCard { static func blueprint() -> SceneBlueprint }`: about 60 nodes: plinth, floor, walls, two
figures (vance, park) with all ten joints, one evidence prop (`till-log`) with its interactable, two room
interactables (domeRoom, keyNook), each light role (moon, two lamps, hero, selection, rim), lens, lid, slit, title
text and its layout. Square boxes and lathed balls only (a rounded system box costs about 13,000 triangles, a system
sphere about 8,000). Used by unit tests; K's shipped blueprint is tested alongside it.

### scripts/shots.sh

Options: `--case <id>`, `--states a,b,c` (default: all of `StageDebug`'s list, mirrored in the script; with
`--case` and no `--states` the app lists the case's states itself through `-AlibiListStates`),
`--device duo|iphone|small|both|all` or a comma-separated list (`duo` is the iPhone Duo's outer display, `iphone`
an iPhone 16 Pro Max, `small` an iPhone 17e; `both` is `duo,iphone`, `all` is the three), `--layouts split,stacked`,
`--launch-args "<args>" --name <label>` for any screen a launch argument can reach, `--settle <seconds>`,
`--out build/shots`, `--derived-data build/shots-dd`, `--ready-timeout 90`, `--no-build`, `--keep`.

The script creates its own simulators and never boots an existing one. Each is named after the run and the
device, `Alibi-shots-<date>-<time>-<pid>-<tag>` with the tag `duo`, `16pm` or `17e`, so two runs at once never
share one (decision D20). The Duo uses the `iPhone-Duo` device type on the `iOS-27-2-iPhone19-4` runtime; the
other two use `iPhone-16-Pro-Max` and `iPhone-17e` on `iOS-27-2`. One simulator is booted at a time and shut down
before the next. All of them are deleted when the script exits, also when it fails or is interrupted; `--keep`
leaves them and prints their UDIDs.

It builds the app once and installs it. For stage states it launches, for each state and layout, with
`-AlibiForceScripted YES -AlibiScene <state> -AlibiSceneFreeze YES -AlibiForceLayout <layout>` (and
`-AlibiCase <id>`), and writes `<out>/<state>-<layout>-<tag>.png`. With `--launch-args` it launches once per
device with `-AlibiForceScripted YES -AlibiSceneFreeze YES -AlibiSaves memory` followed by the given arguments,
and writes `<out>/<label>-<tag>.png` (or `<label>-<layout>-<tag>.png` when `--layouts` is given). The console goes
to a log file through `--console-pty` (`--stdout=<file>` wrote nothing on this simulator). Either way it waits up
to `--ready-timeout` seconds for `ALIBI_STAGE_READY`, then the settle time (0.5 s for stage states, 2 s for other
screens, which fade in after the stage is ready), takes `simctl io <udid> screenshot` (`--display=1` on the Duo,
the default display on the others), terminates the app, and finally writes `<out>/index.html` as a contact sheet.

## 4. Edge cases

- Snapshot names a suspect or evidence that the blueprint does not have: ignored (logged once in DEBUG).
- `focus` changes while a move is in flight: the new tween starts from the live parameters (no jump).
- Mood changes mid-blend: blend continues from `current`. Repeated snapshots with `.caught` do not replay the beat;
  `.caught → .calm → .caught` replays it.
- `talkPulse` decreasing (new conversation) resets without a bob.
- View size zero (first layout pass): apply is deferred until a non-zero size.
- Covered fractions above 0.85 on an axis are clamped (at least 15% stays visible).
- `presented` with an evidence ID that has no prop: shows the paper card.
- Lens location going backwards (a new game): lid closes, lens hidden, no particles.

## 5. Tests

`ShotPlannerTests` (pure): for aspects 390/844, 844/390, 1/1 and covered 0%, 45% bottom, 60% bottom, 45% trailing:
every focus's target box corners project inside the visible rectangle; determinism; a covered edge moves the box
centre into the visible centre; in overview at 390 x 844 every suspect and evidence collision centre lies inside the
view and the effective tap target (projected collision size or the 52 pt snap disc) is at least 44 pt; the
projected collision sizes are recorded. Projection round trip with the camera ray.
Both suites run against the test card and K's shipped blueprint (`SceneBuilder.halleyLens`).
`RealizerTests` (app test host): the shipped blueprint realizes within budget (triangles from
`MeshResource.contents`, materials, entities, every joint, lamp, light role and interactable); the test card realizes; entity count equals node count plus stage-owned helpers;
each interactable has `InputTargetComponent`, `CollisionComponent` and the right target; every figure has its ten
joints indexed; light roles indexed; triangle total read from `MeshResource.contents` within budget; materials
cached (one instance per spec); `CaughtBeat` returns zero after 0.6 s and is continuous; pose application
round-trips rest at the zero pose; picking on the test card returns the right target for points projected from
each interactable's centre and `.background` for a corner of empty sky; the caught beat fires once per change
into `.caught`; a focus change flies the camera, and with Reduce Motion it cross-fades (0.2 s) and cuts; every
debug state name resolves; light levels follow moods (evasive 30% dimmer, other rooms 40%, lineup beams).
Real taps are checked outside the unit tests (section 9).

## 6. Deviations from PLAN-3D

- Camera moves are tweened by the rig instead of `Entity.move`, so fov animates and taps use live parameters.
- Taps use one `SpatialTapGesture` plus a raycast from the stage's own camera ray (all hits, sorted by distance),
  with a screen-space snap for small targets. Measured (spike 1): `targetedToAnyEntity` fires, but it reports the
  first collision along the ray, which is the room box that encloses every figure and prop, and it never reports
  empty space. The 44 pt rule is met by the snap
  disc rather than by padding collision shapes to 1.4 m (which would overlap neighbours in a portrait overview).
- `frozen` turns particles off instead of freezing them mid-flight.
- Title shot: a slow ±7 degree camera yaw drift instead of turning the plinth, so the turntable stays free for drags.

## 7. Contract change requests

None blocking. Clarifications for K are in section 2 (axes, joint pose application, `Palette.rgb`).

## 8. Integration notes

- K landed during this workstream; `RealizerTests` and `ShotPlannerTests` run against both the test card and
  `SceneBuilder.halleyLens`.
- G: `StageHost` still shows `StageStub`. To switch, replace it with
  `SceneStageView(blueprint:snapshot:options:onTap:)`, mapping `StageCoverage` to `StageOptions.covered` (include
  the outer display's camera housing, top trailing, which swallows touches) and `reduceMotion` from the
  environment. In DEBUG, when `StageDebug.Launch.current.scene` is set, pass `StageDebug.snapshot(for:)` and
  `frozen: StageDebug.Launch.current.freeze` instead of the store's snapshot; `-AlibiForceLayout` is
  `StageDebug.Launch.current.forceLayout`. Build the blueprint once (it is `Hashable`; the stage cache compares it
  on re-host).
- K: spot lights need far more than the plan's guesses (measured below); `heroIntensity` 60,000 and
  `selectionIntensity` 30,000 barely show. Spot angles are full cone angles.

## 9. Spike results and measurements

All in the simulator (Xcode 27.3, iOS 27.2 iPhone Duo runtime and iOS 27.3 iPhone 17), with K's shipped
blueprint unless noted. Nothing was run on hardware.

1. **Taps.** Exercised for real with XCUITest coordinate taps (the system touch path), on the Duo outer display
   (466 x 678 pt) and on an iPhone 17 (402 x 874 pt). Shipped route (spatial tap + raycast + snap): overview 15 of
   15 targets correct on both devices (5 evidence, 3 suspects, 6 rooms, empty sky → `.background`); `room-domeRoom`
   shot: every on-screen target correct; 45% bottom covered: 14 of 14 visible targets correct, a tap in the covered
   band reports nothing. `targetedToAnyEntity` does fire in a virtual-camera `RealityView`, but returned the
   enclosing room for every figure and prop (0 of 8 small targets) and nothing for empty space, so it is not used.
   The Duo outer display's camera housing (top trailing, about 90 x 180 pt) swallows touches and the next touch
   after it; G must report it as covered.
2. **Light limits.** One floor mesh with N point lights in a row: 4 and 8 lights all lit the floor; with 12 and 16
   only 8 pools appeared. So about 8 point lights affect one mesh. The plan's rig (6 lamps + rim = 7 point lights,
   lamps disabled in the lineup) fits. Two shadowed spots rendered with their shadows alongside 16 points.
   Spot lights are far dimmer per unit than point lights here: a 20,000 spot from 4 m left a faint ring, 2,000,000
   gave a clear pool; outer angles behave as full cone angles. The test card uses 300,000 to 400,000.
3. **Generated environment.** `EnvironmentResource(equirectangular:)` from a Core Graphics gradient (palette
   colours) via `ImageBasedLightComponent` + receivers works and visibly changes the fill: exponent 0 is too dark,
   1 gives a night-blue fill with readable faces (shipped), 2 is brighter. Without it the default environment
   lights the scene noticeably whiter. `-AlibiStageIBL NO` and `-AlibiStageIBLExponent <n>` (DEBUG) compare.
4. **Bloom and depth of field.** Not attempted beyond compiling; needs hardware. The stage does not use them.
5. **Frame rate** (count of `SceneEvents.Update` per second, `ALIBI_FPS`), shipped blueprint, Duo simulator, nothing
   else running: 60 in `overview`, 60 during a streamed reply (talk pulse every 120 ms), 60 in a nervous
   interrogation (flicker, sweat), 60 on the title drift. With another simulator running UI tests at the same time
   it fell to 35 to 45, with dips to 20. Frozen screenshots: about 55 to 58.

Other measurements:
- Phase changes: cycling 12 snapshot states kept `stageBuilds == 1`; the caught beat fired once per change into
  `.caught` (3 times for 3 transitions, not on repeats).
- Re-hosting the view three times (a stand-in for a fold change): `stageBuilds == 1`, scene still drawn (after the
  fresh-camera fix in section 3).
- `frozen`: two launches of the same state gave pixel-identical images below the status bar (`overview`,
  `suspect-park-nervous`).
- First frame on a booted simulator: `ALIBI_STAGE_READY` within about 2 to 3 s of launch.
