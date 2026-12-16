# Inner monologue

## Pitch

Stuck? Ask your detective to think it over. In a dry, rain-on-the-window noir voice, they sum up what the notebook holds and point at one loose thread: a story that does not square with a document in your pocket, two statements that cannot both be true, a confession you forgot to write down, a witness nobody has talked to. Three thoughts per case. A thought that gives the answer away (show this item to that person) costs the third star.

## How it works

Layers follow PLAN section 3.

| Layer | File | Role |
|---|---|---|
| Engine | `Alibi/Engine/Monologue/MonologuePlanner.swift` | Builds a `MonologueBrief` from `GameState`: one line per notebook entry (clipped, newest eight) and a single `MonologueLead`. Pure Foundation. |
| Engine | `Alibi/Engine/Monologue/MonologueRules.swift` | `MonologueBudget` (3 per case, plus the strongest hint taken), `HintStrength` (nudge, direction, answer, per lead), `MonologueGuard` (grounding checks on generated text). |
| Engine | `Alibi/Engine/GameState.swift` | `hints: MonologueBudget`, so the budget is saved and resumed with the game. |
| Engine | `Alibi/Engine/Scoring.swift` | `CaseScore`: the plan's 0 to 3 stars (PLAN-GAME 1.3) and the lines behind them. |
| AI/Scripted | `Alibi/AI/Scripted/ScriptedMonologue.swift` | Hand-written noir lines filled from the brief. Used in scripted mode and as the fallback for every live failure. |
| AI/Live | `Alibi/AI/Live/LiveMonologue.swift` | `@Generable struct MonologueSpeech { recap, nudge }`, a fresh `LanguageModelSession` per thought, no tools, `toolCallingMode: .disallowed`. |
| App | `Alibi/App/MonologueFeature.swift` | Feature flag and the voice for the current `AIMode`. |
| UI | `Alibi/UI/Monologue/` | `DetectiveMonologue` (`@MainActor @Observable`: last thought, the generation in flight), the notebook section, and the verdict score card. |

### Choosing the lead

The planner ranks leads and returns the first that applies:

1. **First look**: nothing collected and nobody heard.
2. **Confront**: the player heard a cover story or deflection, and holds a notebook item (evidence or a pinned statement's claim) listed in that memory's `brokenBy` / `unlockedBy`, and the memory is not yet broken.
3. **Compare**: two pinned statements form an authored contradiction that is not yet in the notebook.
4. **Pin**: an admission was heard but not pinned.
5. **Probe**: the player holds a breaker for a subject that suspect has not been asked about.
6. **Meet**: someone has not been questioned.
7. **Search**: evidence is still out in the rooms.
8. **Decide**: review and accuse.

### Engine truth stays authoritative

- The brief holds only text the player can already read: notebook entries and replies they received. Facts, the solution and unheard memory text never enter it (tested in `briefHoldsNoGroundTruth`). Case data is used only to choose which of the player's own items to point at.
- The model receives the brief and nothing else. `MonologueGuard` rejects a generated field that names a clock time or a case entity (evidence title, place) absent from the brief, which stops it naming evidence not yet found, or that uses accusing phrases ("culprit", "guilty", "did it"). The nudge must also mention a word from the lead's anchors (`staysOnLead`). A rejected field is replaced by the scripted line; any thrown error uses the whole scripted thought.
- Hints never change disclosure state or the verdict.

### Stars

The verdict screen shows one rating, the plan's stars (`CaseScore`): 0 for a wrong culprit, 1 for right culprit but not proven, 2 for solved, 3 for solved with every proof group, every genuine evidence item found (evidence named by no proof group and no lie or withholding is a decoy and does not count) and no answer-strength hint. Each lead has a strength in the Sergeant's terms: first look, meet, search and decide are nudges; compare, pin and probe are directions; confront is an answer. Nudges and directions are free. Not scored yet: the questions par (not authored) and reopening (not built), so a wrong culprit is always 0.

### Generation lane

A thought runs on the store's `GenerationLane` as background work, like an overheard conversation. It cannot start while a suspect is answering, the judge is weighing or another background generation holds the lane, and a new question or accusation preempts it. The hint is recorded in `GameState` only when the thought arrives, so a preempted thought costs nothing.

### Shared files touched (small, additive)

- `Alibi/UI/RootView.swift`: owns the `DetectiveMonologue`, injects it, resets it when a game starts or ends.
- `Alibi/UI/Investigation/NotebookView.swift`: one line, `MonologueSection()` at the top of the list.
- `Alibi/UI/Accusation/VerdictView.swift`: one line, `CaseScoreCard()` under the grades.
- `Alibi/UI/GameStore.swift`: `takeHint(_:)`, which records a hint in the game state.
- `Alibi/UI/Shell/GameShellView.swift`: passes the monologue into the compact sheet and adds "Think It Over" to the overflow menu.

No changes to `Alibi/Contracts/` or the scene.

## How to try it

```sh
xcodegen generate
# build and run on a simulator, then launch with:
xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES -AlibiFeaturemonologue YES
```

Begin the case, open the Notebook tab (or the overflow menu, "Think It Over"). The feature is on by default; `-AlibiFeaturemonologue NO` hides it. With `-AlibiAutoplay breakVance` the game jumps to a state with evidence and statements, so the confront/pin leads show up.

Tests: `AlibiTests/MonologueTests.swift` (planner leads, grounding, budget, rating, guard, scripted voice, UI state object).

## Limitations

- The budget is in `GameState` and round-trips through `Codable`, but there is no save and resume yet to exercise it.
- Topic labels are used verbatim in prose, so a label like "Where they were" reads a little stiffly ("asked about where they were").
- The live path was not exercised in the simulator (scripted mode only). Its prompt and guard are covered indirectly: the guard is unit tested, and every failure falls back to the scripted thought.
- The planner's lead order and the lead strengths are hand-tuned for the one shipped case. Retest both for every new case; a case with many breakers per memory may want weighting.
- Only one thought is kept; earlier thoughts are not archived in the notebook.
