# Nemesis: recurring characters and memory

## Pitch

The detective has a past. Every case you close goes into a file that the game keeps between launches:
who you accused, whose lies you broke, who you never bothered to question, and who walked free.
Two characters return in every case. Inspector Odile Marsh, a county police rival, keeps score and
tells you what she thinks of each verdict. Lowell Crane, a fixer, turns up afterwards to tidy away
whatever you left behind, and makes sure you know you owe him. Suspects you have met before remember
you too: the guest you wrongly accused last time greets you with that when you walk back in.

## How it works

Engine truth stays in charge. The model only writes the wording, and only from facts the game stored.

1. **Recording** (`Features/Nemesis/Model/CaseRecordBuilder.swift`). When a verdict lands,
   `CaseRecordBuilder` reads the case file, the engine's transcripts and notebook, the accusation and
   the outcome `VerdictRules` decided, and writes a `CaseRecord`: outcome, accused and culprit, lies
   broken out of the case's total, clues found, and a `SuspectTreatment` per suspect. Each treatment
   comes from fixed rules, in priority order: caught, wrongly accused, escaped, cracked (a lie broken),
   grilled (two or more presentations, or 70% of their questions), ignored, questioned.
2. **Profile** (`DetectiveProfile.swift`, `ProfileStorage.swift`). Records are appended to a
   `DetectiveProfile` (capped at 40) saved as JSON in `Application Support/Alibi/detective-profile.json`.
   The profile derives solved and wrong counts, the current solved streak and the rival's standing
   (contemptuous, needling, wary, grudging respect) from the last five verdicts.
3. **Planning** (`CallbackPlanner.swift`). For each place a callback appears, the planner picks the
   speaker and renders the facts they may use from the profile, plus a scripted fallback line and the
   list of names the line may contain:
   - the rival's note on the title card (`dossier`),
   - a line from each returning suspect on the briefing (`arrival`), keyed by suspect ID so a character
     who shows up in any later case file is recognised,
   - the rival's comment and the fixer's word after the verdict (`rival`, `fixer`), plus a
     deterministic "what became of them" line per suspect.
4. **Writing** (`AI/Live/Nemesis/`). In live mode `LiveCallbackWriter` asks the on-device model for a
   single line (a `@Generable` `CallbackLineDraft`) with the speaker's voice in the instructions and only
   the facts in the prompt. In scripted mode, or when the model fails, the scripted fallback is used.
5. **Guarding** (`CallbackGuard.swift`). A model line is accepted only if it is non-empty, at most 280
   characters, stays in character, names no character outside the request's allowed names, and quotes
   no number (digits or "two" to "ten") that the facts do not contain. The writer tries twice, then
   falls back.
6. **Showing** (`Features/Nemesis/UI/`). `NemesisModel` owns the profile and the written lines.
   `.nemesis(store)` at the app root creates it, puts it in the environment, and records each verdict
   once. Rival and fixer lines are saved with their record, so the next title card can quote the fixer's
   last word. Three slot views draw the feature and draw nothing when it is off:
   `NemesisDossierSlot` (title card), `NemesisArrivalsSlot` (briefing), `NemesisEpilogueSlot` (verdict).
   While a line is being written, the scripted line shows as a redacted placeholder. Returning suspects
   pick between two scripted lines by their ID, and an old false accusation overrides whatever happened
   since ("I keep count, detective").

Layering: the model and planner use Foundation only. FoundationModels is imported only in
`AI/Live/Nemesis/LiveCallbackDriver.swift`. Nothing in `Contracts/` or `Scene/` changed.

Shared files touched, one line each: `App/AlibiApp.swift` (`.nemesis(environment.store)`),
`UI/Home/HomeView.swift`, `UI/Home/BriefingView.swift` and `UI/Accusation/VerdictView.swift` (the slots).

## How to try it

- Play a case to the verdict. The epilogue appears under the grades. Tap Play Again: the title card
  now shows Marsh's file on you, and opening the case shows every suspect remembering you.
- Launch arguments:
  - `-AlibiFeaturenemesis NO` turns the feature off (on by default).
  - `-AlibiNemesisReset YES` forgets every past case at launch.
  - `-AlibiNemesisSeed YES` (Debug builds) loads two sample past nights (one wrong accusation, one
    solved) so the callbacks show on the first launch.
  - `-AlibiNemesisGallery YES` (Debug builds) opens a sheet with all three surfaces at once, for
    screenshots. With `-AlibiAutoplay verdict -AlibiForceLayout split` it shows the epilogue, the
    arrivals and the rival's file for a fresh verdict.
  - Combine with `-AlibiForceScripted YES` for the scripted lines, and `-AlibiAutoplay briefing` or
    `-AlibiAutoplay verdict` to jump to the briefing or the epilogue.
- Tests: `AlibiTests/Nemesis/NemesisTests.swift` (records from a real scripted playthrough, treatment
  rules, standing, planner facts, the guard, the live writer's retry and fallback with a stub driver,
  file storage, and once-per-verdict recording).

## Limitations

- The game ships one case, so "returning characters" are the same three suspects on a replay. The memory
  is keyed by suspect ID, so it carries over to any future case that reuses a character's ID.
- On the title card floating over the scene (compact width) the rival's file is shortened to one row
  (monogram, record and the quote) so the Open Case button stays on screen.
- Callbacks are flavour: they do not change how suspects answer questions. Feeding the treatment into the
  suspect's instructions would be the natural next step, but it touches the interrogation prompt.
- The guard checks names and numbers, not every claim. A model line can still say something vague that
  the facts do not support (for example a feeling), though it cannot name someone or count something new.
- There is no screen to view or clear the full history yet; `-AlibiNemesisReset YES` is the only reset.
- Live lines were exercised through a stub driver in tests; on a device the model writes them, which was
  not verified in this prototype (the simulator runs scripted).
