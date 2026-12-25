# CASE-fairweather-cup: case 6, The Fairweather Cup

Content for the sixth campaign case (docs/DECISIONS.md D15 to D18). This round lands the case file, its
walkthrough and the difficulty row. The diorama, and the dark rooms it introduces, land next round; until then
the case is bundled but hidden (`DioramaCatalog.hasDiorama` is false, so `availableCases()` leaves it out and
starting it throws `noDiorama`).

| File | What |
|---|---|
| `content/cases/fairweather-cup.py` | The case module. |
| `Alibi/Resources/Cases/fairweather-cup.json` | Generated case file. |
| `Alibi/Resources/Walkthroughs/fairweather-cup-walkthrough.json` | Generated walkthrough and staging. |
| `content/caselib.py`, `Alibi/Engine/CaseValidator.swift` | Row 6, and `difficulty` as a field of every row. |

## 1. Story

Gull Rock Light, the eve of the Fairweather Regatta. A storm has cut the rock off: nothing has landed since the
supply boat at four, and nothing will before the morning tide. The regatta's silver cup spends the night in the
watch room, in its travelling case, because that is the one room on the rock with a keeper awake in it. At 9:10
the lamp goes dark for the first time in forty years. When it is relit at 9:21 the case is empty.

Clock: 8:30 to 10:00 pm (`clockStart` 1230, 90 minutes). Nobody is hurt and nothing is damaged; the cup is found
unmarked in the lifebuoy locker.

**Ines Calder**, lighting engineer to the Harbour Commission, took it. She is also a director of the Sentinel
Lamp Company, which sells automatic lamps. Her survey report was typed before she sailed and is dated tonight;
its last section, "Tonight's failure of the watch", recommends that the keepers be stood down and a Sentinel
lamp ordered. All it wanted was a night to match it. At supper she asked the head keeper how long the standby
burner takes to light (ten minutes, and no keeper leaves it while it warms), so she gave the rock eleven.

The blackout is the heart of the case. The stair lights share the lamp's circuit, so the stair goes dark with
the lamp. The keepers never move without a lantern, and the rule of the rock is that nobody crosses the yard at
night without a light. The one person who climbed the tower and crossed the yard in those eleven minutes showed
no light at all.

## 2. Truth timeline

| Time | Where | What |
|---|---|---|
| 8:30 | watchRoom | Silas Marrow takes the watch. The cup is set in its travelling case on the table. |
| 8:40 | boathouse | Wynn Tolley hauls the tender up the slip and starts patching the plank he sprang that afternoon. He stays until 9:35. |
| 8:45 | quarters | Commodore Fane goes to rest. |
| 8:50 | watchRoom | Calder asks Marrow for the switchboard key, "for readings". He gives it to her off his ring. |
| 9:00 | kitchen | Calder sits down by the stove with her readings. |
| 9:02 | watchRoom | Fane comes up through the watch room on his way to the lantern, "for a look at the weather". Marrow logs it. |
| 9:03 to 9:05 | lanternRoom | Fane waits for the keeper to leave. |
| 9:05 | watchRoom | Marrow leaves the watch and the cup to fetch a mantle from the store, against orders. |
| 9:06 | watchRoom | Fane finds the room empty and lifts the lid. The cup is there; the finial he glued has held. |
| 9:07 | lampStore | Marrow signs a mantle out of the ledger. |
| 9:08 | quarters | Fane is back on his bunk. |
| 9:10 | lampStore | Calder unlocks the switchboard, trips the lamp's cut-out and draws its fuse link. Lamp and stair lights go out. |
| 9:10 to 9:21 | lanternRoom | Marrow, by his hand lantern, warms the standby burner. He does not leave it. |
| 9:13 | watchRoom | Calder lifts the cup out of its case in the dark and puts it under her oilskin. |
| 9:18 | boathouse | Tolley, under the tender, sees her cross the yard with no lantern, strike a match at the lifebuoy locker and put a bundle inside. |
| 9:20 | kitchen | Calder is back by the stove. |
| 9:21 | lanternRoom | The standby burner lights. The lamp shows again. |
| 9:23 | watchRoom | Marrow comes down and finds the travelling case empty. |

## 3. Suspects and the lie graph

| Suspect | Temperament | Says at first | Truth | Broken or opened by |
|---|---|---|---|---|
| `calder` Ines Calder, lighting engineer (**culprit**) | steady | Lie: at the kitchen table from nine until the lamp came back. | Tripped the cut-out, took the cup, hid it in the buoy locker. | **Only** Tolley's admission about the slip. |
| `marrow` Silas Marrow, head keeper | yields to pressure | Withholds: "I kept the watch"; "the key lives on my ring". | Left the watch at 9:05 for a mantle; lent Calder the key at 8:50. | Store ledger, or Fane's admission (the watch). Switchboard key or the switchboard itself (the loan). |
| `tolley` Wynn Tolley, assistant keeper | opens to warmth | Lie: in his bunk from 8:30. | On the slip, patching the tender he holed; saw Calder at the locker. | Winch tally (the bunk). What he saw is **guarded**: rapport 3 and the tally shown. |
| `fane` Commodore Aubrey Fane, regatta chairman | yields to pressure | Lies: rested from 8:45; the cup is in perfect order. | Went up at 9:02 to check the finial he broke in the spring and glued back; saw the cup at 9:06 in an empty watch room. | Watch log, or Marrow's remark that he logged him (the rest). Travelling case (the finial). |

Every innocent has something to hide: Marrow left his post and lent a key he may not lend, two days before
the Commission retires him; Tolley sprang a plank of the rock's only boat; Fane dropped the cup and mended it himself.
Red herrings (innocents who lie): Tolley and Fane. Marrow only withholds.

Calder's other stories, none of which is in the opportunity group:

| Memory | Says | Broken or opened by | Group |
|---|---|---|---|
| `calder-key` | Carries no keys on the rock. | Switchboard key, or Marrow's admission. | means |
| `calder-fuse` | Has not touched the board since six. | Fuse link. | means |
| `calder-lamp` | Old lamps fail on their own. | Switchboard cut-out, or the fuse link. | none (supports only) |
| `calder-report` | The report is the Commission's property. | Survey report. | motive |
| `calder-yard` | Has not crossed the yard since she landed. | Tolley's admission. | opportunity |
| `calder-locker` | Would not know where to look. | Her own admission about the kitchen or the yard. | none (names the hiding place) |

Guarded memories (3, of which 1 is required):

| Memory | Opens at | Needs | What it gives |
|---|---|---|---|
| `tolley-saw` | rapport 3, warm | the winch tally shown to him | **Required.** The only way into Calder's kitchen story. |
| `marrow-burner` | rapport 2, pressing | nothing | Calder asked at supper how long the standby burner takes. Explains the eleven minutes. |
| `fane-steps` | rapport 2, pressing | nothing | Someone went up past the quarters with no lantern and came down slowly. A keeper would have shown a light. |

Authored contradictions: Calder's kitchen and yard stories against Tolley's sighting; her "no keys" against
Marrow's loan; Tolley's bunk against Fane, who found it empty; Fane's rest against Marrow's log; Marrow's watch
against Fane, who found the watch room empty.

## 4. Proof groups and routes

All three groups are needed.

| Group | Proofs | Route |
|---|---|---|
| opportunity | `calder-whereabouts/admission`, `calder-yard/admission` | One route, chain depth 1: winch tally → Tolley (two warm questions, then the tally) → Face to Face, Tolley's statement to Calder. Four questions. |
| means | `key-tag`, `fuse-link`, `marrow-key/admission`, `calder-key/admission`, `calder-fuse/admission` | The key found in her oilskin, or the fuse link found in her instrument case, each by itself; or Marrow's admission, opened by the key or by the switchboard. |
| motive | `report`, `calder-report/admission` | The survey report. |

Cheapest solution: 4 questions (3 with Tolley, 1 with Calder). Par is 18. The walkthrough uses 11: three with
Tolley (the warm route), three with Calder (one of them the confrontation), two with Marrow and three with Fane.

Measured row (`scripts/build_cases.py --report`): difficulty 4, suspects 4, rooms 6, genuine 8, decoys 2, red
herrings 2, chain depth 1, questions 8, groups 3 of 3, tell off, tutorial no, par 18, guarded 3 (1 required),
concealed 3, free clock conflicts 1. No target was moved.

The one free clock conflict is Fane "resting in the quarters" against the watch log's 9:02 (Marrow's remark that
he logged the Commodore makes the same mark). The winch tally carries no whereabouts, so Tolley's bunk story
shows no mark until he admits the slip.

## 5. Staging

| Item | Kind | Room | Concealed in | Suggested form | Lit at the start |
|---|---|---|---|---|---|
| `travelling-case` Travelling case | genuine | watchRoom | | `displayCase` (an oak case, lid open, green baize) | yes |
| `watch-log` Watch log | genuine | watchRoom | | `register` | yes |
| `store-ledger` Lamp store ledger | genuine | lampStore | | `ledger` | **no** |
| `switchboard` Switchboard cut-out | genuine | lampStore | | bespoke: the board's open door, or `label` on it | **no** |
| `key-tag` Switchboard key | genuine | kitchen | `oilskinPocket`: the pocket of the wet oilskin hung by the stove | `keyTag` | yes |
| `winch-tally` Winch tally | genuine | boathouse | | `clipboard` (a slate) | **no** |
| `report` Survey report | genuine | kitchen | `surveySatchel`: the survey satchel under the kitchen table | `memo` | yes |
| `fuse-link` Fuse link | genuine | quarters | `instrumentCase`: the Commission instrument case among the baggage | `tool` | yes |
| `rider` Insurance rider | decoy | quarters | | `envelope` | yes |
| `heaving-line` Heaving line | decoy | lanternRoom | | `tube` (a coil), or bespoke | **no** |

Prize: the Fairweather Cup, a two-handled silver cup with a small racing yacht as the lid's finial. Home: its
travelling case on the watch room table (`watchRoom`). Hidden: the lifebuoy locker by the slip door, under the
buoys (`boathouse`, container `buoyLocker`). The travelling case is both an item and the prize's home, as the
display case is in case 1.

The oilskin that holds the key should read as wet (a darker hem, a drip mark on the floor) and carry the
Commission's badge; the keepers' own oilskins can hang dry in the quarters.

## 6. Figures

Build, coat and hair differ across the four. Suggested looks:

| Suspect | Stands in | Build | Coat | Hair | Accessory | Hand prop | Habit |
|---|---|---|---|---|---|---|---|
| `calder` | kitchen, at the table by the stove with her readings | tall, 1.02 | `coat8` | bun | collarAndGlasses | clipboard | glasses |
| `marrow` | watchRoom, beside the empty travelling case | broad | `coat1` | peakedCap | beltAndKeys | lantern | keys |
| `tolley` | boathouse, by the tender on the slip | slight, 0.95 | `coat2` | curls | scarf | none | wringHands |
| `fane` | quarters, at the foot of his bunk | stout, 1.04 | `coat6` | slick | shirtAndBowTie | rolledChart | bowTie |

Tolley's hand should be empty: a pitch brush would give away the patching before the winch tally does.

## 7. Notes for the diorama

- **Silhouette.** The first tall diorama: a white tower with a gallery rail and a glazed lantern on top, on a
  wet black rock, with a low kitchen and a boathouse with its slip at the foot. Rooms, top to bottom then the
  foot: `lanternRoom` (glass), `watchRoom` (study), `quarters` (hall), `lampStore` (machinery, with the
  switchboard on its wall), `kitchen` (service), `boathouse` (outdoors).
- **The envelope.** Four stacked storeys do not fit the 7 m wing height in `DioramaBuilder.wingEnvelope` at the
  3 m storey the other cases use. This needs a decision before the spec is written: shorter tower storeys, a
  taller envelope for this wing with the overview shot checked on the narrow outer display, or both. A tower
  suits a portrait screen, so a taller envelope is the natural choice.
- **Wings.** Either one wing, or a `tower` wing (four rooms) and a `foot` wing (kitchen and boathouse). If two,
  Calder and Tolley are in one wing and Marrow and Fane in the other, which matches the overheard pairs below.
- **The beam.** The lamp is burning on its standby burner, so the lens turns and throws a beam out over the
  sea. It lights the weather, not the lantern room floor.
- **Sea and storm.** Rain, spray on the seaward side of the plinth, a swell that reaches the foot of the slip.
  The tender sits hauled out on the slip with a canvas patch on her port bow and the winch handle still shipped.
- **Things that open.** `oilskinPocket` and `surveySatchel` in the kitchen, `instrumentCase` in the quarters,
  `buoyLocker` in the boathouse (the prize's hiding place).
- **Dressing that the statements rely on.** A stove and a table in the kitchen; bunks in the quarters, one with
  its blanket folded square (Tolley's); the key ring on Marrow's belt; a storm lantern for each keeper; the
  standby burner in the lantern room; a grey line hanging from the gallery rail.

## 8. Dark rooms

`lanternRoom`, `lampStore` and `boathouse` start unlit; the other three are lit. In the story the fuse link is
still out, so the lamp circuit is down: the lamp store has no light of its own, the boathouse is open to the
storm, and the standby burner's light goes out through the lens, not into the room. Each dark room needs a
lamp the player can light (a hand lantern on a hook reads well in all three).

What the content asks of the feature:

- Four items sit in dark rooms: `store-ledger` and `switchboard` (lampStore), `winch-tally` (boathouse) and the
  decoy `heaving-line` (lanternRoom). The prize's hiding place is in a dark room too.
- The only route to opportunity starts with `winch-tally`, so the cheapest solution always passes through a
  dark room. The planner, the hints and the walkthrough player treat finding an item as free; lighting a lamp
  has to be free as well, and a hint that says "search the boathouse" must still make sense while it is dark.
- Tolley stands in a dark room. He should be visible and selectable before the lamp is lit (his own shuttered
  storm lantern is a reason for a small glow at his feet).
- No case field was added for this. The list of unlit rooms belongs in the diorama spec.

## 9. Rooms that should adjoin

`RoomAdjacency` pairs suspects whose rooms touch, and each pair can be overheard twice.

| Rooms | Pair | Topics they share |
|---|---|---|
| `watchRoom` above `quarters` | Marrow and Fane | The Fairweather Cup, the travelling case, the keepers, the boathouse, the storm |
| `kitchen` beside `boathouse` | Calder and Tolley | Where they were, the boathouse, the dark minutes, the lamp, the keepers, the Commission, the cup, the storm |

`kitchen` may also touch `lampStore` (nobody stands there). It should not touch `quarters`, or Calder and Fane
become a third pair.

## 10. What the diorama author must extend

Catalog:

- `Alibi/Scene/Kit/Diorama/DioramaCatalog.swift`: add `"fairweather-cup"` to `caseIDs` and to `spec(for:)`.
- New files, by the pattern of the other cases: `Scene/Dioramas/FairweatherCup.swift`,
  `Scene/Kit/Props/FairweatherCupProps.swift`, `Scene/Kit/Envelopes/FairweatherCupEnvelope.swift`,
  `Scene/Kit/Palette+FairweatherCup.swift`, `AlibiTests/Dioramas/FairweatherCupTests.swift`.

Tests whose lists were left alone this round because they need a playable case:

- `AlibiTests/Core/SaveResumeWalkthroughTests.swift`: `cases`.
- `AlibiTests/UI/UIFixtures.swift`: `campaignIDs`. With it, the tests that treat case 5 as the last card:
  `FrontDeskTests` (the browsed case after everything is closed, `nextCase(after: "wren-chart")`) and
  `CaseCardsTests` (card numbers 1 to 5).
- `AlibiTests/Core/CampaignStoreTests.swift`: any expectation that the last playable case is case 5.

Already extended this round (they need only the bundled file): `CaseCatalogTests.campaign`,
`CampaignContractTests.campaign`, `ProgressTests` in `SaveStoreTests.swift`, the catalog order in
`CampaignStoreTests`, the two lists in `HeadlineTests`, and `SergeantCases.ids`.

Things in the app that still assume five cases and become visible once case 6 is playable:

- `HeadlineBrief.mastheadTitles` has five titles, so case 6 reuses the first: its paper is "The Gull Ledger".
  It differs from case 1's only by the town.
- `CaseSelectView` lays its cards out eagerly, with a comment that there are five at most.
- `scripts/shots.sh` takes the case by `--case`, so it needs no list; the store screenshot set is chosen by
  hand and will want a sixth.

One thing that is visible already, while the case is bundled but hidden: `ResultsCard` passes
`store.catalogCases()` to `Commendations.earned`, so "The Whole File" and "Spotless Record" now ask for all six
cases and cannot be earned until case 6 can be played. Passing `availableCases()` there would keep them
earnable in the meantime.
