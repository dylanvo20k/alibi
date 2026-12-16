# Daily case

## Pitch

A fresh, small mystery every day at Pinecrest Observatory. Each date gives a different case: a different
object missing from the Dome Room display case, a different person behind it, a different reason, and
different stories to break. Everyone who plays on the same day gets the same case, so it can be compared.
The engine proves every case can be solved before it is offered, and keeps a streak of days solved.

## How it works

Everything lives in `Alibi/Features/DailyCase/` (pure Foundation, except the SwiftUI card), plus one live
model file in `Alibi/AI/Live/`.

- **Seed** (`DailyCaseSeed.swift`). `DailyCaseDay` is the player's local calendar day. Its string
  ("2026-12-16") is hashed with FNV-1a into a SplitMix64 generator, so a day gives the same case on every
  device and every launch.
- **Grammar** (`DailyCaseGrammar.swift`). Pools of names, roles, personas, events, objects, motives, errands
  and alibis. The three diorama figures are fixed *slots* with a look that fits their kind of character
  (senior staff, the keyholder, a guest); any slot can be the culprit.
- **Plot and lie chains** (`DailyCaseGenerator.swift`). A day picks a culprit, a witness and a red herring.
  The skeleton is always the same, so it fits the diorama: the object leaves the Dome Room display case
  after the 8:30 toast and ends up in the archive's star-chart box.
  - The culprit claims to have been in the gift shop. The till log or the witness's truthful sighting
    breaks that story.
  - Means is the master key. If the keyholder is innocent, he holds back that he lent the key until the key
    log is shown; his admission then breaks the culprit's "never touched the key" story. If the keyholder did
    it, the key log breaks his own story.
  - Either key admission unlocks where the object is hidden.
  - The red herring sneaked up to the Dome Room for an innocent errand and covers it up; the coat-check
    ticket or the witness's stairs sighting breaks that.
  - Motive is one of four (sale, loan abroad, bank vault, rival study), with a matching document in the
    archive and lines for all three suspects.
  - Solving needs two of motive, means and opportunity, and at least one must come from a statement,
    so collecting the props alone never solves the case (tested).
- **Validation.** `validDraft(for:)` runs the engine's `CaseValidator` (vocabulary, references,
  reachability and the 10-question budget) with all props treated as findable in the scene, trying up to
  8 salts. A day that fails every salt is not offered. Tests validate every day of a year.
- **Diorama reuse.** Cases use the suspect ids `vance`, `park`, `bell` and the five Halley evidence ids, so
  `SceneBuilder.halleyLens(caseFile:)` places the same figures and props; names, roles, titles and details
  are re-dressed. The reveal caption names the day's object.
- **Model flavor only** (`DailyCaseFlavor.swift`, `AI/Live/LiveDailyFlavorWriter.swift`). In live mode the
  on-device model writes a one-sentence teaser and a voice description per suspect. It only sees the event,
  the object and the names and roles, never the culprit or the stories. Each line is checked (length,
  banned words, no clock times, no other suspects' names, no clue titles, no words such as "culprit" or
  "hid"), and the dressed case must pass `CaseValidator` again; otherwise the template text stays.
  Scripted mode uses the template text.
- **Log and streak** (`DailyCaseLog.swift`). The first verdict of each day is stored in `UserDefaults`.
  The streak counts consecutive solved days ending today, or yesterday while today is unplayed.

Shared files touched (small, additive): `UI/Home/HomeView.swift` (shows the card), `UI/RootView.swift`
(attaches the verdict recorder), `UI/Shell/RevealPanel.swift` (object name in the reveal caption).

## How to try it

The card is on the Home screen, above the Halley Lens.

- `-AlibiFeaturedailycase NO` hides it (on by default).
- `-AlibiDailyCaseDay 2027-01-02` plays another day's case (debug builds).
- `-AlibiDailyCaseOpen YES` opens the daily case straight away (debug builds).
- `-AlibiForceScripted YES` plays it with the scripted suspects.

Tests: `AlibiTests/DailyCaseTests.swift`.

## Limitations

- One skeleton: the object always ends up in the archive star-chart box, the alibi is always the gift
  shop, and the timeline is fixed. Variety comes from who, why, what and the wording, not from the
  shape of the deduction. More skeletons (a different hiding room, a different means) would need more
  props and reveal beats in the scene.
- The 3D object in the reveal is always the brass lens model, whatever the day's object is called.
- The room names and figures are fixed; only text is re-dressed.
- `ShellAutoplay` still plays the Halley case only.
- Live flavor needs Apple Intelligence; it has a 12 second timeout and is skipped silently on failure.
