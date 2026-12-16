# The morning paper

## Pitch

The case ends, and the next morning it is on the front page. After the verdict, a "Read the Morning Paper" button opens a broadsheet about how your case turned out: masthead, dateline, headline, deck, byline, a two-column story that opens with bold capitals, a real quote that came out under questioning, and the judge's grades in a small box. Solve it and the paper names the culprit. Accuse the wrong person and the headline says they were cleared while the real culprit is still free. You can share the page as an image.

## How it works

The engine stays in charge of what the paper knows. The model only writes the wording.

- `Alibi/Features/Headline/FrontPage.swift` (Foundation only)
  - `HeadlineBrief` is built from the `CaseFile`, the `Verdict`, the accused and the lies the player broke. It holds the outcome, the accused, the public account of the evening (the briefing without its instructions to the player, put in the past tense), and the motive and method only when the case was solved. For a wrong accusation the real culprit's name and their broken lies are left out entirely, so the paper cannot give the answer away. `factLines` are the only facts that reach the prompt.
  - `FrontPageGuard` checks the copy before it is printed: it tidies whitespace and stray quotes, enforces length limits, rejects the hidden culprit's name (also in capitals), rejects a suspect's name in the invented byline, requires the accused's surname near the top, rejects clock times that are not in the facts, and rejects words like "confessed" or "convicted" unless the case was solved.
  - `TemplateFrontPageWriter` writes a front page for each outcome from the same brief. It is used in scripted mode and whenever the live copy fails the guard or the model errors. Tests check that every template output passes the guard.
  - The pull quote, the findings box, the masthead, the dateline and the outcome stamp come from engine data, never from the model.
- `Alibi/AI/Live/LiveFrontPageWriter.swift`: a `@Generable FrontPageDraft` (headline, deck, byline, lead, follow) written in one fresh `LanguageModelSession` with no tools. The instructions say to report only the given facts. Its output goes through `FrontPageGuard`, and anything rejected falls back to the template. `HeadlineFeature.writer(for:caseFile:)` chooses the live or the template writer from the game's `AIMode`.
- `Alibi/UI/Headline/BroadsheetView.swift`: the page, drawn in code (Didot and Baskerville, double rules, newsprint colours). It uses fixed sizes so the shared image always looks the same. With accessibility text sizes the sheet switches to a single column.
- `Alibi/UI/Headline/MorningPaperPress.swift`: writes the page once per verdict (keyed by case, accused and outcome) and keeps it with its share image, so reopening the sheet shows the same page. The live writer claims the store's `GenerationLane` as background work; a foreground generation preempts it and nothing is cached. If the lane is busy the template writes the page instead. `GameShellView` owns the press and resets it when the game leaves the verdict.
- `Alibi/UI/Headline/MorningPaperView.swift`: the button and the sheet. While the page is being written the sheet shows "Setting the morning edition…". After that, `ImageRenderer` draws the page at 390 pt wide and 3x scale, and a `ShareLink` shares that image.
- The button waits for the reconstruction replay: it is hidden while the replay plays or is due to start on its own (`ReconstructionDirector.holdsTheStage`), and appears once it ends or is skipped.
- Shared file change: `Alibi/UI/Accusation/VerdictView.swift` orders the end of the panel as grades, Replay the Evening, Read the Morning Paper, Play Again.

## How to try it

The feature is on by default. To turn it off, pass `-AlibiFeatureheadline NO`.

- Play to a verdict and tap **Read the Morning Paper**, then use **Share**.
- Debug shortcut: launch with `-AlibiForceScripted YES -AlibiAutoplay verdict -AlibiHeadlineOpen YES`. This plays the reference solution and opens the paper.
- In debug builds with `-AlibiHeadlineOpen YES`, the share image is also written to the app's `Documents/morning-paper.png` so it can be checked without tapping Share.
- Tests: `AlibiTests/HeadlineTests.swift` covers the flag, building the brief (including hiding the culprit), every guard rule, and template output for each outcome. `AlibiTests/MorningPaperPressTests.swift` covers the cache, reset, the generation lane, and waiting for the replay.

## Limitations

- The guard is lexical. It catches names, times and claims of conviction, but it cannot catch every invented detail, such as a made-up place. The prompt contains only engine facts, which keeps that risk small.
- The live path has not been tried on hardware in this prototype. In scripted mode, and on the simulator without the model, you get the template page.
- The masthead, volume line and weather line are fixed flavour text. They are not drawn from the case.

## Verified

`scripts/check.sh` passes: the layering greps, the build, and all 295 tests, including `HeadlineTests`. In scripted mode on an iPhone Duo simulator, the autoplay launch opens the sheet. The full page was checked both on screen and as the rendered share image.
