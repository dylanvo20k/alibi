# Pressure and rapport

## Pitch

How you ask matters. Lean on a suspect and they clam up: answers turn clipped and reluctant, and the figure in the diorama folds its arms or fidgets. Be courteous and they warm up and chat. A meter above every interview shows the pressure and rapport you have built and how your last question came across. The facts a suspect gives you never change with the tone; only the way they say them does.

## How it works

Everything lives in `Alibi/Features/Pressure/` except the model call, which sits in `Alibi/AI/Live/` with the rest of the FoundationModels code.

- **Tone reading.** Each question (and each comment attached to a presentation) is read as `friendly`, `neutral`, `accusatory` or `threatening`.
  - Live edition: `LiveToneClassifier` runs the keyword reader first and asks the on-device model only when the keywords hear nothing (neutral). The model returns a `@Generable` `ToneReading` from a fresh session with greedy sampling and a 24-token cap. If it fails, is refused, or does not answer within 800 ms (`LiveToneClassifier.defaultTimeLimit`), the keyword reading stands. The read runs inside the foreground turn, after background work on the generation lane has been preempted, so it never overlaps another generation.
  - Scripted edition and tests: `HeuristicToneClassifier`, a phrase list (polite words, accusations, threats) plus a shouting check (repeated `!`, words in capitals).
  - The provider supplies the classifier through the `ToneClassifierProviding` protocol, so `AIProvider` is unchanged.
- **Temper.** `PressureLedger` keeps a `Temper` (pressure 0-100, rapport 0-100, last tone) per suspect. Friendly questions cool pressure and build rapport; neutral ones cool slowly; accusations and threats raise pressure and cost rapport. Presenting evidence adds pressure, more when it breaks a story. Values are in `PressureTuning`.
- **Stance.** The temper maps to a stance: `cornered` (pressure 70+), `guarded` (40+), `chatty` (rapport 45+, pressure low) or `steady`.
- **Turn flow.** In `GameStore.run`, before a move is sent, `PressureTracker.read` classifies the tone and projects the stance; `begin` hands it to the interrogator (`StanceReceiving.setStance`). The ledger is updated in `commit` only when the reply lands, so cancelled turns leave no trace.
- **Voice.**
  - Live: `SuspectPromptBuilder` adds one line of direction to the per-turn prompt (for example "Answer in one short, reluctant sentence with only what you remember"). Steady adds nothing, so prompts are byte for byte what they were.
  - Scripted: `PressureVoice` wraps the engine's claim text: chatty keeps the persona opener and adds a warm closing line, guarded drops the opener for a curt lead ("Fine."), cornered adds a lead and a closing brush-off. Steady is byte for byte the old reply.
- **Posture.** `PressurePosture` maps guarded to the evasive pose and cornered to the nervous pose, applied on top of the scene director's snapshot in `GameStore.sceneSnapshot`. It only replaces the calm mood, so the director's own tells (nervous, caught) always win.
- **Score.** The adaptive music reads suspect moods from the same `sceneSnapshot`, so a guarded or cornered suspect also raises interrogation intensity in `AudioCueMapper` with no audio code changed. A test pins this.
- **Meter.** `PressureMeter` sits above the interview: the stance with an icon, a "Heard as" chip for the last tone, and two ten-segment gauges for pressure and rapport. Before the first question it shows a one-line hint.

**The engine still owns disclosure.** The stance never reaches `SuspectMind`. Claims are recalled and served exactly as before, and `ClaimGuard` still checks live replies. Tests check that every stance serves the same claim IDs for the same question, with the claim text intact.

## How to try it

The feature is on by default. To turn it off: `-AlibiFeaturepressure NO`.

- Play normally and ask the same suspect "You're lying, admit it." twice, then something kind.
- Debug builds can play a scripted interview hands-free:

```sh
xcrun simctl launch <udid> com.dylanvo20k.alibi -AlibiForceScripted YES -AlibiAutoplay searchAll -AlibiPressureDemo press
# or: -AlibiPressureDemo charm
```

- Tests: `AlibiTests/PressureTests.swift`, which covers tone reading, ledger rules, voices, prompt direction, posture, unchanged disclosure, and the store integration.

## Files touched outside the feature folder

- `Alibi/AI/Live/LiveToneClassifier.swift`: new. The `@Generable` tone schema and the model call.
- `Alibi/AI/Live/LiveInterrogator.swift`, `SuspectPromptBuilder.swift`, `Alibi/AI/Scripted/ScriptedInterrogator.swift`: a stored stance, `setStance`, and the stance passed to prompt or text composition.
- `Alibi/UI/GameStore.swift`: a `pressure` tracker, reset on start and restart, and the tone read before each move. `GameStore+Scene.swift` applies the posture.
- `Alibi/UI/Investigation/InterrogationView.swift`: the meter as a top inset. `Alibi/UI/Shell/GameShellView.swift`: the debug demo hook.

## Limitations

- Tone has no effect on what is disclosed, so pressure has no mechanical payoff yet; it is pure flavour plus feedback. A later version could let rapport unlock withheld memories through authored case data, so the engine stays in charge.
- The scripted voices use a small generic pool of lines, not per-persona lines. Authored lines per suspect in the case JSON would read better.
- On a neutral-sounding question the live classifier adds up to 800 ms before the reply starts streaming, covered by the thinking indicator; a question the keywords already read costs nothing. Cut the feature if the device pass still shows slow replies. A threatening question can trip the model's guardrails; the keyword reader then decides.
- The keyword reader is English-only and misses sarcasm.
- A chatty live suspect is asked for extra colour, so `ClaimGuard` may reject an invented detail more often and fall back to a strict retry.
- Pressure is not saved; it resets with the case (game state is not persisted yet either).
