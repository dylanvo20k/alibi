# Photo mode

## Pitch

Stop the investigation, step behind the camera and take a picture of the diorama. Fly a free camera around
the observatory, light it for the gala, the blackout or dawn, pose each suspect using the same moods the
interrogation drives (calm, evasive, nervous, caught), pull a tilt-shift focus band across the frame, then
press the shutter. A polaroid slides out, develops, and is ready to share with the case title written
underneath and a date stamp in the corner. Everything is drawn in code: no image assets.

## How it works

Pure model, `Alibi/Scene/Model/PhotoMode.swift` (Foundation and simd only):

- `PhotoCamera` is an orbit camera (target, yaw, pitch, distance) with a lens in millimetres (18 to 105 mm,
  mapped to a vertical field of view). Orbit, pan in the screen plane, pinch dolly, and clamps that keep the
  target inside the diorama's bounds. It starts from the game's overview shot, then `reframed(...)` backs
  off and slides it so the diorama sits inside the print's square rather than behind the controls.
- `PhotoLightingPreset` (`gala`, `blackout`, `dawn`) resolves to `PhotoLightLevels`: lamp, moon, hero and
  torch intensities, palette tints, moon direction, image-based fill and the sky gradient. Colours are
  `PaletteColor` references, so colour literals stay in `Scene/Kit/Palette.swift`.
- `PhotoPose` is a mood and activity from the figure acting tables; `nearest(to:)` seeds each figure from
  its live `SuspectVisual`, and `next` cycles through the poses.
- `FocusBand` describes the depth-of-field look: an in-focus horizontal band with a soft ramp to blur
  above and below, with mask stops for the live preview and a per-row blur amount for the developed print.
- `PolaroidLayout` and `PolaroidCaption` size the card (border, square photo, chin) and write the caption:
  case title, location (dropped when the title already names it) and preset phrase, the most rattled
  suspect, and a date stamp.

Stage, `Alibi/Scene/Stage/PhotoStage.swift` (the only new RealityKit code):

- `PhotoStageCoordinator` realizes a private copy of the blueprint, so the free camera, preset lights and
  posed figures never disturb the game's own camera, lighting or acting. `apply(_:)` diffs a `PhotoSetup`
  and only touches the camera, lights or figures that changed.
- The viewfinder is a `RealityView` with its own camera entity; the shutter renders the view to a
  `CGImage` through the stage handle.

UI, `Alibi/UI/PhotoMode/`:

- `PhotoModeView` is the full-screen mode: viewfinder with a rule-of-thirds square (the print's crop) and
  dimmed margins, preset chips, a pose chip per suspect, a Lens / Focus / Blur dial, an Orbit / Move toggle
  for one-finger drags, pinch to dolly, double tap or the scope button to reset the camera. Portrait and
  wide (Duo unfolded) layouts.
- `PhotoDarkroom` develops the capture with Core Image: square crop, masked variable blur from the focus
  band, a slight warm shift and a vignette. The card is rendered with `ImageRenderer` and shared with
  `ShareLink`.
- `PhotoModeOverlay` / `PhotoModeButton` (`PhotoModeEntry.swift`) read the case title and the suspects'
  current acting from `GameStore`, keeping `Scene/` free of the store.

Shared file touched: `Alibi/UI/Shell/GameShellView.swift` (an overlay, a menu entry in the investigation
overflow menu, a toolbar button after the reveal, and hiding the panel sheet while photo mode is open).

## How to try it

- In the game: open the overflow menu during the investigation and choose Photo Mode, or tap the camera
  button on the verdict screen once the reveal has finished.
- Feature flag: on by default; `-AlibiFeaturephotomode NO` hides the entry points.
- Debug launch arguments for repeatable shots:
  - `-AlibiPhotoMode YES` opens photo mode on launch (pair with `-AlibiAutoplay overview` so a case is loaded).
  - `-AlibiPhotoPreset gala|blackout|dawn` picks the starting preset.
  - `-AlibiPhotoAutoShutter YES` takes a picture a few seconds after the viewfinder is ready.

Example:

```
xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES -AlibiAutoplay overview \
  -AlibiPhotoMode YES -AlibiPhotoPreset blackout -AlibiPhotoAutoShutter YES
```

Tests: `AlibiTests/Scene/PhotoModeTests.swift` covers the lens and field-of-view round trip, orbit and
pitch clamps, pan bounds, dolly limits, reframing into the print square, preset levels and light direction, pose seeding and cycling, the
focus band curve and mask, polaroid layout and square crop, and caption wording.

## Limitations

- Depth of field is a screen-space tilt-shift band, not a true depth-based blur; objects at the same height
  in the frame blur equally regardless of distance.
- Photo mode realizes a second copy of the diorama while open, which costs memory and GPU time.
- Poses cycle through the mood table; there is no per-limb posing.
- The camera clamps the target to the diorama bounds but does not collide with walls, so a very short
  distance can put the camera inside geometry.
- The only case-specific text is the case title; the location line assumes the Pinecrest Observatory set.
- Verified in the iPhone Duo simulator (folded, portrait) with the gala, blackout and dawn presets and the
  auto shutter; not yet checked on device or in the unfolded wide layout.
