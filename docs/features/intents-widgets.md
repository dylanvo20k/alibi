# Siri, Shortcuts, Spotlight and the case board widget

## Pitch

Say "Ask Theo where he was in Alibi" and the game opens on Theo with the question already typed. The Home Screen shows your case board: the three suspects' faces, drawn in code to match the diorama figures, with a red ring on anyone whose story you've broken and a count of the clues you hold. Search "Halley" or "till log" in Spotlight to jump back into the case.

## How it works

Everything lives in `Alibi/Features/IntentsWidgets/` plus a small widget extension in `AlibiWidgets/`.

- **Board/** is compiled into both the app and the widget extension, so it uses only Foundation and SwiftUI. There are no case contracts here.
  - `CaseBoardSnapshot`: a small Codable value: case title, stage, one card per suspect (questions asked, standing, `FaceStyle`), and clue, pinned-statement and conflict counts.
  - `BoardStore`: stores the snapshot as JSON in the app group defaults (`group.com.dylanvo20k.alibi`). A save that changes only the timestamp is skipped.
  - `AlibiLink`: the deep link grammar: `alibi://board`, `alibi://ask?suspect=park&q=...`, `alibi://evidence/till-log`. Ids must be short slugs and questions are capped at 200 characters.
  - `SuspectFaceView`: a `Canvas` that draws the peg-doll head front-on, with hair or hat, glasses, bow tie or key ring, and coat colour. The ring shows standing: dim means not asked, lamp amber means questioned, alarm red means story broken.
  - `CaseBoardViews`: small, medium and Lock Screen rectangular layouts. On the medium layout, each face links to `alibi://ask?suspect=<id>`.
- **App/** (app only):
  - `CaseBoardBuilder`: builds the snapshot from `CaseFile` + `GameState` + phase. Standing comes only from what the player has seen: a reply with `brokeMemories` means the story broke, and any player message means the suspect has been questioned. Claim kinds and the solution are never used. Face colours and hair come from `FigureSpec.spec(for:)` and `Palette.hex`, so the widget faces match the 3D figures.
  - `SuspectEntity`, `SuspectQuery`, `SuspectDirectory`: suspects as App Intents entities, loaded from the bundled case. Siri can match first or last names ("Theo", "Park").
  - `AlibiIntents`: `AskWhereaboutsIntent` ("Ask Theo where he was"), `AskSuspectIntent` (any question) and `OpenCaseBoardIntent`. All three use `supportedModes = .foreground(.immediate)` and hand an `AlibiLink` to `IntentRouter`. They never send a question themselves: the player reads it and taps send, so a misheard phrase doesn't cost a question. `AlibiShortcuts` registers the Siri phrases.
  - `RoutePlanner`: a pure function from (link, phase, case) to store steps: start the case if none is open, begin the investigation, select the suspect, fill the draft or examine a clue. A closed case ignores asks and clue links, and an unknown suspect falls back to the People list.
  - `CaseSpotlight`: indexes the case file, the suspects (name, role, current status) and only the clues the player has taken. Each item's identifier is an `alibi://` link, so a Spotlight tap is routed like a widget tap.
  - `IntentsWidgetsBridge`: one view modifier on the game root. When the board changes it saves the snapshot, reloads the widget timeline and re-indexes Spotlight. It also handles `onOpenURL`, Spotlight continuation and pending intent links.
- **AlibiWidgets/**: `CaseBoardWidget` (static configuration, `.never` reload policy, since the app pushes reloads) in `.systemSmall`, `.systemMedium` and `.accessoryRectangular`.

The engine stays authoritative. The widget and Spotlight only display a snapshot built from engine state. Intents only navigate and fill the draft; every move still goes through `GameStore.send()`.

### Shared files touched

- `project.yml`: adds the `AlibiWidgets` app-extension target (embedded in the app), app group entitlements for both targets, and the `alibi` URL scheme. The scheme is set through a generated `Support/Alibi-Info.plist`, which is merged with the generated Info.plist keys.
- `Alibi/App/AlibiApp.swift`: one line, `.intentsAndWidgets(environment.store)`.
- No changes to `Alibi/Contracts/` or the scene contracts.

## Feature flag

On by default. Pass `-AlibiFeatureintentswidgets NO` to turn the in-app side off: no publishing, no Spotlight and no routing. The intents stay registered (App Intents metadata is static) but have nothing to act on.

## How to try it

- **Widget preview without a Home Screen:** launch with `-AlibiForceScripted YES -AlibiWidgetGallery YES`. A gallery shows every widget size for your live board and for a sample mid-case board.
- **Deep links without the system prompt:** add `-AlibiOpenLink "alibi://ask?suspect=park&q=Where%20were%20you%3F"` to the launch arguments. The link is applied at launch exactly as a Siri or widget link would be. Combine with `-AlibiWidgetGallery YES` to see the live board with a case open.
- **Deep links:** `xcrun simctl openurl <udid> "alibi://ask?suspect=park&q=Where%20were%20you%3F"` opens the case on Theo with the question typed. The simulator asks "Open in Alibi?" first.
- **Siri and Shortcuts:** open the Shortcuts app and find Alibi's "Ask Where They Were", "Question a Suspect" and "Case Board". Or say "Ask Theo where he was in Alibi".
- **Widget:** long-press the Home Screen, choose Add Widget, then Alibi, then Case Board. Play a few moves and the board updates.
- **Spotlight:** search "Halley Lens", "Theo" or the name of a clue you've taken.

## Limitations

- The board shows one case at a time, the one in play. With no case open it shows "No open case", because state is not saved across launches yet (PLAN.md post-MVP).
- App group storage needs signing with the group on device. In unsigned builds `BoardStore` falls back to standard defaults, so the in-app gallery still works but the widget shows its placeholder.
- Siri phrases carry one parameter (the suspect). Free-form questions go through the Shortcuts "Ask a Suspect" action or Siri's follow-up prompt.
- The Siri phrase is "where they were" for every suspect. Siri has no pronoun-aware phrase variants.
- Spotlight items are re-indexed on every board change. That is cheap for one case and would need batching for case packs.
- The widget gallery is an overlay on the game root, so once a suspect's interview sheet is open it is drawn underneath the sheet.
- In the simulator test host, refreshing App Shortcut parameters can log a metadata database error. It does not affect the app or tests.
