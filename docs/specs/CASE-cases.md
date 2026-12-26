# Workstream CASE: authoring pipeline and cases 2 to 5

Owner: CASE. Scope (PLAN-GAME 8.3): `content/`, `scripts/build_cases.py`, `Resources/Cases/`,
`Resources/Walkthroughs/`, `AlibiTests/Catalog/`. One line in `scripts/check.sh` (owned by REL)
calls the staleness check; it sits in its own block and can be moved by REL.

## 1. Pipeline

| File | Contents |
|---|---|
| `content/caselib.py` | The DSL (`truth`, `lie`, `withhold`, `guarded`, `item`, `topic`, `fact`, `at`, `group`, `solution`, `meta`, `staging`, walkthrough moves), the difficulty table, lints, and Python mirrors of `TopicMatcher`, claim rendering and the validator's cost fixpoint. |
| `content/cases/<id>.py` | One module per case, ending in `CASE = case(...)`. |
| `scripts/build_cases.py` | Lints every module and writes `Alibi/Resources/Cases/<id>.json` and `Alibi/Resources/Walkthroughs/<id>-walkthrough.json`. `--check` fails on a lint error, a stale or missing file, or an orphan file; `--report` prints each case's measured row. |
| `AlibiTests/Catalog/CaseCatalogTests.swift` | The binding checks, parameterised over every bundled case. |

Walkthrough files carry a `-walkthrough` suffix: XcodeGen copies resources into the bundle root,
where `Cases/<id>.json` and `Walkthroughs/<id>.json` would collide. `CaseRepository` skips them
because they do not decode as a `CaseFile`.

The generator emits every field, including `null` for absent optionals. Forward fields from
PLAN-GAME 8.2 (`meta`, `Persona.temperament`, `Evidence.isDecoy`/`whereabouts`,
`Memory.coverPlaces`/`truthPlaces`, `Fact.room`/`who`, `Solution.confession`/`nonConfession`) are
written next to today's fields; synthesized `Codable` ignores unknown keys, so today's engine
decodes every file unchanged.

**Guarded memories.** `LiePolicy.guarded` does not exist yet and an unknown enum case would fail
to decode. Each guarded memory is therefore emitted as a `withhold` unlocked by authored
**stand-in** proofs, plus `"guarded": {"opensAt": n}` on the memory. Flip
`EMIT_GUARDED_POLICY` in `caselib.py` once ENG decodes `{"guarded": {...}}`; the stand-ins are
then dropped. Stand-ins are chosen so that today's chain depth equals the plan's.

The walkthrough file also carries `staging` (the room of every item, the concealed items and
their containers, the prize's home and hiding place) for the DIO authors and the planner, and
`pending` (waivers, below).

**Torn evidence** (docs/DECISIONS.md D33). `torn(id, title, detail, [piece(...), ...])` authors an
item in two to four pieces; it is the one field the generator leaves out when it is absent
(`Evidence.pieces`), so files without a torn item are unchanged. `staging(..., piece_rooms=...)`
gives each piece its room, and a concealed piece is listed in `concealed` under its own ID. The
walkthrough takes pieces by ID with `take`. Rules, lints and the planner's stopgap:
`docs/specs/CASE-ludgate-negative.md`, sections 11 and 12.

## 2. Lints (`build_cases.py`) and tests (`CaseCatalogTests`)

Both run the same rules; Swift is binding.

- `CaseValidator.validate(_:discoverable:)` with every item discoverable returns no errors
  (until the dioramas exist), and no item is available at the start.
- Banned vocabulary in every authored string, read from `CaseVocabulary.bannedWords` in the Swift
  source so the lists cannot drift; also the confession, the tagline and the walkthrough's
  questions. Persona and setting may not contain "secret" or "interrogat" (they reach the
  instructions).
- Lengths: setting 60 words, narrative 80, claim 45, confession 60, tagline 60 characters.
- No keyword is shared by more than two topics; every reference resolves.
- Every genuine item is used by a breaker or a proof group; no decoy is; decoys carry no
  whereabouts. Every innocent has a lie or a withhold.
- The truth (facts, genuine items, every memory's truth places) never puts one person in two
  rooms at once. Spans are half-open; a single minute is one minute long.
- `parQuestions` is between 1.25 x the cheapest solution and the total cap.
- The difficulty row (below), and the walkthrough.
- Per case: `SuspectPromptBuilder` instructions contain no memory, fact or solution text and stay
  under 2,000 characters (reusing `SuspectPromptBuilderTests.assertNoSecrets`).

### Measured knobs

| Knob | Measured as |
|---|---|
| suspects, questions, groups needed, tell, tutorial, par | Read from the case. |
| rooms | `meta.audio.rooms.count` (the diorama will own the real count). |
| genuine, decoys | Items by `isDecoy`. |
| red herrings | Innocent suspects with at least one `lie` (a withhold alone is not a red herring). |
| chain depth | Per proof: evidence and first-heard claims 0; an admission is 0 if anything but an admission breaks it, else 1 + the breaking admission's depth. Required depth = over every combination of the needed groups, the deepest group's cheapest depth; the minimum over combinations. `deepGroups` counts the needed groups at that depth (case 5's "2, twice"). |
| guarded, guarded required | Memories with `guarded`; required = the case is unsolvable when that memory never opens. |
| concealed | `staging.concealed`. |
| free clock conflicts | Pairs of sources the player can collect without breaking anyone (item whereabouts, claims as first heard) that put one person in two rooms in overlapping minutes. |

## 3. Walkthroughs

Moves: `take`, `ask` (with `tone` and the claims that must be served), `present` and `confront`
(with the memories that must flip), `pin`, `accuse`. `WalkthroughPlayer` plays them through the
real `GameState`, `SuspectMind`s, `ScriptedInterrogator`s and `VerdictRules`, and computes stars
by PLAN-GAME 1.3 for a run that never reopens and takes no answer hint. Every walkthrough
reaches **solved, all three groups, 3 stars**, takes every genuine item and stays at or under
par. The Python simulation in `caselib.simulate` mirrors it for fast authoring.

## 4. The cases

| # | Case | Culprit | Measured row |
|---|---|---|---|
| 1 | The Halley Lens | Dr. Imogen Vance | as shipped; two knobs pending (below) |
| 2 | The Kestrel Violin | Rufus Hale, steward | 3 suspects, 6+1 items, 1 herring, depth 0 (optional 1), 9 q, 2 of 3, par 15, guarded 2 (0), concealed 1, conflicts 2 |
| 3 | The Prompt Book | Hugo Marchetti, producer | 4, 7+1, 2, depth 1, 8 q, 2 of 3, par 18, guarded 2 (0), concealed 2, conflicts 1 |
| 4 | The Ghost Orchid | Dr. Anton Reyes, judge | 4, 8+2, 2, depth 2, 8 q, 3 of 3, tell off, par 20, guarded 3 (1), concealed 3, conflicts 1 |
| 5 | The Wren Chart | Mina Sorel, cataloguer | 5, 9+3, 3, depth 2 twice, 7 q, 3 of 3, tell off, par 24, guarded 4 (2), concealed 4, conflicts 0 |
| 6 | The Fairweather Cup | Ines Calder, lighting engineer | 4, 8+2, 2, depth 1, 8 q, 3 of 3, tell off, par 18, guarded 3 (1), concealed 3, conflicts 1 (`docs/specs/CASE-fairweather-cup.md`) |
| 7 | The Ludgate Negative | Clement Ashby, advertising manager | 5, 9+2, 3, depth 2 (one group), 8 q, 3 of 3, tell off, par 22, guarded 3 (1), concealed 3 (one a piece), conflicts 1; one item torn in three (`docs/specs/CASE-ludgate-negative.md`) |

## 5. Deviations from PLAN-GAME section 3, with reasons

- **Halley** keeps every shipped string. Waived, and listed in its walkthrough's `pending`:
  `row:guarded` (adding Park's guarded memory changes what the tutorial serves on the gift-shop
  topic; it should land with the engine's `guarded` policy), `row:freeConflicts` (the row counts
  "Vance in the shop" against "the shop closed at 8:20"; an empty room cannot be written as
  `Whereabouts`, which names a person, so only Bell's conflict measures), `unused:display-case`
  (no proof uses it; it is the tutorial's first tap), `setting-words` (65 words).
- **Red herrings are innocents who lie.** To meet rows 3 and 5, Pia Lark (case 3) and Jonas Pike
  (case 5) lie instead of withholding.
- **Chain depth with "2 of 3".** With two groups needed, a required depth of 1 (case 3) means two
  groups must sit behind an admission. In case 3 both opportunity and means are broken only by
  Nell Okafor's admission; the trap room key tag is in an unmarked overcoat and unlocks Nell
  instead of naming Hugo. Means therefore has one route (the "two routes" guideline holds for the
  way into Nell).
- **Cases 4 and 5:** opportunity (and in case 5 means) has exactly one route, as allowed there.
  Any item that could break the culprit (scoring sheets, desk diary, pot ring, dispatch label)
  breaks a story whose admission is in no group.
- Case 2: the punch card opens all three of Brandt's withholds at once; a second route to his
  key admission is the violin case or the hook. Brandt's sighting of Fenn is a second route to
  her and the second free conflict.
- Case 4: the finder is the show organiser (the word "secretary" contains "secret", which the
  instruction test rejects).

## 6. Gaps

- Engine: no `guarded` policy, rapport, `Whereabouts`, `meta`, decoys or confessions in the Swift
  types yet; the forward fields ride along unread. `CaseCatalogTests` decodes them with its own
  `CaseExtras`; replace it with the contract types once they land.
- The validator additions of 5.3 (par bounds, evidence use, row checks) live in the test file,
  not in `CaseValidator` (owned by ENG); `CaseMetrics` mirrors the cost fixpoint.
- Evidence is all "discoverable" until `DioramaSpec`s exist; the scene checks of 5.3 (one prop
  per item, figures in rooms that exist) wait for DIO.
- Face to Face counts (row "Face to Face needed") are not asserted; they depend on how ENG counts
  guarded memories in the planner. Today's walkthroughs confront once (3), twice (4) and four
  times (5).
- The app lists every decodable bundled case on the home screen, and `GameShellView` builds its
  first diorama from `availableCases().first` (now `ghost-orchid`, alphabetically). Until UI
  orders the catalog by `meta.order` and gates cases without a diorama, cases 2 to 5 show on the
  home screen and open into the Halley diorama.
- Guardrail smoke test (`scripts/guardrail_smoke.sh`) and the live play test are not done.
