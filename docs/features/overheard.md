# Overheard conversations

## Pitch

Leave two suspects alone in neighbouring rooms and they start whispering to each other. Tap the ear chip
over the diorama and listen in: the caretaker mutters that he saw the collector on the east stairs, and
the collector says he never went near them. Note the line, show it to the right person, and a story
breaks. You still have to earn every confession. The two only ever say what they would tell you
themselves.

## How it works

Layers follow PLAN section 3 and PLAN-3D section 5.

| Piece | Folder | Role |
|---|---|---|
| `OverheardPlanner`, models, `Eavesdropping` protocol | `Engine/Overheard/` (Foundation only) | Decides when a pair talks, what about, and exactly which claims each speaker may use. |
| `RoomAdjacency` | `Scene/Model/` (Foundation, simd) | Works out which rooms share a wall or floor from the layout's room interiors, then which suspects stand in neighbouring rooms. |
| `OverheardStaging` | `Scene/Model/` | Pure overlay on the director's snapshot: the speaker talks (talk pulse from streamed words), the partner listens, the camera looks into the speaker's room. |
| `OverheardDialogue`, `OverheardPromptBuilder` | `AI/Live/Overheard/` (no FoundationModels import) | Two sessions in dialogue through the existing `SessionDriving` seam, each line checked by `ClaimGuard`. |
| `LiveOverheard` | `AI/Live/Overheard/` | The only new file importing FoundationModels: builds `LiveSessionDriver`s over `SystemLanguageModel`. |
| `ScriptedOverheard` | `AI/Scripted/` | Reads the engine's lines word by word; the deterministic path and the test double. |
| `OverheardDesk`, chip and sheet | `UI/Overheard/` | Holds what was heard, runs one conversation at a time, notes lines into the notebook. |

### When a pair talks

- Pairs come from the diorama: Dr. Vance (Dome Room) sits over Marcus Bell (reception); Theo Park (key
  nook) is beside him. The Dome Room and the key nook only meet at a corner, so Vance and Park never talk.
- A pair talks once the detective has had 2 counted replies from *other* suspects since the pair last
  talked. Questioning Park lets Vance and Bell talk; questioning Vance lets Park and Bell talk;
  questioning Bell keeps everyone apart. Refunded replies do not count, and a pair never talks while one
  of them is the suspect selected for questioning.
- At most 2 conversations per pair, each on a topic both have a memory on and have not discussed yet.
  Topics with more stories the player has not heard come first. The speaker with something new opens.
- Overhearing is free (no question is spent), but it has to be earned by spending questions elsewhere.

### What they may say (the engine still owns the truth)

- Each line's claims are the speaker's own memory on the topic, rendered through `Memory.claim(of:disclosed:)`
  with disclosure read from that suspect's `SuspectMind` (`isDisclosed`). A cover stays a cover; an
  admission appears only after the detective has already broken it. The planner never mutates a mind.
- Each session's instructions are the same shape as an interview's: role frame, public setting, persona,
  who they are talking to, and the rules. No memories, facts or other suspects' knowledge.
- Each per-line prompt has a "What you remember" block with only that line's claims, then the partner's
  last line (sanitized, capped) or "Bring up <topic> with <name>". The closing beat has no claims and is
  told to react without adding facts.
- `ClaimGuard` checks every line: times and case entities must appear in the setting, the two names and
  roles, this line's claims, or lines already spoken aloud. A failure regenerates once with a strict line,
  then falls back to the engine's verbatim text. Any model error falls back the same way.
- Lines carry the engine's claim IDs, not anything parsed from model text, so a noted line is a normal
  notebook `Statement`: it can be presented, compared and cited in the accusation exactly like a pinned
  interview reply.

### Concurrency and scene

- One generation at a time: a conversation claims `GameStore.generations` (`UI/GenerationLane.swift`)
  for its whole run, and can only claim it while no suspect is answering and the judge is idle. A new
  question, a comparison or an accusation preempts it: the conversation stops and what was heard stays in
  the log. The chip is also disabled while a suspect answers or the judge works, and the sheet is modal.
  Dismissing the sheet cancels the conversation.
- `StageHost` chains the snapshot: the director, then overheard staging (`store.stagedSceneSnapshot`),
  then the rewind override. Opening the rewind closes the overheard sheet, so a conversation is never
  acted out under the rewind. The cue only exists during the investigation, so the evening replay after
  the verdict never meets one. No scene contract changed.

## How to try it

The feature is on by default. `-AlibiFeatureoverheard NO` turns it off.

```sh
xcodegen generate
# Scripted suspects, deterministic:
xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES -AlibiFeatureoverheard YES
```

1. Begin the case, tap Theo Park and ask him two questions.
2. The chip "Marcus and Imogen are whispering" appears at the top left of the scene. Tap it.
3. Watch the figures take turns in the diorama while the lines stream in the sheet. Tap "Note it" on any
   line marked NEW LEAD.
4. Question Dr. Vance twice to let Park and Bell talk. Once you have heard their other stories, they turn
   to the stairs: note Park's line and present it to Bell.

For a hands-off look, `-AlibiAutoplay breakVance -AlibiOverheardAutolisten YES` (debug builds) plays the
opening, then opens the waiting Park and Bell conversation.

Tests: `AlibiTests/Overheard/OverheardTests.swift` (adjacency, planner timing and topic choice, claim
scoping, dialogue with fake sessions including guard and error fallbacks, staging, store flow from cue to
a broken story).

## Shared files touched (all additive)

- `Engine/GameState.swift`: `note(_ statement:)` adds a statement heard outside an interview.
- `UI/GameStore.swift`: `minds` readable (`private(set)`, read only by the desk), `var overheard:
  OverheardDesk?`, reset on start and restart, `noteOverheard(_:)`, and the `generations` lane that turns
  and the judge preempt.
- `App/AppEnvironment.swift`: attaches the desk (live dialogue or scripted) when the flag is on.
- `UI/Shell/SceneHUD.swift` (chip), `UI/Shell/PanelHost.swift` (sheet), `UI/Shell/StageHost.swift`
  (staged snapshot): one line each.

## Limitations

- Live dialogue is untested on device here; the simulator runs scripted. It costs up to 3 extra
  generations per conversation and opens two fresh sessions each time (they are small: no tools, no
  history beyond the conversation).
- Balance: a conversation can hand over truthful proofs for free. Not yet playtested; once the game
  has a par, consider counting a listen against it.
- The scripted closing lines are generic and shared by all suspects.
- Conversation topics are limited to topics both suspects have a memory on, so a pair cannot discuss a
  third person's story unless it is in one of their own memories.
- Overheard lines show in the notebook as "<name> said", the same as interview pins.
- Adjacency is computed from room interiors and would need tuning if the diorama's walls get thicker
  than half a metre.
