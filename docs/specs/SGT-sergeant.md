# SGT: the Sergeant, the Confession and the endings

Status: phase 1 spec, 2026-12-16. Binding inputs: `docs/PLAN-GAME-DELTA.md` (section 5, SGT; ownership in
section 4), `docs/PLAN-GAME.md` SF4, SF8, 8.11 and 8.12, `docs/features/monologue.md`,
`docs/features/headline.md`. Where PLAN-GAME and the delta differ, the delta wins.

## 1. Scope of this pass

| Item | This pass | Notes |
|---|---|---|
| SF4 the Sergeant | Yes | Three strengths the player picks, leads from a route planner, per-case tuning, strength reaches the result. |
| SF8 the Confession | Yes | Live and scripted, sentence-gated streaming under `ClaimGuard`, authored fallback, sequenced after the replay and before the paper. |
| Morning Paper per case | Yes | Masthead and dateline from `CaseMeta`; template passes `FrontPageGuard` for all five cases in all three outcomes. |
| Rewind from `Timeline` | No | Waits for ENG's `Timeline`. `RewindScript` stays until then. |
| Reconstruction from `Fact.room`/`who` | No | Next SGT pass; the replay keeps its keyword reader. |

### Decisions and deviations

1. **No Sergeant figure** (delta, SF4). The in-world partner is the detective's own voice, the merged
   inner monologue. Everything PLAN-GAME gives Pell (three strengths, a recap, the budget, the guard) lives in
   the monologue. No `SceneTarget.sergeant`, no plugin, no light.
2. **Route planner inside `Engine/Monologue/`** until ENG's `SolutionPlanner` lands. `HintRoute` computes the
   cheapest remaining route from the notebook and transcripts alone (no `SuspectMind` access is needed:
   breaks and admissions are visible in the replies). Its step type is `HintStep`, deliberately not named
   `PlanStep`, so ENG's type can merge beside it. Swapping is one function: `HintRoute.plan` maps
   `SolutionPlanner.plan` output to `HintStep` (section 3.3). Guarded memories are planned through their
   stand-in proofs, which is what the engine does today.
3. **Strength is the player's choice**, not a property of the lead. The old hand-ranked lead list (first
   look, confront, compare, pin, probe, meet, search, decide) is gone; every strength words the same next
   step of the route at a different depth.
4. **The budget is per case** (`MonologueBudget.allowance(for:)`), from difficulty: 3 thoughts on cases of
   difficulty 1 and 2, 4 on difficulty 3, 5 on 4 and 5. The tutorial case keeps 3. The stored budget keeps
   its shape (`used`, `strongest`), so `GameState` and `Scoring` are untouched; `spend` refuses only past
   `MonologueBudget.ceiling` (5), and the UI enforces the case's allowance.
5. **`hintTaken` is emitted by SGT.** `DetectiveMonologue` calls `store.takeHint(_:)` and, when it records,
   `store.emit(.hintTaken(strength))`. CORE must not emit it again from `takeHint`.
6. **The confession plays after the replay**, not during the reveal: the merged shell starts the replay
   automatically when the reveal completes (`GameShellView`, not SGT's), so the order on a proven case is
   reveal, replay, confession, paper. On a weak case (no automatic replay): reveal, non-confession, paper.
   After a wrong accusation there is no confession (the culprit walked free).
7. **The confession streams by sentence.** Each complete sentence is checked before it is shown, so no
   unchecked word ever reaches the screen (section 4.3). Scripted and fallback text streams the same way.
8. **No caught pose while confessing.** The figure's pose comes from `SceneDirector` (CORE). Requested
   below as a `FeatureSceneInput` field.

## 2. Files

| File | Change |
|---|---|
| `Engine/Monologue/HintRoute.swift` | New. `HintStep`, `HintRoute.plan(caseFile:state:)`, cost. |
| `Engine/Monologue/MonologuePlanner.swift` | `MonologueLead` reworded per step and strength; `brief(caseFile:state:strength:rooms:)`. |
| `Engine/Monologue/MonologueRules.swift` | `HintStrength` copy, `MonologueBudget` allowance per case, `MonologueGuard` (unchanged rules). |
| `Engine/Monologue/Confession.swift` | New. `ConfessionBrief`, `ConfessionEvent`, `Confessing`, `ConfessionText` (sentences, word cap). |
| `AI/Scripted/ScriptedMonologue.swift` | Lines for the new leads. |
| `AI/Live/LiveMonologue.swift` | Prompt carries the strength; anchors per lead. |
| `AI/Scripted/ScriptedConfession.swift` | New. The authored text, streamed by sentence. |
| `AI/Live/LiveConfession.swift` | New. Culprit session, sentence gate, `ConfessionGuard` over `ClaimGuard`. |
| `App/MonologueFeature.swift` | `makeConfessor(mode:caseFile:)`. |
| `UI/Monologue/DetectiveMonologue.swift` | `think(in:strength:)`, `escalate`, allowance, event. |
| `UI/Monologue/MonologueViews.swift` | Three-strength picker, the thought card with "Think harder", score card. |
| `UI/Confession/ConfessionModel.swift` | The feature model (`GameFeature`): stream, cache key, lane. |
| `UI/Confession/ConfessionSection.swift` | The results section. |
| `UI/Headline/MorningPaperView.swift` | The paper waits for the confession. |
| `Features/Headline/FrontPage.swift` | Masthead and dateline from `CaseMeta`. |
| `AlibiTests/Sergeant/*` | Route, wording, every-case blind solve, prompt hygiene, confession. |
| `AlibiTests/{MonologueTests,HeadlineTests}.swift` | Updated for the new leads and per-case paper. |

## 3. SF4: the Sergeant

### 3.1 The route (`HintRoute`)

Pure. Input: `CaseFile`, `GameState`. Output: `[HintStep]?`, the cheapest remaining route to `solved`,
ending in `.accuse`; nil when no route fits the questions left.

```swift
enum HintStep: Hashable, Sendable {
    case search(EvidenceID)                    // take an item from the scene (free)
    case ask(SuspectID, TopicID)               // one question
    case present(Proof, to: SuspectID)         // one question
    case pin(SuspectID, ClaimID)               // pin the reply that served this claim (free)
    case accuse(SuspectID, cite: [Proof])
}
```

What the player holds and has heard is read from the state only:

- held proofs: `GameState.proof(for:)` over the notebook (evidence, pinned claims, compared statements);
- broken memories: `reply.brokeMemories` plus any admission served;
- heard claims: claims of pinnable suspect replies.

Recipes, a fixpoint like the validator's, cost counted per suspect in questions:

| Proof | Recipe |
|---|---|
| held | nothing |
| evidence not held | `search` |
| claim heard in a pinnable reply | `pin` |
| truth, cover or deflection of an unbroken memory | `ask(S, topic)`, `pin` |
| admission of a broken memory | `ask(S, topic)`, `pin` |
| admission of an unbroken memory | the cheapest breaking proof's recipe, `present(p, S)`, `pin` |
| cover or deflection of a broken memory, never heard | unreachable |

Merging recipes keeps the first occurrence of each step, so a shared prerequisite is paid once. Group choice:
every combination of `groupsNeededToSolve` groups, each with every candidate proof that has a recipe (at most
the four cheapest per group), merged; the cheapest whose per-suspect cost fits `questionsLeft` wins (ties:
fewer steps, then the authored group order). A group already satisfied by a held proof costs nothing. The
route ends with `accuse(culprit, cite:)` citing the chosen proofs.

### 3.2 Strengths and wording (`MonologueLead`)

The first step of the route, worded three ways. Nudges name nothing the player has not seen; in practice
they name nothing at all.

| Step | Nudge | Direction | Answer |
|---|---|---|---|
| search | `lookAgain`: not everything here is in the notebook | `searchRoom(room)` | `take(item, room)` |
| ask | `unasked`: someone has not been asked the right thing | `talkTo(suspect)` | `ask(suspect, topic)` |
| present | `doesNotSquare`: a story and the notebook disagree | `pressOn(suspect, topic)` | `confront(suspect, story?, item)` |
| pin | `worthKeeping`: something said is not written down | `pinFrom(suspect, topic)` | `pin(suspect, topic)` |
| accuse | `enoughToClose` | `reviewAndDecide` | `accuse(suspect, items)` |
| no route | `stuck` (any strength) | | |
| empty notebook, nothing heard | `firstLook` (nudge only; direction and answer use the route) | | |

`MonologueLead.strength`, `.anchors` (what a generated line must mention: none for nudges), `.suspect` (for
"Go to"), `.plainText` (the line the voice rephrases). Room titles come from the layout
(`evidenceRoom` and `roomTitles`), passed in as `[EvidenceID: String]`; without them the direction says
"the rooms". Topic labels and item titles are the only case words used; no memory, fact or solution text.

### 3.3 Swapping in `SolutionPlanner`

When ENG's planner lands: `.search(room:)` and `.open(container:room:)` map to `.search` of the item in that
room, `.ask`, `.present`, `.pin` map one to one, `.warmUp(s, approach)` gets a new `HintStep.warmUp` and the
wording "Ask S more gently" or "Press S harder", `.accuse` maps with the planner's citation. The every-case
test (5.2) stays the acceptance.

Until then `HintRoute` plans guarded memories itself (SF1): it reads each suspect's `MindSnapshot` (rapport,
proofs shown) and adds one `HintStep.warmUp(suspect, approach, toRapport:)` per missing level, in the
suspect's favoured approach. Answers word it as "Ask S something, more gently" / "Press S harder".

### 3.4 Budget and result

`MonologueBudget.allowance(for:)` (decision 4). `remaining(for:)`, `canThink(for:)`. Every thought spends one,
whatever its strength. The strongest strength taken is kept in `GameState.hints.strongest`, read by
`CaseScore` and `Scoring.result` as today (an answer costs the third star). The `alone` modifier (no hints)
is CORE's: when `PlayRecord.modifiers` reaches the store, `DetectiveMonologue.isAvailable` reads it.

### 3.5 UI

- Notebook section "Inner Monologue": three buttons in one row group: **Nudge** ("Something I've missed"),
  **Direction** ("Who or where"), **Answer** ("The next move; costs the third star"), each with an accessible
  hint. The answer asks for confirmation the first time in a case.
- The thought card: recap (serif italic), the pointer (lamp amber), a strength chip, "Go to <name>" when the
  lead names a suspect, and **Think harder** (the same step one strength up) while budget remains.
- The toolbar's "Think It Over" (shell, UI-owned) keeps calling `think(in:)`, which is a nudge.

## 4. SF8: the Confession

### 4.1 Flow

`ConfessionModel` (`store.features.confession`) is a `GameFeature`. `ConfessionSection` (verdict panel) asks
it to begin when: the verdict is `solved` or `rightCulpritWeakCase`, the reveal is complete, and the replay
does not hold the stage. Cache key: case, accused, outcome, questions used, notebook size; a new key restarts,
the same key keeps the text. `caseStarted` and `caseResumed` reset it. The paper button waits until the
confession has finished or does not apply.

### 4.2 Brief

`ConfessionBrief`: case title, culprit name, role, persona voice and demeanor, `proven`, the narrative,
motive and method, and the authored line (`Solution.confession` or `nonConfession`). Built only after a
verdict (a precondition: `init?` returns nil without one). The game is over, so the narrative may be used.

### 4.3 Voices

- Scripted: the authored line, split into sentences, one sentence per beat (0.7 s; zero in tests).
- Live: a fresh session in the culprit's voice; `streamResponse`; a sentence is released when the next one
  begins (or at the end) and only if it passes `ConfessionGuard`. If the first sentence fails, or any error
  is thrown before a sentence is shown, the authored line plays instead. If a later sentence fails, the
  confession stops at the last good sentence. At most 3 sentences and 70 words.
- `ConfessionGuard`: `ClaimGuard` over the case's entity terms, allowed terms from the narrative, motive,
  method, the authored line, the culprit's name and role; no banned word; written in the first person; and
  for a weak case, none of the solution's method words that the player did not prove are needed (the
  non-confession prompt holds no narrative).
- The non-confession prompt holds the persona and the authored non-confession only.

### 4.4 UI

A card: "Confession" or "No confession", the culprit's name and role, the text in serif italics, a caret
while streaming, a signature line when done. VoiceOver reads the full text when finished.

## 5. Tests (`AlibiTests/Sergeant/`)

1. `HintRouteTests`: an empty game plans a route ending in `accuse` with every cited proof reachable; a held
   proof is not re-planned; a broken memory's admission is planned as ask then pin; questions-left exhaustion
   gives nil; merging pays shared steps once.
2. `SergeantCampaignTests`: for each of the five bundled cases, following answer-strength steps blindly
   through the real engine and scripted interrogators reaches `solved` within the caps.
3. Wording: a nudge's plain text names no suspect, item, topic or room of the case, for every step of every
   case; direction names no item; answers match their step.
4. Prompt hygiene: for every case and every step, the monologue prompt holds no memory text the player has
   not heard, no fact text and no solution text.
5. Budget: allowance per difficulty, spending, ceiling.
6. `ConfessionTests`: the brief needs a verdict; the scripted confession streams the authored line by
   sentence; the guard rejects a new name, a new time, a banned word and third-person text; the sentence gate
   keeps good sentences, stops at a bad one, falls back on a bad first sentence and on an error; the model
   caches by key and resets on `caseStarted`; no confession after a wrong culprit; the paper waits.
7. Morning Paper: for all five cases and three outcomes the template passes `FrontPageGuard`; the masthead
   and dateline come from `CaseMeta`.

## 6. Contract change requests

1. `FeatureSceneInput`: `confessing: SuspectID?` so `SceneDirector` can hold the culprit in the caught pose
   and frame them while the confession streams; and `hintTarget: SceneTarget?` so an answer or direction can
   set `SceneSnapshot.highlight` (the item to take, the suspect to see).
2. `VerdictView` (UI): host `ConfessionSection()` under the stamp and headline. Applied in this branch as a
   one-line change so the feature can be seen; UI keeps it when the results screen replaces the view.
3. CORE: `GameStore.takeHint` must not emit `hintTaken` (decision 5); expose `record.modifiers` so `alone`
   can hide the hints.
