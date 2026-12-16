# Live Activity and Dynamic Island

## Pitch

Put the phone down mid-case and the case stays with you. The Lock Screen and the Dynamic Island show
how many suspects you have questioned, how much evidence you have found, how many questions you have
left, and the last thing a suspect said to you. Tap it and you are back in the case, talking to that
same suspect. When you name the culprit the activity closes with the outcome and lingers for 15
minutes.

## How it works

- `Alibi/Features/LiveActivity/Shared/` is compiled into both the app and the new `AlibiWidgets`
  extension. `CaseActivityModel.swift` is Foundation only: `CaseActivityState` (the 4 KB content
  state), `CaseActivityStatus` and `CaseActivityLink` (`alibi://case/<case>[/suspect/<suspect>]`).
  `CaseActivityAttributes.swift` is the `ActivityAttributes` type (case ID and title).
- `CaseActivityProgress.swift` (pure, tested) reads the engine's `CaseFile` and `GameState`:
  suspects with at least one reply, evidence in the notebook, the summed questions left, contradictions,
  distinct broken memories and the verdict outcome. The engine stays the source of truth; nothing is
  stored on the side. `CaseActivityPlanner` turns "what is running" and "what the game wants" into
  start, update or end actions (start only once the investigation begins, update only on change, end
  with the verdict, end at once when the player leaves for home or switches case).
  `CaseActivityRoute` resolves a tapped link against the open game.
- `CaseActivityController.swift` (app only, imports ActivityKit) observes the `GameStore` with
  `withObservationTracking`, as the audio director does, and applies the planner's actions through
  ActivityKit on a serial queue. ActivityKit objects are looked up by ID off the main actor because
  they are not Sendable. At launch it ends any leftover activity, since progress is not saved
  between launches.
- `.alibiLiveActivity(store)` is one added line in `AlibiApp`; it also handles `onOpenURL`, calling
  `GameStore.openCaseActivityLink(_:)`, which only uses the store's public game methods
  (`startCase`, `beginInvestigation`, `select`).
- `AlibiWidgets/` holds the widget bundle and `CaseActivityWidget` (Lock Screen view, expanded,
  compact and minimal Dynamic Island) in the game's night colours with the lamp-amber accent.
- `project.yml`: new `AlibiWidgets` app extension target (embedded in the app),
  `NSSupportsLiveActivities` on the app.

Feature flag: on by default; launch with `-AlibiFeatureliveactivity NO` to turn it off.

## How to try it

1. `xcodegen generate`, run the app on an iPhone with a Dynamic Island (iPhone 16 Pro Max
   simulator works), with `-AlibiForceScripted YES`.
2. Open the case and tap through the briefing. The activity starts when the investigation begins.
   `-AlibiAutoplay question` gets there without tapping.
3. Go to the Home Screen: the compact island shows the case glyph and questions left; long-press it
   for the expanded view. Lock the device to see the Lock Screen card.
4. Tap it to return to the case and the last suspect who spoke.

## Verified

On an iPhone Duo simulator (iOS 27.2) with `-AlibiForceScripted YES -AlibiAutoplay question`, the
system log shows the activity requested when the investigation begins and its content state updated
as replies arrive (`[CaseActivityAttributes] Updating activity ... to state: active`). The iPhone Duo
has no Dynamic Island, so the island presentations were not seen on screen there; use an iPhone with
a Dynamic Island or the Lock Screen to look at the views.

## Tests

`AlibiTests/LiveActivity/CaseActivityTests.swift`: the state from a fresh and a played case (autoplay
to the verdict ends `solved` with all evidence), clipping, last-speaker detection, payload size, the
planner's start/update/end table, link round trips and rejections, routing, the feature flag, and the
deep link driving a real store into the investigation with the right suspect selected.

## Limitations

- Progress is not persisted, so an activity cannot survive the app being killed; it is ended at the
  next launch, and a tap after a relaunch opens the case's briefing from scratch.
- Updates come only from the running app (no push token). If the system suspends the app the
  activity simply shows the last state, which is correct because the game cannot change meanwhile.
- The `alibi` URL scheme is not registered in the app's Info.plist; widget taps are delivered to the
  containing app regardless, but other apps cannot open these links.
- Colours in the extension repeat a few `Theme` values because the extension does not link the app's
  UI layer.
