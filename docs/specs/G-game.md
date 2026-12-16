# Workstream G: game integration and UI shell

Owner: G. Binding: docs/PLAN-3D.md sections 1, 4, 5, 7.4 and the product decisions at the end of 8.4 (tell on, separate Take button, night-toned panels), on top of docs/PLAN.md and docs/specs/C-ui.md.

Scope (files):

| File | Status |
|---|---|
| `Alibi/Scene/Model/SceneDirector.swift` | new, pure (Foundation only) |
| `Alibi/UI/GameStore.swift` | extended: scene stored state, `examine`, `take`, `dismissExamine`, `stepBack`, `focusRoom`, reveal beats |
| `Alibi/UI/GameStore+Scene.swift` | new: `sceneInput`, `evidenceProgress`, `talkPulse`, `handleSceneTap`, `canStepBack` |
| `Alibi/UI/Shell/*` | new: `GameShellView`, `StageArrangement`, `StageHost`, `PanelHost`, `CasePanel`, `PeopleTab`, `SceneHUD`, `ExamineCard`, `RevealPanel`, `StageStub`, `StageCoverage`, `StageLaunch`, `ShellAutoplay`, `RoomNames` |
| `Alibi/UI/RootView.swift` | rewritten: one shell for every phase; DEBUG `-AlibiForceLayout split|stacked` |
| `Alibi/UI/Investigation/NotebookView.swift`, `MessageBubble.swift` | theme only: card-coloured list rows, slate player bubbles |
| `Alibi/UI/Home/HomeView.swift`, `BriefingView.swift` | become cards (`HomeCard`, `BriefingCard`) hosted by the shell; starting-evidence list removed |
| `Alibi/UI/Accusation/AccusationSheet.swift` | culprit bound to `store.accusationCulprit`; "You have not searched everywhere." line |
| `Alibi/UI/Accusation/VerdictView.swift` | no `NavigationStack`, no full-screen cover: a single scrolling panel |
| `Alibi/UI/Shared/Theme.swift` | night palette for panels |
| `Alibi/UI/Investigation/InvestigationView.swift`, `CaseBoardView.swift`, `SuspectListView.swift` | deleted (replaced by `GameShellView`, `CasePanel`, `PeopleTab`) |
| `AlibiTests/SceneDirectorTests.swift`, `AlibiTests/GameStoreSceneTests.swift` | new |
| `scripts/check.sh` | layering greps from PLAN-3D 5.1 |

## 1. SceneDirector (`Scene/Model/SceneDirector.swift`)

`struct SceneDirector: Sendable { static let tellsEnabled = true; static func snapshot(from: SceneInput) -> SceneSnapshot }`. Pure, no time, no randomness. Internally split into `focusAndLighting`, `suspectVisuals`, `evidenceVisuals`, `reveal`.

### 1.1 Phases

| Phase | focus | lighting | other |
|---|---|---|---|
| home | `.title` | `.title` | suspects calm, evidence from notebook (all undiscovered) |
| briefing | `.room(.domeRoom)` | `.gala` | moods computed as in investigation (so returning to the briefing mid-game keeps poses) |
| investigation | table 1.2 | table 1.2 | moods 1.3, `presented` 1.4 |
| verdict | `.reveal(beat ?? .restored)` | `.reveal(outcome)` | table 1.5 |

### 1.2 Investigation focus, first match wins

1. `accusationOpen` → `.lineup`, `.lineup`, `accused = accusationCulprit`, that figure `isSelected`.
2. `isJudging && accusationCulprit != nil` (accusation submitted, verdict pending) → `.lineup`, `.judging`, `accused` set.
3. `isJudging` (a statement comparison) → focus as below, lighting `.judging`.
4. `examining` → `.evidence(id)`, `.gala`.
5. `selectedSuspect` → `.suspect(id)`, `.interrogation(id)`, that figure `isSelected`.
6. `focusedRoom` → `.room(r)`, `.gala`.
7. otherwise `.overview`, `.gala`.

### 1.3 Moods (PLAN-3D 1.6), per suspect, first match wins

Definitions over that suspect's transcript (completed exchanges only):

- `lastReply`: the last `.suspect` message's reply; `lastPlayer`: the player message just before it.
- `inFlight`: `answeringSuspect == s` (a new exchange has begun).
- `breakers(m)`: `brokenBy` / `unlockedBy` of a `.lie` / `.withhold` memory.
- `broken`: memory IDs in any reply's `brokeMemories` in this suspect's transcript.
- `held`: the union of `state.proof(for:)` over every notebook entry.
- `presentedTo(s)`: proofs in `presented` of the player messages in this suspect's transcript, plus a pending `.present` to them.

Rules:

1. **caught**: `lastReply.brokeMemories` is not empty and not `inFlight`.
2. **nervous** (only if `tellsEnabled`): some memory `m` of `s` with `m ∉ broken` has a proof in `held ∩ breakers(m)` that is not in `presentedTo(s)`.
3. **evasive**: not `inFlight` and the last reply is a dodge the player can see: `origin` is `.fallback`, or `text == fallbackLines.deflect`, or `claims` is empty, or `lastPlayer.presented != nil && brokeMemories.isEmpty`.
4. **calm** otherwise.

`isSubdued = !broken.isEmpty`. Claim kinds are never read: a cover or deflection reply carries claims, so on its own it leaves the suspect calm (the no-lie-detector rule). **Deviation (ordering):** the plan lists no priority between nervous and evasive. Nervous wins, so the tell is not hidden behind an older dodge; the reply text already tells the player the present had no effect.

Activity: `answeringSuspect == s` and `isStreaming` → `.talking` with `talkPulse`; `answeringSuspect == s` and not streaming → `.thinking`; selected → `.listening`; else `.idle`.

### 1.4 Presented prop

When `pendingMove` is `.present(proof, …)` and `answeringSuspect` is set: `PresentedProp(to:, evidence: proof's evidence ID or nil, token:)`. The token must change per presentation but be stable across recomputes, and the director has no clock, so it is a deterministic UUID built from the total number of transcript messages and the suspect ID's UTF-8 bytes (FNV-1a). Each completed exchange adds two messages, so consecutive presentations always differ.

### 1.5 Reveal (verdict phase), outcome from `state.verdict.rules.outcome`

| beat | focus | accused mood | culprit | lens |
|---|---|---|---|---|
| accused | `.reveal(.accused)` | solved: caught; weak case and wrong: evasive; `isSelected` | nil | hidden |
| archive | `.reveal(.archive)` | same as beat 1, not selected | nil | hidden |
| lensFound | `.reveal(.lensFound)` | same | nil | risingFromBox |
| restored | `.reveal(.restored)` | wrong culprit: evasive; else caught + subdued | `solution.culprit`, caught, `isSelected` | onDisplay |

Everyone else is calm and idle. Evidence keeps collected / undiscovered. `accused = accusationCulprit`.

### 1.6 Evidence

For every `caseFile.evidence`: `.examining` if it is `examining` (also when already taken), else `.collected` if `state.hasCollected`, else `.undiscovered`.

## 2. GameStore additions

Stored (in `GameStore.swift`, `private(set)` unless noted):

```swift
enum BoardTab { case talk, notebook, people }          // was suspects/notebook; not used by tests
private(set) var examining: EvidenceID?
private(set) var focusedRoom: RoomID?
private(set) var revealBeat: RevealBeat?
private(set) var isRevealComplete = false
var accusationOpen = false        // didSet false: clears accusationCulprit unless judging or closed
var accusationCulprit: SuspectID?
var sceneLayout: SceneLayout?     // set by the shell from the blueprint; tests inject one
var revealTask: Task<Void, Never>?
init(provider:, repository:, revealBeatDuration: Duration = .seconds(2.6))
```

Methods (all no-ops outside `.investigation` unless stated):

- `focusRoom(_:)`: `focusedRoom = room`, clears `examining` and `selectedSuspect` (no cancel; a streaming reply still lands, as with back navigation in C).
- `select(_:)` (existing) additionally clears `examining` and sets `focusedRoom` to the figure's room from `sceneLayout`, and `boardTab = .talk`.
- `examine(_:)`: unknown ID or game closed: no-op. Sets `examining`, `focusedRoom` from layout, clears `selectedSuspect`. Does not collect.
- `take(_:)`: `state.collect`; returns silently if already taken. Allowed whether or not the item is the one examined. Not allowed once the verdict is in.
- `dismissExamine()`: `examining = nil` (focus falls back to the room).
- `stepBack()`: examining → dismiss; selected suspect → `selectedSuspect = nil`; room → `focusedRoom = nil`. In `.verdict` it calls `skipReveal()`.
- `canStepBack`: any of the three is set (investigation only).
- `handleSceneTap(_:)`:
  - verdict, reveal running: `skipReveal()`; otherwise ignored. home and briefing: ignored.
  - investigation, `accusationOpen`: `.suspect(id)` sets `accusationCulprit`; everything else ignored.
  - `.suspect(id)`: `select(id)`. `.evidence(id)`: `examine(id)`. `.room(r)`: `focusRoom(r)` unless `r` is already focused with nothing deeper selected (no-op). `.background`: `stepBack()`.
- `accuse(_:)`: sets `accusationCulprit = accusation.culprit` before judging; on success `phase = .verdict`, `startReveal()`.
- `startReveal()`: `revealBeat = .accused`, `isRevealComplete = false`; a task sleeps `revealBeatDuration` per beat through `.restored`, then sets `isRevealComplete`. With a zero duration it still runs as a task; tests await `revealTask`.
- `skipReveal()`: cancel the task, `revealBeat = .restored`, `isRevealComplete = true`.
- `start`, `restart`: clear all of the above and cancel the reveal.

`GameStore+Scene.swift`: `talkPulse` (word count of `streamingText`, so it only grows while one reply streams), `isStreaming` (`streamingText` non-empty), `sceneInput` (maps `.home/.briefing/.investigation/.verdict`), `snapshot` (`SceneDirector.snapshot(from: sceneInput)`), `evidenceProgress` (taken / total case evidence), `room(of: SceneTarget)` from `sceneLayout`.

Existing tests keep working: the existing fixture still has `availableAtStart` evidence, and no existing test reads `boardTab`.

## 3. Shell

### 3.1 Structure (PLAN-3D 4.1)

`RootView` → `GameShellView`, one for every phase:

```
NavigationStack {
  StageArrangement(regular) {                 // ArrangementView(.split) in regular width
     StageHost                                // stage + HUD + overlays (home card in compact, examine card in regular)
  } secondary: { PanelHost }                  // regular only: home, briefing, case panel, reveal, verdict
  .toolbar { phase items }
}
.sheet(compact && phase != .home) { PanelHost(compact) }   // one non-modal sheet, content by phase
```

- Branching is on `horizontalSizeClass` only. `StageArrangement` keeps the stage as the primary in regular width and alone in compact width; the stage is never put in a `ScrollView`. Phases change the snapshot only, so the stage is not rebuilt between phases. A size-class change re-hosts it; keeping its entities alive across that is S's (7.3: "survives phase changes and fold changes").
- Compact sheet: `.presentationDetents([.height(96), .medium, .large], selection:)`, `.presentationBackgroundInteraction(.enabled(upThrough: .medium))`, `.interactiveDismissDisabled()`. Content: briefing card; case panel; examine card while examining; reveal caption then verdict. Selecting a suspect or examining raises it to medium; a background tap lowers it to peek; Notebook in the toolbar raises it to large on the Notebook tab.
- Regular width: the examine card is an overlay at the bottom of the scene half; the secondary half holds the panel.
- `StageHost` reads `GeometryProxy.reservedRegions(kind: .occlusion)`, the side safe-area insets (the toolbar strip, the camera housing), the top inset, and the compact sheet's measured height (or the floating home card's, or half the height while the accusation sheet is open) and computes `StageCoverage` (fraction hidden at each edge, bottom capped at 60%). Pure helper, unit tested.
- During the reveal the compact sheet uses a 150 pt detent instead of the 96 pt peek, so the caption and Skip fit.
- Accusation sheet: presented from `PanelHost` (works in both widths, since in compact the panel is itself a sheet), bound to `store.accusationOpen`, detents medium and large so the lineup stays visible above it.

### 3.2 Toolbar (all `Label`s, standard placements)

| Phase | Items |
|---|---|
| home | none |
| briefing | Close Case (cancellation, first visit only), Begin / Resume (primary, high priority) |
| investigation | Back (navigation, when `canStepBack`), Accuse (primary, high), Notebook (compact only, secondary), overflow: Case Briefing, Restart Case |
| verdict | Skip (while the reveal runs), Play Again (primary, after) |

### 3.3 Views

- `CasePanel`: header (selected suspect name and "N left", or "Pinecrest Observatory" and "Evidence 3/5"; one line of the latest reply or the streaming text, so the 96 pt peek is useful), a segmented `Picker` Talk / Notebook / People, then `InterrogationView` / `NotebookView` / `PeopleTab`. Talk without a selected suspect shows a `ContentUnavailableView` that points to People.
- `PeopleTab`: suspects as buttons (name, role, "N left", progress while answering) calling `select`; then "Search the rooms": one `DisclosureGroup` per room with its evidence titles (from `sceneLayout.evidenceRoom`, flat list if no layout), each row an Examine button with "Taken" state. This is the no-scene and VoiceOver path to a full game.
- `SceneHUD`: "Evidence n/5" chip (pulses after two minutes with items missing, from a view-local timer), the first-run hint "Tap the display case" until anything has been examined, and the judging caption "The judge is weighing your case…". Placed top-leading inside the safe area, so it stays clear of the outer display's camera housing.
- `ExamineCard`: title, detail, `Label("Take", systemImage: "hand.raised.fill")` (prominent) or "In your notebook" once taken, `Label("Close", systemImage: "xmark")`. Posts a VoiceOver announcement on take.
- `RevealPanel`: one caption per beat ("The accused…", "Down in the archive…", "The Halley Lens", "Where it belongs") and a Skip button.
- `HomeCard`, `BriefingCard` (case text and three suspect chips, Begin), `VerdictView` (summary + cited proof + lies, one scroll column).
- `StageStub`: snapshot as text plus one button per `SceneTarget` (rooms, suspects, evidence, background). The game is fully playable on it. Used while S's stage did not exist; now only with DEBUG `-AlibiStageStub YES`.
- The real stage: `GameShellView` builds `SceneBuilder.halleyLens(caseFile:)` once per launch (from the first available case at home), keeps it in `@State` at the root, and gives the store `blueprint.layout`. `StageHost` passes `SceneStageView(blueprint:snapshot:options:onTap:)` the director's snapshot and `StageOptions(covered:reduceMotion:frozen:)`.
- `StageLaunch` (DEBUG): `-AlibiScene <state>` replaces the snapshot with `StageDebug.snapshot(for:)` and `-AlibiSceneFreeze YES` sets `frozen`, as S's spec asks of G.
- `ShellAutoplay` (DEBUG): `-AlibiAutoplay <step>` plays the reference solution through the same store calls the scene and panel make (taps, Take, present, pin, accuse) and stops after the step (`home` … `verdict`). Used for screenshots and by `ScenePlaythroughTests`.

### 3.4 Night theme

`RootView` sets `.preferredColorScheme(.dark)` so system lists, forms and sheets go dark. `Theme` gains night colours (`night` #0A0D1F background, `panel` #121933, `card` #1B2340, `raised` #26305A), the accent becomes a warm lamp amber (#F2B35E) and player bubbles a muted slate blue with white text. Lists in the panel hide their scroll background and sit on `Theme.panel`. Scene colours stay in K's `Palette`; UI colour literals stay in `Theme.swift`.

## 4. check.sh additions (PLAN-3D 5.1)

- `Scene/` never imports FoundationModels.
- `import RealityKit` only under `Scene/Stage/`.
- `Scene/Model/` and `Scene/Kit/` import only Foundation and simd.
- `Scene/` does not reference `GameStore`.
- Colour literals (`Color(red:`, `UIColor(red:`, `#colorLiteral`, `PaletteColor` hex strings are K's) under `Scene/` only in `Palette.swift`.
- Existing UI rule (no device, screen or orientation API) unchanged; it already covers `UI/Shell`.

## 5. Edge cases

- Examining while a reply streams: the stream continues and lands in the transcript (selection is cleared, not cancelled).
- Taking twice, taking after the verdict: no-op. Presenting needs the item taken: the notebook only holds taken items.
- Tap on a figure while the accusation sheet is open sets the culprit, never selects for questioning.
- Background tap at overview: no-op (nothing to step back from); in compact it also lowers the sheet.
- Accusation sheet closed without accusing: `accusationCulprit` cleared, so the lineup does not linger.
- Restart during the reveal: the reveal task is cancelled.
- Fold mid-stream: selection, draft, transcript, focus and tab live in the store; the sheet detent is view state and resets to medium, which is acceptable.

## 6. Tests

`SceneDirectorTests` (table-driven over `SceneInput`, built from `EngineFixtures.shippedHalley()` plus crafted transcripts via `GameState` APIs):

1. Home → title/title; briefing → dome room/gala.
2. Overview; focused room; selected suspect (focus, lighting, isSelected, listening).
3. Examining → evidence focus and `.examining`; taken → `.collected`; untaken → `.undiscovered`; examining a taken item stays `.examining`.
4. Thinking (answering, not streaming), talking with pulse.
5. Pending present → `presented` with evidence ID; statement → nil evidence; token stable across calls, different for the next presentation.
6. Accusation open → lineup, accused; judging after accusation → lineup/judging; judging without accusation → judging lighting, normal focus.
7. Moods: calm by default; nervous only when an unpresented breaker is held (Park with the key log); not nervous once presented, nor once broken; nervous off when the breaker is not held; a cover reply alone leaves calm; fallback / no-claims / deflect / no-effect present → evasive; caught after a breaking reply; caught drops when a new exchange starts and the suspect is subdued.
8. Reveal per outcome × beat: focus, lighting, accused and culprit moods, `culprit` only at restored, lens location per beat.

`GameStoreSceneTests` (stub provider pattern from `GameStoreTests`, own fixture with evidence not available at start and an injected `SceneLayout`):

1. Tap evidence examines without collecting; `take` collects once; progress counts.
2. Tap suspect selects and sets the room; tap room focuses and clears; background steps back evidence → room → overview and suspect → room.
3. Presenting needs the item taken (notebook empty before take).
4. Lineup: accusation open + tap on a figure sets the culprit and does not select.
5. Accuse runs the reveal with zero delay to `restored` and `isRevealComplete`; skip jumps to the end; restart clears everything.
6. `sceneInput` mirrors store fields; `talkPulse` grows with streamed words.

`ScenePlaythroughTests`: the shipped case won to `solved` by `ShellAutoplay` (taps alone) with the real scripted provider; every autoplay step reachable; the People/notebook path without scene taps. `StageCoverageTests`: edge fractions, occlusion attribution, degenerate sizes.

Existing `GameStoreTests` unchanged.

## 7. Deviations from PLAN-3D

- Nervous beats evasive (1.3). The plan gives no order.
- Briefing focuses `.room(.domeRoom)`; the plan's "stops on the empty case" is a room shot of the Dome Room whose hero is the case (no separate briefing focus exists in the contract).
- Tapping evidence or a room clears the suspect selection, so focus is a single stack (overview → room → suspect or evidence) and `stepBack` is unambiguous. The conversation is kept in the store and comes back on re-select.
- `BoardTab` cases change to `talk / notebook / people`.
- In regular width the interrogation's navigation title (suspect name and role) shows in the shell's bar, because the panel shares the shell's `NavigationStack`. Kept: it names who is being questioned.

## Contract change requests

None. The talk-pulse token and the reveal-complete flag live in the store; `SceneInput` is used as frozen.
