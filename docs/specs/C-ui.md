# Workstream C: UI and game flow

Owner: C. Scope: `Alibi/UI/**`, `AlibiTests/GameStoreTests.swift`. Consumes `Contracts/`, `GameState`, `SuspectMind`, `VerdictRules`, `CaseRepository` (A) and any `AIProvider` (B or D).

## 0. SDK facts this spec relies on (read from the iOS 27.3 SDK interfaces)

| Symbol | Signature | Availability |
|---|---|---|
| `ArrangementView` (SwiftUICore) | `init(@ContentBuilder primary: () -> Primary, @ContentBuilder secondary: () -> Secondary)` | `anyAppleOS 27.1` |
| `View.arrangementViewStyle(_:)` | `func arrangementViewStyle(_ style: some ArrangementViewStyle) -> some View`; styles `.automatic`, `.split`, `.overlay`; `SplitArrangementViewStyle().axes(_: Axis.Set)` | `27.1` |
| `GeometryProxy.reservedRegions` | `reservedRegions(kind: ReservedRegion.Kind, options: ReservedRegion.QueryOptions = [], layoutDirectionBehavior: LayoutDirectionBehavior = .mirrors) -> [ReservedRegion]` | `27.1` |
| `ToolbarContent.visibilityPriority(_:)` | `func visibilityPriority(_ priority: ToolbarItemVisibilityPriority) -> some ToolbarContent`; `.automatic/.low/.high`, `init(higherThan:)`, `init(lowerThan:)` | `iOS 27.0` |
| `ToolbarOverflowMenu` (SwiftUI) | `struct ToolbarOverflowMenu<Content: View>: ToolbarContent { init(@ContentBuilder content: () -> Content) }`; also `View.toolbarOverflowMenu(content:)` | `iOS 27.0` |
| `View.onHingeChange` | `onHingeChange(isEnabled: Bool = true, _ action: @escaping (DeviceHingeContext, DeviceHingeContext) -> Void)` | `27.1` (not used, per PLAN 6) |

All are at or below the 27.1 deployment target, so no `#available` checks are needed.

HIG points adopted: navigation containers go *around* an `ArrangementView`, never inside it; every toolbar item has title + symbol; use the system overflow menu instead of a custom ellipsis menu; prioritize frequently used items; controls that act on a pane stay with that pane.

## 1. GameStore (`UI/GameStore.swift`)

`@MainActor @Observable final class GameStore`. Superset of the PLAN 8 signature; additions are marked (+).

```swift
enum Phase { case home, briefing, investigation, verdict }           // (+)
enum BoardTab { case suspects, notebook }                             // (+)

init(provider: any AIProvider, repository: CaseRepository)
private(set) var mode: AIMode
private(set) var caseFile: CaseFile?
private(set) var state: GameState?
private(set) var streamingText: String?
private(set) var isAnswering: Bool
var selectedSuspect: SuspectID?
var draft: String                                                     // capped at 200 chars on write
private(set) var phase: Phase                                         // (+)
var boardTab: BoardTab                                                // (+)
private(set) var answeringSuspect: SuspectID?                         // (+) whose reply is streaming
private(set) var pendingMove: PlayerMove?                             // (+) the question being answered
private(set) var isJudging: Bool                                      // (+) verdict or compare in flight
private(set) var lastFinding: ContradictionFinding?                   // (+)
private(set) var lastAccusation: Accusation?                          // (+) for the verdict screen
private(set) var deflectionStreak: [SuspectID: Int]                   // (+) for the guardrail hint

func availableCases() -> [CaseFile]                                   // (+) for Home
func startCase(id: String) throws
func start(_ caseFile: CaseFile)                                      // (+) used by startCase and tests
func beginInvestigation()                                             // (+) Briefing -> Investigation
func select(_ suspect: SuspectID)
func send()
func present(_ entry: NotebookEntry)
func pin(messageID: UUID)
func compare(_ a: NotebookEntry, _ b: NotebookEntry) async
func prewarmJudge()                                                   // (+) accusation sheet opened
func accuse(_ accusation: Accusation) async
func restart()
var activeTurn: Task<Void, Never>?                                    // internal, for tests to await
```

### Internals

- `minds: [SuspectID: SuspectMind]` built in `start(_:)`, one per suspect. `interrogators: [SuspectID: any Interrogating]` created lazily on first `select`. `judge: any Judging` created in `start`.
- `start(_:)` resets everything (cancels any turn), builds `GameState(caseFile:)`, sets `phase = .briefing`, `selectedSuspect = nil`, `draft = ""`.

### Turn pipeline (`send`, `present`)

Guard: phase is `.investigation`, a suspect is selected, `!isAnswering && !isJudging`, `state.canAsk(suspect)`. `send` additionally requires a non-blank trimmed draft.

1. Build the move. `send`: `.question(trimmed draft)`. `present`: `.present(proof, title:, comment:)` where `comment` is the trimmed draft if non-blank (so the player can say "Explain this."). Draft is cleared.
2. `pendingMove = move`, `answeringSuspect = s`, `isAnswering = true`, `streamingText = ""`. A fresh `turnID: UUID` is stored.
3. `activeTurn = Task { for try await event in interrogator.ask(move) { ... } }`. Every event is ignored unless `turnID` still matches (guards against a cancelled stream that still delivers).
   - `.partial(text)`: `streamingText = text`.
   - `.final(reply)`: `state.recordPlayerMove(move, to: s)` then `state.recordReply(reply, from: s)`. Update `deflectionStreak[s]` (+1 for `.fallback(.guardrail/.refusal)`, else 0).
4. Finish (normal, thrown, or cancelled): clear `pendingMove`, `streamingText`, `answeringSuspect`, `isAnswering`, `activeTurn`, only if `turnID` still matches.

**Why the player move is recorded at completion.** PLAN 4 says a cancelled turn is "discarded and refunded". `GameState` has no API to remove a message, so the store keeps the in-flight question as `pendingMove` and the UI renders it after the transcript. Only completed exchanges reach `GameState`, so cancel needs no rollback and the question count is untouched. If the stream throws something other than cancellation (contract says it should not), the turn is discarded the same way.

**Cancel.** `select(other)` while answering for a different suspect, `accuse`, `restart` and `start` call `cancelTurn()`: bump `turnID`, `activeTurn?.cancel()`, clear the in-flight fields. Navigating back in compact width (selection becomes nil) does *not* cancel; the reply lands in that suspect's transcript.

### Choosing the proof to present

`state.proof(for: entry)` can return several proofs (a statement expands to its claims). `PlayerMove.present` carries one. The store picks the first proof that appears in any `brokenBy`/`unlockedBy` list of the *selected suspect's* memories (read from `caseFile`), else the first proof. This is deterministic, uses case data only, and never reveals anything to the player. Title: evidence title; statement: "<Name>'s statement"; contradiction: "Contradiction".

### Pin

`pin(messageID:)` forwards to `state.pin`. `isPinned(_ message:)` (lookup helper) is derived from state: the notebook holds a statement whose ID is the message ID (GameState uses the message ID as the statement ID). No parallel bookkeeping.

### Compare

Both entries must be `.statement`. Sets `isJudging`, awaits `judge.compare(a, b)`, stores `lastFinding`, and if `relation == .contradict` calls `state.addContradiction(finding, a: entryA.id, b: entryB.id)` (notebook entry IDs). Skipped if the same pair already has a contradiction note.

### Accuse

`cancelTurn()`, `isJudging = true`, `rules = VerdictRules(caseFile:).evaluate(accusation)`, `verdict = await judge.verdict(for:rules:)`, `state.close(with: verdict)`, `lastAccusation = accusation`, `phase = .verdict`. Guard: 1...4 cited, game not closed.

### Restart

Cancel, drop case, minds, interrogators, judge; `phase = .home`. Mode is unchanged (a game never switches mode).

## 2. Lookups (`UI/GameStore+Lookup.swift`)

Pure read helpers used by views: `suspect(_:)`, `evidence(_:)`, `transcript(for:)`, `questionsLeft(for:)`, `title(for: NotebookEntry)`, `subtitle(for:)`, `isPinned(_:)`, `statementEntries`, `canCompare`, `entry(id:)`, `claimKind(_ id: ClaimID) -> ClaimKind?` (suffix after the last `/`, per the `ClaimID` doc comment), `revealedText(for: ClaimID)` (renders a memory from the case data in the given kind), and `lieReveal() -> [LieRevealItem]` for the verdict (every `.lie`/`.withhold` memory: suspect, what they said, the truth, and whether the player broke it, i.e. its admission claim appears in any transcript reply).

## 3. Views

Routing, `UI/RootView.swift` (`struct RootView: View`, store from `@Environment(GameStore.self)`):

```
switch phase
  .home          HomeView
  .briefing      BriefingView
  .investigation InvestigationView
  .verdict       InvestigationView + fullScreenCover(VerdictView)
```

| File | Content |
|---|---|
| `Home/HomeView.swift` | `NavigationStack`, title "Alibi". Case card per available case: monospaced "CASE FILE" label, serif title, first sentence of briefing, "3 suspects · N questions each". Start button (`.borderedProminent`). `ModeNoticeView` when scripted. Error alert if loading fails. |
| `Home/BriefingView.swift` | `NavigationStack { ArrangementView { briefing text } secondary: { starting evidence } .arrangementViewStyle(.split) }`. Each half scrolls on its own. Toolbar: "Begin" (`Label`, `magnifyingglass`) primary action, `.visibilityPriority(.high)`; plus a large "Begin Investigation" button at the end of the text for reach. |
| `Investigation/InvestigationView.swift` | `NavigationSplitView { CaseBoardView } detail: { InterrogationView or empty state }`. Owns the accusation sheet, the compact notebook sheet, the restart confirmation, and the judging overlay. |
| `Investigation/CaseBoardView.swift` | Segmented `Picker` (Suspects/Notebook) as the list header; shows `SuspectListView` or `NotebookView`. Toolbar: "Accuse" only in compact (in regular width it sits on the detail column, trailing edge), overflow menu (Briefing, Restart). |
| `Investigation/SuspectListView.swift` | `List(selection:)` bound to `selectedSuspect` via `select`. Row: name, role, "N left", a progress dot when that suspect is answering. |
| `Investigation/NotebookView.swift` | Sections Evidence / Statements / Contradictions. Context menu "Present to <Name>" when a suspect is selected. "Check for a contradiction" mode: tick two statements, then Compare; finding shown inline. |
| `Investigation/InterrogationView.swift` | `ScrollViewReader` + `ScrollView` + `LazyVStack` of `MessageBubble`s, pending question + streaming bubble at the end, auto-scroll to bottom. Composer via `safeAreaInset(edge: .bottom)`. Toolbar: "Accuse" (`.visibilityPriority(.high)`), "Notebook" only in compact, overflow menu. Posts a VoiceOver announcement once when a reply completes. |
| `Investigation/MessageBubble.swift` | Player bubbles trailing and tinted, suspect bubbles leading on `secondarySystemBackground`. `@ScaledMetric` max width 520 (about 34 em at body size). Pinned badge. Context menu + `accessibilityAction` "Pin to Notebook" when `reply.isPinnable` and not pinned. Accessibility label "<Name> said: …" / "You asked: …" / "You presented …". |
| `Investigation/ComposerView.swift` | Present button (`Menu` of notebook entries in regular width, sheet picker in compact), multi-line `TextField` (200 chars), Send. Disabled while answering, judging or out of questions. Status line: "7 of 10 questions left" or "Out of questions for Theo". Hint after three guardrail fallbacks in a row. |
| `Accusation/AccusationSheet.swift` | `NavigationStack { Form }`: culprit picker, cited items (1 to 4, ticked rows with a counter), theory (200 chars). Toolbar Cancel / Accuse (Labels). Prewarms judge on appear. |
| `Accusation/VerdictView.swift` | `NavigationStack { ArrangementView { VerdictSummaryView } secondary: { CitedProofListView } .arrangementViewStyle(.split) }`. Summary: outcome stamp, motive/means/opportunity grades (rules group satisfied shown with the judge's `Support`), judge summary, the solution narrative. Secondary: cited items (each statement flagged "This was a lie" when any of its claims is `.cover`/`.deflection`), then "The lies" reveal list. Toolbar: "Play Again". |
| `Shared/ModeNoticeView.swift` | Text per `ScriptedReason` (PLAN 5). |
| `Shared/Theme.swift` | Accent (deep oxblood, dynamic light/dark via `UIColor` provider), stamp style, case-file label style, card background. System text styles only; serif design for titles. |
| `Shared/EntryRow.swift` | Notebook entry row used by notebook, present picker, accusation and verdict. |
| `Shared/RequiresIntelligenceView.swift` | README rule 7. Imports FoundationModels. Reason-specific explanation and steps; "Open Settings" for `.intelligenceOff`; progress for `.modelDownloading`. Reads `SystemLanguageModel.default.availability` in `body` (the model is `Observable`), and calls `onAvailable` from `.onChange` and from `.task` if already available. |

## 4. Duo and layout rules (from PLAN 6, checked per view)

- Only `horizontalSizeClass` drives branching (notebook toolbar button, present menu vs sheet, where Accuse lives). No `UIScreen`, `UIDevice`, idiom, orientation.
- Split view and sheets handle the fold. Briefing and Verdict use `ArrangementView(.split)`; no custom fold math, no `reservedRegions`, no `onHingeChange`.
- No fixed widths above 44 pt except the bubble cap.
- All toolbar items are `Label(title, systemImage:)`. Overflow via `ToolbarOverflowMenu`.
- Selection, board tab, draft and transcripts live in `GameStore`, so a size-class change rebuilds views without losing state.

## 5. Edge cases

- Send with blank draft, while answering, while judging, at 0 questions, with no suspect: no-op.
- Switching suspect mid-stream: cancel, discard, refund; the composer of the new suspect is live immediately.
- Same suspect re-selected mid-stream: nothing happens.
- Back navigation in compact mid-stream: stream continues and lands in the transcript.
- Pin of a non-pinnable or already pinned message: `GameState` returns nil; UI hides the action for those.
- Compare with non-statements or the same entry twice: no-op.
- Accuse with 0 or more than 4 cited: rejected by the sheet and by the store.
- `startCase` with an unknown ID throws; Home shows an alert.
- Verdict for a game in progress cancels the turn first.

## 6. Tests (`AlibiTests/GameStoreTests.swift`, Swift Testing, `@MainActor`)

In-test `StubProvider` / `StubInterrogator` / `StubJudge` over a small in-test `CaseFile` fixture (2 suspects, 1 lie broken by evidence, cap 3). The stub interrogator drives the real `SuspectMind` (`beginTurn`, `recall`/`present`, `endTurn`) so claim IDs are real. A `hang` flag makes it yield a partial and wait for cancellation.

1. `send` appends question and reply, decrements, clears draft, ends idle.
2. `send` ignored for blank draft and while answering.
3. `present` of evidence breaks the lie: reply has `brokeMemories`, player message has `presented`.
4. `pin` adds a statement once; a second pin is a no-op; `isPinned` is true.
5. Question cap: after `questionsPerSuspect` sends, `canAsk` is false and `send` does nothing.
6. Cancel and refund: start a hanging turn, `select` the other suspect; transcript unchanged, questions unchanged, `isAnswering` false.
7. Accuse: correct culprit with enough proof gives phase `.verdict`, `state.verdict.rules.outcome == .solved`; wrong culprit gives `.wrongCulprit`.
8. Restart returns to `.home` and clears the case.

## 7. Deviations from PLAN

- Player move is recorded in `GameState` at reply completion, not at send (section 1). Visible behavior is the same.
- GameStore adds the members marked (+); the PLAN signature is kept intact.
- Accuse appears on the detail column in regular width and on whichever column is visible in compact, instead of always on the sidebar (HIG: actions on the trailing edge strip; keep one copy visible).

## Contract change requests

None.
