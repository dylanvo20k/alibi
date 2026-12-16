# Workstream A: Engine and case content

Owner: A. Scope: `Alibi/Engine/**`, `Alibi/Resources/Cases/halley-lens.json`, and
`AlibiTests/{CaseValidatorTests,TopicMatcherTests,SuspectMindTests,GameStateTests,VerdictRulesTests}.swift`.
Foundation only. The PLAN section 8 engine surface is matched exactly; anything listed under
"Additive helpers" is extra and safe to ignore.

## 0. Contract check (README-agents rule 7): result

Verified with `swiftc` against the frozen `Contracts/` (scratch program, 2026-12-15):

| Value | JSON produced by synthesized Codable |
|---|---|
| `SuspectID(rawValue: "vance")` | `"vance"` (single string, via stdlib `RawRepresentable` default) |
| `[SuspectID]` | `["vance"]` |
| `Proof.evidence(EvidenceID("till-log"))` | `{"evidence":{"_0":"till-log"}}` |
| `LiePolicy.lie(cover:admission:brokenBy:)` | `{"lie":{"cover":..,"admission":..,"brokenBy":[..]}}` |
| `LiePolicy.truthful(text:)` | `{"truthful":{"text":..}}` |
| `ProofGroup` | `{"id":"motive","anyOf":[..]}` |
| `[SuspectID: Int]` | `["vance",3]` (flat key/value array, because the key is not `String`/`Int`) |

Conclusion: **no contract patch needed.** IDs are plain strings. Unlabeled enum payloads use the
synthesized `_0` key, so the case JSON writes proofs as `{"evidence":{"_0":"till-log"}}` and
`{"claim":{"_0":"park-keys/admission"}}`. Dictionaries keyed by IDs (`GameState.transcripts`,
`questionsLeft`) round-trip correctly but as flat arrays; acceptable for MVP (save/resume is
post-MVP). If a readable save format matters later, the integrator can add
`CodingKeyRepresentable` to the ID types in Contracts.

## 1. Files

| File | Contents |
|---|---|
| `Engine/ClaimRendering.swift` | `ClaimID` derivation, `Memory` rendering into `Claim`s, `CaseFile` claim lookup helpers. |
| `Engine/TopicMatcher.swift` | Tokenizer and ranked keyword matcher. |
| `Engine/SuspectMind.swift` | `PresentationResult`, `actor SuspectMind`. |
| `Engine/CaseVocabulary.swift` | Case entity terms, clock-time extraction, banned-word list (shared by mind and validator). |
| `Engine/VerdictRules.swift` | Deterministic outcome and authored-contradiction lookup. |
| `Engine/GameState.swift` | Codable game state. |
| `Engine/CaseRepository.swift` | Bundle loading. |
| `Engine/CaseValidator.swift` | Integrity, vocabulary, reachability and cap checks. |
| `Resources/Cases/halley-lens.json` | The MVP case. |

## 2. Claim IDs and rendering

`ClaimID = "<memoryID>/<kind>"` with kind in `truth | cover | deflection | admission`.

| Policy | Before disclosure | After disclosure |
|---|---|---|
| `.truthful(text)` | `/truth` = text | same |
| `.lie(cover, admission, brokenBy)` | `/cover` = cover | `/admission` = admission |
| `.withhold(deflection, admission, unlockedBy)` | `/deflection` = deflection | `/admission` = admission |

Memory IDs must be unique across the whole case (claim IDs do not embed the suspect); the
validator enforces it. Rendering is a pure function of (memory, disclosed?) so repeated recall
in the same state is byte-identical.

Additive helpers (`extension CaseFile`): `allClaims: [Claim]` (every state of every memory),
`claim(withID:) -> Claim?`, `suspect(withID:)`, `evidence(withID:)`, `title(for: Proof) -> String`.
`extension ClaimID { init(memory:kind:) ; var memoryID ; var kind }`. B, C and D may use these
(e.g. the verdict "which statements were lies" reveal: `claim(withID:)?.kind`).

## 3. TopicMatcher

- Tokenize: lowercase, fold diacritics, split on any non-alphanumeric character (so `theo's` gives
  `theo`, `s`; `8:30` gives `8`, `30`; curly apostrophes too). Keywords are tokenized the same way,
  so multi-word keywords (`"where were you"`, `"master key"`, `"8:30"`) match token sequences.
- Word match: token equals the keyword word, or equals it plus `s` / `es` (cheap plural).
- Score per topic = sum over its distinct matched keywords of the keyword's word count (phrases
  outrank single words). Topics with score 0 are dropped. Sort by score desc, then case order.
  Return at most `limit` (default 3). Empty or `limit <= 0` returns `[]`.
- Deterministic; `Sendable` value type, precomputes tokenized keywords at init.

## 4. SuspectMind (actor)

State: `disclosed: Set<MemoryID>`, `servedOrder: [MemoryID]` (first-serve order, deduplicated),
`turn: [ClaimID]` (deduplicated, in order), `presentedTitles`/`presentedTimes` for allowedTerms.

- `beginTurn()` clears `turn`.
- `recall(matching:)`: topics = `TopicMatcher.topics(in:limit:3)`; for each topic in rank order,
  this suspect's memories on that topic (case order), rendered in current state; dedup; cap at
  **3 claims** (PLAN section 4 per-turn budget). Records served.
- `recall(topic:)`: all of this suspect's memories on the topic, rendered; records served.
- `present(proof)`: every undisclosed `.lie`/`.withhold` memory of this suspect whose
  `brokenBy`/`unlockedBy` contains `proof` is disclosed; returns `.broke(admissionClaims)` in memory
  order and records them as served. Otherwise `.noEffect`. Presenting an already-landed proof
  again is `.noEffect`. Records the proof's title and its evidence detail times for allowedTerms
  either way. This is the only mutation of disclosure state.
- `endTurn()` returns `turn` and clears it.
- `saidSoFar()`: memories in `servedOrder`, each rendered in **current** state (so a served cover
  later broken appears as its admission). Deduplicated by memory, oldest first.
- `allowedTerms()`: lowercase strings. Union of
  1. clock times (`h:mm`, plus `h am/pm`, `h o'clock` forms as written) found in the setting, in
     served claim texts (current state of `saidSoFar` plus anything in this turn), and in presented
     evidence details;
  2. case entity terms (see section 5) that occur in the setting, this suspect's own name/role,
     the served claim texts, or presented proof titles;
  3. this suspect's own name parts.
  Clock times are normalized `h:mm` (`08:30` -> `8:30`); `"8 pm"` style is returned as `"8 pm"`.

### CaseVocabulary (additive, `enum CaseVocabulary`)
- `entityTerms(in: CaseFile) -> Set<String>`: lowercase suspect full names and each name part
  longer than 2 letters excluding honorifics (`dr`, `mr`, `mrs`, `ms`), evidence titles, fact
  places. B may pass this as `caseEntities` to `ClaimGuard`.
- `clockTimes(in: String) -> Set<String>`.
- `bannedWords`: section 5 vocabulary rules list used by the validator.

## 5. VerdictRules

- Proofs of a cited entry: evidence -> `.evidence(id)`; statement -> `.claim` for each claim ID;
  contradiction -> the claims of any cited statement whose `Statement.id` or entry id equals `a`
  or `b` (VerdictRules has no notebook, only the cited list).
- `satisfied` = groups whose `anyOf` intersects the cited proofs. Computed for every outcome.
- Outcome: wrong culprit -> `.wrongCulprit`; else `satisfied.count >= groupsNeededToSolve` ->
  `.solved`; else `.rightCulpritWeakCase`.
- `authoredContradiction(between:and:)`: first authored pair with `a` in one statement's claims
  and `b` in the other's, in either order. Same statement on both sides is allowed only if both
  claims are in it (no special case).
- Additive: `groups(satisfiedBy entry:) -> Set<ProofGroup.Kind>` so judges can list irrelevant items.

## 6. GameState

Stored: `notebook`, `transcripts` (every suspect present, `[]`), `questionsLeft` (every suspect at
`questionsPerSuspect`), `verdict`. Codable via synthesis.

- `canAsk`: `verdict == nil && questionsLeft[s] ?? 0 > 0`.
- `recordPlayerMove`: appends a player `ChatMessage`; question -> text; present -> text is the
  comment if non-empty else the title, `presented = proof`. Returns the new message ID. Does not
  decrement (the reply decides).
- `recordReply`: appends a suspect message with `reply`. Decrements (floored at 0) when
  `countsAgainstLimit`.
- `pin(messageID:)`: finds a suspect message with a pinnable reply. The `Statement.id` **is the
  message ID**, which is how "already pinned" is detected. Returns the new entry or nil.
- `addContradiction(finding, a, b)`: `a`/`b` are notebook **entry** IDs (statement IDs also
  accepted). Appends only when `finding.relation == .contradict`, and only once per unordered pair.
  Text is `finding.explanation`.
- `close(with:)` sets `verdict`.
- `proof(for:)`: evidence -> one proof; statement -> claims; contradiction -> the claims of both
  referenced statements resolved through the notebook.

## 7. CaseRepository

`loadCase(id:)` looks for `<id>.json` in `Cases/` subdirectory, then bundle root (XcodeGen
flattens groups, so the root is the usual location). Throws `CaseRepositoryError.notFound(id)` or
the `DecodingError`. `availableCaseIDs()` lists `.json` resources in both places, keeps those that
decode as a `CaseFile` with matching `id`, sorted, deduplicated.

## 8. CaseValidator

Returns human-readable error strings; empty means valid. Checks:
1. Non-empty title, briefing, setting; `questionsPerSuspect > 0`.
2. Unique IDs: topics, facts, suspects, evidence; memory IDs unique across all suspects.
3. Topics: at least one keyword; keywords lowercase and non-empty. Facts and memories reference
   existing topics; `about` references an existing fact.
4. Every suspect has a non-empty `dontKnow`, `deflect`, `noEffect`, and at least one opener
   (covers "a memory or a dontKnow path" for every topic).
5. Every proof referenced by policies, groups and contradictions resolves (evidence exists;
   claim ID is a renderable state of an existing memory).
6. Reachability fixpoint: start = `availableAtStart` evidence plus every pre-disclosure claim; add
   admissions whose `brokenBy`/`unlockedBy` intersects the reachable set; repeat. Every policy
   must be breakable, every group must have a reachable proof, every authored contradiction claim
   must be reachable.
7. Cap: min-cost per proof as moves per suspect (pre-disclosure claim = 1 question to its owner;
   admission = 1 presentation to its owner + cheapest breaking proof; starting evidence = 0).
   Presentations are counted as questions (conservative). For the cheapest combination of
   `groupsNeededToSolve` groups, every suspect's move total must be `<= questionsPerSuspect`.
8. `groupsNeededToSolve` in `1...requiredProof.count`; group kinds unique; culprit exists.
9. Vocabulary: no banned word (section 5: murder, kill, victim, crime scene, weapon, interrogate,
   lie/lies/lied/lying, deceive, steal/stolen/theft/thief, blood, dead, death, gun, knife, poison,
   drug, injury, abuse) as a whole word in any authored text. Solution narrative at most 80 words.

## 9. The Halley Lens (authored)

Topics (10): whereabouts, toast, lens, gift-shop, keys, sale, stairs, archive, coat-check,
display-case. Facts: 13. Memories: Vance 7, Park 8, Bell 7. Evidence (all at start): display-case,
till-log, key-log, coat-ticket, sale-memo.

| Memory | Policy | Broken/unlocked by |
|---|---|---|
| vance-whereabouts | lie: counting the till 8:30 to 9:15 | till-log, park-gift-shop/truth |
| vance-gift-shop | lie | till-log, park-gift-shop/truth |
| vance-keys | lie: never touched the master key | park-keys/admission |
| vance-archive | withhold | park-keys/admission, vance-keys/admission |
| park-keys | withhold: "every key back where it belongs" | key-log |
| bell-whereabouts, bell-stairs, bell-coat-check | lie: never left reception | coat-ticket, park-stairs/truth |

Groups: opportunity {vance-whereabouts/admission, vance-gift-shop/admission,
vance-archive/admission}; means {park-keys/admission, vance-keys/admission}; motive {sale-memo,
vance-sale/truth, park-sale/truth}. Needed: 2. The key log names only "T.P.", so it does not move
Vance; it unlocks Park, whose admission then breaks Vance's key story and opens the archive.

Shortest solve (2 moves): present till-log to Vance, present key-log to Park, cite sale memo plus
both admissions.

## 10. Tests

- CaseValidatorTests: shipped case valid; broken fixtures (duplicate memory ID, unknown proof,
  unreachable break, banned word, unreachable group, cap too low, unlockable only by non-start
  evidence) each produce an error.
- TopicMatcherTests: word boundary (`keyboard` not `key`), plural, possessive, phrase ranking,
  limit, case-insensitivity, empty text, time tokens.
- SuspectMindTests: cover before/after, never cover+admission together, determinism, noEffect,
  repeat presentation, turn bookkeeping, saidSoFar current state and order, 3-claim cap,
  allowedTerms gating, withhold chain via claim proof.
- GameStateTests: init, decrement/refund, canAsk after close and at zero, pin rules, contradiction
  dedup and relation filter, proof expansion, Codable round-trip.
- VerdictRulesTests: reference solve, weak case, wrong culprit, contradiction entry resolution,
  authored contradiction in either order.

## Deviations from PLAN

- Topics: 10 instead of "about 8"; facts 13 instead of about 12. Generous coverage of player
  phrasing.
- `recall(matching:)` caps at 3 claims (PLAN section 4 "at most 3 claims per memory block").

## Contract change requests

None required. Optional later: `CodingKeyRepresentable` on ID types for readable dictionaries.
