# Flashlight search

## Pitch

The observatory's lights are down. Drag a finger over the diorama and a flashlight beam follows it,
throwing a warm-white pool of light across the dark rooms. Evidence no longer glints from the first
second: a clue gives itself away only once the beam has rested on it for a moment, with a small
sparkle, a pop of its brass glint and a light haptic tap. Searching becomes something you do, not
something you read off the screen.

## How it works

- `Alibi/Features/flashlight/FlashlightSearch.swift` (pure, Foundation + simd):
  - `FlashlightFeature`: the switch. On by default; `-AlibiFeatureflashlight NO` turns it off.
  - `FlashlightSearch`: tuning constants, `isSearchFocus(_:)` (overview or room focus under gala
    light, nothing being presented), `beam(rayOrigin:rayDirection:cameraDistance:)` (the lamp sits on
    the view ray a fixed throw short of the focus depth, so the pool lands under the finger and keeps a
    similar on-screen size in wide and close shots) and `illumination(of:by:)` (smooth cone falloff
    between the inner and outer angle, cut at range).
  - `FlashlightExposure`: per-item exposure. Full light for `dwell` (0.45 s) reveals an item; exposure
    drains while the beam is elsewhere, so a quick swipe past does not count, and the ragged edge of the
    cone does not count at all. Revealed stays revealed for the game.
- `Alibi/Scene/Stage/FlashlightRig.swift` (RealityKit): owns one `SpotLightComponent` entity and a
  small particle sparkle. Each frame it eases the aim towards the finger (in NDC, so camera moves
  carry the beam along), places the spot from the pure beam, measures each hidden prop's light and
  steps the exposure. On a reveal it un-hides that prop's glint, pops it, bursts the sparkle and taps
  the haptic engine.
- Small edits to existing stage files:
  - `StageOptions.flashlight` (set by `StageHost` during briefing and investigation when the flag is on).
  - `LightRig.apply(_:animated:searchDark:)` and `LightRig.searchDarkened(_:)`: lamps, hero and moon
    turned down while the beam is on; the existing animated light transitions fade in and out of it.
  - `Effects.concealed` hides glints of unrevealed items; `popGlint(_:)` and `glintPosition(_:)`.
  - `StageCoordinator` builds and ticks the rig, and disables the turntable drag while the beam is on
    (the same drag now steers the light).
  - `SceneStageView` adds a zero-distance drag that steers the beam; taps still pick as before.
- UI copy: the briefing and the first HUD chip say "drag to sweep your flashlight" when the flag is on.

Game truth is untouched: the engine, `SceneDirector` and `GameStore` know nothing about the beam.
Tapping a prop still examines it whether or not it has been revealed, and examining or taking an item
by any route (including the evidence list) marks it revealed.

## Accessibility and fallbacks

- The existing per-room evidence list in the People tab still examines every item; nothing is gated.
- With VoiceOver running the rig stands aside: no darkening, glints show as before.
- The two-minute HUD nudge and the accusation reminder still apply.

## How to try it

    xcodegen generate
    xcodebuild -project Alibi.xcodeproj -scheme Alibi -destination 'platform=iOS Simulator,id=<udid>' \
      -derivedDataPath build/flashlight build
    xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES -AlibiAutoplay overview

Then drag over the rooms. Debug-only helpers for screenshots without a finger:
`-AlibiFlashlightSweep YES` sweeps the beam slowly across the view, `-AlibiFlashlightAim x,y` holds it
at an NDC point. Both stop at the first touch. Reveals log `ALIBI_FLASHLIGHT_REVEAL <id>`.
`-AlibiFeatureflashlight NO` restores the old always-glinting search.

## Limitations

- No occlusion: a prop behind a wall from the camera's view counts as lit if it is in the cone. The
  diorama is a cutaway, so this rarely matters.
- The reveal state lives in the stage and resets when the title screen returns, not when a saved game
  is resumed mid-case (a resumed game re-hides items not yet examined).
- The briefing copy does not change when VoiceOver is on.
- No sound of its own yet; the existing room glint cue still plays on entering a room with something
  hidden in it.
- Intensity and dimming levels were tuned by eye on the iPhone Duo simulator only.
