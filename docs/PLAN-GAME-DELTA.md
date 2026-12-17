# Alibi: PLAN-GAME delta (phase 0)

Status: 2026-12-16. Binding for phase 1. It supersedes `docs/PLAN-GAME.md` section 8 (workstreams, ownership,
contracts) where the two differ. Sections 1 to 7 of PLAN-GAME (the game, the cases, art scaling, authoring,
release, audio) still describe the target, with the product decisions D1 to D14 at its end.

Why a delta: PLAN-GAME was written for one hand-built case. Since then six features were merged from the
feature tournament (`docs/TOURNAMENT.md`, `docs/INTEGRATION-REPORT.md`, `docs/features/*.md`), the authoring
pipeline and cases 2 to 5 were written on `game/cases`, and the owner decided D1 (no scripted edition in
Release), D10 (voice is opt-in) and D13/D14 (regular iPhones first-class and portrait only). This document maps
the plan onto what exists, records what phase 0 committed, and gives the twelve phase 1 workstreams their
scope, files and acceptance, so nobody redoes merged work.

Read with: `docs/specs/README-agents.md` (layering, required devices, orientation, simulator rules).

---

## 1. Where things stand

### 1.1 Merged on `master`

| Piece | Where | Notes |
|---|---|---|
| The one-case 3D game | everything | The Halley Lens, scripted and live suspects, verdict and reveal. |
| Rewind the Evening | `Scene/Model/Rewind/`, `Scene/Stage/RewindStage.swift`, `UI/Rewind/` | A clock scrubber; stand-ins at claimed rooms, solid figures where established. Movements are authored for Halley in `RewindScript`. |
| Reconstruction | `Scene/Model/Reconstruction/`, `Scene/Stage/ReconstructionPlayer.swift`, `UI/Reconstruction/` | Post-verdict replay of the true evening. Reads facts by keyword; routing is Halley's lanes and east stairs. |
| Overheard | `Engine/Overheard/`, `AI/Live/Overheard/`, `AI/Scripted/ScriptedOverheard.swift`, `UI/Overheard/`, `Scene/Model/{RoomAdjacency,OverheardStaging}.swift` | Neighbouring suspects whisper; lines are engine claims and can be noted. |
| Inner monologue | `Engine/Monologue/`, `AI/Live/LiveMonologue.swift`, `AI/Scripted/ScriptedMonologue.swift`, `UI/Monologue/`, `App/MonologueFeature.swift` | Hints in three strengths with a budget in `GameState.hints`; `CaseScore` gives 0 to 3 stars. |
| The Morning Paper | `Features/Headline/`, `AI/Live/LiveFrontPageWriter.swift`, `UI/Headline/` | A front page per verdict, cached, shareable; waits for the replay. |
| Pressure and rapport | `Features/Pressure/`, `AI/Live/LiveToneClassifier.swift` | Four tones (friendly, neutral, accusatory, threatening), a ledger, stances that change voice and posture. Disclosure untouched. |
| Audio | `Audio/` | Synthesized score, ambiences, haptics (AU). Still names Halley's rooms and suspects. |
| Release scaffolding | `scripts/release.sh`, `scripts/appstore-shots.sh`, `scripts/store_lint.py`, `scripts/make_icon.swift`, `Resources/PrivacyInfo.xcprivacy`, `docs/appstore/`, `docs/{privacy,support}.html` | From `game/release`. |
| QA harness | `AlibiUITests/PlaythroughUITests.swift`, `docs/QA-REPORT.md` | |

### 1.2 Merged in phase 0 (this pass)

- `game/cases` (merge commit `Merge game/cases ...`): `content/caselib.py`, `content/cases/*.py`,
  `scripts/build_cases.py` (run by `check.sh`), five case JSON files and five walkthroughs, `CaseCatalogTests`,
  `docs/specs/CASE-cases.md`. Cases 2 to 5 carry every PLAN-GAME 8.2 content field (meta, temperaments,
  whereabouts, decoys, confessions, guarded markers).
- The game lists only cases whose diorama exists, in `meta.order`, and refuses to start any other
  (`GameStore.availableCases`, `startCase`, `DioramaCatalog.hasDiorama`). Today that is The Halley Lens alone;
  a case appears by itself the day its diorama builds.

### 1.3 In flight elsewhere

- `fix/qa-round1` (bug-fix lane, not merged): QA-1, 2, 4, 5, 6, 7, 10, 11, 13, 15, 16, 17. It edits
  `AI/Live/{LiveInterrogator,SuspectPromptBuilder,LiveTuning}.swift` plus new `StoryGuard.swift` and
  `ReplyDeadline.swift`, `Scene/Stage/{SceneStageView,StageCoordinator,CameraRig}.swift`,
  `UI/GameStore.swift`, `UI/GameStore+Scene.swift`, `UI/Investigation/ComposerView.swift` (+ new
  `QuestionField.swift`), `UI/Shell/{CasePanel,GameShellView,PanelHost,StageHost}.swift` (+ `PeekDetent.swift`),
  `UI/Accusation/{AccusationSheet,VerdictView}.swift` and tests. **The integrator merges it before the
  fan-out.** Phase 0 touched some of the same files with small hunks (renames, the plugin loop, the feature
  hub, the case gate); expect a handful of trivial conflicts. INT, UI and CORE start from the merged tree.
- QA items not on that branch and still open: QA-3 (landscape keyboard, now moot: regular iPhones are portrait
  only, D14), QA-8 (close-up framing: KIT), QA-9 (lineup cut off on the Duo outer display: UI with KIT),
  QA-12 (briefing review: UI), QA-14 (examine card over the prop: UI), QA-18 (debug fallback: CORE), the
  polish list (UI).

---

## 2. Signature features and PLAN-GAME workstreams, mapped

| PLAN-GAME | What exists now | What is left | Phase 1 owner |
|---|---|---|---|
| SF1 Approach | Pressure: tone reader (keywords then model, 800 ms), ledger, stances, voice, posture, meter. | Make rapport mechanical: an `Approach` (warm, neutral, pressing) per question registered on the suspect's mind; per-suspect `Temperament` from the case; guarded memories that open at a rapport threshold; tone buttons when "Read my tone" is off; the `ToneTag` on the bubble. The four tones map onto the three approaches. | ENG (engine rules), INT (reader, UI, prompts) |
| SF2 Face to Face | `present(.claim)` to another suspect works; nothing staged. | Confront action, the visitor's aside, staging, figure travel. | INT |
| SF3 Evening Clock | Rewind (scrubber, stand-ins, broken-story marks) and Reconstruction (replay). | Drive both from data instead of Halley scripts and keywords: `Whereabouts` on memories and evidence, `Fact.room`/`Fact.who`, a pure `Timeline`; conflicts noted into the notebook; routing on any layout and wing. Ghost rendering from PLAN-GAME is replaced by rewind's stand-ins. | ENG (`Timeline`), SGT (rewind, replay) |
| SF4 The Sergeant | Inner monologue: the detective's own voice, three strengths, budget, guard. | Leads from the engine's `SolutionPlanner` instead of the hand-ranked list; retest per case; hint strength reaches the result. **No Pell figure**: the monologue is the hint system (decided here; saves a figure, a light and a plugin). | SGT |
| SF5 Cold Cases | Nothing (a `proto/daily-case` prototype was not shipped). | All of it. First on the cut list. | GEN |
| SF6 The house opens | Nothing. | Façade and hinge opening, drag to present. | DEV (KIT supplies façade nodes) |
| SF7 Ask out loud | Nothing shipped (`proto/voice` not merged). | All of it, opt-in in Settings (D10). | DEV |
| SF8 The Confession | Nothing. Content has `Solution.confession` and `nonConfession` for all five cases. | Streamed confession after a proven case, fallback to authored text. | SGT |
| Morning Paper (not in PLAN-GAME) | Done for Halley. | Per-case masthead and dateline from `CaseMeta`; check every case's templates pass the guard. | SGT |
| Overheard (not in PLAN-GAME) | Done for Halley. | Pairs from any layout (wings), balance against par, per-case closing lines. | INT |

| PLAN-GAME 8.x | Status | Phase 1 |
|---|---|---|
| 8.1 Phase 0 | Done here, except Q0 (bugs go through `fix/qa-round1`) and the Halley port (assigned to KIT). | |
| 8.2 Contracts | Committed with the deviations in section 3. | |
| 8.4 ENG | Not started. Adds content ownership from CASE. | ENG |
| 8.5 CORE | Types and seams committed; no save, no progress, no results yet. | CORE |
| 8.6 KIT | `DioramaSpec` types, catalog and plugin host committed; builder and port not started. | KIT |
| 8.7 DIO | Room IDs, staging and themes fixed by content; nothing built. | DIO-kestrel, DIO-prompt, DIO-orchid, DIO-wren |
| 8.8 CASE | **Done** for pipeline and cases 2 to 5 (`docs/specs/CASE-cases.md`). Pending waivers and the guarded flip move to ENG; the guardrail smoke run and human play tests move to the integrator at content lock. | (ENG) |
| 8.9 UI | Not started. | UI |
| 8.10 INT | SF1 half done (pressure). | INT |
| 8.11 CLOCK | Mostly done as rewind and reconstruction. No CLOCK workstream: generalisation goes to SGT, the pure timeline to ENG. | (SGT, ENG) |
| 8.12 SGT | SF4 done as monologue for one case. Adds rewind, replay, the paper. | SGT |
| 8.13 GEN | Not started. | GEN |
| 8.14 DEV | Not started. | DEV |
| 8.15 REL | Partly done (`game/release`: icon script, release script, metadata, privacy manifest). No REL workstream in phase 1: remaining rows of PLAN-GAME 6.2 stay with the integrator. | (integrator) |
| 8.16 Lane Q | `fix/qa-round1`. After it merges, bugs go to the owner of the file. | owners |

---

## 3. Contracts committed in phase 0, and how they differ from PLAN-GAME 8.2

All of these are in `master` and compile; the app plays exactly as before.

**Case content** (`Contracts/CaseModels.swift`): `CaseFile.meta: CaseMeta`, `CaseAudio`, `Temperament`,
`Whereabouts`, `Persona.temperament`, `Evidence.isDecoy`/`whereabouts`, `Memory.coverPlaces`/`truthPlaces`,
`Fact.room`/`who`, `Solution.confession`/`nonConfession`. Every new stored property has a default, so
hand-built fixtures compile; decoding still requires each key (the generator writes them all).
- **Deviation: guarded memories are `Memory.guarded: GuardedMemory?` (`opensAt`), not a new `LiePolicy` case.**
  A new enum case would have broken every switch over `LiePolicy` in five workstreams' files. Content already
  emits guarded memories as a `withhold` with stand-in proofs plus `"guarded": {"opensAt": n}`; ENG makes the
  rapport threshold a second way to open them and then flips `EMIT_GUARDED_POLICY` in `content/caselib.py` to
  drop the stand-ins.
- `CaseMeta.parQuestions` 0 means no par; `CaseMeta.unlisted` is the default for fixtures.

**Scene** (`Scene/Model/SceneContracts.swift`, `Blueprint.swift`):
- `RoomID` and `WingID` are string structs. The observatory's rooms are static constants in
  `Scene/Dioramas/HalleyLens.swift` (`RoomID.domeRoom` ..., `RoomID.halleyLens` for their order). They are
  transitional: new code reads `layout.orderedRooms` and `layout.roomTitles`, and KIT deletes them after the
  port.
- `RevealBeat` is `accused, hidingPlace, prizeFound, restored`; `PrizeLocation` replaces `LensLocation`;
  `SceneSnapshot.prize` replaces `.lens`; `NodeRole` `.prize`, `.hidingLid` (KIT turns it into an `opening`),
  `.skyGlow`, plus `.wing`, `.wingProxy`, `.opening`, `.facade`.
- `SceneTarget` adds `.wing`, `.container`, `.caseModel`, `.coldCaseDrawer`. `CameraFocus` adds `.cabinet`,
  `.container`, `.faceToFace`. Not added: `.sergeant` (no figure), `.replay` (reconstruction runs its own
  camera), `Ghost` and `clockMinute` (rewind's stand-ins), `SceneLighting.clock`.
- `SceneSnapshot` adds `wing`, `highlight`, `opened`, `opening`. `SuspectVisual` adds `visiting` (not
  `rapport`: posture comes from pressure stances).
- `SceneInput.Phase` is `title, cabinet, briefing, investigation, verdict`. `SceneInput` adds `tellsEnabled`
  (replaces `SceneDirector.tellsEnabled`; the store sets it from `meta.tellAllowed`), `activeWing`,
  `revealStopsAfterAccused`, `opened`, and `features: FeatureSceneInput`.
- `SceneDirector.snapshot(from:layout:)` takes the layout; briefing frames `layout.briefingRoom`.
- `SceneLayout` renames `lensBox`/`displayCase` to `hidingPlace`/`prizeHome` (boxes) and adds `roomOrder`,
  `roomTitles`, `wings`, `wingBounds`, `wingTitles`, `roomWing`, `guestSpot`, `evidenceContainer`,
  `containers`, `containerRoom`, `hidingContainer`, `prizeRoom`, `hidingRoom`, `briefingRoom` (all defaulted;
  `orderedRooms` is computed). Not added: `ghostSpot`, `figureRigs`, `sergeant`.
- `SceneBlueprint` adds `caseID` and `theme`.
- `PaletteColor` replaces the three named coats with `coat1`...`coat8` (coats 1 to 3 keep Halley's values);
  `PaletteTheme` has six themes; `Palette.hex/rgb(_:theme:)` re-tint only `Palette.themedSlots`. Each theme's
  row lives in `Scene/Kit/Palette+<Case>.swift`, so four diorama authors never share a file; `check.sh` allows
  colour literals in `Scene/Kit/Palette*.swift`. The stage still reads the untinted values until KIT switches
  `StageMaterials` to the blueprint's theme.

**Kit** (`Scene/Kit/Diorama/`): `DioramaSpec`, `DioramaEnvelope` (named so to avoid the audio `Envelope`),
`WingSpec`, `RoomSpec` (with `anchors`), `ShellSpec`, `PropPlacement`, `OpeningSpec`, `LampPlacement`,
`FigureLook` (the parametric figure as data; KIT maps it to `FigureSpec` and `FigureRig`), `FigurePlacement`,
`EvidenceForm`, `EvidencePlacement`, `PrizeSpec`. Not `Hashable` (they carry `Parts`). `DioramaCatalog`
(per-case spec functions in `Scene/Dioramas/<Case>.swift`, `hasDiorama`, `blueprint(for:)`) and a stub
`DioramaBuilder` (`isAvailable = false`, returns nil). **The Halley port and its golden test were not done in
phase 0; they are KIT's first deliverable.**

**Engine** (`Engine/`): `MindSnapshot` (ENG fills `SuspectMind.snapshot()` and restore), `Progress.swift`
(`CaseModifiers`, `CaseResult`, `PlayRecord`, `ProgressState` with linear unlock), `SaveStore.swift`
(`SavedGame`, `SaveStoring`, `MemorySaveStore`), `Scoring.result(for:state:record:)` over the merged
`CaseScore`. Deviations: hint strength is the merged `HintStrength` (`nudge, direction, answer`), not a new
`HintLevel`; `CaseResult.strongestHint: HintStrength?`; the hint budget stays in `GameState.hints`, so
`PlayRecord` has no hint field. Not committed: `Approach`, `SolutionPlanner`, `Timeline`, `HintEngine`,
generator types (owners write them, signatures in section 5).

**Seams**:
- Events: `UI/Store/GameEvent.swift` (`GameEvent` with `hintTaken`, the `GameFeature` protocol with default
  no-op members). `GameStore.emit(_:)` forwards to the hub; nothing emits yet (CORE).
- `UI/Store/FeatureHub.swift`: `store.features` with six stub models: `faceToFace` (INT), `confession` (SGT),
  `coldCases` (GEN), `device` and `voice` (DEV), `meta` (UI). The merged features keep their current homes
  (`store.pressure`, `store.overheard`, the shell's rewind model, reconstruction director, morning-paper press,
  the root's monologue); each owner adds a `GameFeature` conformance in its own files when CORE builds saving.
- Scene directors (`Scene/Model/Directors/`): `FaceToFaceDirector` (INT), `DeviceDirector` (DEV),
  `TutorialDirector` (UI), each with its own field group in `FeatureSceneInput`, called by `SceneDirector`
  in that order. Pressure posture, overheard staging and the rewind override keep their current chain in
  `GameStore.sceneSnapshot` and `StageHost`.
- Stage plugins (`Scene/Stage/Plugins/`): `StagePlugin`, `StagePlugins.make()` in fixed order
  `OpeningsPlugin` (KIT), `FigureTravelPlugin` (INT), `FacadePlugin` (DEV); `StageCoordinator` attaches,
  applies and ticks them. `RealizedScene` indexes `wings`, `wingProxies`, `openings`, `facade`. Rewind and
  the replay stay as they are (SGT may move them behind the protocol).
- UI slots (stub views): `ToneControl`, `ToneTag`, `ToneSettings` (`UI/Approach/`, INT), `ConfrontAction`
  (`UI/FaceToFace/`, INT), `VoiceButton`, `VoiceSettings` (`UI/Voice/`, DEV), `NotebookDrag` modifier
  (`UI/Duo/`, DEV), `ConfessionSection` (`UI/Confession/`, SGT), `ColdCaseDrawer` (`UI/ColdCases/`, GEN).
  Wired now: `ToneTag` in `MessageBubble`, `NotebookDrag` and `ConfrontAction` in `NotebookView`. **UI wires
  the rest** (`ComposerView`, `VerdictView`/results, settings, case select) after `fix/qa-round1` lands,
  because that branch rewrites the composer.
- Not changed: `AppGate` stays `requiresIntelligence` (D1 is No; the scripted edition is DEBUG and tests
  only). `GameStore.Phase` keeps `.home` until CORE renames it.

---

## 4. Ownership

A path has exactly one owner; existing files keep it for every change. Folders are under `Alibi/` unless
they start with `AlibiTests/`, `content/`, `scripts/` or `docs/`. Each workstream writes
`docs/specs/<KEY>-<name>.md` first (README-agents rule 1) and may create new files only inside its paths.

| Key | Owns |
|---|---|
| **CORE** | `Engine/{Scoring,Progress,SaveStore}.swift`; `UI/GameStore*.swift`, `UI/GenerationLane.swift`, `UI/Store/`; `App/` except `App/MonologueFeature.swift`; `Scene/Model/SceneDirector.swift`; `AlibiTests/Core/`, `AlibiTests/{GameStoreTests,GameStoreSceneTests,SceneDirectorTests,ScriptedPlaythroughTests,ReleaseGateTests}.swift`, `AlibiTests/App/` |
| **ENG** | `Engine/` except CORE's three files, `Engine/Monologue/`, `Engine/Overheard/`, `Engine/Generator/`, `Engine/Commendations.swift`; new `Engine/{Approach,SolutionPlanner,Timeline}.swift`; `content/`, `scripts/build_cases.py`, `Resources/Cases/`, `Resources/Walkthroughs/`; `AlibiTests/Catalog/`, `AlibiTests/{CaseValidatorTests,GameStateTests,SuspectMindTests,TopicMatcherTests,VerdictRulesTests}.swift`, `AlibiTests/Engine/` |
| **KIT** | `Scene/Kit/` except `Palette+<Case>.swift`, `Palette+Cabinet.swift`, `Props/<Case>Props.swift`, `Envelopes/<Case>Envelope.swift`, `Generated/`; `Scene/Dioramas/HalleyLens.swift`; `Scene/Stage/` except `RewindStage.swift`, `ReconstructionPlayer.swift` and other owners' plugins; `Scene/Stage/Plugins/{StagePlugin,OpeningsPlugin}.swift`; `Scene/Model/{ShotPlanner,FigurePose,MeshMath}.swift`; `scripts/shots.sh`; `AlibiTests/Scene/` except `RewindTimelineTests.swift` |
| **DIO-kestrel** | `Scene/Dioramas/KestrelViolin.swift`, `Scene/Kit/Props/KestrelViolinProps.swift`, `Scene/Kit/Envelopes/KestrelViolinEnvelope.swift`, `Scene/Kit/Palette+KestrelViolin.swift`, `AlibiTests/Dioramas/KestrelViolinTests.swift` |
| **DIO-prompt** | the same five paths for `PromptBook` |
| **DIO-orchid** | the same five paths for `GhostOrchid` |
| **DIO-wren** | the same five paths for `WrenChart` |
| **UI** | every other file under `UI/` (`Home/`, `Investigation/`, `Accusation/`, `Shell/`, `Shared/`, `RootView.swift`, and new `Title/`, `Cases/`, `Results/`, `Settings/`, `Tutorial/`, `Meta/`); `Scene/Model/Directors/TutorialDirector.swift`; `Scene/Shelf/`; `Scene/Kit/Palette+Cabinet.swift`; `Engine/Commendations.swift`; `AlibiTests/UI/` |
| **INT** | `AI/Live/` and `AI/Scripted/` except SGT's and GEN's files below; `Features/Pressure/`; `Engine/Overheard/`; `UI/Overheard/`, `UI/Approach/`, `UI/FaceToFace/`; `Scene/Model/{RoomAdjacency,OverheardStaging}.swift`; `Scene/Model/Directors/FaceToFaceDirector.swift`; `Scene/Stage/Plugins/FigureTravelPlugin.swift`; `AlibiTests/Overheard/`, `AlibiTests/Interrogation/`, `AlibiTests/{PressureTests,LiveInterrogatorErrorTests,SuspectPromptBuilderTests,ClaimGuardTests,ContextLedgerTests}.swift` (and `StoryGuardTests.swift` once merged) |
| **SGT** | `Engine/Monologue/`; `App/MonologueFeature.swift`; `AI/Live/{LiveMonologue,LiveFrontPageWriter,LiveConfession}.swift`; `AI/Scripted/{ScriptedMonologue,ScriptedConfession}.swift`; `UI/Monologue/`, `UI/Rewind/`, `UI/Reconstruction/`, `UI/Headline/`, `UI/Confession/`; `Features/Headline/`; `Scene/Model/Rewind/`, `Scene/Model/Reconstruction/`; `Scene/Stage/{RewindStage,ReconstructionPlayer}.swift`; `AlibiTests/{MonologueTests,HeadlineTests,MorningPaperPressTests}.swift`, `AlibiTests/Reconstruction/`, `AlibiTests/Scene/RewindTimelineTests.swift`, `AlibiTests/Sergeant/` |
| **GEN** | `Engine/Generator/`; `AI/Live/CaseWriter.swift`; `Scene/Kit/Generated/`; `UI/ColdCases/`; `Resources/Templates/`; `AlibiTests/Generator/` |
| **DEV** | `UI/Duo/`, `UI/Voice/`, `Voice/`; `Scene/Model/Directors/DeviceDirector.swift`; `Scene/Stage/Plugins/FacadePlugin.swift`; `AlibiTests/Device/` |
| AU (standing) | `Audio/`, `AlibiTests/Audio/` |
| Integrator | `Contracts/`; `Scene/Model/{SceneContracts,Blueprint,FeatureSceneInput}.swift`; `Scene/Kit/Diorama/DioramaCatalog.swift` case list; `UI/Store/FeatureHub.swift` member list; `project.yml`, `Config/`, `scripts/` except `build_cases.py` and `shots.sh`; `Resources/{PrivacyInfo.xcprivacy,Assets.xcassets}`; `AlibiUITests/`; `docs/` except each workstream's own spec; merges |

Rules:
- A change to a file you do not own is a contract change request at the bottom of your spec. Small,
  mechanical requests (a new `SceneTarget` case, a field in `FeatureSceneInput`, an Info.plist key) are applied
  by the integrator between merges.
- Content changes a diorama needs (a container ID, an item's room) go to ENG as a request; ENG regenerates the
  JSON with `scripts/build_cases.py`.
- New `Scene/Model` code stays Foundation and simd only; RealityKit only in `Scene/Stage/`; `Engine/` is
  Foundation only; FoundationModels only in `AI/Live/` (and `RequiresIntelligenceView`). `check.sh` enforces
  these.

---

## 5. Phase 1 workstreams

Shared acceptance for every workstream: `xcodegen generate` and `scripts/check.sh --derived-data
build/<key> --simulator-id <own simulator>` green; no new warnings in owned files; every UI or scene change
looked at in screenshots on the iPhone Duo (outer display, and `-AlibiForceLayout split`) and the iPhone 16
Pro Max in portrait (D13, D14; no landscape layouts for regular iPhones); one simulator booted at a time;
nothing in the repository mentions tools or assistants.

### CORE — campaign and store

Scope: the store surface of PLAN-GAME 8.2 on the merged code. `FileSaveStore` (Application Support, atomic
writes, discard on schema, revision or decode failure, `progress.bad.json`); autosave after every completed
turn, take, pin, comparison, note, hint and verdict and on backgrounding; resume (rebuild minds from
`MindSnapshot`, refund any in-flight turn, restore feature blobs); progress and linear unlock; scoring
consolidation (`Scoring.result` becomes the one rating: par, reopen cap, modifiers, decoys by `isDecoy`;
`CaseScore` remains only as its display lines); wrong-culprit flow (D4: `reopenCase`, `showSolution`,
`revealStopsAfterAccused`; the replay's "Show the Solution" already confirms and must call `showSolution`);
`GameStore.Phase` to `title, cabinet, briefing, investigation, verdict`; `browse`, `play(caseID:resume:modifiers:)`,
`continueLastGame`, `saveAndExit`, `playNextCase`, `switchWing`, `open(container:)`, `noteHint` (or the
`hintTaken` event from SGT), `GameSettings` in `UserDefaults` (Hints drives `tellsEnabled` together with
`meta.tellAllowed`; `readMyTone`; `voiceQuestions`; `tutorialCompleted`), lifecycle (`sceneDidBecomeInactive/
Active`, `isSuspended`, memory warning), emitting every `GameEvent` exactly once per cause; migrating the
merged features' per-game state behind `GameFeature` (the owners write the conformances). QA-18.

Consumes: `MindSnapshot` and `SuspectMind` snapshot/restore and `GameState.reopen` (ENG), `DioramaCatalog`
(KIT), feature conformances (INT, SGT, DEV, UI, GEN). Provides: the store surface for UI, the event bus, the
save blobs, `store.lastResult`, `store.progress`, `store.catalog`.

Acceptance: PLAN-GAME 8.5, with "every walkthrough" meaning the five bundled walkthroughs: stop after each
move, save, rebuild the store from disk, finish, and get the same notebook, questions, `recall`, feature
state and `CaseResult`; corrupt, wrong-schema and wrong-revision files give "no save" without throwing;
`Scoring` covered row by row; unlock, reopen, show-solution and modifiers as specified; backgrounding during a
stream cancels, refunds and saves; a recording test feature sees each event exactly once; `GameStore` names
no concrete feature type beyond the hub and the merged features' existing properties.

### ENG — engine rules and content

Scope: everything rule-shaped. Rapport: `Engine/Approach.swift` (`Approach`, `RapportChange`,
`SuspectMind.register(_:)` with the `Temperament` table of PLAN-GAME SF1: +1 right approach, -1 wrong, floor
0, cap 4, `steady` gains only after one of its stories broke); guarded memories open at `opensAt` (and through
their stand-in proofs until the flip), then flip `EMIT_GUARDED_POLICY` and clear Halley's `row:guarded`
waiver; `MindSnapshot` snapshot and restore; `GameState.reopen`; modifiers applied to caps;
`SolutionPlanner` (generalising the validator's cost fixpoint into explicit steps, including guarded
warm-ups); `Timeline` (pure: spans and conflicts from notebook contents only, `truth` after the verdict; the
data source for rewind and the replay); validator additions of PLAN-GAME 5.3 moved from `CaseCatalogTests`
into `CaseValidator`; `CaseExtras` in the catalog tests replaced by the contract types; content requests from
DIO (container IDs for concealed items and the prize's hiding place: today `staging.concealed` holds prose).
Owns the authoring pipeline from CASE; runs `scripts/guardrail_smoke.sh` design but the run itself is at
content lock.

Consumes: the case contracts. Provides: `Approach`, `register`, `rapport`, `MindSnapshot` round trip,
`reopen`, `SolutionPlanner.plan/cost/chainDepth`, `Timeline.spans/conflicts/truth`, content JSON.

Acceptance: PLAN-GAME 8.4; plus `build_cases.py --check` and `CaseCatalogTests` green for all five cases with
no `pending` waiver left except ones the owner accepts in the spec; the planner's plan, played blindly,
solves every bundled case and its cost equals the validator's; every authored free clock conflict (row
"Free clock conflicts" of PLAN-GAME 2.2) is found by `Timeline` and no false one; `Timeline` with an empty
notebook returns nothing; `Engine/` imports only Foundation; coverage of owned files at or above 85%.

### KIT — art kit and stage

Scope: in this order. (1) `DioramaBuilder` from `DioramaSpec` through `RoomBuilder`, then
`Scene/Dioramas/HalleyLens.swift` as a spec with a golden test against `SceneBuilder.halleyLens` (layout boxes
within 1 cm, stats no worse); flip `DioramaBuilder.isAvailable`; delete `SceneBuilder.halleyLens` and, once
nothing in `Scene/` names them, the `RoomID` statics. (2) `FigureLook` to `FigureSpec`/`FigureRig`
(parametric builds, hair, accessories, hand props, habits); `FigurePose.resting` from the rig. (3) Generic
evidence forms; `Palette` themes in `StageMaterials` and the material table (budget 20); stroke lettering for
the plinth title. (4) Openings (`OpeningsPlugin`, the hiding place's lid as an opening, generic prize reveal
in `Effects`), wings and proxies, wing camera, guest spots, containers in the layout, façade node support for
DEV. (5) Stage blueprint swap behind a fade with coalescing (spike S2) and S3. (6) Halley names out of
`LightRig`, `Effects`, `StageDebug`, `StageTestCard` (states from the layout). QA-8 framing.

Consumes: the scene contracts. Provides: a working builder for DIO and GEN, `layout` fields filled
(`roomOrder`, `roomTitles`, `wings`, `containers`, `guestSpot`, `prizeRoom`, `hidingRoom`, `briefingRoom`),
`RealizedScene` indexes, the plugin host.

Acceptance: PLAN-GAME 8.6, starting with the golden test; DIO must be unblocked (builder plus port merged)
before any other KIT item; a test that every bundled case with a spec builds, and that `DioramaCatalog
.hasDiorama` is true exactly for those; no system font, sphere or rounded box in any blueprint.

### DIO-kestrel, DIO-prompt, DIO-orchid, DIO-wren — dioramas 2 to 5

Scope (each): the case's `DioramaSpec`, envelope with façade panels and per-wing proxies, props, theme row,
room anchors for SF5, concealed placements and the prize's container. Room IDs, suspects, item rooms,
concealed items and the prize are fixed by content (`meta.audio.rooms` keys, `Whereabouts.room`, and
`staging` in `Resources/Walkthroughs/<id>-walkthrough.json`); use them verbatim:

| Key | Case, theme | Rooms (wings) | Suspects |
|---|---|---|---|
| DIO-kestrel | The Kestrel Violin, `sleeper` | `luggageVan, galley, diningSaloon, compartments, conductorCabin` (one) | `hale, brandt, fenn` |
| DIO-prompt | The Prompt Book, `theatre` | `trapRoom, propStore, stage, dressingRooms, flyGallery, producersOffice` (one) | `marchetti, okafor, vale, lark` |
| DIO-orchid | The Ghost Orchid, `glasshouse` | glasshouse: `palmHouse, orchidRoom, fernery, gallery, boilerRoom`; lodge: `pottingShed, seedOffice, judgesRoom` | `reyes, webb, osei, quill` |
| DIO-wren | The Wren Chart, `auction` | sale: `saleroom, entranceHall, library, gallery, auctioneersOffice`; service: `strongroom, strongroomCorridor, conservationWorkshop, portersLodge, packingRoom` | `sorel, finch, vane, pike, harrow` |

Consumes: `DioramaSpec`, `FigureLook`, `EvidenceForm`, `PropBuilder` (read only; new props in your own
`Props` file), the builder once KIT lands it. Provides: `DioramaCatalog.<case>()`. Until the builder lands,
write the spec and spec-level tests; your case becomes playable by itself when both exist.

Acceptance (each): PLAN-GAME 8.7 (budgets, invariants, figure distinctness, theme contrast, module test per
room, contact sheet from `scripts/shots.sh --case <id>` reviewed, five title silhouettes tellable apart);
plus: every room ID equals the content's, every item is placed exactly once in its staging room, every
concealed item sits in an opening, the prize's home and hiding container match staging, every suspect has
one figure; the case's walkthrough still passes with evidence discoverable from the diorama; screenshots on
the Duo and the 16 Pro Max of title, overview of each wing, and one close-up per room.

### UI — front of house

Scope: (a) title screen; case select pager in `meta.order` with lock lines and stars (cases without a
diorama stay hidden); per-case diorama in the shell (`DioramaCatalog.blueprint(for:)` for the current or
browsed case, through KIT's swap); results screen from `CaseResult` (replaces the score card; keeps Replay the
Evening, then the Morning Paper, in that order); reopen or show-solution panel after a wrong culprit; pause
menu; settings (`AudioSettingsSection`, `ToneSettings`, `VoiceSettings`, hints, reset, about); tutorial coach
line on case 1 with `TutorialDirector` highlights; layout-driven People and Rooms lists (titles from
`layout.roomTitles`, wing chip); host every remaining slot (`VoiceButton`, `ToneControl`,
`ConfessionSection`, `ColdCaseDrawer`); the gate screen per D1 (clear explanation, Settings link, automatic
continue, no scripted button). QA-9, 12, 14 and the polish list. (b) the cabinet (`Scene/Shelf/`, after KIT's
proxies), seals, commendations, the case postcard.

Consumes: CORE's store surface, KIT's layout and swap, slot views. Provides: hosts, `MetaModel`,
`TutorialDirector`.

Acceptance: PLAN-GAME 8.9; slot hosts lay out with every slot empty; no `UIScreen`, `UIDevice`, idiom or
orientation API; Dynamic Type to AX5 on the 16 Pro Max portrait and the Duo outer display.

### INT — interrogation: Approach, Face to Face, overheard

Scope: SF1 on top of pressure: map the four tones to `Approach` and register it once per question (the call
site is CORE's `run`; INT provides the mapping and the reader), the meter's rapport from the engine's rapport,
a one-line demeanour note in prompts built from rapport and never from memory text, tone buttons when "Read
my tone" is off, `ToneTag`, `ToneSettings`, the labelled evaluation set and the SF1 kill-criterion
measurement. SF2: `ConfrontAction`, `FaceToFaceModel`, the visitor's aside (`Interrogating.aside`, under
`ClaimGuard`), `FaceToFaceDirector`, `FigureTravelPlugin`. Overheard on any layout (pairs across wings; a
visitor in another wing makes it active), count a listen against par if CORE scores par, per-suspect closing
lines. Start after `fix/qa-round1` is merged (it rewrites `LiveInterrogator` and the prompt builder).

Consumes: `Approach`/`register`/`rapport` (ENG), `guestSpot` (KIT), store (CORE). Provides: tone mapping,
`aside`, the slot views, director and plugin.

Acceptance: PLAN-GAME 8.10; plus the pressure tests still prove disclosure is unchanged by tone, and
guarded text is never in any prompt below its threshold.

### SGT — hints, the clock and the endings

Scope: monologue leads from `SolutionPlanner` (nudges only from what the player has seen), per-case retest,
hint strength recorded through CORE; rewind from `Timeline` and `Whereabouts` instead of `RewindScript`
(delete the Halley script), third-party sightings, a "note this conflict" action that adds a contradiction
like Compare; reconstruction from `Fact.room` and `Fact.who` instead of keyword reading, routing on any
layout (wings, any stairs; a Reduce Motion path), skip and the alarm beat checked on screen; the Morning
Paper per case (masthead and dateline from `CaseMeta`, templates pass the guard for all five cases); SF8 the
confession (`ConfessionSection`, `ConfessionModel`, live and scripted, `ClaimGuard` with the solution's
entities, fallback to `Solution.confession`/`nonConfession`).

Consumes: `SolutionPlanner`, `Timeline` (ENG), layout (KIT), store and results (CORE, UI). Provides: the
four features working on every playable case.

Acceptance: PLAN-GAME 8.11 and 8.12 where they apply: rewind shows nothing the notebook does not assert;
every authored free conflict shows; the replay of every case moves each named suspect to the fact's room;
following answer-strength hints blindly solves every case; hint and confession prompts contain no memory,
fact or solution text before the verdict; every case's paper passes `FrontPageGuard` in all three outcomes.

### GEN — Cold Cases

Scope: PLAN-GAME SF5 and 8.13: five location templates from the five cases, `CaseSkeleton`, `ProseGuard`,
`CaseWriting` (`AI/Live/CaseWriter.swift`), `DioramaGenerator` from the room modules (anchors) of the five
dioramas, the daily seed, the seven-day shelf, `ColdCaseModel`, `ColdCaseDrawer`. Starts with the skeleton
and spike S7; the diorama half waits for KIT's builder and two DIO specs. First on the cut list.

Consumes: validator and planner (ENG), builder and modules (KIT, DIO), store `play(generated:diorama:)`
(CORE). Provides: generated `CaseFile` + `DioramaSpec`.

Acceptance: PLAN-GAME 8.13 (500 seeds through validator, planner, budgets and tap tests; determinism; prose
guard; kill-safe writing; the play test recorded).

### DEV — the Duo and voice

Scope: SF6 (hinge-driven façade on title and cabinet with a timed fallback, `DeviceModel`,
`DeviceDirector`, `FacadePlugin`; drag-to-present with `NotebookDrag` and a drop on the stage, spike S9) and
SF7 (hold-to-talk with on-device transcription, `VoiceModel`, `VoiceButton`, `VoiceSettings`; opt-in and
permission requested only when turned on, D10; spike S8). Duo checks: inner display, `-AlibiForceLayout
split`, all orientations on the Duo only (D14). Info.plist usage strings through an integrator request.

Consumes: façade nodes (KIT), store present path (CORE), settings (CORE, UI). Provides: the three seams.

Acceptance: PLAN-GAME 8.14; plus the voice button is absent unless the setting is on and transcription is
available, and nothing asks for the microphone at launch.

---

## 6. Order, merging and things every agent must know

```
fix/qa-round1 merge (integrator) ──┬─> CORE ──┬─> UI (a) ──> UI (b)
                                   ├─> INT    └─> DEV
ENG ───────────────────────────────┼─> SGT (rewind, replay need Timeline; monologue needs the planner)
KIT (builder + Halley port first) ─┴─> DIO x4 ──> GEN (diorama half)
GEN (skeleton half) starts at once; AU follows the renames as needed.
```

Every workstream can start on day one against the stubs; the arrows are "needs the other's real
implementation to finish". The integrator merges in this order when several are ready: ENG, KIT, CORE, then
the rest; `check.sh` green after each.

- **Merge `fix/qa-round1` first.** It is not merged yet. Do not start INT, UI or CORE edits on files it
  touches until it is (list in 1.3).
- **A case appears only when its diorama builds.** Never bypass `DioramaCatalog.hasDiorama`; tests that need
  an unplayable case's data load it through `CaseRepository`.
- **Halley's room constants are transitional.** Do not use `RoomID.domeRoom` and friends in new code; read the
  layout.
- **Content is generated.** Never hand-edit `Resources/Cases/*.json` or the walkthroughs; ask ENG.
- **Release requires Apple Intelligence** (D1). The scripted edition is for DEBUG and tests only.
- **Portrait only on regular iPhones; every orientation on the Duo** (`App/OrientationPolicy.swift`, D14).
- **Load limit.** The host crashed earlier from parallel builds. One simulator booted per agent, your own
  (create it with `xcrun simctl create`, delete it at the end), never the shared ones; own derived data under
  `build/<key>`; no redundant full rebuilds.
- **Untested on hardware.** No live model path of any merged feature has run on a device; latency and prompt
  quality are unknown until the device pass (pressure is the first cut if replies are slow).
- Each workstream's final report: what was built, files, what was verified and how (tests, screenshots with
  device names), known gaps, contract change requests.
