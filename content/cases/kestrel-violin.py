"""Case 2: The Kestrel Violin. The Aurora Limited, snowed in at Halvard Pass.

Culprit: Rufus Hale, the steward. While the conductor was outside clearing the points lamp, Hale
took the carriage key from the galley hook, let himself into Compartment 3 and hid the violin in
the galley bread bin, to hand over at Corran Junction and clear a debt.

Routes (2 of 3 needed):
- opportunity: Hale's galley story, broken by the order slips, by Brandt's view of the empty
  galley, or by Fenn finding the galley empty (both admissions: the optional chain).
- means: Brandt's admission about the hook (punch card, violin case or the hook itself), or Hale's
  own key admission, which only Brandt's words can break (optional Face to Face).
- motive: the telegram draft, or Hale's admissions about it and about his debt.

Red herring: Odile Fenn, who says she slept but went to the luggage van for a letter that shows
she is leaving her employer. Guarded (optional): Hale's debt (warmth), Brandt on the hook (pressure).
Free clock conflicts: Fenn "asleep in Compartment 4" against the tag book and against Brandt
finding her in the van at 11:40.
"""

from caselib import *

START = 22 * 60  # minutes after 10 pm
T = lambda clock: hm(clock, START)

ROOMS = {"luggageVan": "carriage", "galley": "service", "diningSaloon": "hall", "compartments": "carriage",
         "conductorCabin": "study"}

topics = [
    topic("whereabouts", "Where they were", [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "all night", "all evening", "the whole time", "between", "went", "go", "leave", "left", "stay", "stayed",
        "doing", "movements", "after the recital", "asleep", "sleep", "slept", "sleeping", "bed", "awake",
        "eleven", "half past", "11", "11:20", "11:30"]),
    topic("violin", "The Kestrel Violin", [
        "violin", "kestrel", "fiddle", "instrument", "scroll", "carved", "bird", "missing", "gone", "vanished",
        "disappeared", "stole", "steal", "stolen", "thief", "theft", "took", "take", "taken", "who did it",
        "who took", "culprit", "midnight", "12:00", "found", "discovered", "alarm", "where is it", "worth",
        "valuable", "cremona"]),
    topic("violin-case", "The case in Compartment 3", [
        "violin case", "case", "compartment 3", "compartment three", "door", "locked", "lock", "opened", "open",
        "forced", "berth", "latch", "rosin", "strings", "marks", "scratch", "scratches"]),
    topic("galley", "The galley and the bells", [
        "galley", "kitchen", "glasses", "polishing", "polish", "bell", "bells", "order slips", "slips", "slip",
        "order", "orders", "cocoa", "hot water", "counter", "compartment 5", "11:18", "11:35", "answered",
        "answer", "steward", "window", "see anyone", "saw anyone", "anyone", "nobody", "empty"]),
    topic("keys", "The carriage key", [
        "key", "carriage key", "chain", "hook", "key hook", "unlock", "unlocked", "pass key", "borrow",
        "borrowed", "lend", "lent", "hung", "hang", "hanging", "11:10", "11:40"]),
    topic("rounds", "The conductor's rounds", [
        "rounds", "round", "punch card", "punch", "punched", "card", "patrol", "lantern", "points", "points lamp",
        "lamp", "outside", "ice", "signal", "11:05", "11:45", "conductor", "brandt"]),
    topic("luggage", "The luggage van", [
        "luggage", "luggage van", "van", "trunk", "trunks", "tag book", "tag", "tags", "baggage", "bags",
        "signed out", "sign out", "11:32", "music trunk", "see", "saw", "seen"]),
    topic("bread-bin", "The bread bin", [
        "bread bin", "bread", "bin", "rolls", "lid", "squeak", "squeaked", "squeaking", "hide", "hid", "hidden",
        "hiding", "tablecloth", "where is the violin now"]),
    topic("recital", "The recital", [
        "recital", "concert", "played", "play", "playing", "performance", "piano", "music", "supper", "10:00",
        "10:50", "last seen", "last saw", "audience", "applause", "saloon", "dining saloon"]),
    topic("telegram", "The telegram draft", [
        "telegram", "wire", "telegraph", "draft", "pad", "parcel", "junction", "corran", "corran junction", "r h",
        "message", "sent", "send", "handwriting", "writing"]),
    topic("money", "Money and debts", [
        "money", "debt", "debts", "owe", "owed", "owes", "wages", "pay", "paid", "brennick", "motive", "settle",
        "settles", "in full", "afford", "trouble", "troubles", "creditor"]),
    topic("snow", "The snow and the delay", [
        "snow", "snowed", "drift", "drifts", "stuck", "stopped", "delay", "delayed", "halvard", "halvard pass",
        "pass", "plough", "rails", "train", "weather", "storm", "9:40", "morning"]),
    topic("moraes", "Lidia Moraes", [
        "moraes", "lidia", "soloist", "employer", "accompanist", "accompany", "quartet", "aldermann", "letter",
        "leaving", "job", "post", "twelve years", "work for", "grievance", "credit"]),
    topic("glove", "The grey glove", [
        "glove", "gloves", "grey glove", "kid glove", "dropped", "lost", "corridor floor", "corridor"]),
]

facts = [
    fact("f-stopped", "The Aurora Limited stops at Halvard Pass at 9:40 pm with snow over the rails.", ["snow"],
         None, "Halvard Pass"),
    fact("f-recital", "Lidia Moraes plays for the carriage in the dining saloon, with Odile Fenn at the piano. Rufus Hale serves cocoa.",
         ["recital"], 0, "Dining saloon", "diningSaloon", ["fenn", "hale"]),
    fact("f-telegram", "Rufus Hale writes a telegram draft to a man at Corran Junction. The line is down and it is never sent.",
         ["telegram", "money"], T("22:55"), "Galley", "galley", ["hale"]),
    fact("f-locked", "Lidia Moraes puts the violin in its case in Compartment 3, locks the door and goes back to the saloon.",
         ["violin", "violin-case"], T("23:00"), "Compartment 3", "compartments"),
    fact("f-key-hung", "Ansel Brandt hangs the carriage key on the galley hook and goes outside to clear the points lamp.",
         ["keys", "rounds"], T("23:10"), "Galley", "galley", ["brandt"]),
    fact("f-key-taken", "Rufus Hale takes the carriage key from the galley hook.", ["keys"], T("23:20"), "Galley",
         "galley", ["hale"]),
    fact("f-violin-taken", "Rufus Hale lets himself into Compartment 3, takes the violin out of its case, wraps it in a tablecloth and locks the door again.",
         ["violin", "violin-case"], T("23:22"), "Compartment 3", "compartments", ["hale"]),
    fact("f-fenn-passes", "Odile Fenn walks through the empty galley on her way to the luggage van.", ["galley", "luggage"],
         T("23:29"), "Galley", "galley", ["fenn"]),
    fact("f-fenn-trunk", "Odile Fenn signs her music trunk out in the luggage van.", ["luggage"], T("23:32"),
         "Luggage van", "luggageVan", ["fenn"]),
    fact("f-hidden", "Rufus Hale puts the violin in the galley bread bin under the rolls. Odile Fenn hears the lid from the van.",
         ["bread-bin"], T("23:32"), "Galley", "galley", ["hale"]),
    fact("f-bell", "Rufus Hale answers the 11:18 bell from Compartment 5.", ["galley"], T("23:35"), "Compartment 5",
         "compartments", ["hale"]),
    fact("f-key-back", "Rufus Hale hangs the carriage key back on the galley hook.", ["keys"], T("23:38"), "Galley",
         "galley", ["hale"]),
    fact("f-brandt-back", "Ansel Brandt comes in through the luggage van and finds Odile Fenn at her trunk.",
         ["luggage", "rounds"], T("23:40"), "Luggage van", "luggageVan", ["brandt", "fenn"]),
    fact("f-key-retrieved", "Ansel Brandt takes the carriage key back from the galley hook.", ["keys"], T("23:41"),
         "Galley", "galley", ["brandt"]),
    fact("f-discovered", "Lidia Moraes unlocks Compartment 3 and finds the case open and the violin gone.",
         ["violin", "violin-case"], T("24:00"), "Compartment 3", "compartments"),
    fact("f-debt", "Rufus Hale owes a moneylender in Brennick more than a year's wages.", ["money"]),
]

hale_galley_breakers = [ev("order-slips"), cl("brandt-galley/admission"), cl("fenn-whereabouts/admission")]
fenn_breakers = [ev("tag-book"), cl("brandt-fenn/truth"), cl("brandt-galley/admission")]

hale = suspect(
    "hale", "Rufus Hale", "Steward of the sleeping car",
    persona(
        "Warm and chatty, a railwayman's son who likes to tell you what is for breakfast and how the line ran in his father's day.",
        "Obliging and cheerful, always ready with a cup of something hot.",
        ["Now then,", "Truth be told,", "Well,", "Ah,"],
        "opensToWarmth"),
    [
        truth("hale-recital", "recital",
              "I kept the cocoa going in the saloon through the whole recital, ten till ten to eleven. Miss Moraes played like the snow had stopped to listen.",
              "f-recital", places=[at("hale", "diningSaloon", T("22:00"), T("22:50"))]),
        truth("hale-violin", "violin",
              "The Kestrel's the one with the little bird carved on the scroll. Miss Moraes says it's worth more than this whole carriage, and I believe her."),
        lie("hale-whereabouts", "whereabouts",
            "From eleven until Miss Moraes called out at midnight I was in the galley, polishing glasses. I never set foot outside it.",
            "I wasn't in the galley the whole time. At 11:20 I went along to the compartments, and I was back in the galley by 11:32.",
            hale_galley_breakers, "f-violin-taken",
            cover_places=[at("hale", "galley", T("23:00"), T("24:00"))],
            truth_places=[at("hale", "galley", T("22:55"), T("23:20")), at("hale", "compartments", T("23:21"), T("23:31")),
                          at("hale", "galley", T("23:32"), T("23:34")), at("hale", "galley", T("23:38"), T("24:00"))]),
        lie("hale-galley", "galley",
            "Every bell tonight I answered inside a minute. Look at my slips if you like; it's all written down.",
            "The 11:18 bell from Compartment 5 waited until 11:35. I wasn't in the galley to hear it.",
            [ev("order-slips"), cl("brandt-galley/admission")], "f-bell",
            truth_places=[at("hale", "compartments", T("23:35"), T("23:37"))]),
        lie("hale-keys", "keys",
            "I've never once held the carriage key. Mr Brandt keeps it on his chain, day and night.",
            "Mr Brandt's key was hanging on the galley hook. I took it down at 11:20, opened Compartment 3, and had it back on the hook before he came in.",
            [cl("brandt-keys/admission")], "f-key-taken",
            truth_places=[at("hale", "galley", T("23:20")), at("hale", "compartments", T("23:22"))]),
        withhold("hale-bread-bin", "bread-bin",
                 "The bread bin holds tomorrow's rolls, and not many of those with the line blocked.",
                 "The violin is in the bread bin, wrapped in a tablecloth under the rolls. Not a scratch on it; I made sure of that.",
                 [cl("fenn-luggage/admission"), cl("hale-keys/admission")], "f-hidden",
                 truth_places=[at("hale", "galley", T("23:32"))]),
        lie("hale-telegram", "telegram",
            "That draft isn't mine. The telegraph pad sits on the galley counter, and anyone can write on it.",
            "Yes, I wrote it, at five to eleven, for a man who meets the train at Corran Junction. What the parcel was is my own business.",
            [ev("telegram")], "f-telegram",
            truth_places=[at("hale", "galley", T("22:55"))]),
        guarded("hale-debt", "money",
                "My money's my own affair, and there's little enough of it.",
                "I owe a man in Brennick more than a year's wages, and he isn't a patient man. He said Corran Junction, tonight, or not at all.",
                2, "f-debt"),
        truth("hale-brandt", "rounds",
              "Mr Brandt went out with his lantern at ten past eleven to see to the points lamp. I watched him go from the galley.",
              "f-key-hung", places=[at("hale", "galley", T("23:10"))]),
    ],
    "Couldn't tell you, I'm afraid. That's past what I saw.",
    "Let's keep to tonight, shall we? I'll tell you anything about tonight.",
    "I don't see what that has to do with a steward.",
)

brandt = suspect(
    "brandt", "Ansel Brandt", "Conductor of the Aurora Limited",
    persona(
        "Clipped and formal, every sentence squared off like a timetable. He quotes the railway's regulations from memory.",
        "Stiff and proud of his record, quick to bristle when his duties are questioned.",
        ["Detective.", "For the record,", "Plainly put,", "As it happens,"],
        "yieldsToPressure"),
    [
        truth("brandt-snow", "snow",
              "We stopped at Halvard Pass at 9:40 with drifts over the rails. The plough from Corran won't reach us before six in the morning.",
              "f-stopped"),
        truth("brandt-violin", "violin",
              "Miss Moraes came for me at midnight. Her compartment door was locked, just as she'd left it, and the violin case lay open on the berth.",
              "f-discovered"),
        withhold("brandt-rounds", "rounds",
                 "My rounds are kept, Detective, and they are the railway's business.",
                 "I punched nothing from 11:05 to 11:45. From ten past I was outside chipping ice off the points lamp, and I came back in through the luggage van at 11:40.",
                 [ev("punch-card")], "f-key-hung",
                 truth_places=[at("brandt", "compartments", T("23:05")), at("brandt", "luggageVan", T("23:40"))]),
        withhold("brandt-keys", "keys",
                 "The carriage key never leaves my chain. That is the rule, and I keep it.",
                 "I hung the carriage key on the galley hook at 11:10 so I wouldn't lose it in the snow, and took it back at 11:40. It was right where I'd left it.",
                 [ev("punch-card"), ev("violin-case"), ev("key-hook")], "f-key-hung",
                 truth_places=[at("brandt", "galley", T("23:10")), at("brandt", "galley", T("23:41"))]),
        withhold("brandt-galley", "galley",
                 "The galley is the steward's concern. I don't keep watch on it.",
                 "From the points lamp you can see straight into the galley window. From 11:20 until near half past there was nobody in there, only Miss Fenn passing through toward the van.",
                 [ev("punch-card")], "f-fenn-passes",
                 truth_places=[at("fenn", "galley", T("23:29"))]),
        guarded("brandt-hook", "keys",
                "A hook is a hook. I can't say I've studied it.",
                "That hook hangs in plain view of the galley counter. Whoever works in there would know when my key was on it.",
                2),
        truth("brandt-fenn", "luggage",
              "When I came through the luggage van at 11:40, Miss Fenn was kneeling by her trunk with the lid up. She did not look pleased to see me.",
              "f-brandt-back",
              places=[at("brandt", "luggageVan", T("23:40")), at("fenn", "luggageVan", T("23:40"))]),
        truth("brandt-hale", "telegram",
              "Rufus asked me twice this week what time we reach Corran Junction. I told him we'll be lucky to see it by noon now."),
        truth("brandt-glove", "glove",
              "Passengers drop gloves all over this train. I keep a box of strays in my cabin and nobody ever claims them."),
    ],
    "That is not something I observed, and I won't guess.",
    "I'll answer for my train and my duties. Ask me about those.",
    "That has no bearing on my duties.",
)

fenn = suspect(
    "fenn", "Odile Fenn", "Accompanist to Lidia Moraes",
    persona(
        "Dry and exact, with a musician's ear for the wrong note in anything said to her. She chooses words as if each one costs her.",
        "Cool and unhurried, unimpressed by uniforms.",
        ["Detective,", "If you must know,", "Simply put,", "Very well,"],
        "steady"),
    [
        truth("fenn-recital", "recital",
              "Lidia played for an hour after supper, ten until ten to eleven, and I kept up with her on that saloon piano. It is half a tone flat.",
              "f-recital", places=[at("fenn", "diningSaloon", T("22:00"), T("22:50"))]),
        truth("fenn-violin", "violin",
              "Lidia never lets anyone else carry the Kestrel. She put it in its case herself at eleven, and I heard her lock her door."),
        lie("fenn-whereabouts", "whereabouts",
            "After the recital I went to bed in Compartment 4, next to Lidia's, and slept until she raised the alarm at midnight.",
            "I wasn't asleep. At half past eleven I went to the luggage van for my trunk, and the galley was empty when I passed through. I was back by a quarter to twelve.",
            fenn_breakers, "f-fenn-trunk",
            cover_places=[at("fenn", "compartments", T("22:52"), T("24:00"))],
            truth_places=[at("fenn", "compartments", T("22:52"), T("23:28")), at("fenn", "galley", T("23:29")),
                          at("fenn", "luggageVan", T("23:30"), T("23:44")),
                          at("fenn", "compartments", T("23:46"), T("24:00"))]),
        lie("fenn-luggage", "luggage",
            "My trunk has been in the van since Vienna. I haven't been near it.",
            "I signed my trunk out at 11:32. While I was in the van I heard the bread bin lid in the galley, the wooden one that squeaks. Someone was at it.",
            fenn_breakers, "f-hidden",
            truth_places=[at("fenn", "luggageVan", T("23:32"))]),
        withhold("fenn-letter", "moraes",
                 "What I keep in my trunk is music, Detective, and it stays there.",
                 "There is a letter in my trunk from the Aldermann Quartet. I am leaving Lidia at the end of this tour, and I went to fetch it so I could answer them. She doesn't know.",
                 [ev("tag-book")]),
        truth("fenn-moraes", "moraes",
              "Twelve years I have played for Lidia Moraes. The applause is hers and the flowers are hers. That is how it goes for accompanists."),
        truth("fenn-glove", "glove",
              "That is Lidia's glove, grey kid. She drops them everywhere she goes, and she had both on at supper."),
        truth("fenn-keys", "keys",
              "I know nothing about keys. Lidia keeps her own and the conductor keeps the rest."),
    ],
    "I couldn't say. I wasn't paying attention to that.",
    "I'd rather not wander off the point, Detective.",
    "That means nothing to me.",
)

evidence = [
    item("violin-case", "Violin case",
         "Found open on the berth in Compartment 3. The compartment door was locked again when Miss Moraes came back, and it has no marks on it. Rosin and spare strings are still inside; the violin is gone."),
    item("order-slips", "Galley order slips",
         "Bell calls and when they were answered. 10:58, saloon, cocoa for two: answered 10:59. 11:18, Compartment 5, hot water bottle: answered 11:35. 11:50, saloon, tea: answered 11:51. Each initialled R.H."),
    item("punch-card", "Conductor's punch card",
         "Tonight's rounds card for A. Brandt. Punched in the cabin at 10:50, the corridor at 11:05, the corridor at 11:45 and the cabin at 12:00. Nothing between 11:05 and 11:45.",
         places=[at("brandt", "conductorCabin", T("22:50")), at("brandt", "compartments", T("23:05")),
                 at("brandt", "compartments", T("23:45")), at("brandt", "conductorCabin", T("24:00"))]),
    item("tag-book", "Luggage tag book",
         "The luggage van's sign-out book. Trunk 7, O. Fenn, music: signed out 11:32. No other entry tonight.",
         places=[at("fenn", "luggageVan", T("23:32"))]),
    item("telegram", "Telegram draft",
         "Pencilled on the train's telegraph pad and never sent, because the line is down: PARCEL READY AT CORRAN JUNCTION STOP SETTLES ALL IN FULL STOP R.H."),
    item("key-hook", "Galley key hook",
         "A brass hook beside the galley door with a painted label: CARRIAGE KEY, CONDUCTOR ONLY. It is an arm's length from the steward's counter."),
    item("glove", "Grey kid glove",
         "A lady's grey kid glove on the corridor floor outside Compartment 3. Its pair is not in the corridor.",
         decoy=True),
]

contradictions = [
    contradiction("hale-whereabouts/cover", "brandt-galley/admission",
                  "Rufus Hale says he never left the galley between eleven and midnight, but Ansel Brandt saw nobody in the galley from 11:20 until near half past."),
    contradiction("hale-whereabouts/cover", "fenn-whereabouts/admission",
                  "Rufus Hale says he never left the galley, but Odile Fenn walked through it at half past eleven and found it empty."),
    contradiction("hale-galley/cover", "brandt-galley/admission",
                  "Rufus Hale says he answered every bell inside a minute, but Ansel Brandt saw the galley empty from 11:20 until near half past."),
    contradiction("hale-keys/cover", "brandt-keys/admission",
                  "Rufus Hale says the carriage key never leaves Mr Brandt's chain, but Mr Brandt left it on the galley hook from 11:10 to 11:40."),
    contradiction("fenn-whereabouts/cover", "brandt-fenn/truth",
                  "Odile Fenn says she slept in Compartment 4 until midnight, but Ansel Brandt found her at her trunk in the luggage van at 11:40."),
    contradiction("fenn-luggage/cover", "brandt-fenn/truth",
                  "Odile Fenn says she hasn't been near her trunk, but Ansel Brandt saw her kneeling by it in the luggage van at 11:40."),
]

sol = solution(
    "hale",
    "Rufus Hale owed a moneylender in Brennick more than a year's wages and meant to settle the debt by handing the violin over at Corran Junction.",
    "While the conductor was outside at the points lamp, Hale took the carriage key from the galley hook at 11:20, let himself into Compartment 3 and hid the violin in the galley bread bin, then said he had never left the galley.",
    "Rufus Hale took the Kestrel Violin. At 11:20, with Ansel Brandt outside clearing the points lamp, he lifted the carriage key from the galley hook, let himself into Compartment 3 and carried the violin back in a tablecloth. It sits in the galley bread bin. His slips showed an unanswered bell, and Odile Fenn, out for a letter of her own, heard the bin's lid. He meant to clear a debt at Corran Junction.",
    [
        group("opportunity", cl("hale-whereabouts/admission"), cl("hale-galley/admission"), cl("hale-bread-bin/admission")),
        group("means", cl("brandt-keys/admission"), cl("hale-keys/admission")),
        group("motive", ev("telegram"), cl("hale-telegram/admission"), cl("hale-debt/admission")),
    ],
    2,
    "All right. I owed more than I could ever earn back, and the man said Corran Junction or nothing. The key was hanging right there on the hook. I wrapped the violin in a tablecloth and put it in the bread bin. Not a scratch on it, I promise you that.",
    "You've the right man, and I won't pretend otherwise. But you never showed how it was done, and I'll not do it for you.",
)

walkthrough = [
    take("violin-case"), take("order-slips"), take("key-hook"), take("telegram"), take("punch-card"), take("tag-book"),
    ask("hale", "Where were you between eleven and midnight?", ["hale-whereabouts/cover"], tone="warm"),
    present("hale", ev("order-slips"), ["hale-whereabouts", "hale-galley"]),
    pin("hale-whereabouts/admission"),
    ask("brandt", "Does the carriage key ever leave your chain?", ["brandt-keys/deflection"], tone="pressing"),
    present("brandt", ev("punch-card"), ["brandt-rounds", "brandt-keys", "brandt-galley"], tone="pressing",
            opens=["brandt-hook"]),
    pin("brandt-keys/admission"),
    confront("hale", "brandt-keys/admission", ["hale-keys"]),
    pin("hale-keys/admission"),
    present("hale", cl("hale-keys/admission"), ["hale-bread-bin"]),
    ask("fenn", "Were you asleep after the recital?", ["fenn-whereabouts/cover"]),
    present("fenn", ev("tag-book"), ["fenn-whereabouts", "fenn-luggage", "fenn-letter"]),
    ask("hale", "Who wrote the telegram draft to Corran Junction?", ["hale-telegram/cover"], tone="warm",
        opens=["hale-debt"]),
    present("hale", ev("telegram"), ["hale-telegram"], tone="warm"),
    pin("hale-telegram/admission"),
    accuse("hale", [cl("hale-whereabouts/admission"), cl("brandt-keys/admission"), ev("telegram")]),
]

CASE = case(
    "kestrel-violin", "The Kestrel Violin",
    "The Aurora Limited is snowed in for the night at Halvard Pass. At 11 pm the touring soloist Lidia Moraes put the Kestrel Violin, named for the bird carved on its scroll, in its case in Compartment 3 and locked the door. At midnight she found the door still locked, the case open and the violin gone. No one was hurt and nothing was broken, and nobody has left the train. Three people had the chance to take it. Question them, collect their statements, and show who took the violin and how.",
    "The Aurora Limited sleeper is stopped for the night by snow at Halvard Pass. After supper the soloist Lidia Moraes gave a recital in the dining saloon. At 11 pm she locked her violin, the Kestrel, in Compartment 3. At midnight its case lay open and the violin was gone. A detective is asking everyone about the night.",
    9,
    meta(order=2, revision=1, location="The Aurora Limited, Halvard Pass",
         tagline="A soloist's violin vanishes from a snowbound sleeper.",
         difficulty=2, tell=True, par=15, tutorial=False, clock_start=START, clock_end=START + 180,
         rooms=ROOMS, voices={"hale": "bassoon", "brandt": "horn", "fenn": "oboe"}),
    topics, facts, [hale, brandt, fenn], evidence, contradictions, sol,
    staging(
        {"violin-case": "compartments", "order-slips": "galley", "punch-card": "conductorCabin",
         "tag-book": "luggageVan", "telegram": "galley", "key-hook": "galley", "glove": "compartments"},
        {"telegram": ("stewardsLocker", "the steward's locker in the galley")},
        dict(name="The Kestrel Violin", home="compartments", hidden="galley", container="the bread bin",
             containerID="breadBin")),
    walkthrough,
    expect("solved", ["opportunity", "means", "motive"], 3),
)
