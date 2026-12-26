# Alibi decision log

Product decisions taken after the owner decisions D1 to D14 at the end of `docs/PLAN-GAME.md`. The ship
checklist comes first and is kept current; the log below it is append-only. Each entry gives the date, the
decision, the reason and what it replaces.

## Ship checklist for 1.0

"Ready to ship" means: eight campaign cases and the daily Cold Case play from start to verdict on an
iPhone 16 Pro Max, an iPhone Duo and a small iPhone with nothing clipped, overlapping or truncated; no open
bug above P3; the game is playable with VoiceOver and at large text sizes; a full play with the live model
has been read and judged fair; the store copy and screenshots match the game; and `scripts/check.sh` and the
Release dry run pass on the final tree.

Status on 2026-12-25, after the first round of work on this list.

### Content

- [x] Cases 1 to 5, each with its own diorama and a three-star walkthrough (`docs/FULL-GAME-REPORT.md`).
- [x] Daily Cold Case with a seven-day shelf.
- [x] Case 6, The Fairweather Cup. Playable with its three dark rooms under a storm sky, solved by its
      walkthrough (`docs/specs/CASE-fairweather-cup.md`, `docs/specs/DIO-fairweather.md`,
      `docs/features/dark-rooms.md`). Draws 146 of 150; 144 once the storm's sky leaves the tree (D48).
- [ ] Case 7, The Ludgate Negative, at the Ludgate Print Works. Content done; torn evidence works in the
      engine, the planner, the hints, the store and the diorama data (`docs/specs/CASE-ludgate-negative.md`,
      `docs/features/torn-evidence.md`); open: the views for pieces (D33, D38, D41), the diorama.
- [ ] Case 8, The Last Exhibit, at Harbour Street Station: content, diorama, old acquaintances (D42, D43).
- [ ] Cold Case locations for the three new settings (stretch; cut first if time runs short).

### Quality

- [x] Front of house, verdict and replay visual pass (D21), checked on the Duo outer display, the Duo split
      layout, an iPhone 16 Pro Max and an iPhone 17e. Open from it: case select at the largest text sizes
      (D27), and the past-days row covering the diorama when opened on the Duo.
- [x] Tests and in-memory runs never write into the app's own Application Support (D23).
- [x] Cold Case log: a verdict recorded during a refresh is kept; Reset Progress clears it (D22).
- [x] Scripts make their own simulators (D20).
- [x] A live suspect's failed session is replaced and the turn retried (D32).
- [x] Campaign-wide rewards and Next Case count playable cases (D28).
- [x] Case select at the largest text sizes keeps its action in view (D27). Open from it: the stage still
      frames the diorama for the ordinary 28%.
- [x] More > Restart Case asks on whichever sheet is on top, and a case panel the system takes down comes
      back by itself. Pause chosen behind the accusation sheet opens too.
- [x] The tap-through UI test suite (`PlaythroughUITests`, D31): all fourteen scenarios pass on an iPhone 16
      Pro Max; the navigation and restart scenarios also on the Duo outer display and an iPhone 17e.
- [x] The first tap on the question field always brings the keyboard (the whole field takes the tap).
- [x] A live reply that carries the prompt's own line is rejected as an echo.
- [x] Admissions are spoken in the authored words (D44): 93 of 93 in three live plays of all six cases.
      Replies that contradict a claim served in the same reply: 8 before, 0 after. Replies that contradict an
      earlier claim or invent something: 143 before, 26 after.
- [ ] Live replies, what is left (D50, D51): a later reply about something already admitted is still the
      model's and six times took the admission back; a cut can leave a fragment; times written in words are
      not checked; guardrail deflections rose from 2 to 10 of 423; more than half of the model's replies are
      now the case's text word for word.
- [ ] On the Duo's outer display the panel at middle height, and the accusation sheet, cover the More
      button, so Pause and Restart Case are out of reach while someone is being questioned (D46).
- [ ] Case Briefing chosen behind the accusation sheet leaves the accusation marked open (D47; seen in the
      code, not yet tried).
- [ ] In-case panel and chat visual pass, including the largest text sizes.
- [x] Wide shots of all six playable cases, checked in 96 images on four layouts: a theme's sky (D36), the
      first wing alone on the title and case select and a faded stand-in in the overview (D37), the last
      reveal beat framing the prize's home when the culprit is far from it.
- [ ] Left from that pass: the resting moon sits behind the case title and evidence chip in The Wren
      Chart's overview on the Duo (D48); the stand-in façade spans both wings on a two-wing title; every case
      is painted on the observatory's night colour; the selection light falls on the roof above an upstairs
      culprit in the last beat.
- [ ] Close-ups and the lineup on all three devices for every case (stacked close-ups could not be judged
      until the debug states stop drawing the front-of-house card).
- [ ] In-case copy and fit: the interview's opening line says "at the gala" in every case; the case title is
      cut beside the back button on a small phone ("The Fairweath...").
- [ ] VoiceOver: the scene reads names a person would say (it still reads raw identifiers), and case 1 can
      be played to its verdict by ear. Reduce Motion honoured everywhere.
- [ ] Live model: every campaign case played with live suspects and the transcripts read. On simulators
      now (D30); on hardware when the owner has signed in to Xcode again.
- [ ] Frame rate and memory checked on hardware in the largest diorama.
- [ ] Full-game verification repeated on the final tree, all eight cases, three devices.

### Release mechanics

- [x] `scripts/check.sh` green; unsigned Release archive passes its checks; privacy manifest; icon;
      Apple Intelligence gate; privacy and support pages.
- [ ] Store copy, review notes and the four screenshot sets updated for eight cases.

### Owner actions

These need the owner and are not decided here.

1. **Sign in to Xcode again** (Xcode > Settings > Accounts). The account session can no longer be read and
   the seven-day profile from 2026-12-18 has lapsed, so the build on the iPhone Duo has very likely stopped
   opening and nothing new can be installed on it until this is done.
2. A ten-minute hands-on check on the iPhone Duo once a fresh build is on it: turn it to landscape on the
   outer and the inner display (R1); switch on Ask Out Loud and ask a question aloud (R2); fold and unfold
   on the title; drag a notebook card across the fold; on the inner display choose More > Pause and More >
   Restart Case with someone being questioned (the simulator cannot be unfolded, so that display has only
   been checked with the layout forced). Report anything that looks wrong.
3. Confirm live suspects answer on the iPhone Duo with the game category set (spike S1, `docs/RELEASE.md`
   section 4), and the gate check: Apple Intelligence off, open Alibi, back on.
4. Enrol in the Apple Developer Program and set the team in `Config/Local.xcconfig`.
5. Enable GitHub Pages on `/docs` (D6).
6. App Store Connect: the app record, TestFlight upload, screenshots, submission.
7. Look at the icon on a home screen in default, dark and tinted modes.

## Log

### 2026-12-25

**D15. 1.0 ships with eight campaign cases.** Three new cases join the five. Reason: five cases is a short
evening for a finished game, and the pipeline (case module, validator, diorama as a value) makes a new case
a bounded piece of work. Replaces PLAN-GAME 10.2 ("five authored cases") and moves the sixth case of 10.3
into 1.0.

**D16. Cases 6 to 8 keep the linear unlock, and difficulty is no longer the same number as the order.**
Case 6 is 4 pips, case 7 is 4, case 8 is 5. Each new case gets its own row in the difficulty table, set
from what the validator measures. Reason: the pips stop at five, and the new cases differ by mechanic
rather than by one more suspect. Replaces the validator rule that `meta.difficulty` equals `meta.order`
(the rule becomes a `difficulty` field in each row; rows 1 to 5 keep their values) and the "one step per
case" ramp of PLAN-GAME 2.2 for cases after the fifth.

**D17. Each new case brings one thing the first five do not have.**

- Case 6, *The Fairweather Cup*. Gull Rock Light on the eve of a regatta, in a storm. The lamp goes dark
  for eleven minutes and the regatta cup is gone from the watch room when it is relit. The diorama is the
  first tall one: a lighthouse tower with a kitchen and a boathouse at its foot. New mechanic: **dark
  rooms**. Rooms start unlit; nothing in a dark room glints or can be taken until its lamp is lit.
- Case 7, the printing house of a city newspaper on the night of a big edition. The only glass negative of
  the front-page photograph is gone and the presses cannot run. A press hall with a turning rotary press, a
  composing room, the editor's glass office, a darkroom lit red and a dispatch dock. New mechanic: **torn
  evidence**. A proof was torn up and its pieces lie in different rooms; they become one item, and can be
  shown to a suspect, only when all are found.
- Case 8, *The Last Exhibit*. The detective's own station house on the night of an inspection. An exhibit
  from an earlier case is gone from the evidence room, where the prizes of cases 1 to 5 stand on the
  shelves. Faces from earlier cases return as suspects, and Sergeant Pell is one of them. New mechanic:
  **working alone**. There are no hints in this case, and a returning suspect starts warm or cold according
  to how the player treated them the first time.

Reason: the owner asked for bespoke cases, never a reskin; a new verb per case is the plainest proof of it.

**D18. A case's content lands one round before its diorama.** The bundled case stays hidden until its
diorama exists (the existing gate in `DioramaCatalog.hasDiorama`). Reason: the diorama is tested against
the real case file, and each piece is small enough to review properly.

**D19. Feature scope for 1.0.** In, beyond what is built: dark rooms, torn evidence, working alone (D17);
the VoiceOver and text-size baseline; a record of closed cases that keeps each Morning Paper if the game
does not already keep them. Out of 1.0: Game Center, Live Activities and widgets, two players on one Duo,
SharePlay, spoken suspects, AR, tapping a sentence to press on it. Reason: everything in scope improves
the campaign itself and can be verified on a simulator; the rest needs accounts, new targets or hardware
time. The hinge features and Ask Out Loud stay in as built, subject to the owner's hands-on check; if that
check fails, Ask Out Loud ships hidden and the house opens on launch only (their kill criteria in
PLAN-GAME 1A).

**D20. Scripts make their own simulators.** `scripts/check.sh` (and through it `scripts/release.sh`) must
not default to the simulator named "iPhone Duo"; with no simulator given it creates a private one and
deletes it afterwards. `scripts/shots.sh` uses names unique to each run and gains a small-phone target.
Reason: the default pointed at a shared simulator that is not for test use, and two runs at once collided.

**D21. Visual rules for the front of house, the verdict and the replay.**

- The moon never sits behind the wordmark or the tagline on the title.
- On case select the staged diorama keeps at least 28% of the screen height clear above the card on every
  supported display. Where it would not, the Cold Case drawer collapses to one row.
- The guidance line in the collapsed panel is never truncated at the default text size, and the panel
  header does not repeat the evidence count shown on the scene.
- The replay caption fades in place and never crosses the top safe area. While the replay plays, the
  collapsed panel shows whole lines only.
- The Morning Paper's dateline breaks at its separator, never inside the date. The case card's facts wrap
  only at their separators.

Reason: these are the P3 items of the full-game report plus what the report's own screenshots show.

**D22. Reset Progress also clears Cold Case records.** Results, the streak and the unlock go with the
campaign progress; generated case files may stay. Reason: after a reset the drawer still showed and still
carried old stars, which contradicts "your stars, seals and saved cases will be deleted".

**D23. A debug run with in-memory saves leaves nothing on disk.** That includes the Cold Case log and
generated files, which go to a temporary directory. Reason: it fixes the P2 test-hygiene finding at its
root and lets a walkthrough run on a real device without touching the player's progress.

**D24. Hardware evidence without the owner present.** When the iPhone Duo is connected, a Debug build
plays each case's walkthrough with live suspects and in-memory saves, and its console log is kept for
review. No screenshots are taken of the device. The Release build is put back afterwards. This covers the
live-model check (R3) and the first half of S1; rotation, speech and the hinge stay with the owner's
hands-on check. It uses the signing already set up on this Mac and changes nothing on the developer
account; if it cannot run that way it is skipped and listed as an owner action.

### 2026-12-25, after round 1

Round 1 is accepted: the front-of-house visual pass, the Cold Case and script safety work, and the content
of case 6. Case 6 measures as its row asked, with no waivers; **its par of 18 stands** (the cheapest route is
4 questions, against 5 for case 4).

**D25. A wing may be tall.** A wing fits either the wide envelope (13 m wide, 7 m tall) or a tall one
(11 m wide, 12.5 m tall), 5.5 m deep in both. A tall wing has at most three columns and may use a storey of
2.6 m or more. Budgets and the 44 pt tap-target rule are unchanged, and in a viewport wider than it is tall
every room of a tall wing must itself be a 44 pt target, so the player can step into it. Reason: a four-storey
lighthouse does not fit 7 m, and a tall model fills a portrait screen better than the wide ones do. Extends
PLAN-GAME 4.5.

**D26. Dark rooms.** A diorama may name rooms that start unlit.

- Tapping a dark room, or its row in the room list, lights its lamp. It costs nothing, cannot be undone and
  is kept in the save.
- Until then nothing in the room glints, its items cannot be examined or taken, and its containers do not
  open. A suspect standing in a dark room is still visible and can be questioned.
- The evidence count on the scene does not change. The Sergeant never points at an item in a dark room; he
  says the room is dark first. The planner and the walkthrough treat lighting a lamp as a free step.
- The reveal, the replay and the Evening Clock show every room lit.

Reason: it has to be a new thing to do, never a way to lose, and every genuine item must stay findable from
the first second in the sense of PLAN-GAME 2.1: one free tap away.

**D27. At the largest text sizes the action comes first on case select.** At accessibility sizes the button
that opens the case stays visible under a scrolling card, and the share of the screen kept for the diorama
drops from 28% to 15%. Reason: a player who needs large text needs the button more than the view. Amends D21.

**D28. Campaign-wide rewards count playable cases.** Commendations that need "every case", and Next Case,
look at the cases that can be played, never at a case that is bundled but hidden. Reason: with D18 a hidden
case is normal, and it must not make a reward unreachable.

**D29. Timing tests measure processor time.** Tests that hold a build to a time limit (a diorama in under
300 ms) measure the thread's processor time, best of three, with the limits unchanged. Reason: one failed
on wall-clock time while the machine was busy with other work, which says nothing about the code.

**D30. Live evidence comes from simulators until the hardware is reachable.** Every playable case is walked
with live suspects on a simulator each round and the transcripts are read. The hardware pass of D24 runs
once the owner has signed in to Xcode again; nothing on the developer account is changed to get there.
Replaces the timing of D24, not its rules.

**D31. The tap-through UI tests are repaired, not retired.** `PlaythroughUITests` still waits for a home
screen that no longer exists. It is the only suite that plays through real taps, so its launch path is
brought up to date and it runs again. Reason: deleting a suite because the screen moved would lower the bar.

Accepted deviations from round 1: on case select the stage may count the card for up to 72% of the height
when framing (other panels stay at 60%), and the evidence chip carries an accessibility identifier.

### 2026-12-25, during round 2

Accepted so far in round 2: the live-session recovery and the five fixes that went with it, the Gull Rock
Light diorama (case 6 is playable), and the first half of the dark-rooms work (the mechanic, proved on
case 1 with two rooms forced dark). The tower stands on 3 m storeys, inside the tall envelope of D25.

**D32. A live suspect who cannot answer falls back to the engine's words, for that case.** A turn that fails
for an unclassified reason is retried once on a fresh session. If two turns in a row fail that way, the
suspect answers in the authored words for the rest of the case, exactly as when the model is unavailable;
questions count and replies can be pinned, so the case stays solvable. Any answer from the model clears the
count. Reason: one bad session must never strand a suspect, and a model that fails four sessions running is
not coming back within the case.

**D33. Torn evidence.** An item may be authored as torn into two to four pieces.

- Each piece sits in a different room and is found like any item (it glints, and it may be concealed).
- A found piece is kept on a "Pieces" strip in the notebook with its own fragment of a description. It is
  not a notebook entry: it cannot be shown to a suspect, compared or cited.
- When the last piece is taken the pieces become the whole item, which then behaves like any other.
- The evidence count on the scene counts the item once, when it is whole. Finding a piece is free, like
  finding an item, so the validator and the planner treat the whole item as findable from the first second.
- A decoy is never torn, and a case has at most two torn items.
- In the case file the pieces are an optional list on the item; files without it load unchanged.

Reason: case 7's new mechanic (D17). The pieces of its torn photograph lie along the route the culprit
walked, so finding them is itself a deduction.

**D34. Case 7 is *The Ludgate Negative*.** The Ludgate Print Works on the night of a big edition; the only
glass negative of the front-page photograph is gone from the darkroom. Five suspects, six rooms in one wide
wing, 4 pips. Its Morning Paper is the paper in the story, *The Ludgate Dispatch*.

**D35. A dark-room hint is free.** When the Sergeant can only say that a room is still dark, it does not use
one of the case's thoughts. Reason: lighting a lamp is free (D26), so being told to should be too.

### 2026-12-26, end of round 2

Accepted: the lighthouse's three dark rooms (case 6 is complete but for its sky and draw headroom), and
case 7's content with torn evidence in the engine. **Case 7's par of 22 stands** (cheapest route 5 questions;
case 4 is 20, case 5 is 24). In the dark boathouse the assistant keeper's own shuttered lantern stays lit:
it is his light, not the room's lamp, and it is why he can be seen.

**D36. A theme chooses its sky.** Clear (stars and a moon) or storm (low cloud, rain, no moon and no stars).
Gull Rock Light is a storm; the other five are clear. On the title a moon is wholly on screen or not drawn at
all; it is never cut by the screen's edge. Reason: a full moon over a storm reads as a mistake, and on the
tall lighthouse the moon was pushed half off the left edge. Amends D21.

**D37. Wide shots of a two-wing diorama.** On the title and on case select only the first wing is drawn,
whole; the other wing is not shown there. Inside a case the overview keeps the other wing as its stand-in,
because tapping it is how the player crosses over, but it sits clear of the status area and its far end
fades into the night instead of being cut by the screen's edge. Reason: on the two-wing cases the second
building was sliced by the right edge and sat under the Duo's status clock. Extends PLAN-GAME 4.5.

**D38. Torn evidence in play** (completes D33).

- Searching a room takes the pieces lying in it along with its items, so the planner needs no new kind of
  step; the item is in hand when its last piece is.
- The room list counts a piece as one thing to take in its room. The evidence count on the scene still counts
  the item once, when whole.
- The Sergeant: a nudge says something was torn up and how many pieces are in hand; a direction names the
  room of a missing piece; an answer names where in the room. He never describes what the whole will show.
- Pieces obey dark rooms and containers exactly as items do.

**D39. Case 7's photographer is renamed.** Case 4 already has a Calloway (the nursery), and case 8 brings
earlier names back, so no surname is used twice across the campaign. The new surname is one that appears in
no case and no Cold Case name pool.

**D40. At most two pieces of building work at a time**, and at most one of them taking a full set of
screenshots. Reason: the disk filled twice in round 2. This is a working rule, kept here so the pace of
later rounds is understood.

### 2026-12-26, round 3

Accepted: torn evidence below the views (planner, hints, store, diorama data), with the stopgap of the
content round removed. Case 7's revision stays 1; the case has never been playable.

**D41. The store refuses anything shut away.** An item inside a closed container is refused by the store
exactly as a piece is, not only kept out of reach by the stage. Reason: pieces and items must obey one rule
(D38), and a rule that lives only in the stage is one a new caller can walk round.

**D42. Case 8's new thing is old acquaintances, not working alone.** D17 said the last case would have no
hints because the Sergeant is a suspect. In the game as built the hints are the detective's own thoughts
(Think It Over); there is no Sergeant on screen to take away, and a five-pip case with no way to get unstuck
would only stall players. So hints stay, and the new thing is that three suspects are people the player has
met in earlier cases, who remember how they were treated (D43). The case also uses one dark room and one
torn item, so the last case asks for everything the campaign has taught. Replaces the "working alone" part
of D17. Where this log says "the Sergeant", it means the hint the player reaches through Think It Over.

**D43. Old acquaintances.**

- Progress records, for each case, which suspects the player accused wrongly. Records start with this
  change; earlier play counts as "never accused".
- A returning suspect starts **warm** (rapport 1) if the player closed that suspect's first case and never
  accused them wrongly, and **cold** (rapport 0) if they did. Each has an authored first line for each.
- The validator proves the case from rapport 0, so warmth only ever saves questions; it never gates proof.
- A returning suspect keeps their name, look, voice and temperament from their first case.

Reason: it rewards how the whole campaign was played without letting an old mistake make the last case
unwinnable.

**D44. Admissions are spoken in the authored words.** When a story breaks, the suspect's admission is the
case's own text, exactly; the model may add one short beat of reaction before it and nothing after. Every
other reply is still the model's. Reason: an admission is what the player pins and cites, and in live play
the model's versions dropped clock times, or added a sentence that took the admission back ("I didn't touch
it"). Extends the rule of PLAN section 1: the engine owns the truth.

**D45. Start order for the open work**, two at a time (D40): the scene pass, then case 7's diorama, in one
lane; in the other the live-reply work, case 8's content, the in-case panel and VoiceOver pass, then the
views for pieces once case 7 can be played.

### 2026-12-26, the Restart Case fix

Accepted: the Restart Case fix with its audit of fourteen presentations, the case-select framing at the
largest text sizes, the prompt-echo rule, the question field's tap target, and the rest of the tap-through
suite. The accusation sheet is now one of the three places a front sheet may be raised from; exactly one is
active at a time.

**D46. Pause is never more than one step away.** In compact layouts, whenever the case panel stands above
its lowest height or the accusation sheet is up, the sheet's own header carries a Pause button that opens
the pause menu (Restart Case, Settings and Save and Exit are in it). The toolbar keeps its More menu.
Reason: on the Duo's outer display the toolbar is a strip down the edge and a sheet at middle height covers
its last button; at full height a sheet covers the whole toolbar on every phone.

**D47. Opening the briefing puts the accusation away.** Choosing Case Briefing while the accusation sheet
is up closes the sheet and keeps what was chosen in it, so Accuse opens it again as it was. Reason: the
briefing and an open accusation cannot both be on screen, and the store was left saying they were.

A debug-only sheet (the voice settings demo) hangs on the app's root in the way that caused the Restart
Case defect. It is moved behind the same front-sheet rule with the panel pass; players never see it.

### 2026-12-26, the scene pass

Accepted: the sky kinds, the two-wing wide shots, the last reveal beat, the lighthouse's merged dressing
and the fixed order of `Parts.bounds`. The pinned figures for cases 4, 5 and 6 were re-recorded on purpose;
cases 1 to 3 are unchanged. The lighthouse stands at 146 draws rather than the 144 asked for, because every
diorama's tree still carries the stars and the moon; see D48.

**D48. The sky is built for its theme, and the moon keeps clear of the screen's furniture.**

- A storm diorama's tree carries no stars and no moon disc at all; the builder asks the theme for its sky.
- Inside a case the resting moon is not drawn when any of it would sit behind the case title, the evidence
  chip or the toolbar, or be cut by the screen's edge. It is whole and in open sky, or absent.
- The night behind a diorama is its own theme's night colour, not the first case's.

Reason: the scene pass found the last two draws of the lighthouse's budget were a sky it never shows, a
moon behind the words "The Wren Chart" on the Duo, and one night colour painted behind all six cases.
Extends D36.

**D49. Build-time tests take the best of seven.** The limits stay (a diorama in under 300 ms of processor
time). Reason: best of three still failed twice at a hair over the limit while another build was running;
more samples cost two seconds and say more about the code than about the machine. Amends D29.

### 2026-12-26, live replies

Accepted: admissions in the authored words with at most one beat of reaction, the measuring harness
(`scripts/live-replies.sh`) and the wording and story rules it led to. Measured over three live plays of
all six cases with off-script questions, 516 replies each time: every walkthrough still solved with three
stars, replies replaced by the engine's words 2.6% (limit 15%), no slower. The tests changed for the new
rules were read; none lowers the bar.

**D50. What the model may say, settled.**

- An admission costs its question whatever became of the beat before it. The player showed the proof and
  got the admission. Replaces the refund of an admission whose generation failed.
- Any reply that serves an admission is in the authored words, on the turn the story breaks and on every
  later turn that returns to it. Only the breaking turn may carry a beat. Reason: all six remaining
  contradictions of an earlier claim were a suspect asked again about something already admitted. Extends
  D44.
- A sentence the story rules cannot found in what the suspect remembers may be left out and the rest of the
  reply kept, as long as what is kept is whole sentences of the model's own, in order, at least four words,
  and passes every check; otherwise the reply is asked for again. A reply that carries the prompt's own
  line is still rejected whole.

**D51. Truth first, then voice.** With the wording that stopped the inventions, a little over half of the
model's replies are the case's own sentences word for word. That is accepted as the floor: in a game of
deduction an invented event is a false clue, and a faithful line in plain words is not. One bounded attempt
is made to win back more of the suspects' own wording without giving up any of the gain; if it cannot, the
present wording ships.
