# Alibi — Plan for the complete game (v1.0)

Status: draft v2, 2026-12-16. Scope: turn the one-case 3D build (commit `8e5929b`, 278 tests) into a complete, top-tier game that can ship on TestFlight and the App Store: a five-case campaign, eight signature features that only this game can have (section 1A), and release readiness. It is written to be built by many parallel workstreams (twelve, section 8) that never edit the same file. Audience: spec authors and implementers.
This document extends `docs/PLAN.md` and `docs/PLAN-3D.md`. The engine rule (the engine owns the truth, the model performs it), the turn pipeline, the failure table and the Duo layout rules are unchanged. **Section 8 here is binding and supersedes PLAN-3D 7.1 where they differ**: the scene contracts were written for one hand-built case and must be generalised.

How facts were established:

- **R** = read in this repository (code, specs, measured numbers in `K-kit.md` and `S-stage.md`).
- **W** = read on Apple's site on 2026-12-16 (links in section 11). Store rules change; re-check before submission.
- **A** = assumption or estimate, not yet tested. Each one has a spike or a check in section 9.

Nothing in this plan has been tested on hardware. No case other than The Halley Lens exists yet. `docs/IDEAS.md` (a parallel ideation pass) and `docs/QA-REPORT.md` (the QA pass) did not exist when this was written; section 8.1 says how each is folded in when it lands. The audio workstream is already running against `docs/specs/AU-audio.md` (R).

---

## 1. Game structure

### 1.1 Screens and flow

```
launch ─> gate (model check) ─> TITLE ─┬─> Continue ───────────────────────┐
                                       ├─> Cases ─> CASE SELECT ─> Briefing ┼─> Investigation ─> Accusation ─> Reveal ─> RESULTS
                                       └─> Settings                         │        │ pause menu                    │
                                                                 resume ────┘        └─> save and exit to cases      ├─> Next case
                                                                                                                      └─> Cases
```

One persistent 3D stage stays alive under every screen, as today (PLAN-3D 4.1). Screens are overlays on it.

| Screen | In 3D | 2D on top |
|---|---|---|
| **Title** | The `title` shot of the last played case's diorama (first launch: Pinecrest), slow turntable, moonlit, windows glowing. | Wordmark "Alibi", **Continue** (only when a save exists; shows case title and "12 questions used"), **Cases**, **Settings**. Total stars. |
| **Case select** | **The cabinet**: a walnut shelf carrying a miniature of every diorama (each wing's low-detail proxy, section 4.5, at one-sixth scale) with a brass plate. Closed cases have lit windows and their recovered prize in front; locked ones are dark. Tapping a miniature pushes in, fades to night and opens the full diorama at its `title` shot. | A horizontal pager of case cards kept in step with the shelf: number, title, location, difficulty pips, suspects and clue counts, best stars, seals, **Open Case** or **Resume** or a lock line ("Close case 2 to unlock"). The pager is the VoiceOver path and the fallback if the shelf is cut. |
| **Briefing, investigation, accusation, reveal** | As built. | As built, plus the pause menu and the tutorial coach line (1.6). |
| **Results** | Reveal beat `restored` holds. | Outcome badge, stars, the four score lines (1.3), judge summary, lie list, **Next Case** (when unlocked), **Replay**, **Cases**. Replaces the "Play again" verdict panel. |
| **Settings** | Stage keeps running behind a sheet. | 1.5. |
| **Pause menu** | Stage frozen (`StageOptions.frozen`), audio ducked. | Resume, Case Briefing, Settings, Restart Case, Save and Exit. Reached from the toolbar overflow menu, which already exists. |

Decision: **the case select is a 3D cabinet of miniatures.** It costs one small builder, because every wing already has a proxy for culling. The 2D pager is built first and stays as the accessible path, so the cabinet can be cut without leaving a hole.

### 1.2 Number of cases

**Decision: five cases in v1.0, with a floor of four.** Case 5 is the first content cut (section 10). Each case costs authored content (about 10 to 16 topics, 7 to 9 memories per suspect, a walkthrough), one bespoke building envelope, about 8 new props and a guardrail pass. A sixth case is v1.1.

### 1.3 Progression, unlocks and results

- **Linear unlock.** Case 1 is open. Case N+1 unlocks when case N is closed with the right culprit (1 star or more). Nothing else is gated. No currencies, no timers, no purchases.
- **A wrong accusation no longer spoils the case.** Today every verdict reveals the solution (PLAN decision 5). With stars and replays that would hand the player three stars on the second try. New rule for `wrongCulprit`: reveal beat 1 plays (the accused shrugs, the beam cuts), then the panel offers **Reopen the Case** (the same game continues; the verdict is cleared; the result is capped at 2 stars) or **Show the Solution** (full reveal, 0 stars, next case stays locked). `solved` and `rightCulpritWeakCase` reveal as today.

**Stars** (deterministic, computed in `Engine/Scoring.swift`, never by the model):

| Stars | Rule |
|---|---|
| 0 | Wrong culprit and the player chose to see the solution. |
| 1 | Right culprit, case not proven (`rightCulpritWeakCase`). |
| 2 | `solved`. |
| 3 | `solved` **and** every proof group cited **and** questions used at or under the case's par **and** every genuine evidence item found **and** never reopened **and** no answer-strength hint from the Sergeant (SF4). |

The results panel shows the four lines behind the stars so the rating is never a mystery: Outcome, Proof ("2 of 3 established"), Questions ("14 used, par 16"), Evidence ("6 of 6 found"; decoys are not counted and are named as decoys only here). The tell and the Sergeant's nudges and directions do not cost a star; only answers do. The result records the strongest hint used.

Best result per case is kept (more stars, then fewer questions).

**Seals and commendations.** A closed case can be replayed with modifiers, each earning a seal on its card: *No Tell*, *Short Leash* (three fewer questions per suspect), *One Shot* (no reopening), *Alone* (no Sergeant). About twenty commendations are awarded for things the engine can verify (close a case under par; break a story with another suspect's words; find every concealed item; solve a cold case seven days running). All local; Game Center is v1.1.

### 1.4 Persistence

`GameState` is already `Codable` (R). Two things it does not hold must be saved with it: each `SuspectMind`'s disclosure state (the actor's `disclosed`, `servedOrder` and `presentedText`, R) and campaign progress.

- **Files, not a database.** `Application Support/Alibi/progress.json` and one `save-<caseID>.json` per case in progress. Atomic writes. No iCloud in v1.0.
- **Autosave** after every completed turn, take, pin, comparison and verdict, and when the app leaves the foreground. There is no manual save.
- **Resume** rebuilds minds from their snapshots and creates model sessions lazily with the engine's recap, which the context-reset path already does (PLAN section 4). A game saved with live suspects may resume with scripted ones and the reverse; state is provider-independent.
- **In-flight turn at save time** is cancelled and refunded, as on a suspect switch today.
- **Schema and content versions.** `SavedGame.schema` and `CaseMeta.revision`. A save whose schema is newer, whose case revision differs, or which fails to decode is deleted and the case card shows "This case was updated. Your notes were cleared." Progress (stars) survives content revisions.
- Finishing a case deletes its save and records the result.

### 1.5 Settings

| Setting | Default | Notes |
|---|---|---|
| Music, sound, haptics | On | One embedded `AudioSettingsSection`, owned and stored by the audio workstream (section 7). |
| Hints | On | Controls the nervous tell, the tutorial coach line and whether the Sergeant offers help unasked. Cases 4 and 5 never show the tell (section 2); the row says so. |
| Read my tone | On | SF1. Off: the composer shows three tone buttons instead of reading the wording. |
| Voice questions | Off until first use | SF7. Shown only where on-device transcription is available. Asks for the microphone on first use, never at launch. |
| Replay tutorial | button | Clears `tutorialCompleted`. |
| Reset progress | destructive, confirmed twice | Deletes progress and all saves. |
| About | | Version and build, "Suspects are performed by the on-device model. Nothing you type leaves this iPhone.", links to the privacy policy and support page. |

Reduce Motion, Dynamic Type, contrast and transparency follow the system; there are no in-app copies. Settings are one `Codable` value stored in `UserDefaults` (declared in the privacy manifest, section 6.3).

### 1.6 Tutorial, built into case 1

No separate tutorial level. The Halley Lens carries `meta.isTutorial`. A pure `TutorialDirector` maps game state to at most one current step; the shell shows it as a one-line coach banner in the HUD and the stage highlights its target (`SceneSnapshot.highlight`, a stronger glint).

| Step | Shown until |
|---|---|
| `lookAround` "Tap the display case." | An item is examined. |
| `take` "Take it. It goes in your notebook." | First take. |
| `findRest` "Four more brass things are waiting." | 3 items taken (not all; the player is not held here). |
| `meetSuspect` "Tap someone to talk." | A suspect is selected. |
| `ask` "Ask where they were." with two tappable suggestions built from `Topic.label` | First reply. |
| `tell` "Someone looks uneasy. Something in your notebook worries them." | Shown once, when any suspect first becomes `nervous`. |
| `present` "Show it to them." | First presentation that breaks a story. |
| `pin` "Keep that statement. Long-press it." | First pin. |
| `accuse` "Ready? Name who did it and cite your proof." | Accusation sheet opens. Sets `tutorialCompleted`. |

Rules: every step is skippable ("Skip tips" on the banner), steps never block input, and nothing appears when Hints is off or the tutorial is complete.

### 1.7 Pause and app lifecycle

The game has no clock, so pausing is about leaving safely. On `scenePhase` `.inactive` or `.background`: cancel and refund any stream, autosave, freeze the stage, suspend audio. On return: thaw, resume audio, re-check model availability (if it went away, suspects fall back per the existing mid-game rule). A memory warning drops all model sessions but the selected one (PLAN risk table; not yet implemented, R).

---

## 1A. Signature features

`docs/IDEAS.md` did not exist when this was written, so these are this plan's own picks. Each one is something a game can only do with an on-device language model, a diorama that is data, or a phone that folds. Each obeys the house rule: **the engine decides, the model performs.** No feature lets generated text change who is guilty, what is true or what the player has proved. Each has a kill criterion, so ambition cannot sink the release.

| # | Feature | One line | Uses | Workstream |
|---|---|---|---|---|
| SF1 | **Approach** | How you ask matters: warmth opens some suspects, pressure others. | Model reads tone | INT |
| SF2 | **Face to Face** | Bring one suspect's words to another: the figure crosses the diorama and they have it out. | Model, diorama | INT |
| SF3 | **The Evening Clock** | Scrub the evening; paper ghosts stand where each statement puts each person; impossible overlaps flicker. | Diorama | CLOCK |
| SF4 | **The Sergeant** | An in-world partner who knows only your notebook and gives hints in three strengths. | Model | SGT |
| SF5 | **Cold Cases** | A new solvable case every day, written on the device, in a diorama assembled for it. | Model, diorama | GEN |
| SF6 | **The house opens with the phone** | Unfolding the Duo swings the dollhouse open; evidence cards are dragged across the fold onto a suspect. | Duo, diorama | DEV |
| SF7 | **Ask out loud** | Hold to speak a question; on-device transcription. | Device | DEV |
| SF8 | **The Confession** | When the case is proven, the culprit confesses in their own voice. | Model | SGT |

### SF1 — Approach

**What the player does.** Types exactly as today. Each suspect has a temperament the player can read from how they talk: one opens up to kindness and closes under pressure, another the reverse, a third gives nothing until one of their stories has been broken. Asking in the right register raises **rapport** (0 to 4); the wrong one lowers it. Some memories are **guarded**: a deflection until rapport reaches their threshold, then the truth. The figure shows rapport in posture (leaning in, arms folded), which is honest information, not a lie detector.

**Who decides.** A tone reader classifies each question as `warm`, `neutral` or `pressing`: one guided-generation call returning a three-case enum, the most reliable task a small model has. Everything after that is engine arithmetic in `SuspectMind`. The sent bubble carries a small tag ("pressing") so the player always sees how they were read. Setting off, or classifier unavailable: three tone buttons on the composer and a keyword-plus-sentiment heuristic. The scripted edition uses the heuristic.

**Fairness.** On cases 1 to 3 a guarded memory is never the only route to a required proof; it is a shortcut or colour. On cases 4 and 5 it may be. The validator counts the questions needed to raise rapport.

**Kill criterion.** A 120-question labelled set per temperament. Under 85% agreement on device, or more than 0.5 s added per turn: ship with the buttons as the default and the reader as an option.

### SF2 — Face to Face

**What the player does.** Presenting a pinned *statement* to a different suspect is already legal and is how chained lies break (R: `Proof.claim`). Today it is a chat bubble. It becomes a scene: the suspect who said it hops across the diorama (peg dolls have no legs; a hop is cheap and in character) and stands beside the one being challenged; the camera frames both; the challenged suspect answers; if their story breaks, the caught beat plays and the visitor gets one short line of their own before going home.

**Who decides.** Nothing new. It is `present(.claim)` with staging. The visitor's line comes from the visitor's own session and may restate only the claim being used, under `ClaimGuard`. It costs one question of the host's, none of the visitor's.

**Why it matters.** It turns the hardest difficulty knob, chains, from bookkeeping into the best moments of cases 3 to 5.

**Kill criterion.** If figure travel cannot be made to read on the outer display, keep the two-shot and the aside and drop the hop.

### SF3 — The Evening Clock

**What the player does.** A clock strip under the HUD spans the evening. Every pinned statement and taken item that fixes someone in a place for a time puts a tick on it. Scrubbing moves the diorama through the evening: the moon and lamps shift, and a translucent paper ghost of each suspect stands in the room their pinned statements put them in at that minute. Where two things in the notebook cannot both be true (one person in two rooms; a statement against a log), both ghosts flicker and the strip marks the minute. Tapping the mark adds the contradiction to the notebook, exactly as the existing compare action does. After a proven case, "Watch the evening" replays the true timeline with ghosts hopping room to room (the follow-up PLAN-3D 8.3 called best).

**Who decides.** Pure engine. Each memory carries authored `Whereabouts` for its cover and its truth; evidence may carry them too. `Timeline` computes spans and conflicts from the notebook only, so the clock never shows what the player has not collected. No model involved.

**Kill criterion.** None needed for the mechanic; if ghost rendering misses the budget, ghosts become flat paper cut-outs (one quad each).

### SF4 — The Sergeant

**What the player does.** A small lantern-carrying figure stands on the corner of every plinth: Sergeant Pell. Tap to ask for help. Three strengths: a **nudge** built only from what the player can already see ("You've shown Mr Park nothing yet"), a **direction** ("Ask the conductor about his rounds"), and the **answer** to the next step. Pell also keeps a running one-paragraph summary of the notebook, on request.

**Who decides.** `HintEngine` (pure) finds the next step on the cheapest remaining route to a proven case and returns a typed `Hint` with templated text. The model only rephrases that text in Pell's voice, given the notebook and nothing else: Pell's session never holds the solution. Nudges are free. A direction or an answer is recorded; three stars require that no answer was taken.

**Kill criterion.** If rephrasing ever adds a fact (checked with `ClaimGuard` against the notebook's terms), the templated text is used. That is also the scripted behaviour.

### SF5 — Cold Cases

**What the player does.** After closing case 3, a filing drawer appears on the cabinet: one new case a day, plus the last seven. Each is a full game: a diorama, three or four suspects, five to seven items, a prize, stars.

**How it stays solvable.** Three layers, the model in the last only:

1. `CaseSkeleton` (pure, seeded by the date): picks a location template, roles, a culprit, the lie graph, the evidence graph and the timeline, and emits a complete `CaseFile` with **template prose**. This is already playable and is what the scripted edition and any failure fall back to. A property test runs 500 seeds through `CaseValidator` and the walkthrough solver in CI.
2. `DioramaGenerator` (pure): assembles a one-wing `DioramaSpec` from **room modules** harvested from the five hand-built dioramas (a module is a `RoomSpec` with named anchors for a figure, evidence and the prize), inside that location's envelope and theme. The same 500 seeds must pass the budget and tap-target tests.
3. `CaseWriting` (model): rewrites one string at a time (a name, a persona line, one claim) from structured facts, at most 30 words out. `ProseGuard` accepts a rewrite only if it keeps every clock time and case entity, adds none, and passes the vocabulary rules; otherwise the template string stays. Writing about 40 strings is estimated at under a minute (A, spike S7), shown as the file being typed, done once and cached on disk.

**Kill criterion.** Ten generated cases played by a person: at least eight judged fair and readable. Otherwise ship layers 1 and 2 as "Practice files" with template prose, or hold the feature for 1.1. It is the first signature feature on the cut list because it carries the most review exposure (generated text the author never read).

### SF6 — The house opens with the phone

- **Opening.** On the title screen and the cabinet, the Duo's hinge angle drives the dollhouse's front: closed phone, closed house; as it unfolds, the façade halves swing open and the lamps come up. On other iPhones the same motion plays once at launch. This amends the PLAN rule that nothing depends on hinge angle: **cosmetic motion may; layout still may not.** (`onHingeChange` and `DeviceHinge.angle` are in the SDK, R: PLAN section 2.)
- **The desk.** In every split layout, and from the bottom sheet, notebook entries are cards that can be **dragged onto a figure** to present them. Half open on a table, the flat half is the detective's desk and the upright half the stage, and the card crosses the fold. The tap path (pick from the notebook) stays for accessibility.

**Kill criterion.** Hinge angle is untestable without hardware; if it cannot be verified before M4 the opening ships as the launch animation only.

### SF7 — Ask out loud

A hold-to-talk button in the composer. `SpeechAnalyzer` with `SpeechTranscriber` (both in the iOS 27.3 SDK, R; behaviour A, spike S8) transcribes on the device into the draft; release to review, release-and-flick to send. The button exists only when transcription is available for the device language and permission is granted; permission is requested on first press. Suspects do not speak with a system voice: the audio workstream gives each a synthesized murmur in their leitmotif's timbre, which keeps the "made in code" rule.

**Kill criterion.** If transcription needs a model download the player must trigger, or latency is over a second: cut for 1.0. Nothing else depends on it.

### SF8 — The Confession

On `solved`, after the reveal, the culprit's session is given the solution narrative (the game is over, so nothing can leak) and produces a three-sentence confession in their voice, streamed while the figure plays the caught pose. `ClaimGuard` with the solution's entities; authored `Solution.confession` as the fallback and the scripted text. On a weak case the culprit gives a non-confession ("You were right. You could not have shown it.").

### Considered and deferred

- **The case on your table (AR).** The same entity tree under a tracked camera. Needs hardware for every test and a camera permission; v1.1.
- **Two detectives on one Duo**, each with a half: needs a second input model; later.
- **Reading the player's handwritten notes with the model's vision capability**: novelty without a mechanic.

---

## 2. Difficulty ramp

### 2.1 The knobs

| Knob | Where it lives | Effect |
|---|---|---|
| Suspect count | Case content | More stories to hold; more red herrings. |
| Rooms and wings | `DioramaSpec` | More places to search; from case 4 the diorama has two wings. |
| Genuine evidence | Case content | Longer search, more to present. |
| Decoy evidence | `Evidence.isDecoy` | Looks like evidence, breaks nothing, cites as irrelevant. Costs attention, never questions. |
| Red-herring suspects | Case content | Innocent suspects with a lie of their own. |
| Chained lies | `brokenBy: [.claim(...)]` only | A story breakable only by another suspect's admission. Depth = admissions needed in sequence. The engine already supports this (`Proof.claim`, R). |
| Questions per suspect | `questionsPerSuspect` | The only limited resource. |
| Groups needed | `groupsNeededToSolve` | 2 of 3, then 3 of 3. |
| The tell | `CaseMeta.tellAllowed` and the Hints setting | Off on the last two cases. |
| Par | `CaseMeta.parQuestions` | Third-star threshold. |
| Guarded memories (SF1) | `LiePolicy.guarded` | Truths that need the right approach. Optional routes early, required late. |
| Concealed evidence | `EvidencePlacement.concealedIn` | The item is inside something that opens (a drawer, a lid, a coat). Two taps instead of one; still available from the first second. |
| Clock conflicts (SF3) | `Whereabouts` | How many contradictions are visible on the Evening Clock without asking anyone. Fewer on harder cases. |

Rules that hold at every level, so harder never means unfair:

1. Every genuine item is findable from the first second (PLAN-3D 1.5). Decoys too.
2. Every innocent suspect has a secret, so nervousness and lies never single out the culprit.
3. `CaseValidator` proves the solution reachable inside the question cap, and that par is at least 1.25 times the cheapest solution.
4. Each proof group has at least two routes on cases 1 to 3. On cases 4 and 5 a group may have exactly one route.

### 2.2 Per-case table

| | 1 Halley Lens | 2 Kestrel Violin | 3 Prompt Book | 4 Ghost Orchid | 5 Wren Chart |
|---|---|---|---|---|---|
| Setting | Observatory | Sleeper train | Theatre backstage | Botanical glasshouse | Manor auction house |
| Theme | Theft | Theft | Sabotage | Switched entry | Forgery |
| Difficulty pips | 1 | 2 | 3 | 4 | 5 |
| Suspects | 3 | 3 | 4 | 4 | 5 |
| Rooms (wings) | 6 (1) | 5 (1) | 6 (1) | 8 (2: 5+3) | 10 (2: 5+5) |
| Genuine evidence | 5 | 6 | 7 | 8 | 9 |
| Decoys | 0 | 1 | 1 | 2 | 3 |
| Red-herring suspects | 1 | 1 | 2 | 2 | 3 |
| Chain depth required | 0 | 0 (one optional) | 1 | 2 | 2, twice |
| Questions per suspect (total) | 10 (30) | 9 (27) | 8 (32) | 8 (32) | 7 (35) |
| Groups needed | 2 of 3 | 2 of 3 | 2 of 3 | 3 of 3 | 3 of 3 |
| Tell | On | On | On | Off | Off |
| Tutorial | Yes | No | No | No | No |
| Par (A, set from the validator) | 14 | 15 | 18 | 20 | 24 |
| Guarded memories (required) | 1 (0) | 2 (0) | 2 (0) | 3 (1) | 4 (2) |
| Concealed evidence | 0 | 1 | 2 | 3 | 4 |
| Face to Face needed (SF2) | No | Optional | Once | Twice | Three times |
| Free clock conflicts (SF3) | 2 | 2 | 1 | 1 | 0 |

Each column moves each knob by at most one step from the one before. The test suite asserts each shipped case against its row (`CaseCatalogTests`, section 5.3).

---

## 3. The cases

All text follows PLAN section 5: mystery party game framing; "the item", "who took it", "guest"; nobody is hurt; nothing is destroyed; no banned word in `CaseVocabulary.bannedWords` (R). **Every case has a prize**: one physical object missing from its home and hidden in a container somewhere in the diorama. This keeps the four-beat reveal generic (accused, hiding place, found, restored).

### Case 1 — The Halley Lens (exists)

Pinecrest Observatory, donor gala. As shipped (PLAN section 3). Changes: gains `meta`, becomes the tutorial, its diorama is re-expressed as a `DioramaSpec` (section 4.6).

### Case 2 — The Kestrel Violin

**Setting.** The Aurora Limited, a sleeper train held overnight by snow at Halvard Pass. A touring soloist's antique violin is in its case at 11 pm and gone at midnight. **Prize**: the violin. Home: its case in Compartment 3. Hidden: the bread bin in the galley.

**Diorama.** One carriage sliced lengthwise on rails, roof lifted and floating above, snow on the plinth. Five rooms in a row: Luggage Van, Galley, Dining Saloon, Compartment 3 with its corridor, Conductor's Cabin. Theme `sleeper`: teal and cream panelling, amber lamps, falling snow.

| Suspect | Truth | Says at first | Broken or unlocked by |
|---|---|---|---|
| Rufus Hale, steward (**culprit**) | At 11:20 took the carriage key from the galley hook, opened Compartment 3, hid the violin in the bread bin to hand over at the next junction and clear a debt. | Lie: polishing glasses in the galley from 11 to midnight, never left. | Galley order slips (a bell unanswered 11:18 to 11:35), **or** Brandt's admission that the galley was empty. |
| Ansel Brandt, conductor | Left the carriage key on the galley hook from 11:10 to 11:40 while he saw to the points lamp. | Withhold: "the key never leaves my chain". | His rounds punch card (no punches 11:05 to 11:45). |
| Odile Fenn, accompanist | Went to the luggage van at 11:30 for a music trunk and heard the bread bin lid. | Lie: asleep in Compartment 4 since 10:30. | Luggage tag book (her trunk signed out 11:32). |

Evidence: violin case (opened with a key), order slips, punch card, tag book, a telegram draft ("Parcel ready at the junction. Settles in full. R.H.", motive), the galley key hook (means). Decoy: a lost glove in the corridor. Groups: opportunity (Hale's story broken), means (Brandt's key admission), motive (telegram). **New here**: a decoy, a sixth item, an optional chain, one question fewer.

### Case 3 — The Prompt Book

**Setting.** The Orpheum Theatre, opening night. Twenty minutes before curtain the stage manager's prompt book, the only copy of every cue, is gone from the prompt desk. The show cannot start. **Prize**: the prompt book. Home: the prompt desk. Hidden: a harp case in the trap room.

**Diorama.** A theatre cut through the proscenium, three storeys by two columns: Trap Room and Prop Store below; Stage with the prompt corner and Dressing Rooms with the stage door in the middle; Fly Gallery and the Producer's Office above. A velvet house curtain half raised, footlights. Theme `theatre`: plum and black, gold light.

| Suspect | Truth | Says at first | Broken or unlocked by |
|---|---|---|---|
| Hugo Marchetti, producer (**culprit**) | At 7:05 took the book and carried it through the prop store to the trap room. Advance sales are poor and his cancellation cover pays a full house if opening night is abandoned for technical reasons. | Lie: in his office counting the advance from 7:00 to 7:30. | **Only** Nell's admission (she saw him come through the prop store at 7:10). |
| Nell Okafor, props master | Wedged the prop store door open to air paint, against the fire rules, and saw Hugo. | Withhold: "the store was locked; nobody came through". | Prop store sign-out sheet (door wedge logged 6:50). |
| Corin Vale, leading actor | Slipped out of the stage door from 7:00 to 7:20 to meet a film agent. | Lie: in make-up since 6:45. | Stage door visitor book. |
| Pia Lark, understudy | Ran lines in the fly gallery and saw the prompt desk empty at 7:08 and the office dark at 7:10. | Withhold: "I saw nothing from up there". | Fly gallery call sheet. Her admission narrows the window and conflicts with Hugo's story, but does not break it. |

Evidence: prompt desk, cancellation cover letter (motive), sign-out sheet, visitor book, call sheet, trap room key tag issued to H.M. (means), office cash sheet (tallied at 6:40, supports only). Decoy: a torn ticket stub. **New here**: a fourth suspect, a required chain of depth 1, two red herrings (the star with a grievance, the understudy with an obvious motive).

### Case 4 — The Ghost Orchid

**Setting.** Thornfield Botanic Garden on the eve of the Midsummer Show. The favourite for Best in Show has been swapped on its bench for a common lookalike. **Prize**: the true orchid under a bell jar. Home: the show bench in the Orchid Room. Hidden: the cold frame in the potting shed.

**Diorama.** Two wings. Glasshouse wing (5): Palm House, Orchid Room, Fernery, the Gallery walkway above, the Boiler Room below; a ribbed glass roof drawn as trim-coloured ribs with a few glass panes. Lodge wing (3): Potting Shed, Seed Office, Judges' Room. Theme `glasshouse`: green-black, misty moonlight, lamp pools among leaves.

| Suspect | Truth | Says at first | Broken or unlocked by |
|---|---|---|---|
| Dr. Anton Reyes, show judge (**culprit**) | At 9:20 carried the orchid across the gallery under a cover and left the lookalike with a label in his own green ink. He holds a stake in the nursery that grew the runner-up. | Lie: scoring sheets in the Judges' Room from 9:00 to 10:00. | **Only** Tansy's admission (saw him on the gallery with a covered pot). |
| Tansy Webb, apprentice | Was sent to the boiler room at 9:10 and crossed the gallery. Hides it because she broke a pane on the way. | Lie: misting the fernery all evening. | **Only** Bram's admission (he sent her). |
| Bram Osei, head gardener | Left the Orchid Room unlocked from 9:05 to 9:40 while he dealt with a boiler fault. | Withhold: "that room is never left open". | Boiler log (fault 9:05 to 9:40, signed B.O.). |
| Henrietta Quill, rival exhibitor | Was in the Orchid Room at 8:40 photographing the bloom, before the switch. | Lie: never went near it. | Visitor pass stub and her camera's frame counter. |

Evidence: show bench label, boiler log, nursery share certificate (motive), judges' pass key register (means), scoring sheets (a gap 9:05 to 9:45, supports only), visitor pass stub, a pot ring in the potting shed compost, the green-ink pen from the judges' set. Decoys: a seed packet, a dropped trowel. **New here**: two wings, a chain of depth 2 (log → Bram → Tansy → Reyes), the tell off, all three groups required, opportunity has a single route.

### Case 5 — The Wren Chart

**Setting.** Harrowgate Hall auction rooms, the preview evening before the sale. The star lot, a seventeenth-century sea chart, is found at closing to be a facsimile. **Prize**: the original chart. Home: its frame in the Gallery. Hidden: a map tube in the Packing Room, labelled for tomorrow's carrier.

**Diorama.** Two wings joined by a portico. Sale wing (5): Saleroom, Entrance Hall with cloakroom, Library, Gallery, Auctioneer's Office. Service wing (5): Strongroom, Strongroom Corridor, Conservation Workshop, Porter's Lodge, Packing Room. Pitched roofs with chimneys, rain. Theme `auction`: oxblood and charcoal, green-shaded lamps.

| Suspect | Truth | Says at first | Broken or unlocked by |
|---|---|---|---|
| Mina Sorel, cataloguer (**culprit**) | Ordered a facsimile in the auctioneer's name, was let into the strongroom at 7:40 "to check a lot number", made the switch and packed the original for a private buyer. | Lie: cataloguing in the Library until 8:30. | **Only** Ada's admission. |
| Ada Finch, head porter | Let Mina into the strongroom and left her post. | Withhold: "nobody goes in without me". | **Only** Lucien's admission (he saw the door open and the lodge empty at 7:45). |
| Lucien Vane, dealer | Went down the strongroom corridor for an early look at the lot. | Lie: in the Saleroom all evening. | His bidder's paddle, found in the corridor. |
| Jonas Pike, conservator | Made the facsimile on a written order signed "C. Harrow" and handed it to Mina. | Withhold: "I only clean and mount". | **Only** Cecily's admission that she signed no such order; that is unlocked by the workshop order book. |
| Cecily Harrow, auctioneer | The house is in debt; the signature on the order is not hers. | Lie: knows of no facsimile. | Workshop order book. |

Evidence: the frame, bidder's paddle, workshop order book, a buyer's deposit receipt addressed to M.S. (motive), strongroom register, the facsimile's fresh watermark, carrier's dispatch label, library desk diary, cloakroom register. Decoys: a bank letter to the house (points at Cecily), a second paddle, a spare frame key. **New here**: five suspects, ten rooms, two depth-2 chains (opportunity and means), three decoys of which one is a planted motive, seven questions each.

### What each case authors for the signature features

| | Temperaments (SF1) | A guarded memory worth finding | Face to Face (SF2) | Clock conflict the player can see unaided (SF3) | Concealed |
|---|---|---|---|---|---|
| 1 Halley Lens | Vance yields to pressure, Park opens to warmth, Bell steady | Park, warmly asked, volunteers that the shop was dark at 8:40 (a second route to Vance's alibi) | Optional: Park's words to Vance | Vance "in the shop 8:30 to 9:15" against the till log's 8:20 close | none |
| 2 Kestrel Violin | Hale opens to warmth, Brandt yields to pressure, Fenn steady | Brandt, pressed, admits the hook is in plain view of the galley door | Optional: Brandt's words to Hale | Fenn "asleep" against the tag book's 11:32 | Telegram draft, in the steward's locker |
| 3 Prompt Book | Marchetti steady, Okafor opens to warmth, Vale yields to pressure, Lark opens to warmth | Lark, warmly asked, mentions the office light | Required: Okafor's words to Marchetti | Vale "in make-up" against the visitor book | Cover letter in a desk drawer; key tag in a coat |
| 4 Ghost Orchid | Reyes steady, Webb opens to warmth, Osei yields to pressure, Quill yields to pressure | **Required**: Webb will not say why she lied about the fernery until rapport 3 | Required twice: Osei to Webb, Webb to Reyes | Quill "never near it" against the pass stub | Share certificate, pen, pot ring |
| 5 Wren Chart | Sorel steady, Finch opens to warmth, Vane yields to pressure, Pike opens to warmth, Harrow yields to pressure | **Required**: Pike (who collected the facsimile) and Finch (why she left her post) | Required three times: Vane to Finch, Finch to Sorel, Harrow to Pike | None: every conflict needs an admission first | Deposit receipt, dispatch label, order book, watermark |

Every case also authors `Whereabouts` for each memory's cover and truth, a `confession`, and a full truth timeline for the replay.

---

## 4. Scaling the art

### 4.1 What is hand-built today (R)

`SceneBuilder.halleyLens` is 425 lines of imperative placement. Worse for scaling, the frozen scene contracts name this one case: `RoomID` is an enum of six observatory rooms; `PaletteColor` has `vanceTeal`, `parkMustard`, `bellBurgundy`; `RevealBeat` has `archive` and `lensFound`; `SceneLayout` has `lensBox` and `displayCase`; `FigureRig.rig(for:)` and `FigureSpec.spec(for:)` switch on suspect ID strings; `LightRig`, `ShotPlanner`, `Effects`, `RoomNames`, `PeopleTab`, `StageDebug`, `ShellAutoplay` and `shots.sh` reference those names. The generalised contracts are in section 8.2.

### 4.2 `DioramaSpec`: a diorama is a value

**Decision: specs are Swift values in `Scene/Dioramas/<Case>.swift`, not JSON.** They are type-checked, props are enum cases with parameters, and the tests already work on values. A file format buys nothing until there is an editor.

A spec lists wings, rooms on a column-and-storey grid, prop placements, figure placements, evidence placements and the prize. **Props and envelopes are values too** (`Parts` and `[NodeSpec]`, produced by `PropBuilder` functions), not cases of one shared enum: each new case adds its props in its own extension file, so four diorama authors never touch the same source file. `DioramaBuilder.blueprint(for:caseFile:)` turns it into the same `SceneBlueprint` the stage already realizes. `SceneLayout` is still computed from the tree, never typed in (R: K-kit section 3).

What each new case costs after the generalisation:

| Piece | Cost per case | Reuse |
|---|---|---|
| Room grid, shells, openings, lamps, name plates | Data only | `RoomBuilder` unchanged. |
| Furniture and dressing | Data, plus about 8 new `PropBuilder` functions (about 25 lines each) in `Kit/Props/<Case>Props.swift` | 35 props exist (R). The library grows to about 65 by case 5 and later cases reuse most of it. |
| Evidence props | Data only | 12 generic brass `EvidenceForm`s (ledger, ticket, memo, clipboard, key tag, photo, envelope, small tool, label, register, tube, case) replace the five bespoke props. Decoys use the same forms, or they would be spotted by shape. |
| Figures | Data only | Parametric (4.3). |
| Envelope (roof, dome, carriage body, proscenium, glass ribs, plinth dressing, weather) | **One hand-written function, about 150 lines** | The only bespoke geometry per case, and the part that makes the silhouettes differ. |
| Palette | One `PaletteTheme` row | 4.4. |
| Shots | None | `ShotPlanner` already works from the layout. |

Estimate (A): a new diorama is roughly a third of the work Halley was. This is a guess until case 2's diorama has been built through the pipeline.

### 4.3 Figures from parameters

`FigureSpec` becomes data: `build` (5: tall, short, broad, slight, stout; each gives a coat profile and a `FigureRig`, with `heightScale` 0.92 to 1.08), `coat` (8 slots), `skin` (3), `hair` (8), `accessory` (8), `handProp` (10), `habit` (6, the evasive gesture). 19 suspects are needed for five cases; the space is far larger. `FigurePose.resting` takes the rig instead of a suspect ID. A test asserts that any two figures in one case differ in build, coat and hair, and that their silhouettes (profile radius sampled at eight heights) differ by a readable margin.

### 4.4 Palette themes

Brass (tap me), paper, skin tones, coat slots and `alarm` are global. A `PaletteTheme` re-tints only the structural slots: `night`, `slateDeep` (floor), `slate` (wall), `slateLight` (trim), `plywood` (cut edge), `walnut` (furniture), `velvet` (accent), `lampWarm`, `moon`. The slot names stay to avoid churn; they now mean a role. All literals remain in `Palette.swift` and the grep check is unchanged. Tests per theme: floor, wall and trim values differ; every coat slot used by that case has 3:1 contrast against the theme's wall; no coat is within 25 degrees of hue of brass.

### 4.5 Bigger scenes: wings, culling and the budgets

Measured (R): about 8 point lights affect one mesh; a rounded system box is 13,068 triangles and a system sphere 8,064, so the kit emits its own meshes; Halley is 183 nodes, 134 draws, 44,930 triangles, of which the system-font title is 7,978.

**Decision: a diorama is one or two wings of at most six rooms each, and exactly one wing is active.** This single rule answers camera, legibility, lights and draw calls:

- **Camera.** `overview` frames the active wing, never the whole model. A wing fits the envelope Halley already proves: at most 13 m wide, 7 m tall, 5.5 m deep. The 44 pt tap-target test in `ShotPlannerTests` runs for every wing of every diorama on the smallest display (the Duo outer display, 466 pt wide, R).
- **Switching.** A HUD chip names the other wing; tapping it, or tapping the other wing itself, turns the plinth and moves the camera. Selecting a suspect or room in the other wing from the People tab switches automatically. The swap happens at the midpoint of the move.
- **Culling and level of detail: two levels per wing, nothing finer.** The builder emits, for each wing, the full subtree and a **proxy**: shell, roof and glowing windows merged into at most 3 meshes and 1,500 triangles. The inactive wing shows its proxy; its full subtree, its lamps and its hit targets are disabled. Per-object LOD is rejected: with authored shots every visible object sits at a similar screen size, so finer levels would cost work and save nothing.
- **Lights.** Only the active wing's lamps are real lights: at most 6 lamps + rim = 7 point lights, under the measured limit, plus moon, hero and selection. Ten lights, two shadowed, as now.

Budgets (asserted per diorama in `DioramaBudgetTests`):

| Scope | Nodes | Draws | Triangles | Materials | Lights |
|---|---|---|---|---|---|
| Visible at once (active wing + other proxy + envelope + sky) | 350 | 150 | 60,000 | 20 | 10 (2 shadowed) |
| Whole blueprint | 700 | n/a | 120,000 | 20 | 18 defined, 10 enabled |

How the bigger cases fit: the plinth title moves to stroke lettering (saves about 7,500 triangles; the system font goes away entirely); each figure's static parts are merged per joint per material (about 15 draws down to 10); each evidence prop is at most 2 draws; room statics stay merged per material (R). Worked draw count for the heaviest wing (A): 6 rooms x 9 + 4 figures x 10 + 8 evidence x 2 + envelope 10 + sky 2 + proxy 3 + prize 3 = 128. Build time must stay under 300 ms on device (Halley: 17 ms on a Mac, R); blueprints are cached per case for the life of the process.

**Swapping dioramas.** The stage today builds once per launch. It must accept a different blueprint: fade to night over 0.3 s, tear down the diorama root, realize the new one, fade in. The sky, camera and light rigs persist. Cost on device is unknown (A, spike S2).

### 4.6 What the signature features ask of the kit and stage

| Need | For | Design | Budget |
|---|---|---|---|
| Things that open | Concealed evidence, the prize's hiding place | `Opening` on a prop: a lid, drawer or door node with a rest and an open transform, role `.opening(id)`. The existing lens-box lid becomes the first instance. Tapping the container opens it and exposes the item's hit target. | Counted in the prop. |
| Figures that travel | SF2 | `SceneLayout.guestSpot[host]`: a floor point beside each figure, checked clear by test. The stage moves the visitor's root along a hop arc; with Reduce Motion, a cross-fade. A visitor in another wing makes that wing active. | None. |
| Ghosts | SF3 | One merged, single-material paper silhouette per suspect, built once from the figure's profile. | At most 5 extra draws, 1,500 triangles. |
| A façade that opens | SF6 | Each envelope supplies two front panels (`.facade(.left / .right)`), at most 300 triangles together, hinged at the outer edges. Fully open is today's cutaway. | In the envelope. |
| The Sergeant | SF4 | One more figure from the same builder on the plinth corner, with a lantern (a small point light counted in the ten). | 10 draws. |
| The cabinet | Case select | `ShelfBuilder`: proxies at one-sixth scale, brass plates in stroke lettering, a drawer for Cold Cases. A blueprint like any other, with `SceneTarget.caseModel`. | Under 20,000 triangles, 40 draws. |
| Room modules | SF5 | A `RoomSpec` plus named anchors (`figure`, `evidence[0...]`, `prize`, `hide`). Each hand-built diorama exports its rooms as modules; a test places a figure and items at every anchor and runs the floating, overlap and tap-size checks. | Same as any room. |

The worked draw count in 4.5 rises by about 20 with ghosts, the Sergeant and a visitor: 148 of 150 on the heaviest wing (A). If a diorama exceeds it, dressing props are merged harder; the budget does not move.

### 4.7 Porting Halley first

The first deliverable of the art workstream is `Dioramas/HalleyLens.swift` producing a blueprint whose layout boxes match the hand-built one within 1 cm and whose stats are no worse, checked by a golden test against the current builder. Only then is `SceneBuilder.halleyLens` deleted. This proves the spec can express a real diorama before four more depend on it.

---

## 5. Case authoring pipeline

### 5.1 Format

**Decision: keep the Python DSL, split it up, and make JSON a build product.** `gen_case.py` today is one script with Halley inside it (R). It becomes:

```
content/
  caselib.py                 truth(), lie(), withhold(), ev(), cl(), decoy(), topic(), fact(), suspect(), group()
  cases/halley-lens.py       one module per case: META, TOPICS, FACTS, SUSPECTS, EVIDENCE, CONTRADICTIONS, SOLUTION, WALKTHROUGH
  cases/kestrel-violin.py ...
scripts/build_cases.py       content/cases/*.py -> Alibi/Resources/Cases/<id>.json and Walkthroughs/<id>.json
scripts/build_cases.py --check    fails if any generated file is stale (run by check.sh)
```

Why not YAML or TOML: nested lie policies with proof lists are compact as function calls, the helpers exist, and Python needs no dependency. The generator emits every field (no optional-by-omission), so the Swift side stays on synthesized `Codable`.

### 5.2 Walkthroughs

Each case authors its reference solution as data: an ordered list of moves (`take`, `ask suspect topic`, `present proof to suspect`, `pin`, `accuse culprit citing ...`) and the expected result. One generic test drives every walkthrough through the scripted provider to the expected outcome and stars. The same data replaces the Halley-specific `ShellAutoplay` and drives the screenshot run (6.3). Walkthroughs are bundled; the case JSON already contains the solution, so nothing new is exposed.

### 5.3 Validation, in three layers

| Layer | Runs | Checks |
|---|---|---|
| `build_cases.py` lints | Every build of content | Banned vocabulary; word limits (setting at most 60 words, narrative at most 80, claim text at most 45); every `ev()` and `cl()` resolves; a keyword shared by more than two topics; a walkthrough exists. |
| `CaseCatalogTests` (Swift Testing, parameterised over every bundled case) | `check.sh` | `CaseValidator.validate(_:discoverable:)` with the evidence set **taken from the case's `DioramaSpec`** returns no errors. New validator rules: every non-decoy evidence item is referenced by some proof or group; every decoy is referenced by none; every innocent suspect has a lie or withhold; `parQuestions` is between 1.25 times the cheapest solution and the cap; the measured chain depth, suspect count, evidence counts, cap and tell flag equal the row in section 2.2. Scene check: every evidence ID has exactly one interactable prop and every suspect one figure, in a room that exists. The walkthrough reaches its expected result. `SuspectPromptBuilder` output for every suspect contains no memory, fact or solution text (existing test, now per case). |
| **Guardrail smoke test** `scripts/guardrail_smoke.sh` | By hand before content lock, on a machine or device where the model is available; not in `check.sh` | For each case: every authored string that can reach the model or come back from it (setting, persona, every claim text in every disclosure state, evidence titles, fallback lines), plus 30 player questions per case including accusatory ones, goes through the real pipeline. Any guardrail violation or refusal fails the run and prints the string. Writes `build/guardrail/<id>.txt`. Also records instruction token counts against the 15% budget. |

New content fields and their checks (all enforced in `CaseCatalogTests`): every suspect has a `temperament`; every `guarded` memory has a threshold of 1 to 4 and is counted in the cheapest-solution cost; on cases 1 to 3 no required proof is reachable only through a guarded memory; every memory that names a place and a time has `Whereabouts` for each disclosure state, in rooms that exist in the diorama; the truth timeline never puts one person in two rooms; the free clock conflicts equal the row in 2.2; `confession` is at most 60 words and passes the vocabulary rules. The walkthrough format gains `tone` on a question and `confront`.

### 5.4 Bundling

All cases ship in the app bundle as JSON under `Resources/Cases/` (about 40 to 90 KB each, A). No downloads, no on-demand resources, no purchases. Campaign order comes from `meta.order`; there is no separate manifest. New authored cases arrive with app updates. Cold Cases (SF5) are generated on the device and cached as the same JSON under `Application Support/Alibi/Generated/`; they load through the same repository and the same validator, and a file that fails validation is regenerated from template prose.

---

## 6. App Store and TestFlight readiness

### 6.1 The two store findings that shape the release

**F1. There is no way to restrict the app to Apple Intelligence devices (W).** Apple's list of `UIRequiredDeviceCapabilities` keys has no Apple Intelligence, Neural Engine or memory key. Apple staff on the developer forums: "The App Store doesn't support a required device capability for Apple Intelligence", and the performance keys are "necessary but not sufficient" because region, language, storage and the user's own setting also decide availability. Their stated recommendation is to "provide some baseline functionality to all users". One developer used `iphone-performance-gaming-tier` as a proxy; Apple discouraged it. It is not used here: it does not guarantee the model, and a required capability cannot be loosened into a fix later without a new review. The iOS 27.1 deployment target is the only device filter.

**F2. A developer reports that Foundation Models stopped working once their app was classified as a game (W).** One forum poster, on OS 26, unconfirmed by Apple beyond "I'll file a Feedback report", no error quoted, no answer for OS 27. Alibi is a game. Today the project sets no `LSApplicationCategoryType` (R), so this has never been exercised. This is the top release risk and spike S1.

Consequences, decided here:

1. **The Release build keeps a playable baseline.** This reverses product decision 2 in PLAN section 9 ("Release builds require Apple Intelligence"), so it is decision D1 for the owner (section 10.4). When the model is unavailable, the gate screen still explains why and how to enable it, still starts the live game automatically when the model arrives, and adds a secondary button: **Play with scripted suspects**. The scripted edition is already a complete, tested, winnable game (R). It protects against F1 (a customer or a reviewer whose device, region or setting has no model), against F2, and against guideline 2.1 rejections for an app that shows only a wall.
2. **Spike S1 runs before any store metadata is fixed**: on an eligible iPhone, a build with the Games category set must hold a live conversation. If it fails: try `LSSupportsGameMode = NO`; if that fails, list the app under Entertainment with Games as the secondary category.
3. **The app is free with no purchases.** Apple's guidance is to check availability before anyone pays; an up-front price cannot do that.

### 6.2 Checklist

Each row names the artefact in the repo and how it is checked. "Owner" rows need the developer account and cannot be done by code.

| # | Item | Artefact | Check |
|---|---|---|---|
| 1 | **Team ID in one place** | `Config/Signing.xcconfig` (committed: `CODE_SIGN_STYLE = Automatic`, empty `DEVELOPMENT_TEAM`, `#include? "Local.xcconfig"`); `Config/Local.xcconfig` (git-ignored, holds the team ID); `project.yml` `configFiles` for both configurations | `grep -R DEVELOPMENT_TEAM` finds it only under `Config/`. A clean clone still builds for the simulator. |
| 2 | **Paid program** (Owner) | The free Personal Team can sign for a personal device for 7 days (A) and cannot use TestFlight or App Store Connect. Enrolment is required before milestone M1. | Decision D2. |
| 3 | Release configuration | `project.yml`: Release has `SWIFT_COMPILATION_MODE = wholemodule`, `-O`, `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym`, `VALIDATE_PRODUCT = YES`. All `-Alibi*` launch arguments and `StageDebug` behaviour are inert in Release (R: designed so; add a test). | `scripts/release.sh --dry-run` archives with `CODE_SIGNING_ALLOWED=NO` in CI. |
| 4 | Archive and export | `scripts/release.sh`: xcodegen, `check.sh`, `xcodebuild archive`, `-exportArchive` with `Config/ExportOptions.plist` (`method: app-store-connect`). Upload from Xcode Organizer for 1.0. | Produces an `.ipa`; `--dry-run` works without signing. |
| 5 | Version and build | `Config/Version.xcconfig`: `MARKETING_VERSION` (semantic; `0.9.x` on TestFlight, `1.0.0` at submission) and `CURRENT_PROJECT_VERSION` (an integer set by `release.sh` to `git rev-list --count HEAD`, so it only rises). Shown in Settings > About. Git tag `v<version>-b<build>` per upload. | `release.sh` refuses a dirty tree and a build number not above the last tag. |
| 6 | App icon | `scripts/make_icon.swift` draws the icon with Core Graphics (the brass lens ring and a keyhole on night blue), so the art rule holds. Writes three 1024 px PNGs into `AppIcon.appiconset`: default (opaque, no alpha), dark, tinted (greyscale), with the `appearances` entries in `Contents.json`. Today there is one image (R). | `sips` confirms 1024 x 1024 and no alpha on the default; viewed on a device home screen in default, dark, clear and tinted modes. A layered Icon Composer file is a later polish. |
| 7 | Launch | Replace `UILaunchScreen_Generation` with a `UILaunchScreen` dictionary naming a `LaunchBackground` colour (the palette's night), in a partial `Alibi/App/Info.plist` merged with the generated one. The stage's own placeholder then shows the wordmark until `ALIBI_STAGE_READY`. | No white flash on cold launch; first frame within the measured 2 to 3 s (R, simulator). |
| 8 | Privacy manifest | `Alibi/Resources/PrivacyInfo.xcprivacy`: `NSPrivacyTracking` false, no tracking domains, no collected data types, and one accessed-API entry, `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` (W). `UserDefaults` is referenced today in five files for debug flags (R) and will hold settings. | `check.sh` adds: fail on `modificationDate`, `creationDate`, `systemUptime`, `volumeAvailableCapacity` or `activeInputModes` under `Alibi/` unless the manifest lists the category. The save file carries its own `savedAt`, so no file-timestamp API is needed. |
| 8a | Permissions (SF7 only) | `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription` in the partial Info.plist: "Alibi listens while you hold the button, to turn your question into text on this iPhone. Audio is not stored or sent anywhere." No other usage string exists in the app. | Requested on first press of the button, never at launch. If SF7 is cut, both keys are removed (a usage string without a use is a review flag). The privacy label stays Data Not Collected (A: Apple defines collection as data leaving the device; confirm in App Store Connect). |
| 9 | No network | The app makes no connection. | `check.sh` adds: forbid `URLSession`, `import Network`, `NWConnection`, `WKWebView` under `Alibi/`. (`openURL` to Settings stays.) |
| 10 | Export compliance | `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` in `project.yml`. True: no encryption beyond the OS. | Present in the built Info.plist. |
| 11 | Category | Primary Games > Puzzle, secondary Entertainment, **subject to S1**. `LSApplicationCategoryType = public.app-category.puzzle-games`. | S1. |
| 12 | Age rating answers (W: tiers are 4+, 9+, 13+, 16+, 18+) | `docs/store/age-rating.md`. Answer truthfully: Parental Controls no; Age Assurance no; Unrestricted Web Access no; User-Generated Content no (text is typed to an on-device character and never shared); Social Media no; Messaging and Chat no (the definition is users talking to one another); Advertising no; Profanity none; Horror none; **Alcohol references: infrequent** (the gala toast in case 1); Dating none; Medical none; Sexuality none; **Mature or Suggestive Themes: infrequent** (the definition includes real-world crimes; the cases are thefts and forgeries); Violence none; Guns none; Gambling, contests and loot boxes none. | Expected result 9+ to 13+ (A; App Store Connect computes it). Do not rewrite content to chase 4+. Not in the Kids category. |
| 13 | Metadata drafts | `docs/store/metadata.md`: name, subtitle, promotional text, description, keywords, What's New, review notes (6.4). | Lengths checked by `scripts/store_lint.py` (name 30, subtitle 30, keywords 100, promo 170). |
| 14 | Support URL and privacy policy | `docs/support.md`, `docs/privacy.md`, `docs/index.md`, served by GitHub Pages from `/docs` on the default branch: `https://dylanvo20k.github.io/alibi/privacy` and `/support`. Policy text: no data collected, no accounts, no network, no analytics, text you type is processed on the device by the system model; contact via GitHub issues. | Owner enables Pages. URLs return 200 before submission. Note: Pages will also serve the plans in `docs/`; they are public in the repo already. |
| 15 | Privacy label (Owner) | App Store Connect: **Data Not Collected**. | Matches row 8. |
| 16 | Screenshots | 6.3. | Sizes verified by script. |
| 17 | Accessibility | 6.5. | Manual pass sheet `docs/store/accessibility.md`. |
| 18 | iPad compatibility run | The app is iPhone-only (`TARGETED_DEVICE_FAMILY = 1`, R) but iPhone apps can be run on iPad and review may do so. | One playthrough of case 1 on an iPad simulator; layouts branch on size class only, so this should hold. |
| 19 | TestFlight (Owner) | Beta description, feedback contact, "What to test" per build in `docs/store/testflight.md`. Internal testers first; external testing needs Beta App Review. | First external build at M3. |
| 20 | Final gate | `scripts/release.sh` runs `check.sh`, `build_cases.py --check`, `store_lint.py`, the walkthrough tests on the Duo and an iPhone simulator. The guardrail smoke report for every case is under 14 days old. | All green. |

### 6.3 Screenshots

Requirements read today (W): at least one screenshot for **iPhone with Dynamic Island (medium display)**, accepted at 1206 x 2622 or 1179 x 2556; the large Face ID size is required unless **Dynamic Island (large)** is supplied (1320 x 2868, 1290 x 2796 or 1260 x 2736); up to 10 per size; PNG or JPEG without alpha. **iPhone Duo**: outer display 1398 x 2034, inner 2007 x 2853 (landscape 2853 x 2007); "Starting in April 2027, screenshots will be required for any app using the iOS 27.1 SDK or later", and supplying them earns a "made for iPhone Duo" badge. The Duo simulator's display sizes match those numbers (R).

**Decision: capture four sets from the start** (large, medium, Duo outer, Duo inner). The Duo is the device this layout was built for, and the requirement lands within months of launch.

- The `AlibiUITests` target already exists in the working tree with the QA pass's `PlaythroughUITests` (R); REL adds `ScreenshotTests` to it and does not edit QA's file. It launches a Debug build with `-AlibiForceScripted YES -AlibiDemo <frame>`; the app plays the bundled walkthrough to that frame and freezes the stage. Frames: title; case 1 overview with evidence glinting; a nervous suspect with the chat open; Face to Face in case 3; the Evening Clock with ghosts; the cabinet; results with three stars; Duo inner only: a card dragged across the fold.
- `scripts/screenshots.sh` clones its own simulators (iPhone 18 Pro Max, iPhone 18 Pro, iPhone Duo; all installed, R), sets the status bar with `simctl status_bar override`, runs the tests, collects attachments into `build/screenshots/en-US/<set>/NN-<frame>.png`, and fails if `sips` reports any size not in the table above.
- Open point (A): whether an XCUITest screenshot captures the Duo inner display. `shots.sh` already captures the outer display with `simctl io screenshot --display=1` (R); the script falls back to `simctl` with the inner display's ID.
- Screenshots use scripted replies. They must still show the real game (guideline 2.3): no mock-ups, no text the app cannot produce. No app preview video in 1.0.

### 6.4 App Review risks for a model-dependent game

| Risk | Guideline | Mitigation |
|---|---|---|
| Reviewer's device has no model, sees only a gate | 2.1 App Completeness | D1: the scripted edition is one tap away. The gate names the exact reason and the fix. |
| Live model silently unavailable in a game-category app (F2) | 2.1 | S1; scripted baseline; category fallback. |
| Generated text is objectionable | 1.1 | The system guardrails stay at `.default`; suspects only ever receive engine-authored claims; `ClaimGuard` replaces fabrications; themes and vocabulary per PLAN section 5; the smoke test (5.3). Review notes say so in three sentences. |
| "It is a chatbot wrapper" | 4.2 Minimum Functionality | Five authored cases, a 3D scene, deterministic verdicts, a full offline scripted mode. |
| Metadata overstates or misuses Apple marks | 2.3, 5.2.5 | "Apple Intelligence" appears only in the description and the gate, as a plain requirement, never in the name, subtitle, icon or screenshots. Description states: "Live suspects need an iPhone with Apple Intelligence turned on. On other devices you can play with scripted suspects." |
| Cold Cases show text nobody at the studio read | 1.1 | Logic comes from a seeded skeleton; every generated string passes `ProseGuard` and the system guardrails or is replaced by template prose; themes are limited to the five authored templates; a "Report this file" row deletes the cached case and regenerates it from template prose. Review notes describe this. |
| Microphone permission with no obvious need | 5.1.1 | Asked only on first use of hold-to-talk; the game is fully playable without it; the purpose string says on-device and not stored. |
| Reviewer cannot finish a case | 2.1 | Review notes contain the case 1 solution in six lines and say no account or network is needed. |
| Privacy answers disagree with the binary | 5.1.1 | Rows 8, 9, 15 are checked by script. |

**How the gate is presented.** `RequiresIntelligenceView` exists (R) and already handles the three reasons and auto-proceeds. Changes: the headline becomes a statement about suspects, not a block ("Live suspects need Apple Intelligence"); the primary action is the fix for that reason (Open Settings, or a progress line while the model downloads); the secondary action is **Play with scripted suspects**; the title screen then carries a small mode chip, and Settings shows the mode and switches to live at the next case start once the model is available.

**Metadata drafts** (full text goes in `docs/store/metadata.md`):

- Name: **Alibi** if free (A, Owner checks at app record creation); fallback **Alibi: Pocket Mysteries**.
- Subtitle (30): `Question suspects. Catch lies.`
- Keywords (98): `detective,mystery,whodunit,suspect,clues,deduction,puzzle,diorama,offline,investigation,case,story`
- Promotional text: "Five miniature mysteries. Every suspect answers in their own words, on your iPhone, with nothing sent anywhere."
- Description, in order: the hook (a dollhouse at night, someone is not telling the truth); how it plays (search, question in your own words, present proof, accuse); what is different (suspects performed on device, verdicts decided by rules); the five cases by location; requirements; privacy in one line.

### 6.5 Accessibility

| Area | Requirement |
|---|---|
| VoiceOver | A full game without touching the scene: People and Rooms lists (exist, R) gain wing switching; every evidence item is reachable from the Rooms list; streamed replies are announced once on completion (R). The tell is exposed as an accessibility value on the suspect row ("appears uneasy") whenever it is shown visually, and never otherwise. Stars and score lines read as one sentence. Case-select pager is a standard paged scroll with adjustable actions. |
| Dynamic Type | System text styles only (R). Panels, cards, results and settings scroll at AX5; the HUD chips wrap instead of truncating. |
| Reduce Motion | Honoured in the stage (R). New motion follows it: diorama swap and wing switch become cross-fades; star and unlock animations become fades. |
| Contrast and colour | Suspects are never identified by coat colour alone (names on every row and chip). Mood is pose and motion, plus text for VoiceOver. Increase Contrast raises panel borders; Reduce Transparency makes panels opaque. Coat and theme contrast tests in 4.4. |
| Hearing | No information is sound-only; every cue has a visual and a haptic. |
| Motor | 44 pt minimum for every scene target on every wing (tested); the lists are an equal path; no timed input anywhere; no multi-finger gesture is required (pinch is a shortcut for Back). |
| Voice Control | Every control is a labelled `Label`; scene targets are also list rows with speakable names. |
| New mechanics | Approach: the tone buttons are always available, so nothing depends on phrasing ability; rapport is exposed as an accessibility value ("guarded", "warming", "open"). Evening Clock: the strip is an adjustable element that reads the minute and who is where; conflicts are also listed in the notebook. Face to Face and drag-to-present each have a tap path. The cabinet has the pager. Ask out loud doubles as an alternative to typing. |
| Store labels | Declare only what the manual pass confirms: VoiceOver, Voice Control, Larger Text, Dark Interface, Differentiate Without Color Alone, Sufficient Contrast, Reduced Motion. |

### 6.6 Crash and edge cases

| Case | Behaviour |
|---|---|
| Save file corrupt, truncated or from a newer schema | Discard that file, keep progress, show one line on the case card. Never crash on decode. |
| Progress file corrupt | Start fresh; keep the broken file as `progress.bad.json` for support. |
| Disk full on save | Keep playing in memory; one non-blocking notice; retry at the next autosave. |
| App killed mid-stream | The turn was never recorded; the question is not spent. |
| Model becomes unavailable mid-case (setting turned off, assets evicted) | Existing rule: that suspect swaps to scripted for the rest of the game (R). Resume re-checks. |
| Model becomes available while on the gate or title | Proceed automatically (R). |
| Device language unsupported by the model | Existing `.unsupportedLanguage` path; UI is English only in 1.0. |
| Memory warning | Drop all sessions but the selected one; drop cached blueprints but the current one. |
| Thermal state serious | Halve particle rates and stop the title turntable. |
| Phone call, Siri, audio route change | Audio suspends and resumes; the stage freezes while inactive. |
| Fold or unfold during a diorama swap, reveal or save | State lives in the store; the stage instance is shared (R). Test each explicitly on the Duo simulator. |
| Rapid case paging | Swaps are coalesced: only the last requested blueprint is realized. |
| Case JSON missing or invalid in the bundle | The card is hidden and an assertion fires in Debug; `CaseCatalogTests` make this unshippable. |
| Reset progress while a save exists | Confirmed twice; deletes everything; returns to the title. |
| Cold case generation interrupted (app closed, model lost mid-write) | The skeleton with template prose is on disk before writing starts; the case is playable; writing resumes or is skipped. |
| Date changes or the clock is set back | The daily seed uses the calendar day; the last seven are kept; cold-case stars are a separate tally, so nothing can be farmed. |
| Microphone or speech permission denied, or revoked in Settings | The button hides; a line in Settings explains how to turn it on. |
| Hinge reports no angle, or the device has no hinge | The opening plays as a timed animation. |
| A dragged card is dropped off any figure | The card returns; nothing is presented; no question is spent. |
| All five cases closed | Title shows total stars; Cold Cases, seals and commendations carry on; every case replayable. |

Crash reporting: none in the binary (no network). Xcode Organizer and TestFlight crash logs only.

---

## 7. Audio

**Decided and in progress.** A separate audio workstream (AU, `docs/specs/AU-audio.md`) owns `Alibi/Audio/` and synthesizes all music, ambience, effects and haptics in code with AVAudioEngine: an adaptive score in stems, a leitmotif per suspect, lie-break stingers. No asset files, matching the art rule. This plan treats it as done and fixes only the contract between the game and audio.

**The contract: audio observes, the game never calls it.**

1. Audio reads `GameStore` (Observation) and `store.sceneSnapshot`, builds its own frame value, and diffs frames into cues. Nothing in `Engine/`, `Scene/` or `UI/` imports or references `Audio/`, except one modifier line on `RootView` and the embedded `AudioSettingsSection`.
2. Audio may read only what the player can perceive: phases, focus, moods from the snapshot, counts, tokens. Never `Claim.kind`, never the solution. This is the same rule the scene director follows.
3. Every new game moment in this plan is exposed as observable state, so audio can score it without new plumbing:

| Moment | Observable |
|---|---|
| Title, cabinet, case opened, case closed | `store.phase`, `store.browsingCaseID`, `store.lastResult` (stars, outcome) |
| Diorama and wing | `sceneSnapshot.wing`, `store.sceneLayout` |
| House opening (SF6) | `sceneSnapshot.opening` (0 to 1) |
| Rapport change, guarded memory opens (SF1) | `features.approach.rapport[suspect]`, `features.approach.lastOpened` |
| Face to Face (SF2) | `features.faceToFace.current` (host, visitor, stage) |
| Evening Clock (SF3) | `features.clock.minute`, `features.clock.conflicts.count` |
| Sergeant speaks, hint strength (SF4) | `features.sergeant.lastHint` |
| Confession (SF8) | `features.sergeant.confession` (streaming text) |
| Cold case being written (SF5) | `features.coldCases.writing` (progress 0 to 1) |
| Listening for speech (SF7) | `features.voice.isListening` (audio ducks and must not start the engine's input) |
| Star awarded, seal, commendation, unlock | `store.lastResult`, `features.meta.lastAward` |

4. **Per-case sound is data, tagged by the case, mapped by audio.** `CaseMeta.audio` (section 8.2) gives each room a `RoomTone` and each suspect a `VoiceTag`; the diorama gives a `PaletteTheme`. The audio spec today names the observatory's rooms and three suspects directly and hashes unknown suspects (R); it switches to the tags. The game never names an instrument and audio never names a case.
5. The phase 0 renames (`RoomID` becomes a struct, `RevealBeat.archive` becomes `.hidingPlace`, `.home` becomes `.title`) touch names the audio spec reads. The integrator applies them in `Alibi/Audio/` in the same commit, by agreement with AU.
6. Lifecycle: the store's `sceneDidBecomeInactive` and `sceneDidBecomeActive` are observable through `store.isSuspended`; audio suspends and resumes on it. SF7 owns the microphone; audio's session must allow it (AU chooses the category; DEV never touches the session).

---

## 8. Workstreams and contracts

Twelve workstreams, the running audio workstream, and a bug-fix lane. The design goal is that **no two workstreams ever edit the same file**: ownership is by path (8.3), and where one screen or pipeline must host several features, the host calls into stub files that the integrator commits first and the owners fill in (8.2, seams). `docs/specs/README-agents.md` still applies: spec first (`docs/specs/<code>-<name>.md`), own paths only, own derived data (`build/<code>`) and simulator clone (`Alibi-<code>`), no commits, no mention of tools in the repository.

### 8.1 Phase 0 (integrator, before the fan-out)

1. **Q0.** When `docs/QA-REPORT.md` lands, fix its P0 and P1 bugs on the current code, while files still have their current names. `check.sh` green. Tag `v0.2-halley`. If the report has not landed when the contracts are ready, proceed; its bugs then go through lane Q (8.16).
2. **Contracts.** Commit 8.2 verbatim: additions to `Contracts/`, the changed scene contracts with their mechanical renames across `Scene/`, `UI/` and `Audio/`, Halley's JSON regenerated with the new fields. All existing tests pass.
3. **Seams.** Commit every stub named in the seam tables: empty feature models, directors that do nothing, stage plugins that do nothing, slot views that are `EmptyView`, default protocol implementations that return the fallback. The app builds and plays exactly as before. From here, every owner replaces bodies in files only they own.
4. **Ideas.** When `docs/IDEAS.md` lands, the integrator compares it with section 1A. An idea is adopted only if it keeps the house rule, has a kill criterion, and fits behind a seam (a feature model, a director, a plugin, slot views) without editing another owner's files. Adopted ideas get a new workstream code and folder, or replace a weaker SF. Nothing in flight is re-scoped mid-milestone; adopted ideas start at the next one.

CASE and REL touch no existing Swift and **start immediately**, in parallel with phase 0.

### 8.2 Shared contracts (verbatim)

**Case content** (`Contracts/CaseModels.swift`; the generator emits every field, so `Codable` stays synthesized):

```swift
struct CaseMeta: Codable, Sendable, Hashable {
    var order: Int                  // 1-based campaign position; 0 for generated cases
    var revision: Int               // bump when IDs or the solution change; invalidates saves
    var location: String
    var tagline: String             // at most 60 characters
    var difficulty: Int             // 1...5
    var tellAllowed: Bool
    var parQuestions: Int           // total across suspects
    var isTutorial: Bool
    var clockStart: Int             // minutes after midnight that Fact.minute counts from
    var clockEnd: Int
    var audio: CaseAudio
}
struct CaseAudio: Codable, Sendable, Hashable {
    enum RoomTone: String, Codable, Sendable { case hall, study, service, machinery, stage, glass, vault, carriage, outdoors }
    enum VoiceTag: String, Codable, Sendable { case cello, clarinet, vibraphone, oboe, horn, harp, viola, bassoon }
    var rooms: [String: RoomTone]           // RoomID raw value
    var voices: [String: VoiceTag]          // SuspectID raw value
}
enum Temperament: String, Codable, Sendable { case opensToWarmth, yieldsToPressure, steady }
struct Whereabouts: Codable, Sendable, Hashable {
    var who: SuspectID; var room: String    // RoomID raw value
    var from: Int; var to: Int              // minutes, same origin as Fact.minute
}
// Stored properties added to existing types:
//   CaseFile.meta: CaseMeta
//   Persona.temperament: Temperament
//   Evidence.isDecoy: Bool            Evidence.whereabouts: [Whereabouts]
//   Memory.coverPlaces: [Whereabouts] Memory.truthPlaces: [Whereabouts]
//   Fact.room: String?                Fact.who: [SuspectID]
//   Solution.confession: String       Solution.nonConfession: String
// New LiePolicy case (rapport threshold 1...4):
//   case guarded(deflection: String, admission: String, opensAt: Int)
```

**Engine** (owners in 8.3):

```swift
// Engine/Approach.swift (ENG)
enum Approach: String, Codable, Sendable, CaseIterable { case warm, neutral, pressing }
struct RapportChange: Sendable, Hashable { var rapport: Int; var delta: Int; var opened: [MemoryID] }
extension SuspectMind {
    var rapport: Int { get }                                    // 0...4
    func register(_ approach: Approach) -> RapportChange        // once per question, before recall
    func snapshot() -> MindSnapshot
    init(suspect: Suspect, caseFile: CaseFile, restoring snapshot: MindSnapshot)
}
struct MindSnapshot: Codable, Sendable, Hashable {
    var disclosed: [MemoryID]; var servedOrder: [MemoryID]; var presentedText: [String]; var rapport: Int
}
extension GameState { mutating func reopen() }                 // clears the verdict; only after wrongCulprit

// Engine/SolutionPlanner.swift (ENG) — shared by the validator, the Sergeant and the generator
enum PlanStep: Codable, Sendable, Hashable {
    case search(room: String)                                   // an untaken item is there
    case open(container: String, room: String)
    case ask(SuspectID, TopicID)
    case warmUp(SuspectID, Approach)
    case present(Proof, to: SuspectID)
    case pin(SuspectID, MemoryID)
    case accuse
}
enum SolutionPlanner {
    /// Cheapest remaining route to `solved` from this state; empty when ready to accuse; nil when unreachable.
    static func plan(caseFile: CaseFile, state: GameState, minds: [SuspectID: MindSnapshot],
                     evidenceRooms: [EvidenceID: String]) -> [PlanStep]?
    static func cost(of plan: [PlanStep]) -> Int                // questions
    static func chainDepth(of caseFile: CaseFile) -> Int
}

// Engine/Scoring.swift, Engine/Progress.swift, Engine/SaveStore.swift (CORE)
struct CaseModifiers: OptionSet, Codable, Sendable, Hashable {
    let rawValue: Int
    static let noTell = CaseModifiers(rawValue: 1), shortLeash = CaseModifiers(rawValue: 2)
    static let oneShot = CaseModifiers(rawValue: 4), alone = CaseModifiers(rawValue: 8)
}
struct CaseResult: Codable, Sendable, Hashable {
    var caseID: String
    var outcome: Outcome
    var stars: Int                                              // 0...3, section 1.3
    var groupsSatisfied: Int, groupsTotal: Int
    var questionsUsed: Int, parQuestions: Int
    var evidenceFound: Int, evidenceTotal: Int                  // decoys excluded
    var reopened: Bool
    var strongestHint: Int                                      // 0 none, 1 nudge, 2 direction, 3 answer
    var modifiers: CaseModifiers
}
struct PlayRecord: Codable, Sendable, Hashable {                // what a finished or running game carries besides GameState
    var reopened = false; var strongestHint = 0; var sawSolutionAfterWrongCulprit = false
    var modifiers: CaseModifiers = []
}
enum Scoring { static func result(for caseFile: CaseFile, state: GameState, record: PlayRecord) -> CaseResult? }
struct ProgressState: Codable, Sendable, Equatable {
    var schema = 1
    var best: [String: CaseResult] = [:]
    var seals: [String: CaseModifiers] = [:]
    var commendations: Set<String> = []
    var coldCaseStars = 0; var coldCaseStreak = 0; var lastColdCaseDay: String?
    var lastPlayed: String?
    mutating func record(_ result: CaseResult)
    func isUnlocked(_ caseID: String, in catalog: [CaseFile]) -> Bool
    var totalStars: Int { get }
}
struct SavedGame: Codable, Sendable {
    enum Phase: String, Codable, Sendable { case briefing, investigation }
    var schema = 1
    var caseID: String; var caseRevision: Int
    var phase: Phase
    var state: GameState
    var minds: [SuspectID: MindSnapshot]
    var record: PlayRecord
    var featureData: [String: Data]         // one opaque blob per feature model, keyed by GameFeature.saveKey
    var savedAt: Date
}
protocol SaveStoring: Sendable {
    func loadProgress() -> ProgressState                        // never throws; fresh state on any failure
    func saveProgress(_ progress: ProgressState) throws
    func loadGame(caseID: String, revision: Int) -> SavedGame?  // nil, and the file removed, on any mismatch
    func saveGame(_ game: SavedGame) throws
    func deleteGame(caseID: String)
    func resetAll()
}
struct FileSaveStore: SaveStoring { init(directory: URL? = nil) }
final class MemorySaveStore: SaveStoring { init() }

// Engine/Timeline.swift (CLOCK) — pure, notebook in, spans out
struct TimelineSpan: Sendable, Hashable { var place: Whereabouts; var source: UUID; var isClaim: Bool }
struct TimelineConflict: Sendable, Hashable { var a: UUID; var b: UUID; var minute: Int; var who: SuspectID; var explanation: String }
enum Timeline {
    static func spans(notebook: [NotebookEntry], caseFile: CaseFile) -> [TimelineSpan]
    static func conflicts(in spans: [TimelineSpan], caseFile: CaseFile) -> [TimelineConflict]
    static func truth(caseFile: CaseFile) -> [Whereabouts]      // call only after the verdict
}

// Engine/HintEngine.swift (SGT)
enum HintLevel: Int, Codable, Sendable { case nudge = 1, direction, answer }
struct Hint: Codable, Sendable, Hashable { var level: HintLevel; var step: PlanStep; var text: String }
enum HintEngine {
    /// A nudge is worded only from what the player can already see; direction and answer may use the plan.
    static func hint(_ level: HintLevel, plan: [PlanStep], caseFile: CaseFile, state: GameState) -> Hint
}

// Engine/Generator/ (GEN)
struct LocationTemplate: Codable, Sendable { /* roles, room pool, evidence pool, prize pool, name pool, theme */ }
enum CaseSkeleton { static func make(seed: UInt64, template: LocationTemplate) -> CaseFile }   // complete, template prose
enum ProseGuard { static func accepts(_ rewrite: String, replacing original: String, in caseFile: CaseFile) -> Bool }
```

**AI** (`Contracts/AIContracts.swift`). New requirements get default implementations in phase 0, so the existing providers, the scripted path and test doubles compile unchanged:

```swift
protocol ToneReading: Sendable { func approach(of question: String) async -> Approach }     // never throws
protocol Assisting: Sendable {                                                              // the Sergeant
    func phrase(_ hint: Hint, notebook: [String]) async -> String                           // falls back to hint.text
    func recap(notebook: [String]) async -> String
    func confession(by suspect: Suspect, narrative: String, proven: Bool) -> AsyncThrowingStream<String, Error>
}
protocol CaseWriting: Sendable {
    /// One string at a time. Returns `original` when the model is unavailable or the rewrite is rejected.
    func rewrite(_ original: String, kind: ProseKind, facts: [String], voice: String?) async -> String
}
enum ProseKind: String, Sendable { case name, role, personaVoice, claim, evidenceDetail, briefing, narrative }
extension Interrogating {
    /// SF2: one short line restating a claim of this suspect's own. Not pinnable, costs nothing.
    func aside(about claim: ClaimID) -> AsyncThrowingStream<InterrogationEvent, Error>
}
extension AIProvider {
    func makeToneReader() -> any ToneReading
    func makeAssistant(for caseFile: CaseFile) -> any Assisting
    func makeWriter() -> any CaseWriting
}
// PlayerMove.question gains the approach the engine registered:
//   case question(String, approach: Approach)
```

**Scene** (`Scene/Model/SceneContracts.swift`, `Blueprint.swift`; everything not listed is unchanged):

```swift
struct RoomID: RawRepresentable, Hashable, Codable, Sendable { var rawValue: String }   // was an enum
struct WingID: RawRepresentable, Hashable, Codable, Sendable { var rawValue: String }

enum SceneTarget: Hashable, Sendable {
    case room(RoomID), suspect(SuspectID), evidence(EvidenceID), wing(WingID), background
    case container(String)               // something that opens
    case sergeant
    case caseModel(String), coldCaseDrawer   // the cabinet
}
enum RevealBeat: Int, CaseIterable, Sendable { case accused, hidingPlace, prizeFound, restored }
enum PrizeLocation: String, Sendable { case hidden, risingFromHide, onDisplay }          // was LensLocation
enum CameraFocus: Hashable, Sendable {
    case title, overview, lineup, cabinet
    case room(RoomID), suspect(SuspectID), evidence(EvidenceID), container(String)
    case faceToFace(host: SuspectID, visitor: SuspectID)
    case reveal(RevealBeat)
    case replay                           // SF3, wide and slow
}
enum SceneLighting: Hashable, Sendable {
    case title, locked, gala, lineup, judging, clock      // clock: lamps and moon follow snapshot.clockMinute
    case interrogation(SuspectID)
    case reveal(Outcome)
}
struct Ghost: Hashable, Sendable {
    enum Style: Sendable { case claimed, conflict, truth }
    var suspect: SuspectID; var room: RoomID; var style: Style
}
struct SuspectVisual {                    // existing fields, plus:
    var rapport: Int = 0                  // posture only
    var visiting: SuspectID?              // SF2: standing at this host's guest spot
}
struct SceneSnapshot: Hashable, Sendable {
    // existing fields, `lens` renamed:
    var prize: PrizeLocation = .hidden
    var wing: WingID?                     // active wing; nil means the layout's first
    var highlight: SceneTarget?           // tutorial, Sergeant
    var opened: Set<String> = []          // containers standing open
    var ghosts: [Ghost] = []
    var clockMinute: Int?
    var opening: Float = 1                // 0 closed façade ... 1 fully open
    var sergeantIsSpeaking = false
}
struct SceneInput: Sendable {
    enum Phase: Sendable { case title, cabinet, briefing, investigation, verdict }
    // existing fields, plus:
    var tellsEnabled: Bool                // replaces SceneDirector.tellsEnabled
    var activeWing: WingID?
    var revealStopsAfterAccused: Bool
    var features: FeatureSceneInput       // one plain field group per feature model; each owner fills its own
}
enum PaletteTheme: String, CaseIterable, Codable, Sendable { case observatory, sleeper, theatre, glasshouse, auction, cabinet }
enum PaletteColor: String, CaseIterable, Sendable {
    case night, slateDeep, slate, slateLight, plywood, walnut, velvet, lampWarm, moon   // themed slots
    case brass, paper, alarm, skinLight, skinMid, skinDeep                              // global
    case coat1, coat2, coat3, coat4, coat5, coat6, coat7, coat8                         // replace the three named coats
}
enum NodeRole: Hashable, Sendable {
    // existing cases, with: lens -> prize, lensBoxLid removed (it is an opening), domeSlit -> skyGlow, plus:
    case wing(WingID), wingProxy(WingID)
    case opening(String)                  // a lid, drawer or door; open transform in NodeSpec.openTransform
    case facade(left: Bool)
    case ghost(SuspectID)
    case sergeant
}
struct SceneLayout: Hashable, Sendable {
    struct Box: Hashable, Sendable { var center: SIMD3<Float>; var size: SIMD3<Float> }
    var bounds: Box
    var wings: [WingID]; var wingBounds: [WingID: Box]; var wingTitles: [WingID: String]
    var roomOrder: [RoomID]               // replaces RoomID.allCases
    var rooms: [RoomID: Box]; var roomTitles: [RoomID: String]; var roomWing: [RoomID: WingID]
    var suspects: [SuspectID: Box]; var suspectRoom: [SuspectID: RoomID]
    var figureRigs: [SuspectID: FigureRig]
    var guestSpot: [SuspectID: SIMD3<Float>]
    var ghostSpot: [RoomID: [SIMD3<Float>]]               // up to five standing places per room
    var evidence: [EvidenceID: Box]; var evidenceRoom: [EvidenceID: RoomID]
    var evidenceContainer: [EvidenceID: String]           // concealed items only
    var containers: [String: Box]; var containerRoom: [String: RoomID]
    var hidingContainer: String                           // was lensBox
    var prizeHome: Box; var prizeRoom: RoomID             // was displayCase
    var briefingRoom: RoomID
    var sergeant: Box
}
struct SceneBlueprint: Hashable, Sendable { var caseID: String; var theme: PaletteTheme; var root: NodeSpec; var layout: SceneLayout }
extension SceneBlueprint { var stats: Stats { get }; func visibleStats(activeWing: WingID) -> Stats }
extension FigurePose { static func resting(mood: Mood, activity: Activity, rig: FigureRig, rapport: Int, subdued: Bool) -> FigurePose }
```

**Kit** (provided by KIT, consumed by DIO, GEN, UI):

```swift
struct DioramaSpec: Hashable, Sendable {
    var caseID: String
    var plinthTitle: String               // stroke capitals, at most 24
    var theme: PaletteTheme
    var envelope: Envelope                // nodes, façade panels and per-wing proxies, built by the case's own function
    var wings: [WingSpec]                 // 1...2
    var figures: [FigurePlacement]
    var evidence: [EvidencePlacement]
    var prize: PrizeSpec                  // form, home, and the container it is hidden in
    var briefingRoom: RoomID
}
struct Envelope: Hashable, Sendable { var nodes: [NodeSpec]; var facade: [NodeSpec]; var proxies: [WingID: [NodeSpec]] }
struct WingSpec: Hashable, Sendable { var id: WingID; var title: String; var origin: SIMD3<Float>; var columnWidths: [Float]; var storeys: Int; var rooms: [RoomSpec] }
struct RoomSpec: Hashable, Sendable {
    var id: RoomID; var title: String; var column: Int; var storey: Int
    var shell: ShellSpec; var props: [PropPlacement]; var lamp: LampPlacement
    var anchors: [String: SIMD3<Float>]   // "figure", "evidence0"..., "prize", "hide": makes the room a module (SF5)
}
struct PropPlacement: Hashable, Sendable {
    var parts: Parts                      // from a PropBuilder function; Parts becomes Hashable
    var at: SIMD3<Float>; var yawDegrees: Float = 0
    var opening: OpeningSpec?             // id, which sub-part moves, open transform
}
struct FigurePlacement: Hashable, Sendable { var spec: FigureSpec; var room: RoomID; var feet: SIMD3<Float>; var yawDegrees: Float }
struct EvidencePlacement: Hashable, Sendable {
    var id: EvidenceID; var form: EvidenceForm; var room: RoomID; var at: SIMD3<Float>; var yawDegrees: Float = 0
    var concealedIn: String?              // an opening's id
}
enum EvidenceForm: String, CaseIterable, Sendable { case ledger, ticket, memo, clipboard, keyTag, photo, envelope, tool, label, register, tube, displayCase }
struct FigureSpec: Hashable, Sendable {
    enum Build: String, CaseIterable, Sendable { case tall, short, broad, slight, stout }
    enum Hair: String, CaseIterable, Sendable { case bun, flatCap, slick, bob, curls, bald, peakedCap, headscarf }
    enum Accessory: String, CaseIterable, Sendable { case collarAndGlasses, beltAndKeys, shirtAndBowTie, apron, scarf, waistcoat, uniformButtons, shawl }
    enum HandProp: String, CaseIterable, Sendable { case rolledChart, torch, flute, tray, clipboard, wateringCan, gavel, brush, lantern, none }
    var suspect: SuspectID
    var build: Build; var heightScale: Float
    var coat: PaletteColor; var skin: PaletteColor
    var hair: Hair; var accessory: Accessory; var handProp: HandProp; var habit: FigureRig.Habit
}
enum DioramaCatalog { static func spec(for caseID: String) -> DioramaSpec?; static var all: [DioramaSpec] { get } }
enum DioramaBuilder { static func blueprint(for spec: DioramaSpec, caseFile: CaseFile) -> SceneBlueprint }
enum DioramaGenerator { static func spec(for caseFile: CaseFile, seed: UInt64, modules: [RoomSpec]) -> DioramaSpec }   // GEN
enum ShelfBuilder { static func blueprint(catalog: [CaseFile], progress: ProgressState) -> SceneBlueprint }            // UI
enum Palette { static func rgb(_ color: PaletteColor, theme: PaletteTheme) -> SIMD3<Float> }
// SceneStageView(blueprint:snapshot:options:onTap:) keeps its signature. A blueprint with a different caseID is
// swapped in behind a fade; rapid changes coalesce. onDrop is added for SF6:
//   .sceneDropTarget { (entryID: UUID, target: SceneTarget) in ... }
```

**Seams** (stubs committed in phase 0; the right-hand column is who fills each in):

```swift
// UI/Store/GameEvent.swift (CORE)
enum GameEvent: Sendable {
    case caseStarted(CaseFile), caseResumed(CaseFile)
    case willAsk(SuspectID, text: String)
    case didReply(SuspectID, SuspectReply, move: PlayerMove)
    case evidenceTaken(EvidenceID), containerOpened(String), statementPinned(Statement)
    case accusationSubmitted(Accusation), verdictReached(Verdict), caseClosed(CaseResult)
    case phaseChanged, suspended, resumed, memoryWarning
}
@MainActor protocol GameFeature: AnyObject {
    static var saveKey: String { get }
    func handle(_ event: GameEvent, store: GameStore)
    func contribute(to input: inout SceneInput, store: GameStore)
    func encode() -> Data?; func restore(from data: Data?)
}
@MainActor @Observable final class FeatureHub {             // store.features
    let approach: ApproachModel          // INT
    let faceToFace: FaceToFaceModel      // INT
    let clock: ClockModel                // CLOCK
    let sergeant: SergeantModel          // SGT
    let coldCases: ColdCaseModel         // GEN
    let device: DeviceModel              // DEV   (hinge opening, drag in flight)
    let voice: VoiceModel                // DEV
    let meta: MetaModel                  // UI    (seals, commendations, tutorial step)
}

// Scene/Model/Directors/<Feature>Director.swift — pure; SceneDirector calls each in this order after its own work
//   ApproachDirector, FaceToFaceDirector, ClockDirector, SergeantDirector, DeviceDirector, TutorialDirector
//   static func direct(_ input: SceneInput, layout: SceneLayout?, into snapshot: inout SceneSnapshot)

// Scene/Stage/Plugins/<Name>Plugin.swift — the coordinator owns the list and calls every plugin
@MainActor protocol StagePlugin: AnyObject {
    func attach(to scene: StageScene, layout: SceneLayout)   // StageScene: the realized-scene type in Realizer.swift
    func apply(old: SceneSnapshot?, new: SceneSnapshot, options: StageOptions)
    func update(deltaTime: Float)
}
//   OpeningsPlugin (KIT), FigureTravelPlugin (INT), GhostsPlugin (CLOCK), FacadePlugin (DEV), SergeantPlugin (SGT)
```

UI slots. The host file is owned by UI and already calls the slot view; the slot view's file belongs to the feature:

| Slot | Host (UI) | Views |
|---|---|---|
| Composer, leading | `ComposerView` | `VoiceButton` (DEV) |
| Composer, trailing | `ComposerView` | `ToneControl` (INT) |
| Player bubble footer | `MessageBubble` | `ToneTag` (INT) |
| Notebook row actions | `NotebookView` | `ConfrontAction` (INT), `DragHandle` (DEV) |
| Panel tabs | `CasePanel` | `ClockTab` (CLOCK), `SergeantTab` (SGT) |
| HUD | `SceneHUD` | `ClockStrip` (CLOCK), `WingChip` (UI), `CoachBanner` (UI) |
| Results sections | `ResultsView` | `ConfessionSection` (SGT), `ReplaySection` (CLOCK), `SealsSection` (UI) |
| Settings sections | `SettingsView` | `AudioSettingsSection` (AU), `ToneSettings` (INT), `VoiceSettings` (DEV) |
| Cabinet extras | `CaseSelectView` | `ColdCaseDrawer` (GEN) |

**Store, campaign surface** (CORE; the only workstream that edits `GameStore*.swift`):

```swift
struct GameSettings: Codable, Sendable, Equatable { var hints = true; var readMyTone = true; var voiceQuestions = false; var tutorialCompleted = false }
extension GameStore {
    enum Phase { case title, cabinet, briefing, investigation, verdict }     // .home becomes .title
    init(provider: any AIProvider, repository: CaseRepository, saves: any SaveStoring, settings: GameSettings)
    let features: FeatureHub
    private(set) var catalog: [CaseFile] { get }
    private(set) var progress: ProgressState { get }
    var settings: GameSettings { get set }
    private(set) var browsingCaseID: String? { get }
    private(set) var lastResult: CaseResult? { get }
    private(set) var activeWing: WingID? { get }
    private(set) var opened: Set<String> { get }
    private(set) var pendingWrongVerdict: Bool { get }
    private(set) var isSuspended: Bool { get }
    private(set) var saveNotice: String? { get }
    func openCabinet(); func browse(caseID: String); func backToTitle()
    func isUnlocked(_ caseID: String) -> Bool
    func hasSave(_ caseID: String) -> Bool
    func play(caseID: String, resume: Bool, modifiers: CaseModifiers) throws
    func play(generated caseFile: CaseFile, diorama: DioramaSpec)            // SF5
    func continueLastGame() throws
    func saveAndExit()
    func reopenCase(); func showSolution()
    func playNextCase() throws
    func switchWing(_ wing: WingID)
    func open(container: String)
    func send(approach: Approach?)                                           // nil: read the tone
    func confront(_ suspect: SuspectID, with entry: NotebookEntry)           // SF2; forwards to present
    func noteHint(_ level: HintLevel)                                        // SGT reports, CORE records
    func resetProgress()
    func sceneDidBecomeInactive(); func sceneDidBecomeActive(); func handleMemoryWarning()
}
enum AppGate: Sendable, Equatable { case play; case offerScripted(ScriptedReason) }   // was requiresIntelligence
```

### 8.3 Ownership

A path has exactly one owner. Existing files keep their owner for every change to them.

| Code | Workstream | Owns |
|---|---|---|
| **ENG** | Engine rules | Every existing file in `Engine/`; `Engine/Approach.swift`, `Engine/SolutionPlanner.swift`; their tests |
| **CORE** | Campaign and store | `Engine/Scoring.swift`, `Progress.swift`, `SaveStore.swift`; `UI/GameStore*.swift`, `UI/Store/`; `App/`; `Scene/Model/SceneDirector.swift`; `AlibiTests/Core/` |
| **KIT** | Art kit and stage | `Scene/Kit/` (except `Props/<Case>Props.swift` and `Generated/`), `Scene/Stage/` (except `Plugins/` files of others), `Scene/Model/{ShotPlanner,FigurePose,MeshMath}.swift`, `Scene/Dioramas/HalleyLens.swift`, `scripts/shots.sh`, `AlibiTests/Scene/` |
| **DIO** | Dioramas 2 to 5, one sub-task each | `Scene/Dioramas/<Case>.swift`, `Scene/Kit/Props/<Case>Props.swift`, `Scene/Kit/Envelopes/<Case>Envelope.swift`, `AlibiTests/Dioramas/<Case>Tests.swift` |
| **CASE** | Authoring pipeline and cases 2 to 5, one sub-task each | `content/`, `scripts/build_cases.py`, `scripts/guardrail_smoke.sh`, `Resources/Cases/`, `Resources/Walkthroughs/`, `AlibiTests/Catalog/` |
| **UI** | Front of house, two sub-tasks | (a) every existing file under `UI/` except the store; `UI/Title/`, `UI/Cases/`, `UI/Results/`, `UI/Settings/`, `UI/Tutorial/`, `Scene/Model/Directors/TutorialDirector.swift`. (b) `Scene/Shelf/`, `UI/Meta/` (seals, commendations, the case postcard), `Engine/Commendations.swift` |
| **INT** | SF1 Approach, SF2 Face to Face | Every existing file in `AI/Live/` and `AI/Scripted/`; `AI/Live/ToneReader.swift`, `AI/Scripted/ToneHeuristic.swift`; `UI/Approach/`, `UI/FaceToFace/`; the two directors; `Scene/Stage/Plugins/FigureTravelPlugin.swift`; `AlibiTests/Interrogation/` |
| **CLOCK** | SF3 Evening Clock | `Engine/Timeline.swift`, `UI/Clock/`, `ClockDirector.swift`, `GhostsPlugin.swift`, `AlibiTests/Clock/` |
| **SGT** | SF4 Sergeant, SF8 Confession | `Engine/HintEngine.swift`, `AI/Live/Assistant.swift`, `AI/Scripted/ScriptedAssistant.swift`, `UI/Sergeant/`, `SergeantDirector.swift`, `SergeantPlugin.swift`, `AlibiTests/Sergeant/` |
| **GEN** | SF5 Cold Cases | `Engine/Generator/`, `AI/Live/CaseWriter.swift`, `Scene/Kit/Generated/`, `UI/ColdCases/`, `Resources/Templates/`, `AlibiTests/Generator/` |
| **DEV** | SF6 Duo, SF7 Voice | `UI/Duo/`, `Voice/`, `DeviceDirector.swift`, `FacadePlugin.swift`, `AlibiTests/Device/` |
| **REL** | Release readiness | `Config/`, `project.yml`, `App/Info.plist`, `Resources/PrivacyInfo.xcprivacy`, `Resources/Assets.xcassets`, `scripts/{release,screenshots,check}.sh`, `scripts/make_icon.swift`, `scripts/store_lint.py`, `AlibiUITests/ScreenshotTests.swift`, `docs/store/`, `docs/{privacy,support,index}.md`, README |
| AU | Audio (running) | `Alibi/Audio/`, `AlibiTests/Audio/` |
| Q | Bug fixing | `docs/QA-REPORT.md` triage, `AlibiUITests/PlaythroughUITests.swift`; fixes go through the owner of the file |
| Integrator | | `Contracts/`, `Scene/Model/{SceneContracts,Blueprint}.swift`, the seam stubs at creation, `docs/PLAN*.md`, merges |

A workstream that needs a change in a file it does not own files a contract change request in its spec, as today. `check.sh` gains an ownership lint (REL): a commit range may not touch paths of two owners unless it is marked as an integrator commit.

### 8.4 ENG — Engine rules

Guarded memories and rapport in `SuspectMind` (the table in SF1: +1 for the right approach, −1 for the wrong one, floor 0, cap 4; `steady` gains only after one of their stories has broken); `MindSnapshot`; `GameState.reopen`; `SolutionPlanner` (generalising the validator's cost fixpoint into an explicit plan); validator additions in 5.3; modifiers applied to caps.

**Acceptance**: a cover and its admission never appear in one `recall`; guarded text is never served below its threshold; `recall` is identical before and after snapshot and restore; the planner's plan, executed blindly by a test player, solves every bundled case and every one of 500 generated seeds, and its cost equals the validator's; nudge-level planning never needs hidden state; `Engine/` imports only Foundation; coverage at or above 85%.

### 8.5 CORE — Campaign and store

Scoring, progress, saves, the store surface in 8.2, the event bus, feature save blobs, `AppGate`, the base scene director (phases, wing, reveal that stops after beat 1, `opened`).

**Acceptance**: for every walkthrough, stopping after each move, saving, rebuilding the store from disk and finishing gives the same notebook, questions, `recall` results, feature state and `CaseResult` as an uninterrupted run; truncated, wrong-schema and wrong-revision files each give "no save" without throwing; `Scoring` covered row by row for 1.3; unlock, reopen, show-solution and modifiers behave as specified; background during a stream cancels, refunds and saves; every `GameEvent` is emitted exactly once per cause (recorded by a test feature); `GameStore` never references a concrete feature type beyond the hub.

### 8.6 KIT — Art kit and stage

`DioramaSpec`, `DioramaBuilder`, parametric figures, themed palette, evidence forms, openings, wings and proxies, façade support, guest and ghost spots, stage blueprint swap, the plugin host, generic reveal, `ShotPlanner` for wings, two-shots, containers, the cabinet and the replay. Order: spikes S2 and S3, then the Halley port (4.7), then the rest. DIO is blocked only until the port lands.

**Acceptance**: golden test (spec-built Halley within 1 cm of the hand-built layout), then `SceneBuilder.halleyLens` is deleted; `DioramaBudgetTests` pass (both rows in 4.5, six rooms a wing, the wing envelope, proxies, build under 300 ms); every existing `SceneBlueprintTests` invariant holds through the builder; cycling six blueprints three times leaves one diorama root and a constant entity count; plugins are called in a fixed order and a plugin that does nothing changes no pixel in a frozen screenshot; 44 pt tap test for every wing, container and guest spot; no system font, sphere or rounded box in any blueprint; layering greps green.

### 8.7 DIO — Dioramas 2 to 5

Four sub-tasks in parallel after the Halley port, one per case, each in its own three files. Each delivers the spec, its envelope with façade and proxies, its props, its room anchors for SF5, and concealed placements from the table in section 3.

**Acceptance (per diorama)**: budget, invariant, figure-distinctness and theme-contrast tests pass; `scripts/shots.sh --case <id>` contact sheet reviewed against the PLAN-3D 6.2 rubric; **the five title shots are tellable apart as silhouettes at thumbnail size**; every room passes the module test in 4.6.

### 8.8 CASE — Authoring and content

The pipeline in section 5, `meta` and the new fields for Halley, cases 2 to 5 from section 3 with temperaments, guarded memories, whereabouts, confessions and walkthroughs. Four content sub-tasks in parallel once the pipeline and Halley's migration land. Until a case's diorama exists it validates with all evidence discoverable.

**Acceptance**: `build_cases.py --check` passes; `CaseCatalogTests` pass for every case including its row in 2.2; every walkthrough reaches three stars on the scripted path, deterministically; guardrail smoke report per case with zero violations in authored strings, naming the OS build; one person plays each case live without the walkthrough and reaches two stars in under 30 minutes, with notes in the spec.

### 8.9 UI — Front of house

(a) Title, pager, results, settings, pause, tutorial, the gate screen (6.4), layout-driven People and Rooms lists with wings, hosting every slot. (b) The cabinet, seals, commendations, the case postcard (a share-sheet image drawn in code from the diorama's proxy outline, the title, stars and seals; no spoilers).

**Acceptance**: a new player reaches the first question of case 1 using only what the tutorial shows; every screen works split and stacked, at AX5, folded and unfolded mid-screen, and with VoiceOver; Resume, Next Case and lock lines appear exactly when the store says; the cabinet and pager stay in step and the game is fully usable with the cabinet disabled; slot hosts compile and lay out with every slot empty; no `UIScreen`, `UIDevice`, idiom or orientation API.

### 8.10 INT — Approach and Face to Face

Tone reading (model and heuristic), the composer control and tag, rapport in prompts (a one-line demeanour note built from rapport, never from memory text), the labelled evaluation set, staging and the aside for confrontations, figure travel.

**Acceptance**: the SF1 kill-criterion measurement is recorded in the spec; with the reader off the game plays identically using buttons; no prompt contains guarded text below threshold (test over `SuspectPromptBuilder`); the aside may contain only the claim's own terms (`ClaimGuard`); a confrontation costs the host one question and the visitor none; travel never leaves a figure off its floor or inside another's hit volume; every existing live-error test still passes with the new move shape.

### 8.11 CLOCK — The Evening Clock

`Timeline`, the strip and tab, ghosts, lamp and moon by minute, conflict notes, the post-verdict replay.

**Acceptance**: spans and conflicts use only notebook contents (a test with an empty notebook shows nothing; adding entries reveals only what they assert); every authored free conflict in 2.2 is found and no false one is, for every case; a conflict note is added once per pair and is citable like a compared contradiction; `Timeline.truth` is unreachable before a verdict (asserted); ghosts stay inside the budget in 4.6; the replay runs in 20 s, is skippable and cross-fades under Reduce Motion.

### 8.12 SGT — The Sergeant and the Confession

`HintEngine`, Pell's session and voice, the three strengths, recap, the highlight, the confession and non-confession.

**Acceptance**: a nudge never mentions a suspect, room, item or topic the player has not seen (tested against the notebook and visited set); following `answer` hints blindly solves every case; Pell's instructions and prompts never contain memory, fact or solution text before the verdict (test); a rephrasing that adds a term falls back to the template; hint strength reaches the result through `noteHint`; the confession uses only the narrative's entities and falls back to the authored text on any error.

### 8.13 GEN — Cold Cases

Five location templates (from the five settings), `CaseSkeleton`, `ProseGuard`, the writer, `DioramaGenerator`, the drawer, the daily seed and the seven-day shelf. Starts with spike S7.

**Acceptance**: 500 seeds pass `CaseValidator`, the planner, the budget tests and the tap tests in CI; the same seed gives the same skeleton and diorama on every run; every string in a written case either equals its template or passed `ProseGuard`; killing the app at any point during writing leaves a playable case; the SF5 kill-criterion play test is recorded in the spec.

### 8.14 DEV — Duo and voice

Hinge-driven opening and its timed equivalent, drag-to-present from every layout, the desk arrangement when half open, hold-to-talk transcription, permissions.

**Acceptance**: layout still branches on size class only (existing grep, plus: `onHingeChange` appears only in `UI/Duo/`); with no hinge the opening plays once at launch; a drag that ends on a figure calls `present` exactly once and a drag that ends elsewhere calls nothing; nothing interactive is drawn across the fold while half open; the voice button is absent when transcription is unavailable or denied; no permission prompt appears before the first press; no audio buffer is written to disk (test over the `Voice/` API surface).

### 8.15 REL — Release readiness

Everything in section 6. Owns spike S1 with the owner's device, and the ownership lint.

**Acceptance**: every row of 6.2 not marked Owner is satisfied and checked by a script; `release.sh --dry-run` passes from a clean clone with no team ID; the screenshot run produces four correctly sized sets; S1 has a written result.

### 8.16 Lane Q — Bug fixing

`docs/QA-REPORT.md` is the input, with severities (P0 blocks play, P1 wrong behaviour, P2 polish). Q triages each bug to the owner of the file. Before the fan-out, the integrator fixes P0 and P1 directly (8.1). After it, the owner fixes bugs in its paths before its acceptance and adds a regression test where one is possible; `PlaythroughUITests` grows a case per fixed P0. A QA pass on the Duo and an iPhone simulator is repeated at M2, M3 and M4, each producing a dated section in the report. One fifth of every milestone is reserved for Q; a milestone does not exit with an open P0 or P1.

### 8.17 Dependencies and milestones

```
phase 0 ──┬─> ENG ──┬─> CORE ──┬─> UI(a) ──> UI(b)
          │         ├─> INT    ├─> CLOCK
          │         └─> SGT    └─> DEV
          ├─> KIT ──┬─> DIO x4 ──> GEN (diorama half)
          │         └─> plugins of INT, CLOCK, SGT, DEV
          ├─> CASE (pipeline) ──> CASE x4
          ├─> GEN (skeleton half)
          └─> REL                                   AU runs throughout
```

Every arrow is "needs the other's real implementation to finish"; because the seams are stubbed, every workstream can start on day one against the stubs.

| | Contents | Exit |
|---|---|---|
| M0 | Phase 0; spikes S1 to S8 | All existing tests green after renames; spike results written; kill criteria for SF1, SF5, SF7 have their first measurement. |
| M1 | ENG, CORE, KIT (Halley port, swap, plugins), UI (a), signing and manifest | The one-case game on the new rails: title, save and resume, settings, tutorial. First internal TestFlight build `0.9.0` (needs D2). |
| M2 | Case 2 end to end; SF1, SF4 and SF8 on cases 1 and 2; pager, results, stars | Proves both pipelines and the first model features on a second case. QA pass. |
| M3 | Cases 3 and 4; wings; SF2, SF3, SF6; the cabinet | External TestFlight. QA pass. Hardware check of frame rate and S1. |
| M4 | Case 5; SF5, SF7; seals, commendations, postcard; icon, screenshots, metadata, accessibility pass | Kill-criterion decisions made. Content lock. Guardrail reports. QA pass. |
| M5 | Submission `1.0.0` | Checklist row 20. |

---

## 9. Spikes

| # | Question | Owner | If it fails |
|---|---|---|---|
| S1 | With the Games category set, does a live suspect answer on an eligible iPhone (F2)? Free-team device signing is enough to test. | REL | `LSSupportsGameMode = NO`; then Entertainment as primary category. The scripted baseline ships either way. |
| S2 | Cost of swapping a blueprint in a live `RealityView` on device, and whether tearing down 300 entities leaks. | KIT | Keep two diorama roots alive and toggle; the cabinet then opens cases with a longer fade. |
| S3 | Does the 8-point-light limit count disabled lights or lights out of range? | KIT | The wing rule already keeps enabled lights at 7; the Sergeant's lantern becomes emissive only. |
| S4 | Can an XCUITest capture the Duo inner display at 2007 x 2853? | REL | `simctl io screenshot` with the inner display ID. |
| S5 | Live token cost of instructions for the largest case (5 suspects, more entities in `ClaimGuard`). | CASE | Shorten `setting`; the 15% budget is already asserted. |
| S6 | Tone reader: accuracy on the labelled set and added latency per turn (SF1). | INT | Buttons by default. |
| S7 | Writer: seconds per string, rejection rate by `ProseGuard`, and how often the guardrails refuse a rewrite (SF5). | GEN | Rewrite fewer strings (names and personas only); then template prose. |
| S8 | `SpeechTranscriber`: availability without a user-triggered download, latency, and coexistence with the audio engine (SF7). | DEV | Cut SF7. |
| S9 | Does a drop from SwiftUI onto the `RealityView` deliver a point the stage can raycast (SF6)? | DEV | A drag overlay owned by the shell that hit-tests through the existing tap raycast. |
| S10 | Hinge angle updates: rate and smoothness on hardware (SF6). | DEV | Timed animation only. |

---

## 10. Risks and scope

### 10.1 Risks

| Risk | Impact | Mitigation |
|---|---|---|
| The model is unavailable in a game-category app (F2) | No live suspects in the shipped build | S1 first; D1 baseline; category fallback. |
| Rejection for an app that needs Apple Intelligence | Launch delay | D1; review notes; honest description. |
| **Scope: eight signature features on top of a campaign** | Nothing finishes | Every feature sits behind a seam and a kill criterion and can be removed by leaving its stubs empty. The campaign (sections 1 to 6) is shippable with none of them. Cut order in 10.2. |
| Twelve workstreams collide | Merge churn, broken builds | Path ownership with a lint; contracts and stubs first; `GameStore` and each host file have one owner; features talk through events and the hub. |
| Contract generalisation breaks the working game | Regression in the one thing that works | Mechanical renames in one commit with all tests green; Halley golden test before any new diorama. |
| A feature quietly gives the model authority (tone deciding guilt, a hint leaking the solution, a generated case that cannot be solved) | The core promise fails | Each SF states who decides; acceptance tests assert it (no guarded text below threshold, nudges from visible state only, planner solves every seed, `ProseGuard`). |
| An extra model call per turn (tone) slows every question | The game feels sluggish | S6; one generation at a time is preserved; heuristic first, model only when the heuristic is unsure; buttons as fallback. |
| Chained cases are confusing with a small model's vague replies and no tell | Players stall on cases 4 and 5 | Face to Face makes chains visible; the Evening Clock shows what conflicts; the Sergeant unsticks; human play test in CASE's acceptance. |
| Five dioramas look like one diorama repainted | The campaign feels thin | Bespoke envelopes, themes and weather; the thumbnail silhouette rubric. |
| Generated cases are dull or read badly | The headline feature disappoints | Kill criterion with a human bar; template prose is a real fallback, not an error state; one a day sets expectations. |
| Guardrails trip on new themes or on rewritten prose | Refusals in play | Vocabulary rules; smoke test per case; `ProseGuard`; refunds and hints exist. |
| Bigger scenes with ghosts, visitors and a Sergeant drop frames on device | Heat, stutter | Wing culling; budgets as tests; hardware check at M3. Nothing has been measured on hardware (R). |
| Hinge, drag across the fold, speech and frame rate need hardware | Late surprises | S8 to S10 early; every one has a simulator-safe fallback. |
| The audio workstream and the game drift | Wrong music for the moment | The observe-only contract in section 7; tags, not names; renames applied in one commit. |
| Save format changes during development | Lost tester progress | Schema field from day one; feature blobs are optional; progress survives revisions. |
| Store rules move (Duo screenshots, age rating, manifests) | Late surprises | Section 11 links re-read at M4; `store_lint.py` holds the numbers in one place. |

### 10.2 v1.0

Five authored cases (floor: four). Title, the cabinet, results with stars, seals and commendations, save and resume, settings, tutorial in case 1, pause menu. `DioramaSpec` with wings, proxies, openings and themes. Authoring pipeline with three validation layers. All eight signature features, each subject to its kill criterion. Adaptive audio and haptics from AU. Scripted baseline in Release. Icon variants, privacy manifest, metadata, four screenshot sets, privacy and support pages. English only, iPhone and iPhone Duo, free.

**Cut order if time runs out**: (1) SF5 Cold Cases, (2) SF7 Ask out loud, (3) the hinge-driven opening (keep drag-to-present), (4) case 5, (5) the cabinet (the pager remains), (6) the hop in Face to Face (keep the two-shot), (7) the post-verdict replay (keep the clock). **Never cut**: save and resume, the scripted baseline, the validator layers, the privacy manifest, SF1 with buttons, SF3's clock, SF4's nudges.

### 10.3 v1.1 and later

A sixth case (a lighthouse and harbour regatta); the case on your table in AR; Game Center achievements and a cold-case leaderboard; iCloud sync of progress; localisation (limited by the model's languages); iPad and Mac layouts; a layered Icon Composer icon; app preview video; two detectives on one Duo; a case editor with `DioramaSpec` as a file format; sharing a cold case by seed.

### 10.4 Decisions for the owner

| # | Decision | Recommendation |
|---|---|---|
| D1 | Offer the scripted edition in Release when the model is unavailable (reverses PLAN decision 2)? | **Yes.** Apple recommends a baseline, there is no device filter, and it is the only protection against F2. The plan assumes yes; "no" changes one rule in `AppGate`. |
| D2 | Enrol in the paid Apple Developer Program, and when? | Before M1. Nothing in TestFlight or App Store Connect can start without it. |
| D3 | Price. | Free, no purchases, for 1.0. |
| D4 | Wrong accusation: reopen or see the solution (1.3), replacing "always reveal"? | Yes. |
| D5 | App name if "Alibi" is taken. | "Alibi: Pocket Mysteries". |
| D6 | Enable GitHub Pages on `/docs` for the privacy and support URLs. | Yes; or a separate `gh-pages` branch if the plans should not be served. |
| D7 | Accept an expected 9+ to 13+ rating from the alcohol and crime-theme answers, or scrub the gala toast to aim lower? | Accept. |
| D8 | Cases 4 and 5 with the tell forced off, even when Hints is on? | Yes; revisit after the human play test. |
| D9 | Ship Cold Cases (generated text nobody reviewed) in 1.0 if it passes its play test? | Yes, with template prose as the fallback and the report row; it is the feature no competitor without an on-device model can copy. |
| D10 | Add a microphone permission for Ask out loud? | Yes if S8 passes; it is asked on first use only. |
| D11 | A physical iPhone Duo and an Apple Intelligence iPhone for testing. | Needed by M3 for S1, S10 and frame rate; three features fall back to their simulator-safe form without them. |
| D12 | Amend the PLAN rule "no behaviour depends on hinge angle" to allow cosmetic motion. | Yes. |

---

## 11. Sources (read 2026-12-16)

- Screenshot specifications: https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications
- Required device capabilities: https://developer.apple.com/support/required-device-capabilities/
- Forum, distribution strategy for apps that require Foundation Models: https://developer.apple.com/forums/thread/836810
- Forum, restricting installation to Apple Intelligence devices, Game Mode, and the game-classification report: https://developer.apple.com/forums/thread/797023
- Age rating values and definitions: https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions
- Describing use of required reason API: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api

Not verified and flagged above as assumptions: the exact age rating App Store Connect will compute; whether "Alibi" is available as an app name; device cost of diorama swaps; the art-days estimate; par values; the behaviour behind F2 on iOS 27.

## Product owner decisions (2026-12-16)

- **D1: No.** Release builds keep **requiring Apple Intelligence** (the earlier decision stands). Ineligible or disabled devices get `RequiresIntelligenceView`; the scripted edition stays DEBUG/tests only. REL must make the gate excellent: a clear, attractive explanation, a link to Settings, automatic continue once the model is ready, App Store description and App Review notes that state the requirement plainly, and a review-notes section explaining how to test.
- **D2:** The owner will enrol in the paid Apple Developer Program; until then signing uses the free team locally.
- **D3: Free**, no purchases.
- **D4:** Accept reopen / show solution (default).
- **D5:** Fallback name "Alibi: Pocket Mysteries" (default).
- **D6:** GitHub Pages on `/docs`: pending owner action.
- **D7:** Accept 9+ to 13+ (default).
- **D8:** Tell forced off on cases 4–5 (default).
- **D9: Ship Cold Cases in 1.0 if it passes its play test.**
- **D10: Yes, voice questions in 1.0, opt-in** (off by default; microphone and speech permission requested only when enabled in Settings).
- **D11:** Hardware checks: pending owner.
- **D12:** Cosmetic hinge motion allowed (default).
- **D13: Regular iPhones are first-class.** The owner's device is an iPhone 16 Pro Max; it is a required test device for every milestone (portrait and landscape), alongside iPhone Duo and a small phone. The App Store screenshot set must include 6.9" (1320 x 2868) captured on 16/17 Pro Max.
- **D14: Regular iPhones are portrait only;** the iPhone Duo keeps all orientations (detected by its hinge at runtime). No landscape screenshots for regular iPhones.
