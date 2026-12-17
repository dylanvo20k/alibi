# Workstream GEN: Cold Cases (SF5)

Owner: GEN. Binding: `docs/PLAN-GAME-DELTA.md` section 5 (GEN), `docs/PLAN-GAME.md` SF5, 5.4, 8.13 and D9.
Owned paths: `Engine/Generator/`, `AI/Live/CaseWriter.swift`, `Scene/Kit/Generated/`, `UI/ColdCases/`,
`Resources/Templates/`, `AlibiTests/Generator/`, this file.

Starting point: the `proto/daily-case` branch (one observatory plot, re-dressed text over Halley's scene,
model flavour lines, a Home card and a streak). This workstream keeps its best ideas (the date seed, the
slot-based plot, lie chains written from one plot so they are exact, two routes per story, the streak) and
replaces the rest: five locations instead of one, data templates instead of Swift pools, a planner-proven
route instead of validator-only, a diorama assembled from room modules, guarded rewriting instead of
free flavour lines, and a kill-safe on-disk cache.

## 1. What the player gets

- A **cold-case drawer** in the case list: today's case as a card (location, title, tagline, difficulty
  pips, suspects and clues, best stars, the streak), and a strip of the six days before it. Each day is a
  full game: three or four suspects, five to seven items, a prize hidden in a container, stars.
- Everyone gets the same case on the same day (the seed is the date). The difficulty follows the week like a
  crossword: Monday and Tuesday 1, Wednesday and Thursday 2, Friday to Sunday 3.
- With Apple Intelligence the file is "typed" once: up to 40 strings are rewritten by the on-device model,
  each one kept only if `ProseGuard` accepts it. The card shows the typing. Template prose is a finished
  product, not an error state; the scripted edition (DEBUG, tests) plays it as is.

## 2. The three layers

### 2.1 `CaseSkeleton` (pure, `Engine/Generator/`)

`CaseSkeleton.make(seed:template:) -> CaseFile` (the PLAN-GAME 8.2 signature) and
`CaseSkeleton.generate(seed:template:pools:difficulty:) -> GeneratedCase`, which also returns the plot,
the staging and the seed. Determinism: SplitMix64 seeded by FNV-1a of `"alibi-cold-case|<day>|<salt>"`; no `Set` or
`Dictionary` iteration reaches the output order.

**Plot.** Slots are the template's figures. One slot holds the access item (the keyholder `K`). The plot
picks a culprit `C`, a witness `W`, a red herring `H`, and with four slots a bystander `B`.
If `C != K`, `H != K` (so the keyholder's lending secret and the herring's errand never share a slot).

| Story | Lie | Broken by (two routes unless noted) |
|---|---|---|
| Opportunity | `C` says they were in an alibi room that had closed before the event. | The alibi room's record (till log, galley slips ...) or `W`'s sighting of the room dark. |
| Means, `C == K` | `C` says the access item never left its place. | The access log (one route). |
| Means, `C != K` | `K` withholds lending the item; `C` says they never touched it. | `K`: the access log. `C`: `K`'s admission (a chain of depth 1). |
| Hiding place | `C` deflects about the hiding room. | `C`'s access admission, `K`'s admission or the access log. |
| Herring | `H` says they never left the gathering room; and denies the movement place. | The movement record (coat ticket ...) or `W`'s sighting of `H`. |
| Innocent secrets | Every innocent without a story above (`W` when `C == K`; `B`) withholds a small private matter in a secret room. | `H`'s admission (`H` saw them on the errand) or, when the template has one, a secret record. |
| Motive | `C` states their view openly; `W` and `H` repeat the rumour. | The motive record or any of the three statements. |

Proof groups: opportunity (`C`'s whereabouts, alibi or hiding admission), means (`C`'s access admission and,
when `C != K`, `K`'s), motive (record or statements). Two groups solve at difficulty 1 and 2, three at 3.
Each group needs a statement except motive, so taking every item alone never solves a case (tested).
Difficulty also sets questions per suspect (10, 9, 8), the tell (on, on, off), decoys (0, 1, 2, capped by
the template's pool) and the event's start time.

**Text.** Every sentence is a template over the plot, the template's places and the shared pools
(`Resources/Templates/template-pools.json`: names by pronoun, personas with temperaments, motives,
errands, secrets). Times come from one clock: the event at `T0` (8:15 to 8:40), the item out at `T0+5`,
taken at `T0+8`, hidden at `T0+13`, the witness passes the alibi room at `T0+15`, the herring's errand at
`T0+18` to `T0+22`, the sighting at `T0+25`, the item back at `T0+35`, discovery at `T0+45`.
The generator emits every PLAN-GAME 8.2 field: `meta` (order 0, revision = generator version, location,
tagline, difficulty, tell, par, clock, audio tags per room and voice per suspect), temperaments,
`Whereabouts` on memories (cover and truth places) and records, `Fact.room` and `Fact.who`, decoys,
confession and non-confession.

**Proof of solvability.** `ColdCaseFactory.generate(day:)` tries salts 0 to 7 and offers the first draft
that passes `CaseValidator.validate(_:discoverable:)` (all items discoverable from the diorama) and for
which `ColdCaseRoute.plan` finds a route inside the question cap. Par is
`max(ceil(1.25 x cheapest), all-groups route + 2)`, capped by the total cap, so three stars are always
reachable. A day with no passing salt falls back to the previous day's template; tests require that no day
in the 60-day and 500-seed sweeps needs a fallback.

### 2.2 `ColdCaseRoute` (pure, `Engine/Generator/`)

An explicit-step planner over the case data only: the validator's cost fixpoint with a derivation kept per
proof (`take`, `ask(suspect, topic, question)`, `pin(claim)`, `present(proof, to:)`, `accuse(culprit,
cite:)`). It chooses the cheapest combination of groups that fits the per-suspect cap (or every group, for
the three-star route), orders steps so prerequisites come first, and picks for each topic a question
string whose top `TopicMatcher` match is that topic. ENG's `SolutionPlanner` replaces its search when it
lands (contract request 3); the step type is GEN's, so the self-play test does not depend on it.

### 2.3 `DioramaGenerator` (pure, `Scene/Kit/Generated/`)

`DioramaGenerator.spec(for: GeneratedCase, seed:, modules: [RoomModule]) -> DioramaSpec`: one wing, the
template's rooms (at most six) on a three-column, two-storey grid, column widths from the seed (3.0 to
4.6 m, at most 12.6 m in all). Each room comes from a **room module**: a `RoomSpec` with props and named
anchors (`figure`, `figure2`, `evidence0...3`, `prize`, `hide`) and an optional container
(`OpeningSpec`). Modules are keyed by archetype (hall, office, store, shop, corridor, gallery, workshop,
vault, cabin); the template maps each room to an archetype, and an exact room-ID module (harvested from a
DIO spec once those land) wins over the archetype. Figures stand at `figure` anchors with a `FigureLook`
drawn from the seed so any two differ in build, coat and hair; items sit at evidence anchors in their
staging room; the prize stands at the prize room's `prize` anchor and is hidden in the hiding room's
container. Theme from the template.

**Staging today.** `DioramaBuilder` is a stub until KIT lands it. `ColdCaseStaging` decides what can be
staged: a template whose `stagedOn` names a hand-built scene (the observatory: `SceneBuilder.halleyLens`,
whose figures and props are found by ID, so the observatory template uses Halley's suspect and evidence
IDs) is playable now; every other template becomes playable by itself the day
`DioramaBuilder.isAvailable` is true. The daily pick draws only among stageable templates, so the drawer
never offers a case without a scene.

### 2.4 `CaseWriting` and `ProseGuard`

`protocol CaseWriting { func rewrite(_ original:, kind: ProseKind, facts: [String], voice: String?) async
-> String }` (PLAN-GAME 8.2; declared in `Engine/Generator/` because `Contracts/` is frozen, request 1).
`TemplateCaseWriter` returns the original. `LiveCaseWriter` (`AI/Live/CaseWriter.swift`): one fresh
session per string, a `@Generable` single-field reply, 6 s per string, at most 30 words; any error,
refusal or guardrail violation returns the original.

`ProseGuard.accepts(_:replacing:in:)` accepts a rewrite only if: it is one line, 3 to 30 words (or the
original's length when longer, never more than 1.5 times it); it keeps every clock time and every number
exactly; it mentions exactly the case entities the original mentions (names and name parts, item titles,
fact places, room titles, the prize); every capitalised word not at a sentence start already occurs in the
original; negation is kept (has a "not", "never", "no", "n't" iff the original does); no banned word and
no giveaway word ("culprit", "guilty", "confess", "hid", "hidden", "solution") unless the original has it.

`CaseProse` addresses the strings that may be rewritten (briefing, persona voices, fallback lines, every
claim text, evidence details; at most 40, in a fixed order) and gives the writer structured facts only: the
speaker's name and role, the topic label, the kind of line. Never the culprit, never the plot.
`ColdCaseDresser` applies one accepted rewrite at a time and re-runs `CaseValidator` on the patched case;
a rewrite that would make the case invalid is dropped.

### 2.5 Cache, kill safety and the log (`Engine/Generator/ColdCaseStore.swift`)

`Application Support/Alibi/Generated/` (PLAN-GAME 5.4): `<caseID>.json` holds a `StoredColdCase`
(schema, generator version, the `GeneratedCase` with template prose, the written `CaseFile`, how many
slots are done, finished flag). The template case is written before any model call; after each accepted
string the written case is replaced atomically. Killing the app at any point leaves the last atomic file:
a complete, valid case. On load, a file with another schema or generator version, that fails to decode, or
whose written case fails the validator is discarded and the case regenerates from the seed (the template is
deterministic, so nothing the player saw changes but the wording). Files older than the shelf are pruned.
`log.json` keeps each day's best result (outcome, stars, questions) and gives the streak (consecutive
solved days ending today, or yesterday while today is unplayed) and total stars.

## 3. UI (`UI/ColdCases/`)

`ColdCaseModel` (`@Observable`, `GameFeature`, `store.features.coldCases`): `today`, `shelf` (six previous
days), `writing` (progress 0 to 1 for today), `streak`, `isUnlocked`. `refresh(mode:)` builds the shelf
off the main actor, then starts writing today's case (live mode only) on the store's `GenerationLane` while
the store is idle; a case start pre-empts it and the partly written file stays playable. `open(_:in:)`
calls `store.start(caseFile)`. Results: `handle(.verdictReached)` and `.caseClosed` record the day; until
CORE emits events, `contribute(to:store:)` records once per verdict as a bridge (idempotent, deferred out
of the view update). Unlock: after closing case 3 (PLAN-GAME SF5); while fewer than three campaign cases
are playable the drawer is open so the feature can be tested. `-AlibiColdCases YES/NO` overrides in DEBUG;
`-AlibiColdCaseDay 2027-01-02` picks another day.

`ColdCaseDrawer`: a card in the house style (`cardStyle`, `FileLabel`, `.lamp` button): "Cold case" label
with the date, title, location, tagline, difficulty pips, counts, the typing line while writing, then
**Open Today's File** (or the day's stars), and a horizontal strip of the past six days (weekday, pips,
stars or "Open"). Dynamic Type safe (the strip wraps to a list at accessibility sizes), VoiceOver labels per
day, no device or orientation API. It lays out to nothing when locked or before the shelf loads.

## 4. Tests (`AlibiTests/Generator/`)

| Suite | Checks |
|---|---|
| `SeedTests` | FNV and SplitMix golden values; `ColdCaseDay` parsing, weekday, adding days across months and leap years; shelf order. |
| `TemplateTests` | Every template decodes, its rooms, slots and items cross-reference, at most six rooms, every room has a module archetype; pools have enough names per pronoun. |
| `CaseSkeletonTests` | Determinism (same seed, same JSON); 500 seeds over all five templates pass the validator and the planner; authoring rules (lengths, banned words, "secret" not in persona or setting, every innocent has a lie or withhold, genuine items all used, decoys used by nothing, truth never puts one person in two rooms, taking every item alone never solves); par sits between 1.25 x cheapest and the cap and admits three stars; instructions hold no secrets. |
| `SelfPlayTests` | 60 consecutive seeded days (and every template at every difficulty): the planner's route played through the real `GameState`, `SuspectMind` and the scripted interrogators reaches `solved` with every group, inside the cap and at or under par; a wrong accusation scores `wrongCulprit`. |
| `ProseGuardTests` | Accepts faithful rewrites; rejects dropped or added times, numbers, names, places, items; new capitalised words; flipped negation; banned and giveaway words; too long; multi-line. |
| `DresserTests` | A fake writer: accepted strings land, rejected ones keep the template, a rewrite that breaks the validator is dropped, slots stop at 40, facts never contain the culprit's ID or a claim of another suspect. |
| `ColdCaseStoreTests` | Template written before writing; resume from `writtenThrough`; "kill" after every step leaves a valid case; wrong schema, version or corrupt file regenerates; pruning; log best result and streak. |
| `DioramaGeneratorTests` | 500 seeds: one wing, at most six rooms, wing within 13 x 7 m, every item placed once in its staging room, inside the room, apart from every other placement, every suspect one figure, looks distinct, prize hidden in an existing opening in the hiding room; when `DioramaBuilder.isAvailable`, the blueprint builds and keeps the PLAN-GAME 4.5 budgets. |
| `ColdCaseModelTests` | Shelf of seven, unlock rule, recording a verdict once (event and bridge), streak shown. |

## 5. Kill criterion (SF5) and the play test

Ten generated cases played by a person, at least eight judged fair and readable, else ship layers 1 and 2
as "Practice files" or hold for 1.1 (PLAN-GAME SF5). Not run yet: it needs the owner and live
generation on a device. Record here: date, device, the ten days played, fair or not, notes.

| Date | Device | Days | Fair | Notes |
|---|---|---|---|---|
| (pending) | | | | |

## 6. Deviations from PLAN-GAME

- One skeleton family (opportunity, means, motive with a herring and secrets) with many variants rather
  than several unrelated skeletons: the reveal's four beats and the prize/hiding contract fit it, and every
  variant is proven by the planner.
- Names are not rewritten by the model (they are entities every other string depends on); the pools are
  large enough that names repeat rarely.
- `CaseWriting`, `ProseKind` and the writer factory live in GEN's files, not `Contracts/` (frozen).
- Until KIT's builder lands only the observatory template is offered; the other four are generated, proven
  and tested now and appear by themselves.

## 7. Contract change requests

1. Integrator: move `CaseWriting`/`ProseKind` to `Contracts/AIContracts.swift` and add
   `AIProvider.makeWriter()` if other features need it (today only GEN calls it).
2. KIT: `DioramaCatalog.blueprint(for:)` should return `ColdCaseStaging.blueprint(for:)` for generated case
   IDs (`ColdCaseID.isColdCase`), and `GameShellView` should rebuild its blueprint when the case changes
   (it builds once per launch, which works today only because the observatory template reuses Halley's
   IDs). Same for `hasDiorama`.
   Done at integration: `ColdCaseModel.open` registers the generated case with `ColdCaseStaging`, and
   `DioramaCatalog.blueprint(for:)` returns its generated diorama for cold case IDs; the shell already
   rebuilds when the open case changes. `hasDiorama` stays false for cold IDs, so Continue never offers one.
3. ENG: when `SolutionPlanner` lands, `ColdCaseRoute.plan` delegates its search to it (the step mapping is
   one switch); the validator's 5.3 rules moved into `CaseValidator` will then run on every generated case.
4. CORE: emit `.verdictReached`/`.caseClosed` (the model's bridge then goes), record `coldCaseStars`,
   `coldCaseStreak`, `lastColdCaseDay` in `ProgressState` from `ColdCaseModel.log`, and
   `play(generated:diorama:)` when the store learns to swap dioramas.
5. UI: host `ColdCaseDrawer()` in the case select (today it is hosted by one line in `HomeView.swift`).
   Done at integration: the case select hosts `ColdCaseDrawer(compact: floating)`.

## 8. Status (2026-12-16)

Built as specified. `scripts/check.sh` green on an iPhone Duo simulator: 539 tests in 68 suites, 56 of
them in `AlibiTests/Generator/` (500 seeds through the validator and the planner, 500 dioramas, 60 seeded
days of self-play to three stars, every location at every difficulty). Looked at on the Duo outer display
(title with the drawer, briefing of a cold case) and with `-AlibiForceLayout split` (title, investigation),
and on the iPhone 16 Pro Max in portrait (title with the drawer, investigation).

Debug launch arguments: `-AlibiColdCases YES|NO` (show or hide the drawer), `-AlibiColdCaseDay 2027-01-02`
(another day), `-AlibiColdCaseOpen briefing|investigation` (open today's file at launch).

Open: the live writer has not run on a device (no Apple Intelligence in the simulator), so spike S7
(seconds per string, guard rejection rate, refusals) and the kill-criterion play test are still to do;
the four locations other than the observatory wait for `DioramaBuilder` (their cases are generated, proven
and tested now, and their dioramas are specified, but cannot be rendered).
