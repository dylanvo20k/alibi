# Workstream D — Scripted AI, app shell, project and test harness

Owner: D. Source of truth: docs/PLAN.md sections 5 ("Model unavailable", "Scripted path") and 8 ("Workstream D"), plus README-agents rule 7 (AppGate).

## Files

| File | Purpose |
|---|---|
| `Alibi/AI/Scripted/ScriptedAIProvider.swift` | `struct ScriptedAIProvider: AIProvider` |
| `Alibi/AI/Scripted/ScriptedInterrogator.swift` | `actor ScriptedInterrogator: Interrogating` plus the pure `ScriptedReplyComposer` |
| `Alibi/AI/Scripted/ScriptedJudge.swift` | `struct ScriptedJudge: Judging` |
| `Alibi/App/AppEnvironment.swift` | `AppGate`, `AppEnvironment.make(arguments:)`, pure decision helpers |
| `Alibi/App/AlibiApp.swift` | `@main`, holds the environment in `@State`, switches on the gate |
| `Alibi/Resources/Assets.xcassets` | `AppIcon` (one 1024 universal PNG, opaque) and `AccentColor` (brass) |
| `AlibiTests/ScriptedPlaythroughTests.swift` | end-to-end scripted playthroughs, determinism, scripted edge cases, gate logic |
| `scripts/check.sh` | layering greps, `xcodegen generate`, build-for-testing, test on a parameterized simulator |
| `project.yml` | add `ASSETCATALOG_COMPILER_APPICON_NAME` and `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME` |

No file in `AI/Scripted/` or `App/` imports FoundationModels. `App/` imports SwiftUI (for `App`) and Foundation.

## ScriptedAIProvider

```swift
struct ScriptedAIProvider: AIProvider {
    init(reason: ScriptedReason, wordDelay: Duration = .milliseconds(25))
    var mode: AIMode { .scripted(reason) }
    func makeInterrogator(for:mind:in:) -> any Interrogating   // ScriptedInterrogator
    func makeJudge(for:) -> any Judging                         // ScriptedJudge(caseFile:)
}
```

Stateless value type; every interrogator gets its own opener counter.

## ScriptedInterrogator

`actor ScriptedInterrogator: Interrogating`, holding `suspect`, `mind: SuspectMind`, `wordDelay`, and `openerIndex: Int`.

- `prewarm()`: no-op.
- `nonisolated func ask(_:) -> AsyncThrowingStream`: starts one unstructured `Task` that calls `await self.reply(to: move)` (actor-isolated, does all `SuspectMind` work), then streams. `continuation.onTermination` cancels the task.

### Reply composition (actor-isolated)

`.question(text)`:
1. `await mind.beginTurn()`; `claims = await mind.recall(matching: text)`; `served = await mind.endTurn()`.
2. No claims: text = `fallbackLines.dontKnow`, `claims: []`, `isPinnable: false`, `countsAgainstLimit: true`. Opener index does not advance.
3. Claims: text = opener + claim texts (in recall order, joined by a single space). Opener = `persona.openers[openerIndex % count]`, then `openerIndex += 1`. Empty openers list: claims only. `claims: served`, `isPinnable: true`, `countsAgainstLimit: true`.

`.present(proof, title, comment)`:
1. `beginTurn()`; `result = await mind.present(proof)`; `served = endTurn()`.
2. `.broke(admissions)`: text = admission texts joined by a space; `claims: served` (if `endTurn()` returned nothing, fall back to the admission claim IDs so the statement is always citable); `brokeMemories` = unique `admission.memory` in order; pinnable.
3. `.noEffect`: text = `fallbackLines.noEffect`, no claims, not pinnable.
4. Both count against the limit. Reason: a presentation costs a model turn on the live path, and making them free would let the player spam every item at every suspect at no cost. `comment` and `title` do not change scripted text.

All replies: `origin: .scripted`, `brokeMemories: []` unless a presentation landed.

### Opener joining (pure, `ScriptedReplyComposer.join(opener:body:)`)

- Trim both. Opener ending in `...` or `…` is treated as ending in `,` (the PLAN example is `"Look, ..."`).
- Opener ends with `,`: lowercase the body's first letter only when its first word is in a fixed list of common sentence starters (`the`, `that`, `it`, `my`, `nothing`, ...), so names and `I` keep their capital (`"Look, I was..."`, `"Honestly, the shop..."`, `"Well, Theo had..."`).
- Otherwise: `opener + " " + body`.

### Streaming

The full reply is computed first (the mind is mutated exactly once per move), then emitted word by word: words are split on single spaces, each `.partial` carries the cumulative prefix (joined by single spaces, so the last partial equals the final text byte for byte). Between words: `try await Task.sleep(for: wordDelay)` when `wordDelay > .zero`, else `try Task.checkCancellation()`. Then `.final(reply)`, then finish. Cancellation finishes the stream with `CancellationError`. Never throws for any other reason.

### Determinism

No randomness, no dates, no dictionary iteration in output. Same case + same move sequence on fresh minds gives identical event sequences, which the tests compare with `==` on rendered events.

## ScriptedJudge

```swift
struct ScriptedJudge: Judging {
    init(caseFile: CaseFile)
    func prewarm() async {}
    func verdict(for: Accusation, rules: RulesResult) async -> Verdict
    func compare(_ a: Statement, _ b: Statement) async -> ContradictionFinding
}
```

`verdict`:
- `motive/means/opportunity`: `.established` when the kind is in `rules.satisfied`, else `.unsupported` (PLAN: no `.partial` on the scripted path).
- `irrelevantItems`: labels of cited entries whose proofs appear in no `requiredProof` group, max 4. Evidence: proof `.evidence(id)`, label = evidence title. Statement: proofs = its claim IDs, label = `"<suspect name>: <text truncated to 60 chars>"`. Contradiction entries are never marked irrelevant (they reference statements the judge cannot resolve and carry no proof of their own).
- `summary` templates by outcome, naming the accused and listing established groups in fixed order motive, means, opportunity:
  - solved: "You named <Name>, and the record holds. Your case establishes <groups>."
  - rightCulpritWeakCase: "<Name> is the right person, but the case is thin. You established <groups or 'nothing beyond suspicion'>; the rest is still open."
  - wrongCulprit: "The evidence does not support naming <Name>. Someone else had the means and the reason."
- `solutionNarrative`: `caseFile.solution.narrative`. `origin: .scripted`.
- Unknown culprit ID (should not happen): name falls back to the raw ID.

`compare`: `VerdictRules(caseFile:).authoredContradiction(between:and:)`; hit gives `.contradict`, its explanation, `isAuthored: true`. Miss gives `.unrelated`, "Nothing in these two statements clearly conflicts.", `isAuthored: false`. Order of `a`/`b` is the engine's concern (A's `authoredContradiction` is expected to be symmetric; if not, the judge also tries `(b, a)`).

This is also the fallback judge for workstream B: `LiveAIProvider(fallbackJudge: { ScriptedJudge(caseFile: $0) })`.

## AppEnvironment and AppGate

```swift
enum AppGate: Sendable, Equatable { case play; case requiresIntelligence(ScriptedReason) }

@MainActor struct AppEnvironment {
    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> AppEnvironment
    let store: GameStore
    let gate: AppGate
    // pure, nonisolated, tested:
    nonisolated static func isForcedScripted(_ arguments: [String]) -> Bool
    nonisolated static func gate(for mode: AIMode, isDebugBuild: Bool) -> AppGate
    nonisolated static var isDebugBuild: Bool   // #if DEBUG
}
```

- `isForcedScripted`: true when `-AlibiForceScripted` is followed by a truthy value (`YES`, `yes`, `true`, `1`), matching how `UserDefaults` reads launch arguments. A trailing flag with no value counts as forced.
- `make`: `forced = isForcedScripted(arguments)`; `mode = ModelAvailability.currentMode(forceScripted: forced)`; if forced and B returned `.live` anyway, mode becomes `.scripted(.forced)` (defensive).
  - `.live`: `LiveAIProvider(fallbackJudge: { ScriptedJudge(caseFile: $0) })`.
  - `.scripted(r)`: `ScriptedAIProvider(reason: r)`.
  - `store = GameStore(provider:, repository: CaseRepository())`.
- `gate(for:isDebugBuild:)` (rule 7):

| mode | DEBUG | Release |
|---|---|---|
| `.live` | play | play |
| `.scripted(.forced)` | play | play |
| `.scripted(other)` | play | requiresIntelligence(other) |

Tests run in DEBUG and the test scheme passes `-AlibiForceScripted YES`, so tests always get `.play`.

## AlibiApp

```swift
@main struct AlibiApp: App {
    @State private var environment = AppEnvironment.make()
    var body: some Scene {
        WindowGroup {
            switch environment.gate {
            case .play: RootView().environment(environment.store)
            case .requiresIntelligence(let reason):
                RequiresIntelligenceView(reason: reason) { environment = AppEnvironment.make() }
            }
        }
    }
}
```

`.tint(Color.accentColor)` is not needed: the global accent color build setting applies it. The case is not started here; C's home screen calls `store.startCase(id:)`. A rebuilt environment replaces the store, which is fine because no game can be in progress while the gate is closed.

## Assets

- `AccentColor`: brass. Any appearance `#8A6A34` (readable on white), dark `#C9A468`.
- `AppIcon`: single-size universal 1024 PNG, opaque (no alpha), ink `#15181D` field with a brass magnifier ring and handle, drawn by a throwaway CoreGraphics script (not committed). No dark/tinted variants for MVP.

## scripts/check.sh

```
scripts/check.sh [--simulator NAME | --simulator-id UDID] [--derived-data PATH] [--skip-tests] [--greps-only]
env: ALIBI_SIMULATOR (default "iPhone Duo"), ALIBI_SIMULATOR_ID, ALIBI_DERIVED_DATA (default build/check)
```

Order (fail fast, cheap first):
1. Layering greps (each prints offending lines and fails):
   - `Engine/`, `Contracts/`: no `import FoundationModels`, no `import SwiftUI`, no `import UIKit`.
   - `import FoundationModels` anywhere under `Alibi/` except `AI/Live/` and `UI/Shared/RequiresIntelligenceView.swift`.
   - `AI/Live/ClaimGuard.swift`, `AI/Live/ContextLedger.swift`: no FoundationModels.
   - `AI/Scripted/`: no FoundationModels (covered by the rule above, checked explicitly for clarity).
   - `@Generable` outside `AI/Live/`.
   - `UI/`: no `LanguageModelSession`, no `UIScreen`, `UIDevice`, `userInterfaceIdiom`, `UIInterfaceOrientation`, `UIDeviceOrientation`, `interfaceOrientation`.
   - Missing folders are skipped, not failures.
2. `xcodegen generate`.
3. `xcodebuild build-for-testing` with the destination and derived data path.
4. `xcodebuild test-without-building` on the same destination.

`set -euo pipefail`, runs from the repo root regardless of the caller's cwd, uses `xcbeautify` only if installed.

## Tests (`AlibiTests/ScriptedPlaythroughTests.swift`, Swift Testing)

All use `ScriptedAIProvider(reason: .forced, wordDelay: .zero)`, the bundled case via `CaseRepository().loadCase(id: "halley-lens")`, real `SuspectMind`, `GameState`, `VerdictRules`. Moves go through `Interrogating.ask` and `Judging.verdict`; replies are recorded in `GameState` and pinned so the accusation cites real `NotebookEntry` values.

1. `referenceSolutionIsSolved`: ask Vance where she was (cover served), present the till log (lie broken, admission); ask Park about the master key (deflection), present the key cabinet log (withhold unlocked); ask Bell where he was (cover), present the coat-check ticket (lie broken); pin the admissions; accuse Vance citing the opportunity, means and motive items. Asserts each break (`brokeMemories` non-empty), `RulesResult.outcome == .solved`, verdict grades `.established` for every satisfied group, `origin == .scripted`, narrative equals the case's.
2. `wrongCulpritIsRejected`: same notebook, accuse Bell. Asserts `.wrongCulprit`.
3. `repliesAreDeterministic`: run the reference move list twice on fresh minds; rendered event logs are equal.
4. `streamingIsCumulativeAndEndsInFinal`: partials are prefixes, last partial equals final text, exactly one `.final`.
5. `unmatchedQuestionGetsDontKnow` and `irrelevantEvidenceGetsNoEffect`: text equals the fallback line, not pinnable, no claims.
6. `coverNeverCoexistsWithAdmission`: before presenting, no served claim ID ends in `/admission`; after, the next recall of that topic serves the admission and not the cover.
7. `compareFindsAuthoredContradiction` (both orders) and `compareUnrelatedStatements`.
8. `rightCulpritWithThinCaseIsWeak`: Vance with only the sale memo.
9. `cancellingTheStreamThrowsCancellation`, opener joining table, list formatting.
10. `gateRules`, `forcedArgumentParsing`, `forcedEnvironmentPlaysScripted`.

ID resolution: the test does not hard-code memory or evidence IDs. It resolves suspects by PLAN section 3 names ("Vance", "Park", "Bell"), evidence by title fragment plus the requirement that it breaks a memory of that suspect ("till", "key", "coat"; the sale memo by "sale"), the target memory by its `brokenBy`/`unlockedBy` list, and builds each question from the memory topic's first keyword. Claim IDs are derived as `<memoryID>/<kind>`. The accusation cites the PLAN reference set: Vance's admission (opportunity), Park's admission (means), the sale memo (motive).

## Edge cases

- Stream consumer stops early: `onTermination` cancels the task; the mind state already changed for that move (same as the live path; the store discards and refunds the turn).
- Suspect with zero openers: claims only.
- `recall` returning more than one claim: all texts, recall order.
- Presenting a proof that breaks two memories of the same suspect: both admissions, both memory IDs.

## Deviations from PLAN

- `AppEnvironment` gains `gate: AppGate` (README-agents rule 7).
- `AppGate` is also `Equatable` for tests.
- Presentations count against the question limit (PLAN is silent; reason above). B should match; flagged to the integrator.

## Contract change requests

None.
