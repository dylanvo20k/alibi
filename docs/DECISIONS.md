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

Status on 2026-12-25 (master at the full-game report of 2026-12-17).

### Content

- [x] Cases 1 to 5, each with its own diorama and a three-star walkthrough (`docs/FULL-GAME-REPORT.md`).
- [x] Daily Cold Case with a seven-day shelf.
- [ ] Case 6, The Fairweather Cup: content, diorama, dark rooms (D17).
- [ ] Case 7, the newspaper printing house: content, diorama, torn evidence (D17).
- [ ] Case 8, the station house finale: content, diorama, working alone (D17).
- [ ] Cold Case locations for the three new settings (stretch; cut first if time runs short).

### Quality

- [ ] Front of house, verdict and replay visual pass (D21): moon over the tagline, case select covering the
      diorama on the Duo outer display, truncated guidance line, replay caption, paper dateline, card facts.
- [ ] In-case panel and chat visual pass, including the largest text sizes.
- [ ] Scene framing pass over every case: two-wing wide shots, close-ups and the lineup on all three devices.
- [ ] VoiceOver: the scene reads names a person would say (it still reads raw identifiers), and case 1 can
      be played to its verdict by ear. Reduce Motion honoured everywhere.
- [ ] Tests never write into the app's own Application Support (P2 from the full-game report).
- [ ] Cold Case log: a verdict recorded during a refresh is kept (P3 race).
- [ ] Scripts never fall back to a shared simulator (D20).
- [ ] Live model: every campaign case played with live suspects on hardware, transcripts read (R3).
- [ ] Frame rate and memory checked on hardware in the largest diorama.
- [ ] Full-game verification repeated on the final tree, all eight cases, three devices.

### Release mechanics

- [x] `scripts/check.sh` green; unsigned Release archive passes its checks; privacy manifest; icon;
      Apple Intelligence gate; privacy and support pages.
- [ ] Store copy, review notes and the four screenshot sets updated for eight cases.

### Owner actions

These need the owner and are not decided here.

1. A ten-minute hands-on check on the iPhone Duo: turn it to landscape on the outer and the inner display
   (R1); switch on Ask Out Loud and ask a question aloud (R2); fold and unfold on the title; drag a notebook
   card across the fold. Report anything that looks wrong.
2. Confirm live suspects answer on the iPhone Duo with the game category set (spike S1, `docs/RELEASE.md`
   section 4), and the gate check: Apple Intelligence off, open Alibi, back on.
3. Enrol in the Apple Developer Program and set the team in `Config/Local.xcconfig`.
4. Enable GitHub Pages on `/docs` (D6).
5. App Store Connect: the app record, TestFlight upload, screenshots, submission.
6. Look at the icon on a home screen in default, dark and tinted modes.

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
