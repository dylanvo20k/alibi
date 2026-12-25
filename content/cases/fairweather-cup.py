"""Case 6: The Fairweather Cup. Gull Rock Light, the eve of the Fairweather Regatta, in a storm.

Culprit: Ines Calder, lighting engineer to the Harbour Commission. At 9:10 she opened the switchboard
with a key borrowed "for readings", tripped the lamp's cut-out and drew its fuse link, climbed to the
watch room in the dark while the head keeper nursed the standby burner a stair above, and carried
the cup down to the lifebuoy locker in the boathouse. Her survey report, typed before she landed,
already described "tonight's failure of the watch"; it stands the keepers down and orders an
automatic lamp from a company she directs.

Routes (all 3 groups needed):
- opportunity (single route, chain depth 1): winch tally -> Wynn Tolley's bunk story breaks ->
  Tolley, warmly asked (guarded, required), says he watched Calder cross the yard and lift the
  locker lid -> Calder's kitchen story breaks.
- means: the switchboard key found in her oilskin, the fuse link found in her instrument case,
  Silas Marrow's admission that he lent her the key, or Calder's admissions about either.
- motive: the survey report, or Calder's admission about it.

Red herrings: Wynn Tolley (said his bunk; he holed the tender and was patching it) and Commodore
Fane (said he rested; he went up to check the finial he once broke and glued). Silas Marrow only
withholds: he left the watch for a mantle and lent the key. Guarded: Tolley at the slip (required),
Marrow on Calder's supper question, Fane on the steps in the dark (both optional). Free clock
conflict: Fane "resting in the quarters" against the watch log's 9:02. Decoys: the insurance rider
in Fane's name (a planted motive) and a rotten heaving line on the lantern gallery.

The blackout matters in what people say: the stair lights share the lamp's circuit, the keepers
never move without a lantern, and the one person who crossed the tower and the yard in those eleven
minutes showed no light at all.
"""

from caselib import *

START = 20 * 60 + 30  # minutes after 8:30 pm
T = lambda clock: hm(clock, START)

# Tower top to bottom, then the foot of the rock.
ROOMS = {"lanternRoom": "glass", "watchRoom": "study", "quarters": "hall", "lampStore": "machinery",
         "kitchen": "service", "boathouse": "outdoors"}

topics = [
    topic("whereabouts", "Where they were", [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "all evening", "the whole time", "between", "went", "go", "leave", "stay", "stayed", "doing", "movements",
        "this evening", "tonight", "nine", "half past", "9:00", "9:30", "10:00"]),
    topic("cup", "The Fairweather Cup", [
        "cup", "fairweather cup", "fairweather", "silver", "trophy", "prize", "missing", "gone", "took", "taken",
        "who took", "who did it", "culprit", "stole", "steal", "stolen", "thief", "theft", "valuable", "supper"]),
    topic("travelling-case", "The travelling case", [
        "travelling case", "traveling case", "case", "baize", "lining", "catch", "finial", "lid", "glue", "glued",
        "mend", "mended", "repair", "repaired", "dropped", "drop", "damage", "damaged", "perfect order",
        "scratch"]),
    topic("watch", "The watch room", [
        "watch room", "watch", "on watch", "keeping watch", "guard", "guarding", "post", "left your post",
        "orders", "against orders", "unattended", "empty", "left the cup", "watch log", "log", "logged",
        "9:02", "9:05", "9:06"]),
    topic("lamp", "The lamp", [
        "lamp", "light", "lantern room", "beam", "went out", "went dark", "failed", "fail", "failure", "relit",
        "relight", "standby", "standby burner", "burner", "mantle", "mantles", "vapour", "forty years", "9:10",
        "9:21"]),
    topic("dark", "The eleven dark minutes", [
        "dark", "darkness", "blackout", "eleven minutes", "lantern", "lanterns", "hand lantern", "storm lantern",
        "torch", "match", "matches", "see anything", "saw anything", "hear", "heard", "steps", "footsteps",
        "stair", "stairs", "anyone", "someone", "passed"]),
    topic("switchboard", "The switchboard", [
        "switchboard", "board", "cut out", "cutout", "tripped", "trip", "circuit", "circuits", "fuse", "fuse link",
        "link", "carrier", "wiring", "electric", "electrical", "readings", "reading", "meter", "meters",
        "instrument", "instruments", "instrument case", "six"]),
    topic("key", "The switchboard key", [
        "key", "keys", "key ring", "ring", "tag", "key tag", "brass tag", "lent", "lend", "borrowed", "borrow",
        "loan", "lock", "locked", "unlocked", "8:50"]),
    topic("store", "The lamp store", [
        "lamp store", "store", "ledger", "store ledger", "signed out", "sign out", "drawn", "spares", "paraffin",
        "9:07"]),
    topic("boathouse", "The boathouse and the slip", [
        "boathouse", "slip", "slipway", "tender", "boat", "boats", "winch", "winch tally", "tally", "slate",
        "patch", "patching", "plank", "holed", "hull", "yard", "locker", "lifebuoy", "lifebuoys", "buoy", "buoys",
        "buoy locker", "bundle", "covered", "hide", "hid", "hidden", "hiding", "where is it", "where is the cup",
        "where is the cup now", "9:18"]),
    topic("report", "The survey report", [
        "report", "survey", "satchel", "typed", "typewriter", "dated", "date", "written", "wrote", "sentinel",
        "automatic", "automation", "contract", "firm", "company", "director", "motive", "why", "money", "profit",
        "gain"]),
    topic("keepers", "The keepers", [
        "keeper", "keepers", "marrow", "silas", "head keeper", "tolley", "wynn", "assistant", "lad", "retire",
        "retired", "retires", "retirement", "dismissed", "stood down", "pension", "grievance", "job", "posting",
        "service"]),
    topic("commission", "The Harbour Commission", [
        "commission", "harbour commission", "harbour", "engineer", "calder", "ines", "surveyor", "inspection",
        "standing orders", "rules", "manned", "unmanned"]),
    topic("regatta", "The regatta and the insurance", [
        "regatta", "race", "races", "racing", "yacht", "yachts", "club", "commodore", "fane", "aubrey", "chairman",
        "committee", "tomorrow", "insurance", "insured", "rider", "policy", "guineas", "value", "worth"]),
    topic("storm", "The storm", [
        "storm", "gale", "weather", "sea", "wind", "rain", "cut off", "landed", "landing", "supply boat",
        "relief boat", "tide", "wet", "oilskin", "oilskins", "soaked", "dry"]),
    topic("gallery", "The lantern gallery", [
        "gallery", "rail", "line", "heaving line", "rope", "coil", "lowered", "lower", "window", "outside",
        "flagstaff"]),
    topic("quarters", "The quarters", [
        "quarters", "bunk", "bunks", "bed", "asleep", "sleep", "sleeping", "slept", "rest", "rested", "resting",
        "turned in", "baggage", "blanket"]),
]

facts = [
    fact("f-watch", "Silas Marrow takes the watch. The Fairweather Cup is set in its travelling case on the watch room table.",
         ["watch", "cup"], T("20:30"), "Watch room", "watchRoom", ["marrow"]),
    fact("f-tender", "Wynn Tolley hauls the tender up the slip and begins patching the plank he sprang that afternoon.",
         ["boathouse"], T("20:40"), "Boathouse", "boathouse", ["tolley"]),
    fact("f-key", "Ines Calder asks Silas Marrow for the switchboard key, for readings, and he gives it to her off his ring.",
         ["key"], T("20:50"), "Watch room", "watchRoom", ["calder", "marrow"]),
    fact("f-fane-up", "Commodore Fane comes up through the watch room on his way to the lantern, saying he wants a look at the weather.",
         ["watch"], T("21:02"), "Watch room", "watchRoom", ["fane"]),
    fact("f-marrow-leaves", "Silas Marrow leaves the watch room and the cup to fetch a mantle from the lamp store, against orders.",
         ["watch", "store"], T("21:05"), "Watch room", "watchRoom", ["marrow"]),
    fact("f-fane-cup", "Commodore Fane finds the watch room empty and lifts the lid of the travelling case. The cup is there and its glued finial has held.",
         ["watch", "travelling-case"], T("21:06"), "Watch room", "watchRoom", ["fane"]),
    fact("f-mantle", "Silas Marrow signs a mantle out of the lamp store ledger.", ["store"], T("21:07"), "Lamp store",
         "lampStore", ["marrow"]),
    fact("f-dark", "Ines Calder unlocks the switchboard, trips the lamp's cut-out and draws its fuse link. The lamp and the stair lights go out.",
         ["switchboard", "lamp", "dark"], T("21:10"), "Lamp store", "lampStore", ["calder"]),
    fact("f-burner", "Silas Marrow, in the lantern room with his hand lantern, starts warming the standby burner.",
         ["lamp"], T("21:10"), "Lantern room", "lanternRoom", ["marrow"]),
    fact("f-taken", "Ines Calder lifts the cup out of its travelling case in the dark and puts it under her oilskin.",
         ["cup", "dark"], T("21:13"), "Watch room", "watchRoom", ["calder"]),
    fact("f-seen", "Wynn Tolley, under the tender, watches Ines Calder cross the yard without a lantern, lift the lid of the lifebuoy locker and put a bundle inside.",
         ["boathouse", "dark"], T("21:18"), "Boathouse", "boathouse", ["calder", "tolley"]),
    fact("f-back", "Ines Calder is back at the kitchen table by the stove.", ["whereabouts"], T("21:20"), "Kitchen",
         "kitchen", ["calder"]),
    fact("f-relit", "The standby burner comes to light and the lamp shows again.", ["lamp"], T("21:21"),
         "Lantern room", "lanternRoom", ["marrow"]),
    fact("f-discovered", "Silas Marrow comes down to the watch room and finds the travelling case empty.", ["cup"],
         T("21:23"), "Watch room", "watchRoom", ["marrow"]),
    fact("f-report", "Ines Calder's survey report was typed before she landed and already describes tonight's failure of the watch. She is a director of the company it recommends.",
         ["report"]),
    fact("f-finial", "Commodore Fane dropped the cup at the spring dinner and glued its finial back himself.",
         ["travelling-case"]),
    fact("f-plank", "Wynn Tolley sprang a plank of the tender against the landing that afternoon and has told nobody.",
         ["boathouse"]),
    fact("f-retired", "The Harbour Commission retires Silas Marrow the day after the regatta.", ["keepers"]),
]

slip_witness = [cl("tolley-saw/admission")]

calder = suspect(
    "calder", "Ines Calder", "Lighting engineer to the Harbour Commission",
    persona(
        "Cool and exact, an engineer who speaks in readings, circuits and clauses and finishes every sentence she begins.",
        "Composed and faintly impatient, as though each question were a form to be filled in.",
        ["Detective.", "To be precise,", "As I noted,", "Plainly:"],
        "steady"),
    [
        truth("calder-survey", "commission",
              "I am lighting engineer to the Harbour Commission. I landed at four to survey the lamp before the regatta. Gull Rock is the last manned light on this stretch of coast."),
        lie("calder-whereabouts", "whereabouts",
            "I was at the kitchen table by the stove from nine o'clock, writing up my readings, until the lamp came back. I did not leave the kitchen.",
            "Very well. At ten past nine I left the kitchen, went up the tower in the dark and came down with the cup. I was in the boathouse at eighteen minutes past and back by the stove before the lamp was relit.",
            slip_witness, "f-taken",
            cover_places=[at("calder", "kitchen", T("21:00"), T("21:21"))],
            truth_places=[at("calder", "kitchen", T("21:00"), T("21:09")), at("calder", "lampStore", T("21:10")),
                          at("calder", "watchRoom", T("21:13")), at("calder", "boathouse", T("21:18")),
                          at("calder", "kitchen", T("21:20"), T("22:00"))]),
        lie("calder-yard", "boathouse",
            "I have not crossed the yard since I landed. The boathouse is Mr Tolley's concern, not the Commission's.",
            "Yes. I crossed the yard at eighteen minutes past nine with no lantern and a bundle under my oilskin. I did not know Mr Tolley was under the tender.",
            slip_witness, "f-seen",
            truth_places=[at("calder", "boathouse", T("21:18")), at("tolley", "boathouse", T("21:18"))]),
        withhold("calder-locker", "boathouse",
                 "I would not know where to begin looking. I survey lamps, Detective. I do not find silver.",
                 "The cup is in the lifebuoy locker in the boathouse, under the buoys, wrapped in a towel. It has not a mark on it. It was never going any further than that.",
                 [cl("calder-whereabouts/admission"), cl("calder-yard/admission")], "f-seen",
                 truth_places=[at("calder", "boathouse", T("21:18"))]),
        lie("calder-key", "key",
            "I carry no keys on this rock. A surveyor is shown what she asks to see, by a keeper, and that is all.",
            "Mr Marrow lent me the switchboard key at ten to nine, for readings. It was in my oilskin pocket. I do not dispute it.",
            [ev("key-tag"), cl("marrow-key/admission")], "f-key",
            truth_places=[at("calder", "watchRoom", T("20:50")), at("marrow", "watchRoom", T("20:50"))]),
        lie("calder-fuse", "switchboard",
            "I took my readings at the switchboard at six, with Mr Marrow at my elbow. I have not touched the board since.",
            "That is the lamp circuit's fuse link, and it was in my instrument case. I drew it. Without it the cut-out will not close again from the board.",
            [ev("fuse-link")], "f-dark"),
        lie("calder-lamp", "lamp",
            "Lamps of that age fail. Salt gets into the contacts and one night they go. I have been telling the Commission so for two years.",
            "No. It did not fail. The cut-out was tripped by hand and the fuse link drawn. Any engineer would see that in a moment.",
            [ev("switchboard"), ev("fuse-link")], "f-dark"),
        withhold("calder-report", "report",
                 "My report is the Commission's property until it is filed. I do not discuss a survey before it is finished.",
                 "It was typed in my office before I sailed, and it is dated tonight. With a failure of the watch on the Commission's table, the keepers are stood down and my company's automatic lamp is ordered.",
                 [ev("report")], "f-report"),
        truth("calder-dark", "dark",
              "The stair lights are on the lamp's circuit. When the lamp goes, the stair goes dark from top to bottom. I noted that as a weakness this afternoon."),
        truth("calder-keepers", "keepers",
              "Mr Marrow is retired after the regatta whatever I write. Mr Tolley is young. A shore posting would be found for him."),
        truth("calder-cup", "cup",
              "A silver cup for gentlemen who race yachts. I saw it at supper. I am told it is valuable, and I am sure it is well insured."),
        truth("calder-storm", "storm",
              "Nothing has landed since the supply boat put me ashore at four, and nothing will before the morning tide."),
    ],
    "That is outside my survey. I have nothing to tell you about it.",
    "Shall we keep to the evening, Detective? I can account for mine.",
    "I do not see what that has to do with me.",
)

marrow = suspect(
    "marrow", "Silas Marrow", "Head keeper of Gull Rock Light",
    persona(
        "Slow and weathered, a keeper of forty years who speaks in watches, bearings and the state of the glass.",
        "Proud and stiff-backed about his light, though he gives ground when he is pushed hard.",
        ["Aye.", "I'll say this:", "Forty years,", "Mark it down:"],
        "yieldsToPressure"),
    [
        withhold("marrow-watch", "watch",
                 "I took the watch at half past eight and I kept it. That cup was in my charge, and I do not walk away from a charge.",
                 "At five past nine I went down to the store for a mantle, against orders, with the Commodore still up in the lantern. I was back in the lantern room when the lamp went, and the standby burner kept me there until 9:21.",
                 [ev("store-ledger"), cl("fane-rest/admission")], "f-marrow-leaves",
                 truth_places=[at("marrow", "watchRoom", T("20:30"), T("21:05")),
                               at("marrow", "lampStore", T("21:07"), T("21:09")),
                               at("marrow", "lanternRoom", T("21:10"), T("21:22"))]),
        truth("marrow-visitor", "watch",
              "The Commodore came up through the watch room at two minutes past nine and went on up to the lantern. For a look at the weather, he said. I logged it.",
              "f-fane-up", places=[at("fane", "watchRoom", T("21:02"))]),
        withhold("marrow-key", "key",
                 "The switchboard key lives on my ring, and my ring lives on my belt. Nobody else on this rock has call to touch it.",
                 "At ten to nine Miss Calder came up to the watch room and asked for the switchboard key, for readings. I took it off my ring and gave it to her. I have not had it back.",
                 [ev("key-tag"), ev("switchboard")], "f-key",
                 truth_places=[at("marrow", "watchRoom", T("20:50")), at("calder", "watchRoom", T("20:50"))]),
        truth("marrow-lamp", "lamp",
              "At ten past nine the lamp went black, and the stair lights with it. I lit the standby burner by my hand lantern. It takes ten minutes to warm and you do not leave it. It showed at 9:21.",
              "f-burner", places=[at("marrow", "lanternRoom", T("21:10"), T("21:22"))]),
        guarded("marrow-burner", "lamp",
                "Supper talk is supper talk. I do not carry it to detectives.",
                "At supper Miss Calder asked how long the standby burner takes to light. Ten minutes, I told her, and no keeper leaves it while it warms. She wrote that down.",
                2),
        truth("marrow-retire", "keepers",
              "Forty years I have kept this light, and the Commission retires me the day after the regatta. They sent a letter. Not a man; a letter.",
              "f-retired"),
        truth("marrow-cup", "cup",
              "The cup sits in the watch room the night before the regatta because that is the one room on the rock with a keeper awake in it. Forty years, and it has never gone astray."),
        truth("marrow-case", "travelling-case",
              "An oak case lined in green baize, with a brass catch and no lock. The Commodore lets nobody else lift the lid. He is very particular about that lid."),
        truth("marrow-storm", "storm",
              "Nothing has come on or off this rock since four o'clock. Whoever has the cup is still here, and so is the cup."),
        truth("marrow-gallery", "gallery",
              "That line has hung off the gallery rail since the spring gales took the flagstaff. It would not bear the weight of a teacup."),
        truth("marrow-boathouse", "boathouse",
              "Tolley has charge of the boathouse and the tender. The lifebuoy locker is by the slip door and is never locked. That is the whole point of it."),
        truth("marrow-switchboard", "switchboard",
              "The switchboard is in the lamp store behind a locked door. The lamp, the stair lights and the fog bell all run from it."),
        truth("marrow-store", "store",
              "Every mantle and every gallon is signed out of the store ledger with the time. The Commission counts mantles like sovereigns."),
    ],
    "I could not tell you. I keep a light, not a notebook.",
    "Ask me about the light or the rock. Those I know.",
    "That is nothing to me.",
)

tolley = suspect(
    "tolley", "Wynn Tolley", "Assistant keeper",
    persona(
        "Young and quick, a fisherman's son who runs his words together and calls the tender 'her'.",
        "Friendly and anxious to be liked; he goes quiet the moment a voice is raised.",
        ["Right, so,", "Thing is,", "Truth is,", "Lord,"],
        "opensToWarmth"),
    [
        lie("tolley-bunk", "whereabouts",
            "I turned in at half past eight, straight after supper. I was in my bunk till Mr Marrow shouted down the stair that the cup was gone.",
            "I wasn't in my bunk. I was on the slip from twenty to nine, under the tender, patching a plank. I stove it in against the landing this afternoon, and I haven't told Mr Marrow.",
            [ev("winch-tally")], "f-tender",
            cover_places=[at("tolley", "quarters", T("20:30"), T("21:23"))],
            truth_places=[at("tolley", "boathouse", T("20:40"), T("21:35")),
                          at("tolley", "quarters", T("21:40"), T("22:00"))]),
        guarded("tolley-saw", "boathouse",
                "The boathouse has been shut up since the storm came on. There's nothing out there tonight but spray.",
                "At eighteen minutes past nine Miss Calder crossed the yard with no lantern and a bundle under her oilskin. She struck a match at the lifebuoy locker, lifted the lid and put the bundle inside. I kept still under the tender.",
                3, "f-seen",
                truth_places=[at("tolley", "boathouse", T("21:18")), at("calder", "boathouse", T("21:18"))],
                needs=[ev("winch-tally")]),
        truth("tolley-tender", "boathouse",
              "The tender's the only boat the rock has. Sixteen foot, clinker built. I look after her like she was my own."),
        truth("tolley-lanterns", "dark",
              "Mr Marrow and me have a storm lantern each, and we don't stir without one. Rule of the rock: nobody crosses the yard at night without a light."),
        truth("tolley-marrow", "keepers",
              "Mr Marrow taught me the lamp, the log and the glass. He's hard, but he's fair, and nobody on this coast knows a light like him."),
        truth("tolley-case", "travelling-case",
              "I carried the travelling case up the stair myself at six. The Commodore came behind me the whole way, telling me to keep it level and mind the lid."),
        truth("tolley-calder", "commission",
              "Miss Calder's been over every inch of the rock since four with her meters and her notebook. At supper she asked how I'd like a shore posting."),
        truth("tolley-lamp", "lamp",
              "Forty years that lamp's shown every night. I'd never once seen the rock without the beam going over it."),
        truth("tolley-cup", "cup",
              "It's a grand thing, the cup. Silver, with a little racing yacht on the lid. I'd never seen it out of its case till supper."),
        truth("tolley-storm", "storm",
              "The relief boat can't come near in this sea. Morning tide at the earliest, and only if the wind drops."),
    ],
    "Couldn't say. I'd only be guessing, and I'd sooner not.",
    "Ask me about the boats or the lamp. I know those.",
    "I don't follow. What's that to do with me?",
)

fane = suspect(
    "fane", "Commodore Aubrey Fane", "Chairman of the Fairweather Regatta",
    persona(
        "Booming and clubbable, a yachtsman who talks in racing terms and expects the room to agree with him.",
        "Genial until he is crossed, then full of bluster that does not last.",
        ["Now look here,", "Good heavens,", "Between ourselves,", "Dash it,"],
        "yieldsToPressure"),
    [
        lie("fane-rest", "whereabouts",
            "I went to the quarters at a quarter to nine to rest before tomorrow's racing, and I did not stir until the lamp came back.",
            "Very well. At two minutes past nine I went up, told Marrow I wanted the weather, and waited in the lantern. When he went down I looked in the case. The cup was there at six minutes past, and the watch room was empty.",
            [ev("watch-log"), cl("marrow-visitor/truth")], "f-fane-cup",
            cover_places=[at("fane", "quarters", T("20:45"), T("21:21"))],
            truth_places=[at("fane", "quarters", T("20:45"), T("21:02")), at("fane", "watchRoom", T("21:02")),
                          at("fane", "lanternRoom", T("21:03"), T("21:06")), at("fane", "watchRoom", T("21:06")),
                          at("fane", "quarters", T("21:08"), T("22:00"))]),
        lie("fane-finial", "travelling-case",
            "The cup is in perfect order. It has been in my keeping all year and has never had so much as a scratch.",
            "I dropped it at the spring dinner and the finial came off the lid. I glued it back myself and told nobody. I went up tonight to see whether the glue had held.",
            [ev("travelling-case")], "f-finial"),
        guarded("fane-steps", "dark",
                "I heard the wind and the sea. One does not listen at doors in a blackout.",
                "While the lamp was out, somebody went up past the quarters with no lantern, and came down some minutes later, slowly, as one carries a full tray. A keeper would have shown a light.",
                2, "f-taken"),
        truth("fane-insurance", "regatta",
              "Of course the cup is insured, and the rider is in my name. I am chairman. It pays the club, not me. Read the second page."),
        truth("fane-cup", "cup",
              "The Fairweather Cup has been raced for since my grandfather's day. Four hundred guineas of silver, and worth ten times that to the club."),
        truth("fane-marrow", "keepers",
              "Marrow is the best keeper on this coast, and the Commission retires him the day after the regatta. I spoke against it at the Harbour board, for what that was worth."),
        truth("fane-calder", "commission",
              "Miss Calder told me at supper that in five years no light on this coast would need a keeper. She said it in front of Marrow."),
        truth("fane-bunk", "quarters",
              "The lad's bunk was empty when I went to rest, with the blanket folded square. I thought nothing of it at the time."),
        truth("fane-tender", "boathouse",
              "The lad brought us in from the supply boat in the tender, with the cup on my knees. He came in hard against the landing. I heard something crack."),
        truth("fane-storm", "storm",
              "If this sea holds there will be no racing tomorrow at all. Thirty yachts are sitting in harbour waiting on that cup."),
    ],
    "Haven't the faintest idea. Not my department.",
    "Let's not drift. Ask me something I can answer.",
    "And what am I supposed to make of that?",
)

evidence = [
    item("travelling-case", "Travelling case",
         "An oak case lined in green baize stands open on the watch room table, empty. The brass catch was lifted, not forced. In the hollow where the lid's finial rests there is a bead of dried glue."),
    item("watch-log", "Watch log",
         "8:30 S. Marrow on watch. Cup received, in its case. 9:02 Commodore Fane up to the lantern, for the weather. 9:10 Lamp out. 9:21 Relit on the standby burner. Nothing is entered between 9:02 and 9:10.",
         places=[at("marrow", "watchRoom", T("20:30")), at("fane", "watchRoom", T("21:02"))]),
    item("store-ledger", "Lamp store ledger",
         "Mantles, standby burner: one drawn at 9:07 pm, signed S.M. The entry above it is three days old.",
         places=[at("marrow", "lampStore", T("21:07"))]),
    item("switchboard", "Switchboard cut-out",
         "The switchboard door stands unlocked, its lock unmarked. Inside, the lamp circuit's cut-out is tripped and its fuse carrier is empty. The lamp and the stair lights share the one circuit."),
    item("key-tag", "Switchboard key",
         "A key on a brass tag stamped SWITCHBOARD, HEAD KEEPER. It was in the pocket of a Harbour Commission oilskin hung by the kitchen stove. The oilskin is wet through."),
    item("winch-tally", "Winch tally",
         "The slate by the boathouse winch. Tender hauled out, 8:40 pm, W.T. Nothing is chalked for letting her back, and the winch handle is still shipped."),
    item("report", "Survey report",
         "Report of survey, Gull Rock Light, by I. Calder, typed and dated tonight; the rock has no typewriter. Section 4, 'Tonight's failure of the watch', recommends the keepers be stood down and an automatic lamp ordered from the Sentinel Lamp Company. Pinned to it is Sentinel's contract, signed I. Calder, director."),
    item("fuse-link", "Fuse link",
         "A porcelain fuse link marked LAMP CIRCUIT, wrapped in a handkerchief among the meters in the Harbour Commission instrument case."),
    item("rider", "Insurance rider",
         "A rider to the regatta's policy insuring the Fairweather Cup against loss for four hundred guineas, in the name of Commodore A. Fane. It was taken out last month.",
         decoy=True),
    item("heaving-line", "Heaving line",
         "A coil of light line made fast to the lantern gallery rail, its end hanging a little way down the tower. It is grey with weather and frayed through in two places.",
         decoy=True),
]

contradictions = [
    contradiction("calder-whereabouts/cover", "tolley-saw/admission",
                  "Ines Calder says she never left the kitchen, but Wynn Tolley watched her cross the yard to the boathouse at eighteen minutes past nine."),
    contradiction("calder-yard/cover", "tolley-saw/admission",
                  "Ines Calder says she has not crossed the yard since she landed, but Wynn Tolley saw her at the lifebuoy locker with a bundle under her oilskin."),
    contradiction("calder-key/cover", "marrow-key/admission",
                  "Ines Calder says she carries no keys on the rock, but Silas Marrow lent her the switchboard key at ten to nine."),
    contradiction("tolley-bunk/cover", "fane-bunk/truth",
                  "Wynn Tolley says he was in his bunk from half past eight, but Commodore Fane found that bunk empty with the blanket folded."),
    contradiction("fane-rest/cover", "marrow-visitor/truth",
                  "Commodore Fane says he did not stir from the quarters, but Silas Marrow logged him coming up through the watch room at two minutes past nine."),
    contradiction("marrow-watch/deflection", "fane-rest/admission",
                  "Silas Marrow says he never left the watch, but Commodore Fane found the watch room empty at six minutes past nine."),
]

sol = solution(
    "calder",
    "Ines Calder's survey report, typed before she landed, already described tonight's failure of the watch. It would see the keepers stood down and her own company's automatic lamp ordered for Gull Rock.",
    "She borrowed the switchboard key for readings, tripped the lamp's cut-out and drew its fuse link at 9:10, climbed to the empty watch room in the dark, and hid the cup in the lifebuoy locker in the boathouse.",
    "Ines Calder took the Fairweather Cup. With the switchboard key she had borrowed for readings, she tripped the lamp's cut-out and drew its fuse link, climbed to the empty watch room in the dark and carried the cup to the lifebuoy locker in the boathouse. Wynn Tolley saw her from under the tender. Her report on the failure of the watch was typed before she landed.",
    [
        group("opportunity", cl("calder-whereabouts/admission"), cl("calder-yard/admission")),
        group("means", ev("key-tag"), ev("fuse-link"), cl("marrow-key/admission"), cl("calder-key/admission"),
              cl("calder-fuse/admission")),
        group("motive", ev("report"), cl("calder-report/admission")),
    ],
    3,
    "Very well. The report was typed before I sailed; it wanted only a night to match it. Ten minutes on the standby burner, Mr Marrow told me, so I gave the rock eleven. The cup is in the lifebuoy locker, quite unmarked. I never wanted the silver, Detective. Only a light that needs no keepers.",
    "You have named the right person, Detective, but you have not shown your working. I do not sign off a finding on a name alone.",
)

walkthrough = [
    take("travelling-case"), take("watch-log"), take("store-ledger"), take("switchboard"), take("key-tag"),
    take("winch-tally"), take("report"), take("fuse-link"),
    ask("tolley", "Where were you this evening, Wynn?", ["tolley-bunk/cover"], tone="warm"),
    ask("tolley", "Tell me about the tender you look after.", ["tolley-saw/deflection", "tolley-tender/truth"],
        tone="warm"),
    present("tolley", ev("winch-tally"), ["tolley-bunk", "tolley-saw"], tone="warm"),
    pin("tolley-saw/admission"),
    ask("calder", "Where were you when the lamp went out?", ["calder-whereabouts/cover"]),
    confront("calder", "tolley-saw/admission", ["calder-whereabouts", "calder-yard"]),
    pin("calder-whereabouts/admission"),
    present("calder", ev("report"), ["calder-report"]),
    ask("marrow", "Did you leave the watch room tonight?", ["marrow-watch/deflection"], tone="pressing"),
    present("marrow", ev("store-ledger"), ["marrow-watch"], tone="pressing", opens=["marrow-burner"]),
    ask("fane", "Where were you all evening, Commodore?", ["fane-rest/cover"], tone="pressing"),
    present("fane", ev("watch-log"), ["fane-rest"], tone="pressing", opens=["fane-steps"]),
    present("fane", ev("travelling-case"), ["fane-finial"], tone="pressing"),
    accuse("calder", [cl("calder-whereabouts/admission"), ev("key-tag"), ev("report")]),
]

CASE = case(
    "fairweather-cup", "The Fairweather Cup",
    "On the eve of the Fairweather Regatta a storm has cut Gull Rock Light off from the shore. The regatta's silver cup was kept overnight in the watch room, in its travelling case. At 9:10 pm the lamp went dark for the first time in forty years. When it was relit at 9:21 the case was empty. No one was hurt and nothing else was touched. Four people had the chance to take it. Question them, collect their statements, and show who took the cup and how.",
    "Gull Rock Light is cut off by a storm on the eve of the Fairweather Regatta, whose silver cup was kept overnight in the watch room. At 9:10 pm the lamp went dark for the first time in forty years; when it was relit at 9:21 the cup's travelling case was empty. A detective is asking everyone about the evening.",
    8,
    meta(order=6, revision=1, location="Gull Rock Light",
         tagline="The lamp goes dark, and the regatta cup goes with it.",
         difficulty=4, tell=False, par=18, tutorial=False, clock_start=START, clock_end=START + 90,
         rooms=ROOMS, voices={"calder": "viola", "marrow": "bassoon", "tolley": "clarinet", "fane": "horn"}),
    topics, facts, [calder, marrow, tolley, fane], evidence, contradictions, sol,
    staging(
        {"travelling-case": "watchRoom", "watch-log": "watchRoom", "store-ledger": "lampStore",
         "switchboard": "lampStore", "key-tag": "kitchen", "winch-tally": "boathouse", "report": "kitchen",
         "fuse-link": "quarters", "rider": "quarters", "heaving-line": "lanternRoom"},
        {"report": ("surveySatchel", "the survey satchel under the kitchen table"),
         "fuse-link": ("instrumentCase", "the Commission instrument case among the baggage in the quarters"),
         "key-tag": ("oilskinPocket", "the pocket of the wet oilskin hung by the kitchen stove")},
        dict(name="The Fairweather Cup", home="watchRoom", hidden="boathouse",
             container="the lifebuoy locker, under the buoys", containerID="buoyLocker")),
    walkthrough,
    expect("solved", ["opportunity", "means", "motive"], 3),
)
