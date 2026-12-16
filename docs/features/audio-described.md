# Audio-described diorama

## Pitch

The diorama can be played without seeing it. With VoiceOver on, you can explore the 3D model by touch: every room, figure and brass prop is an element at the spot where the camera shows it, with a description of where it stands and what it is doing ("Theo Park, night caretaker. In the Key Nook, near the front, in the middle. Standing one pace from the key cabinet log. Fidgeting, eyes darting. On screen, bottom right."). Rotors jump between rooms, people and evidence. A Describe control, or a magic tap, reads an audio description of the current shot. In live mode the on-device model phrases it from the visible scene data. When the camera moves, a mood changes or a prop is tagged, VoiceOver gets a short cue.

## How it works

Everything is behind `AudioDescribedFeature.isEnabled`. It is on by default; `-AlibiFeatureaudiodescribed NO` turns it off.

**Pure model** (`Alibi/Features/AudioDescribed/Model/`, Foundation and simd only, unit tested):

- `DioramaScene`: plain input copied from the store. It holds the `SceneSnapshot` the stage renders, the `SceneLayout` the stage was built from, and the public names and roles of people and evidence titles. It never holds case facts, memories, claim kinds or the solution.
- `DioramaSpatial`: words for positions, from the player's side of the model. It gives the floor and wing of a room ("upper floor, on the left"), neighbouring rooms by shared wall or floor, where a point sits inside a room ("at the back on the left"), distance in paces, and the on-screen region from normalized device coordinates.
- `DioramaDescriber`: one `DioramaElement` per room, figure and evidence prop, in reading order (upper floor left to right, then the ground floor; each room followed by its people and props). Each element has a label, value, hint and actionability for the current phase (investigation, lineup, judging, reveal). Figure poses describe the body ("Looking away, arms folded"), not the reason for it. That way a listener learns exactly what a viewer sees, including the PLAN-3D 1.6 tell, and nothing more.
- `DioramaProjection`: frames each element's world box into view points. It uses the same `ShotPlanner` maths and the same special cases as `StageCoordinator.shot(for:)`, clamps to the uncovered part of the view, and grows each frame to at least 44 pt. Elements out of shot are pinned to the nearest visible edge and marked "Out of shot", so swipe navigation still reaches them.
- `SceneNarration`: `SceneNarrationFactsBuilder` turns the snapshot into the facts visible in the current shot. Those are the shot, the light, the rooms in view with their set dressing, the people with spot and pose, the props with state, what is being presented and what is happening in a reveal beat. `ScriptedSceneNarrator` is the deterministic template. `NarrationGuard` accepts a model's text only if it is 20 to 700 characters, has no markup, uses no judging words (guilty, culprit, lying, ...) and names nobody who is absent from the facts. `SceneChangeCues` diffs two sets of facts into short announcements (new shot, mood change, prop tagged, item presented, reveal beat).

**Live phrasing** (`Alibi/AI/Live/LiveSceneNarrator.swift`, the only new FoundationModels import): a fresh `LanguageModelSession` with greedy sampling and at most 160 response tokens. Its prompt is only the fact lines. If the model is unavailable, throws, takes longer than 8 s or fails the guard, the scripted narration is used. The model never sees anything that is not already on screen, so the engine stays the only source of truth.

**UI** (`Alibi/Features/AudioDescribed/UI/`):

- `DioramaAccessibilityLayer`: an invisible overlay over the RealityKit stage. Each element is a clear frame with the label, the value plus its screen region, a hint, button and selected traits, and sort priority. The layer adds rotors (Rooms, People, Evidence, Evidence not found yet), custom actions (Describe the scene, Take into notebook, Show to the person being questioned, Questions left, Step back), magic tap for the narration and escape to step back. When the camera pushes into a room, VoiceOver focus moves to that room. The layer takes touches only while VoiceOver runs, so sighted taps still reach the stage.
- `AudioDescriptionController`: caches narrations per set of facts. With VoiceOver on, it speaks through VoiceOver announcements (high priority for the narration, default for cues), which follow the user's voice and braille settings. Otherwise it uses `AVSpeechSynthesizer` with assistive-technology settings and shows a caption that hides itself after a while.
- `AudioDescriptionBar`: the Describe chip under the HUD chips, and the caption.

**Shared files touched**: only `Alibi/UI/Shell/StageHost.swift`. It hides the RealityKit view from accessibility (the layer stands in for it, but not in the text stub), adds the layer as an overlay with the same coverage the stage uses, and puts the Describe chip under `SceneHUD`.

## How to try it

```sh
xcodegen generate
# build and install, then:
xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES -AlibiAutoplay overview
```

- Turn on VoiceOver (Settings > Accessibility, or the Accessibility Inspector on a simulator). Drag a finger over the diorama, swipe between elements, and use the rotor for Rooms, People and Evidence. Double tap a room, figure or glinting prop to act on it. Magic tap (two-finger double tap) describes the scene. Two-finger scrub steps back.
- Without VoiceOver, tap **Describe** under the evidence chip to hear the narration and read its caption.
- DEBUG aids: `-AlibiAudioDescribedShowFrames YES` draws the element frames and labels over the stage, so you can check where they sit. `-AlibiAudioDescribedAuto YES` reads the narration for every new shot without a tap.
- `-AlibiFeatureaudiodescribed NO` restores the previous behaviour.

Checked in the iPhone Duo simulator (scripted mode): element frames sit over the right figures and props in the overview and lineup shots. The scripted narration appears for a suspect close-up. `scripts/check.sh` passes.

## Limitations

- Frames follow the authored shot. They ignore the turntable drag and the camera punch, which spring back within a second, and they do not follow the title shot's turntable spin. During a 0.6 s camera move, frames jump to the destination.
- VoiceOver behaviour (rotor order, focus moves, announcement timing) was built against the SDK but not exercised with VoiceOver on a device. The simulator screenshots check placement and narration only.
- Live narration was not exercised: the screenshots ran with `-AlibiForceScripted YES`. The guard is conservative and will sometimes reject good text, which falls back to the scripted version.
- Room furnishings and figure poses are written by hand for the Halley Lens diorama (they mirror `SceneBuilder` and PLAN-3D 1.1). A new case would need its own lines.
- No spatial audio yet: descriptions say where things are, but sounds are not panned to their positions.
- The caption is sized for phones. On the split layout it sits over the stage pane, which is fine, but it was not checked on the iPhone 16 Pro Max in landscape.
