# Workstream ENG: engine rules and content

Owner: ENG (PLAN-GAME-DELTA section 5). Binding: `docs/PLAN-GAME-DELTA.md` on top of PLAN-GAME sections
1 to 7 (SF1, SF3, SF4, 2.2, 5.3, 8.4). `Engine/` stays Foundation only.

## 1. Files

| File | What |
|---|---|
| `Engine/Approach.swift` (new) | `Approach`, `RapportChange`, `Rapport` (the SF1 table as pure functions), `Temperament.favouredApproach`, `Memory.opensAt`. |
| `Engine/SuspectMind.swift` | `rapport`, `register(_:)`, guarded opening, `snapshot()`, `init(suspect:caseFile:restoring:)`, shown proofs. |
| `Engine/MindSnapshot.swift` | Adds `shown: [Proof]`; tolerant decoding (missing keys take defaults). |
| `Engine/GameState.swift` | `init(caseFile:modifiers:)`, `modifiers`, `questionCap`, `questionsUsed`, `reopen()`, `alone` refuses hints. |
| `Engine/SolutionPlanner.swift` (new) | `PlanStep`, `SolutionPlanner.plan/cost/chainDepth/chainProfile/citations/question(about:)`. |
| `Engine/PlannerModel.swift` (new) | The proof-cost and chain-depth fixpoints shared by the planner and the validator. |
| `Engine/Timeline.swift` (new) | `TimelineSpan`, `TimelineConflict`, `TimelineMark`, `Timeline.spans/conflicts/marks/truth`. |
| `Engine/CaseValidator.swift` | The PLAN-GAME 5.3 rules moved from `CaseCatalogTests`: `validate` (hard rules), `audit` (waivable rules and the row), `measure(_:discoverable:)`, `DifficultyRow.campaign`. |
| `content/caselib.py`, `content/cases/*.py`, `Resources/Cases/`, `Resources/Walkthroughs/` | The guarded flip, Halley's waivers cleared, container IDs, `opens` on walkthrough moves. |
| `AlibiTests/Engine/` (new) | `ApproachTests`, `MindSnapshotTests`, `SolutionPlannerTests`, `TimelineTests`, `CaseValidatorRuleTests`, `GameStateModifierTests`. |
| `AlibiTests/Catalog/CaseCatalogTests.swift` | Reads the contract types (no `CaseExtras`); asks the validator; plays the walkthrough and the planner's plan. |
| `AlibiTests/{CaseValidatorTests,GameStateTests,SuspectMindTests}.swift` | Updated for the new Halley content and rules. |

## 2. Approach and rapport (SF1)

`enum Approach { warm, neutral, pressing }`. Rapport is 0...4 per suspect, starts at 0, lives in
`SuspectMind`. `register(_:)` is called once per question or presentation, before the answer is recalled
(CORE's `run`; INT supplies the approach from the tone reader or the tone buttons).

| Temperament | warm | neutral | pressing |
|---|---|---|---|
| `opensToWarmth` | +1 | 0 | -1 |
| `yieldsToPressure` | -1 | 0 | +1 |
| `steady` | 0 | +1 once a story broke, else 0 | 0 |

Floor 0, cap 4. `Temperament.favouredApproach` is the column that gains (warm, pressing, neutral).
"A story broke" means at least one of the suspect's memories is disclosed; a steady suspect's first
disclosure can only come from a proof, so this is exact. Steady never loses rapport: the plan's table
gives steady no wrong register, only a closed door.

`RapportChange { rapport, delta, opened }`: `delta` is the applied change after clamping, `opened` the
guarded memories this registration opened (in memory order). `Rapport.change(...)` computes a change
without a mind, for previews (the meter, tone buttons).

## 3. Guarded memories

Content: `Memory.guarded = GuardedMemory(opensAt: 1...4)` on a `withhold`. Rule:

> A guarded memory opens once the suspect's rapport is at least `opensAt` **and**, when its
> `unlockedBy` lists proofs, one of them has been shown to this suspect. With no proofs, rapport alone
> opens it.

- Opening through `register` (rapport reached, proof already shown or none needed) only flips
  disclosure; the admission is served the next time the topic is recalled (often the same question,
  since `register` runs first). Opening through `present` (proof shown, rapport already there) serves the
  admission in that reply, like any break.
- A shown proof that does not open a guarded memory (rapport too low) is remembered in `shown` and
  counted later by `register`.
- Once open, a memory stays open if rapport later falls: a told secret is not untold. "Guarded text is
  never served below its threshold" means before the threshold is first reached.

**Deviation (with reason).** The delta says to drop the stand-in proofs at the flip. Dropping all of
them takes the chains of cases 4 and 5 below their rows (ghost-orchid and wren-chart measure chain
depth 1 instead of 2), because rapport alone would let Tansy Webb, Mr Finch and Mr Pike talk without the
admission that the story hinges on. So: stand-ins that were only placeholders are dropped (eight
memories, now rapport only); the three that are real links of a chain stay as **required proofs on top
of rapport** (`webb-gallery` needs Osei's admission, `finch-reason` Vane's, `pike-collected` Harrow's).
This keeps every row, needs no contract change (a guarded memory is still a `withhold` plus `guarded`),
and matches the authored stories ("warmly asked, once she knows Osei sent her"). `EMIT_GUARDED_POLICY`
and the `stand_in` argument are gone; `guarded(..., needs=[...])` names the extra proofs.

## 4. SuspectMind snapshot and restore

`MindSnapshot { disclosed (disclosure order), servedOrder, presentedText, rapport, shown }`.
`snapshot()` reads all five; `init(suspect:caseFile:restoring:)` drops IDs the suspect does not have,
keeps only disclosable memories in `disclosed`, clamps rapport to 0...4. The per-turn buffer is not
saved (CORE refunds a turn in flight). Acceptance: `recall`, `saidSoFar`, `allowedTerms`, `rapport` and
the next `register`/`present` results are identical before and after a JSON round trip, at every step of
every walkthrough.

## 5. GameState: modifiers, caps, reopen

- `init(caseFile:modifiers: = [])`. `questionCap = questionsPerSuspect - 3` with `shortLeash` (never below
  1), else `questionsPerSuspect`. `questionsLeft` starts there.
- `questionsUsed(by:)` and `questionsUsed` are `questionCap - questionsLeft`; CORE's `Scoring` should use
  them (it subtracts from `questionsPerSuspect`, which overcounts under `shortLeash`).
- `takeHint` returns nil under `alone`.
- `reopen() -> Bool` (discardable): clears the verdict only when it was `wrongCulprit` and `oneShot` is
  not set. Questions, notebook, transcripts and hints stay as they were.

## 6. SolutionPlanner (SF4, GEN, the validator)

```swift
enum PlanStep { search(room:), open(container:room:), ask(SuspectID, TopicID), warmUp(SuspectID, Approach),
                present(Proof, to:), pin(SuspectID, MemoryID), accuse }
SolutionPlanner.plan(caseFile:state:minds:evidenceRooms:containers:) -> [PlanStep]?
SolutionPlanner.cost(of:) -> Int            // asks, warm-ups and presentations
SolutionPlanner.chainDepth(of:) -> Int
SolutionPlanner.citations(caseFile:state:) -> [NotebookEntry]?
SolutionPlanner.question(about:in:) -> String
```

Executor conventions (what a blind player, the hint text and the tests do with a step):
- Every question and presentation to a suspect uses their favoured approach; `warmUp` names it.
- `ask(s, t)`: `question(about: t)`, a phrase the matcher reads as topic `t` first.
- `warmUp(s, a)`: any question (`SolutionPlanner.warmUpQuestion`) in approach `a`.
- `pin(s, m)`: pin the latest reply from `s` that served a claim of memory `m`.
- `search(room)`: take every untaken item lying in the room; `open(container, room)`: open it and take
  what is inside. Concealed items come from `containers` (staging's `containers`, or the layout's
  `evidenceContainer`).
- `accuse`: accuse the culprit citing `citations(...)` (one notebook entry per needed group, at most 4).

Algorithm.
1. **Fixpoint** (`PlannerModel`, from the current state and minds): cheapest questions per suspect for
   every reachable proof. Taken evidence and pinned claims cost 0; a first-heard claim 1 question while
   the memory still renders that way; an admission 1 plus its cheapest breaker, or for a guarded memory
   `max(1, opensAt - rapport)` plus its breaker if it lists any (plus a break first for steady). This is
   the validator's old fixpoint, generalised; `unopenable` removes memories for the required-guarded
   measure.
2. **Selection**: for every combination of `groupsNeededToSolve` groups and every choice of one reachable
   proof per group, build the plan by **simulating the engine**: the same rapport table, guarded rule,
   topic matcher, three-claim recall cap and pin semantics (pinning a reply pins all its claims). First-
   heard claims are fetched first (a cover is lost once its memory breaks); warm-ups are emitted only
   while the next opening move would not reach the threshold, so earlier questions to the same suspect
   count. Pick the fewest questions, then fewest steps, then the first in group order; reject any plan
   over a suspect's remaining questions.
3. Search and open steps are hoisted to the front (free and order-independent). The plan ends with
   `.accuse`; `[.accuse]` means ready; `[]` means the case is closed; `nil` means unreachable within the
   remaining questions.

`cost(of: plan(fresh))` is the case's cheapest solution; the validator reports exactly this number, so
"the planner's cost equals the validator's" holds by construction and is tested by executing the plan.
`chainDepth` is the depth the easiest solution is forced through (evidence and first-heard claims 0; an
admission broken only by an admission is one deeper; rapport alone opens at 0).

## 7. Timeline (SF3)

Pure; notebook in, spans out.
- `spans(notebook:caseFile:)`: evidence entries give the item's `whereabouts` (decoys have none);
  statement entries give, per claim, `coverPlaces` for covers and deflections and `truthPlaces` for
  truths and admissions. Contradiction entries give nothing. Deduplicated per source, sorted by minute.
- `conflicts(in:caseFile:)`: two sources putting one person in two rooms in overlapping minutes (spans
  are half-open, `from == to` is one minute). One conflict per pair of sources and person, at the first
  shared minute, with a plain explanation ("Marcus Bell cannot be in the reception and on the east
  stairs at 8:55."). `finding` turns it into a `ContradictionFinding` for `GameState.addContradiction`.
- `marks(in:)`: what the clock strip shows, one per person, minute and pair of rooms. Two statements of
  the same story against one sighting are one mark. The row "Free clock conflicts" counts marks over
  every item plus every first-heard claim.
- `truth(caseFile:)`: facts with a room and minute, genuine items' whereabouts, every memory's
  `truthPlaces`; deduplicated and sorted. `truth(caseFile:state:)` returns nothing before the verdict.

## 8. Validator (PLAN-GAME 5.3 moved in)

Two layers. `validate(_:discoverable:)` decides whether a case is well formed, fair and solvable; KIT's
scene test and GEN call it. `audit(_:discoverable:waivers:)` is `validate` plus the rules an author may
defer with a waiver (the walkthrough's `pending` keys): every non-decoy item is used by a proof or group
(`unused:<id>`), the setting is at most 60 words (`setting-words`), and campaign cases (`meta.order`
1...5) match their row of PLAN-GAME 2.2 (`row:<knob>`; `concealed` is diorama data and stays in
`CaseCatalogTests`). The catalog tests and `build_cases.py` run `audit`.

`validate` keeps the existing checks and adds:
- decoys are used by no proof and carry no places; every innocent has a lie or withhold;
- guarded: `opensAt` 1...4, only on a withhold; at difficulty 3 or less no guarded memory is required;
- whereabouts and fact rooms: known suspect, known room (when the case declares rooms), inside the
  clock; the truth never puts one person in two rooms;
- confession and non-confession: present, at most 60 words, vocabulary; claims at most 45 words,
  tagline at most 60 characters;
- reachability, rapport-aware, and the caps through the planner; par (when set) at least 1.25 times the
  planner's cheapest and at most the cap.

`measure(_:discoverable:) -> CaseMeasure` returns the measured row (for `build_cases.py --report` parity,
GEN and the tests). `CaseCatalogTests` keeps the bundle-level checks (campaign order, voices, staging) and
plays both the authored walkthrough and the planner's plan.

## 9. Content

- Guarded flip as in section 3. Walkthrough moves carry `opens` (guarded memories the move's approach
  opens); `breaks` lists only what the proof broke. Webb, Finch and Pike get one warm question before
  their confrontation, which is now asked warmly.
- Halley: Park's guarded memory on the coat check (opens at 2; he saw Bell take a camera bag at 8:48,
  colour for the red herring), a truthful Bell memory on the archive that sees Vance at 9:05 (the
  second free clock conflict), the setting trimmed to 60 words. `row:guarded`, `row:freeConflicts` and
  `setting-words` are cleared.
- **One waiver stays, for the owner to accept: `unused:display-case` (Halley).** The display case is
  the tutorial's first tap. Any proof use makes it a breaker, and the scene's tell then makes a suspect
  nervous the moment it is picked up (`SceneDirectorTests.nervousOnlyWhenHoldingAnUnpresentedBreaker`
  pins this down); a group use would let the tutorial be solved with no questions. The topics of the
  two new memories were chosen so overheard conversations and existing scene tests stay as they were.
- Staging: `concealed` keeps its descriptions; new `containers` maps each concealed item to a container
  ID and `prize.containerID` names the hiding place, for DIO (`EvidencePlacement.concealedIn`,
  `SceneLayout.hidingContainer`) and the planner. IDs are camelCase and unique within the case:
  `starChartBox`; `stewardsLocker`, `breadBin`; `producersDeskDrawer`, `blackOvercoat`, `harpCase`;
  `judgesCoat`, `galleryPlanter`, `pottingSack`, `coldFrame`; `catalogueDeskDrawer`, `labelDrawer`,
  `workshopBenchDrawer`, `frameBacking`, `mapTube`.
- `caselib.py` mirrors the rapport table, the guarded rule, the planner's additive costs and clock marks.

## 10. Tests

- Approach: table, clamping, steady after a break, `opened` order, preview equals register.
- Guarded: never served below threshold; rapport only; proof then rapport; rapport then proof; stays
  open when rapport falls; a cover and its admission never in one recall, under any approach sequence.
- Snapshot: round trip equality at every walkthrough step; unknown IDs dropped; rapport clamped; old
  JSON without `shown` decodes.
- GameState: `shortLeash` caps, `questionsUsed`, `alone`, `reopen` rules, Codable round trip.
- Planner: ready means `[.accuse]`; unreachable means nil; executed blindly through the scripted provider
  it solves every bundled case from a fresh start and from the midpoint of its walkthrough; its question
  count equals `cost(of:)` and the validator's cheapest; warm-ups pruned; budget respected; covers fetched
  before breaks.
- Timeline: empty notebook gives nothing; the free marks per case equal the row; no false conflicts on the
  truth; explanation text; `truth` gated by the verdict.
- Validator: one failing fixture per new rule; waivers; every bundled case clean with no waivers.

## 11. Contract change requests

1. CORE (`UI/GameStore*.swift`): call `mind.register(approach)` once per question and presentation,
   before the interrogator recalls; publish the returned `RapportChange` (INT shows it). Until then
   guarded memories open in tests and walkthroughs but not in the shipped game. Halley's is optional, so
   the one playable case stays solvable; cases 4 and 5 need it before their dioramas land.
2. CORE (`Engine/Scoring.swift`): use `GameState.questionsUsed` instead of `questionsPerSuspect -
   questionsLeft`; build `GameState(caseFile:modifiers:)`; honour `reopen()`'s result.
3. Integrator: `docs/specs/CASE-cases.md` and the comment on `GuardedMemory` in
   `Contracts/CaseModels.swift` still describe `EMIT_GUARDED_POLICY` and stand-in proofs; section 3 here
   supersedes both (suggested comment: "Opens once rapport reaches `opensAt` and, when the memory lists
   proofs, one of them has been shown to the suspect.").
4. SGT: rewind and the replay read `Timeline`; monologue leads read `SolutionPlanner` with the executor
   conventions above.
5. Owner: accept the `unused:display-case` waiver (section 9), or pick a proof use for the display case
   that keeps the tutorial's opening calm.
6. INT: map the pressure feature's four tones onto `Approach` (friendly to warm, neutral to neutral,
   accusatory and threatening to pressing is the natural reading) and drive the meter from
   `SuspectMind.rapport`; `Rapport.applying` previews a move without a mind.
