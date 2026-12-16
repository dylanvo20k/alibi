# Deduction crafting

## Pitch

Pick two things from your notebook that only make sense together, and work something out: "Dr. Vance could
not have been counting the till after the toast: the gift shop closed at 8:20." The deduction goes on a card
in the notebook. You can present it to a suspect, and cite it in your accusation, where it counts toward
motive, means or opportunity.

## How it works

**The engine decides; the model only phrases.**

- `Alibi/Resources/Deductions/halley-lens.deductions.json` is a sidecar file beside the case (the case
  contract stays as it is). Each authored deduction has two **slots**, each a list of `Proof`s (evidence or
  claim IDs), a title, a canonical sentence, the proof groups it `supports`, and the suspect it is `about`.
- `DeductionCrafter` (Engine, Foundation only) checks a pair of notebook items: an item fills a slot when
  any of its proofs is in that slot, in either order. Evidence and pinned statements can be combined;
  contradictions and other conclusions cannot. Outcomes: `formed`, `alreadyKnown`, `nothing(warm:)` (warm
  when one of the items belongs to some deduction not yet formed, so the player gets a nudge) and `invalid`.
- `DeductionValidator` checks a book against its case: known evidence, claims the engine can actually serve
  (`<memory>/<kind>` for each policy), two non-overlapping slots, unique IDs. A test runs it on the shipped
  book.
- Phrasing: `DeductionPhrasing` is a protocol in Engine. Scripted play uses the authored sentence.
  Live play uses `LiveDeductionPhraser` (AI/Live, the only file that imports FoundationModels for this
  feature): a fresh session, greedy sampling, 80 tokens, asked to reword the conclusion in the detective's
  voice. `DeductionPhraseGuard` accepts the wording only if it keeps every clock time and proper name of
  the authored sentence, adds no new time, and is one short line; otherwise the authored sentence is used.
- Presenting a deduction presents one of the proofs it was built from (the one the suspect's memories react
  to, using the store's existing `preferredProof`), with the deduction's sentence as the detective's remark.
  So presenting "The till alibi fails" to Vance breaks her gift shop story exactly as the till log would.
- Citing: a deduction travels in `Accusation.cited` as a note entry (`.contradiction(a:b:explanation:)`
  with the deduction's ID and text), so both judges read it without a contract change. `GameStore.accuse`
  passes the rules result through `DeductionRules.augment`, which adds the deduction's groups and
  recomputes the outcome. A deduction never rescues the wrong culprit.

The Halley case ships seven deductions: four prove something (the till alibi for opportunity, Vance
holding the key for means, the sale for motive, and Vance alone with the key for means and opportunity),
and three are leads with no proof value that are still worth presenting (the key window, and two that
expose or clear Marcus Bell).

### Files

- `Alibi/Engine/Deduction/` models, crafter, rules, validator, catalog and phrasing guard
- `Alibi/AI/Live/LiveDeductionPhraser.swift` model phrasing and the per-mode phraser factory
- `Alibi/UI/Deduction/` store extension and feature flag, notebook section and card, craft sheet,
  debug demo
- `Alibi/Resources/Deductions/halley-lens.deductions.json`
- `AlibiTests/Deduction/DeductionTests.swift`

Edits to shared files (small and additive): `GameStore.swift` (one stored property, reset in `start` and
`restart`, `present(_:title:comment:)`, and the rules hook in `accuse`), `GameStore+Lookup.swift`
(title and icon for a cited deduction), `NotebookView.swift` (inserts the section),
`AccusationSheet.swift` (lists deductions alongside notebook items). Nothing in `Contracts/` or
`Scene/Model/` changed.

## How to try it

On by default. Turn it off with `-AlibiFeaturedeductioncraft NO`.

1. Run with `-AlibiForceScripted YES`. Start the case, take the till log, ask Dr. Vance where she was after
   the toast, and pin her reply.
2. Open the notebook. Under **Deductions**, tap **Connect Two Clues**, pick the till log and her
   statement, and tap **Connect**.
3. With Vance selected, touch and hold the new card and choose **Present to Dr. Imogen Vance**.
4. Accuse Vance citing the deduction and the board sale memo: the verdict is solved (opportunity from the
   deduction, motive from the memo).

Screenshot shortcut (Debug builds only): `-AlibiAutoplay notebook -AlibiDeductionDemo 3` forms up to three
deductions from the autoplayed notebook; add `-AlibiDeductionDemoSheet YES` to open the craft sheet.

## Limitations

- Deductions are kept on `GameStore`, not in `GameState`, because `NotebookEntry` is a frozen contract.
  They are not part of any future save file until the contract grows a deduction case.
- A cited deduction reaches the live judge labelled as a "Noted conflict", because it borrows the
  contradiction entry shape. The verdict text may call it that.
- The authored sentence is fixed per deduction, so it can mention a detail from the other accepted
  ingredient of the same slot (each slot was kept to items that share the facts the sentence states).
- Deductions do not combine with other deductions or with contradiction notes; there is no chaining.
- The "n of 7" counter tells the player how many deductions exist; some playtesters may prefer not to know.
- Live phrasing was not exercised on a device in this prototype (the simulator runs scripted); the guard
  and the fallback are unit tested.
