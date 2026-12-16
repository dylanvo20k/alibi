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

`enum StageTestCard { static func blueprint() -> SceneBlueprint }`: about 30 nodes: floor, back wall, two figures
(vance, park) with all ten joints, one evidence prop (`till-log`) with its interactable, two room interactables
(domeRoom, keyNook), each light role (moon, two lamps, hero, selection, rim), lens, lid, slit and its layout.
Used by tests and the harness until K's blueprint lands.

### scripts/shots.sh

Options: `--states a,b,c` (default: all of `StageDebug`'s list, mirrored in the script), `--device duo|iphone|both`,
`--layouts split,stacked`, `--out build/shots`, `--derived-data build/shots-dd`, `--keep`. Creates its own
simulators (`Alibi-shots-duo`, `Alibi-shots-17`) from the shared device types, builds the app once, installs, and
for each state and layout launches with `-AlibiForceScripted YES -AlibiScene <state> -AlibiSceneFreeze YES
-AlibiForceLayout <layout>` and `--stdout` to a log file, waits up to 90 s for `ALIBI_STAGE_READY`, waits 0.5 s,
then `simctl io <udid> screenshot --display=1` (Duo) or the default display (iPhone), terminates the app, and finally
builds an index HTML contact sheet. Deletes its simulators unless `--keep`.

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
`RealizerTests` (app test host): the test card realizes; entity count equals node count plus stage-owned helpers;
each interactable has `InputTargetComponent`, `CollisionComponent` and the right target; every figure has its ten
joints indexed; light roles indexed; triangle total read from `MeshResource.contents` within budget; materials
cached (one instance per spec); `CaughtBeat` returns zero after 0.6 s and is continuous; pose application
round-trips rest at the zero pose; picking on the test card returns the right target for points projected from
each interactable's centre and `.background` for a corner of empty sky.

## 6. Deviations from PLAN-3D

- Camera moves are tweened by the rig instead of `Entity.move`, so fov animates and taps use live parameters.
- Taps use one `SpatialTapGesture` plus a raycast from the stage's own camera ray, with a screen-space snap for
  small targets, because entity-targeted gestures cannot report empty-space taps. The 44 pt rule is met by the snap
  disc rather than by padding collision shapes to 1.4 m (which would overlap neighbours in a portrait overview).
- `frozen` turns particles off instead of freezing them mid-flight.

## 7. Contract change requests

None blocking. Clarifications for K are in section 2 (axes, joint pose application, `Palette.rgb`).

## 8. Integration notes

- Until K lands, the real app target cannot compile `Stage/` (it calls `FigurePose.resting/blend/motion` and
  `Palette.rgb`). The harness supplies stand-ins; they are not in the repo.
- When K lands: add `SceneBuilder.halleyLens` cases to `RealizerTests` (entity count, triangle budget) and the
  overview tap-size test.

## 9. Spike results

(filled in after the runs)
