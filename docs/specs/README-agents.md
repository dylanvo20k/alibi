# Rules for parallel workstream agents (A, B, C, D)

Read first: docs/PLAN.md (whole thing; section 8 is binding). Product decisions are at the end of section 9.

1. **Spec first.** Write `docs/specs/<letter>-<name>.md` before code: file-by-file design, key algorithms, edge cases, test list, and any deviations from PLAN with reasons. Keep it concise (150–400 lines). Then implement it.
2. **Ownership.** Only create/edit files in your own folders (listed in your brief). `Alibi/Contracts/` is frozen. If you truly need a contract change, do NOT edit Contracts; add a small extension in your own folder if that suffices, otherwise list it under "Contract change requests" at the bottom of your spec and work around it.
3. **Parallel builds.** Other workstreams are writing code at the same time, so a full build may fail because of their unfinished files. Fix only errors in your own files. Use your own derived data: `-derivedDataPath build/<letter>`. Run `xcodegen generate` freely (idempotent). For isolated typechecking you may use `xcrun -sdk iphonesimulator swiftc -typecheck -target arm64-apple-ios27.1-simulator -swift-version 6 <files...>` over Contracts + the files you depend on + yours.
4. **Simulators.** Never use the shared "iPhone Duo"/"iPhone 17" simulators directly. If you want to run tests or the app, clone your own: `xcrun simctl clone 177531FE-E1A9-4026-8620-B4CDAF575DC4 "Alibi-<letter>"` and delete it when done (`xcrun simctl delete "Alibi-<letter>"`).
5. **No git commits.** The integrator commits.
6. Swift 6, strict concurrency complete, iOS 27.1 deployment target, Swift Testing (`import Testing`) for tests. No third-party packages.
7. Shared cross-workstream decisions not in PLAN:
   - `Alibi/UI/Shared/RequiresIntelligenceView.swift` (owned by C): `struct RequiresIntelligenceView: View { init(reason: ScriptedReason, onAvailable: @escaping @MainActor () -> Void) }`. Explains why the model is unavailable and how to fix it; observes `SystemLanguageModel.default` availability and calls `onAvailable` when it becomes available. (This is the one UI file allowed to import FoundationModels.)
   - `AppEnvironment` (owned by D) gains `let gate: AppGate` where `enum AppGate: Sendable { case play; case requiresIntelligence(ScriptedReason) }`. Rule: Release build + model unavailable + not forced -> `.requiresIntelligence`. DEBUG build, tests, or `-AlibiForceScripted YES` -> scripted provider and `.play`. D's `AlibiApp` shows `RequiresIntelligenceView` for that gate and rebuilds the environment on `onAvailable`.
   - Engine IDs decode from plain JSON strings (e.g. `"id": "vance"`). Workstream A must verify that the `RawRepresentable` + `Codable` combo in Contracts encodes as a single string and, if not, add a fix in `Engine/` (e.g. explicit `init(from:)`/`encode(to:)` extensions are NOT possible on synthesized types, so A reports immediately in its spec and the integrator patches Contracts).
8. Final reply to the integrator: what you built, files list, what you verified (build/tests and how), known gaps, contract change requests.

## Addendum for the 3D workstreams (K, S, G)

- Binding docs: docs/PLAN-3D.md (section 7 contracts; product decisions at the end of 8.4) on top of docs/PLAN.md.
- `Alibi/Scene/Model/SceneContracts.swift` and `Blueprint.swift` are committed and frozen. Members the plan sketched without bodies were moved out of the contract files so they compile; owners declare them in their own files:
  - K: `extension SceneBlueprint { var stats: Stats }` and `extension FigurePose { static func resting(...), blend(...), motion(...) }`, with the exact signatures commented in Blueprint.swift.
  - G: `struct SceneDirector` (`tellsEnabled`, `snapshot(from:)`).
  - S: `struct ShotPlanner` with the nested `Covered` type.
- Engine changes from PLAN-3D 1.5 are done: `GameState.collect(_:)`, `hasCollected(_:)`, `CaseValidator.validate(_:discoverable:)`, and the case JSON starts with no evidence. Test fixture: `EngineFixtures.halley()` treats all evidence as in hand; `EngineFixtures.shippedHalley()` is the real file.
- This repo is public. Don't mention AI assistants or tools in code, comments, docs or file names.

## Required devices (2026-12-16)

Regular iPhones are first-class, not a fallback. The owner plays on an **iPhone 16 Pro Max** (6.9", 440 x 956 pt, Dynamic Island, A18 Pro, Apple Intelligence capable). Every UI/scene change must be checked on:
- iPhone 16 Pro Max (portrait only: regular iPhones are locked upright, see below): the shared simulator "iPhone 16 Pro Max (Alibi)", or create your own from `com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro-Max`.
- iPhone Duo (outer display, and `-AlibiForceLayout split`).
- One small phone (iPhone 16e / 17e) for compact-height layouts.
Respect the Dynamic Island and home indicator safe areas, one-handed reach for primary actions on large phones, and landscape (regular-width on Pro Max landscape can trigger split layout: it must look right).

## Orientation (2026-12-16)

Regular iPhones are **portrait only**. The iPhone Duo supports every orientation. `Alibi/App/OrientationPolicy.swift` decides at runtime: `UIHingeInteraction` only reports a hinge on hardware that has one, and the app delegate returns `.all` once a hinge is seen, `.portrait` otherwise. Do not add landscape layouts for regular iPhones; do keep Duo landscape (outer and inner display) working.

## Phase 1 of the full game (2026-12-16)

- Binding: `docs/PLAN-GAME-DELTA.md` (workstreams CORE, ENG, KIT, DIO-kestrel, DIO-prompt, DIO-orchid, DIO-wren,
  UI, INT, SGT, GEN, DEV; their files, contracts and acceptance), on top of `docs/PLAN-GAME.md` sections 1 to 7
  and its product decisions D1 to D14.
- Spec first as `docs/specs/<KEY>-<name>.md`; derived data in `build/<key>`; your own simulator, created with
  `xcrun simctl create` and deleted when done; one booted at a time.
- `Alibi/Contracts/`, `Scene/Model/{SceneContracts,Blueprint,FeatureSceneInput}.swift`, the feature hub's member
  list and the diorama catalog's case list are integrator-owned. Ask through your spec's contract change requests.
