"""Case 4: The Ghost Orchid. Thornfield Botanic Garden, the eve of the Midsummer Show.

Culprit: Dr. Anton Reyes, show judge. With the Orchid Room left unlocked while the head gardener
fought the boiler, he crossed the gallery with a common lookalike, set it on the Best in Show bench
under a label in his own green ink, and hid the true orchid in the potting shed cold frame. He holds
shares in the nursery that grew the runner-up.

Routes (all 3 groups needed):
- opportunity (single route, chain depth 2): boiler log -> Bram Osei admits he left the room open
  and sent Tansy over the gallery -> Tansy Webb, warmly asked (guarded, required), says she passed
  Dr. Reyes on the gallery with a covered pot -> Reyes's Judges' Room story breaks.
- means: the judges' pass key register, the green-ink pen, or Reyes's admissions about the key and
  the label.
- motive: the Calloway share certificate, or Reyes's admission about it.

Red herrings: Tansy Webb (said fernery; she cracked a pane and fears for her place) and Henrietta
Quill (the rival, who broke the exhibitors' rule to photograph the orchid at 8:40). Bram Osei only
withholds. Guarded: Webb on the gallery (required), Osei on Reyes's cuff, Quill's last photograph
(both optional). Free clock conflict: Quill "in the Palm House all evening" against her pass stub.
"""

from caselib import *

START = 20 * 60  # minutes after 8 pm
T = lambda clock: hm(clock, START)

ROOMS = {"palmHouse": "glass", "orchidRoom": "glass", "fernery": "glass", "gallery": "glass",
         "boilerRoom": "machinery", "pottingShed": "service", "seedOffice": "study", "judgesRoom": "study"}

topics = [
    topic("whereabouts", "Where they were", [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "all evening", "all night", "the whole time", "between", "went", "go", "leave", "stay", "stayed",
        "doing", "movements", "this evening", "tonight", "nine", "ten", "9:00", "9:30", "10:00"]),
    topic("orchid", "The ghost orchid", [
        "orchid", "ghost orchid", "ghost", "bloom", "flower", "flowers", "plant", "favourite", "best in show",
        "show", "midsummer", "switched", "switch", "swapped", "swap", "lookalike", "moth orchid", "fake", "copy",
        "missing", "gone", "stole", "steal", "stolen", "thief", "theft", "took", "taken", "who did it",
        "who took", "culprit", "found", "discovered", "lowther"]),
    topic("orchid-room", "The Orchid Room", [
        "orchid room", "room", "bench", "show bench", "door", "lock", "locked", "unlocked", "left open", "open",
        "left unlocked", "unattended", "viewing", "9:05", "9:40"]),
    topic("keys", "The pass keys", [
        "key", "keys", "pass key", "pass keys", "register", "key register", "signed out", "sign out",
        "gallery door", "lodge door", "access", "key 2", "8:30"]),
    topic("boiler", "The boiler", [
        "boiler", "boiler room", "boiler log", "log", "fault", "valve", "pressure", "heat", "heating", "bell",
        "alarm bell", "speaking tube", "tube", "spanner", "long spanner", "sent", "send", "errand", "9:10"]),
    topic("gallery", "The gallery walkway", [
        "gallery", "walkway", "upstairs", "above", "panes", "pane", "glass", "cracked", "crack", "broke",
        "broken", "elbow", "covered pot", "cloth", "cover", "pot", "carrying", "passed", "see anyone",
        "saw anyone", "anyone", "someone", "9:20"]),
    topic("fernery", "The fernery", [
        "fernery", "fern", "ferns", "tree ferns", "misting", "mist", "misted", "spray", "watering"]),
    topic("label", "The bench label", [
        "label", "labels", "ink", "green ink", "green", "pen", "fountain pen", "handwriting", "hand", "writing",
        "written", "wrote", "black ink", "stewards", "judge 2"]),
    topic("judges", "The judges and the scoring", [
        "judge", "judges", "judging", "judged", "judges room", "scoring", "score", "scored", "sheets",
        "scoring sheets", "marks", "entries", "reyes", "doctor", "cuff", "9:45", "six"]),
    topic("nursery", "Calloway Nurseries", [
        "calloway", "nursery", "nurseries", "share", "shares", "certificate", "stake", "runner up", "runner",
        "money", "profit", "motive", "interest", "interests", "business", "investment"]),
    topic("potting", "The potting shed", [
        "potting shed", "shed", "cold frame", "frame", "compost", "pot ring", "ring", "bell jar", "jar", "hide",
        "hid", "hidden", "hiding", "where is it", "where is the orchid", "where is the orchid now", "sack"]),
    topic("photo", "Photographs and passes", [
        "camera", "photograph", "photographs", "photo", "photos", "picture", "pictures", "frame counter",
        "frames", "pass", "stub", "pass stub", "visitor", "8:40", "8:48"]),
    topic("rivals", "Rival exhibitors", [
        "quill", "henrietta", "rival", "rivals", "exhibitor", "exhibitors", "competition", "second", "beaten",
        "beat", "palm house", "palm", "slipper orchids", "girls", "bench four", "rules"]),
    topic("staff", "The garden staff", [
        "osei", "bram", "head gardener", "gardener", "gardeners", "tansy", "webb", "apprentice", "staff", "job",
        "first show", "sent home", "careless", "trust", "work"]),
    topic("tools", "Seeds and tools", [
        "seed", "seeds", "seed packet", "packet", "sweet pea", "trowel", "trowels", "tool", "tools"]),
]

facts = [
    fact("f-viewing", "The glasshouses open for an evening viewing by staff, judges and exhibitors.", ["orchid-room"],
         0, "Palm House", "palmHouse"),
    fact("f-key-out", "Dr. Reyes signs judges' pass key 2 out of the register in the Judges' Room.", ["keys"],
         T("20:30"), "Judges' Room", "judgesRoom", ["reyes"]),
    fact("f-quill-photo", "Henrietta Quill goes into the Orchid Room against the exhibitors' rule and photographs the ghost orchid.",
         ["photo", "rivals"], T("20:40"), "Orchid Room", "orchidRoom", ["quill"]),
    fact("f-check", "The viewing ends and Bram Osei begins his last check of the Orchid Room.", ["orchid-room"],
         T("21:00"), "Orchid Room", "orchidRoom", ["osei"]),
    fact("f-fetch", "Dr. Reyes collects a covered lookalike from under the potting bench.", ["orchid", "potting"],
         T("21:04"), "Potting shed", "pottingShed", ["reyes"]),
    fact("f-boiler", "The boiler bell rings. Bram Osei runs for the boiler room and leaves the Orchid Room unlocked.",
         ["boiler", "orchid-room"], T("21:05"), "Orchid Room", "orchidRoom", ["osei"]),
    fact("f-tube", "Bram Osei calls up the speaking tube and sends Tansy Webb to the potting shed for the long spanner.",
         ["boiler"], T("21:10"), "Boiler room", "boilerRoom", ["osei"]),
    fact("f-switch", "Dr. Reyes sets the lookalike on the Best in Show bench, writes its label in green ink and covers the true orchid with a cloth.",
         ["orchid", "label"], T("21:12"), "Orchid Room", "orchidRoom", ["reyes"]),
    fact("f-tansy-shed", "Tansy Webb collects the long spanner from the potting shed.", ["boiler"], T("21:12"),
         "Potting shed", "pottingShed", ["webb"]),
    fact("f-gallery", "Tansy Webb passes Dr. Reyes on the gallery. He is carrying a covered pot toward the lodge.",
         ["gallery"], T("21:20"), "Gallery", "gallery", ["reyes", "webb"]),
    fact("f-pane", "Tansy Webb cracks a gallery pane with her elbow.", ["gallery"], T("21:21"), "Gallery", "gallery",
         ["webb"]),
    fact("f-hidden", "Dr. Reyes puts the true orchid under a bell jar in the potting shed cold frame.", ["potting"],
         T("21:24"), "Potting shed", "pottingShed", ["reyes"]),
    fact("f-reyes-back", "Dr. Reyes is back in the Judges' Room. He resumes scoring at 9:45.", ["judges"], T("21:30"),
         "Judges' Room", "judgesRoom", ["reyes"]),
    fact("f-locked", "Bram Osei locks the Orchid Room again.", ["orchid-room"], T("21:40"), "Orchid Room", "orchidRoom",
         ["osei"]),
    fact("f-discovered", "Agnes Lowther, the show organiser, finds a common lookalike on the Best in Show bench.",
         ["orchid"], T("22:00"), "Orchid Room", "orchidRoom"),
    fact("f-shares", "Dr. Reyes holds shares in Calloway Nurseries, who grew this year's runner-up.", ["nursery"]),
]

gallery_witness = [cl("webb-gallery/admission")]

reyes = suspect(
    "reyes", "Dr. Anton Reyes", "Judge of the Midsummer Show",
    persona(
        "Measured and dry, a botanist who gives plants their Latin names and people their full titles. He weighs each sentence like a specimen on a scale.",
        "Courteous, patient and entirely unruffled.",
        ["Detective.", "Let us be exact.", "I would say,", "Quite so."],
        "steady"),
    [
        truth("reyes-show", "orchid",
              "I have judged the Midsummer Show for nine years. I looked at the Thornfield ghost orchid at six, briefly, as a judge should look at a favourite."),
        lie("reyes-whereabouts", "whereabouts",
            "I was in the Judges' Room with my scoring sheets from nine until ten. I did not set foot in the glasshouses.",
            "Very well. A little before twenty past nine I crossed the gallery to the Orchid Room, and I was back in the Judges' Room by half past.",
            gallery_witness, "f-switch",
            cover_places=[at("reyes", "judgesRoom", T("21:00"), T("22:00"))],
            truth_places=[at("reyes", "gallery", T("21:07")), at("reyes", "orchidRoom", T("21:08"), T("21:17")),
                          at("reyes", "gallery", T("21:17"), T("21:23")),
                          at("reyes", "judgesRoom", T("21:30"), T("22:00"))]),
        lie("reyes-gallery", "gallery",
            "I had no reason to be on the gallery tonight. It is a walkway for gardeners, not for judges.",
            "Yes, the apprentice passed me on the gallery at twenty past nine. I had a pot under a cloth. I told her to mind the panes.",
            gallery_witness, "f-gallery",
            truth_places=[at("reyes", "gallery", T("21:20")), at("webb", "gallery", T("21:20"))]),
        lie("reyes-label", "label",
            "The stewards write the labels, in black. I have not touched a label at this show.",
            "The label on that bench is in my hand, in the green ink of the judges' set. I will not insult you by denying it.",
            [ev("bench-label"), ev("pen")], "f-switch"),
        lie("reyes-keys", "keys",
            "Judges carry no keys to the glasshouses. Mr Osei sees to all of that.",
            "I signed out pass key 2 at half past eight. It opens the gallery door from the lodge.",
            [ev("key-register")], "f-key-out",
            truth_places=[at("reyes", "judgesRoom", T("20:30"))]),
        withhold("reyes-nursery", "nursery",
                 "My business interests are my own, and they have no bearing on my judging.",
                 "I hold shares in Calloway Nurseries, who grew the runner-up. With the Thornfield orchid out of the running, their bloom would take Best in Show.",
                 [ev("share-cert")], "f-shares"),
        withhold("reyes-cold-frame", "potting",
                 "The potting shed is the gardeners' affair. I have never looked inside a cold frame in my life.",
                 "The true orchid is in the potting shed cold frame, under a bell jar. It is perfectly well. I would never harm a plant.",
                 [ev("pot-ring"), cl("reyes-whereabouts/admission")], "f-hidden",
                 truth_places=[at("reyes", "pottingShed", T("21:24"))]),
        lie("reyes-scoring", "judges",
            "I scored without a break from nine until ten. Every entry on my sheets is timed.",
            "There is a gap in my sheets from 9:04 until 9:45. I stepped out for some air, and that is all I will say about it.",
            [ev("scoring-sheets")], "f-reyes-back"),
        truth("reyes-quill", "rivals",
              "Mrs Quill has come second to that orchid two years running, and she photographs it at every show. Draw your own conclusions."),
    ],
    "I have no knowledge of that, and I do not speculate.",
    "Let us keep to the evening, Detective. I am happy to account for it.",
    "That has no bearing on anything I did.",
)

webb = suspect(
    "webb", "Tansy Webb", "Apprentice gardener",
    persona(
        "Quick and breathless, a country girl who talks about plants as if they were friends and apologises for everything twice.",
        "Eager to please and easily flustered by a raised voice.",
        ["Oh,", "Honestly,", "Well, see,", "Um,"],
        "opensToWarmth"),
    [
        lie("webb-fernery", "whereabouts",
            "I was misting the fernery all evening, start to finish. The ferns want it every hour in this heat.",
            "I wasn't in the fernery the whole time. At ten past nine Mr Osei called up the speaking tube and sent me for the long spanner, over the gallery to the potting shed, then down to the boiler room.",
            [cl("osei-tube/admission")], "f-tube",
            cover_places=[at("webb", "fernery", T("20:00"), T("22:00"))],
            truth_places=[at("webb", "fernery", T("20:00"), T("21:10")), at("webb", "gallery", T("21:11")),
                          at("webb", "pottingShed", T("21:12"), T("21:17")), at("webb", "gallery", T("21:19"), T("21:22")),
                          at("webb", "boilerRoom", T("21:24"), T("21:40")), at("webb", "fernery", T("21:41"), T("22:00"))]),
        guarded("webb-gallery", "gallery",
                "The gallery? I keep off it at night. Half the panes up there rattle in their frames.",
                "Dr. Reyes was on the gallery at twenty past nine, carrying a pot under a cloth toward the lodge. He told me to mind the panes. I caught one with my elbow after and it cracked.",
                3, "f-gallery",
                truth_places=[at("webb", "gallery", T("21:20")), at("reyes", "gallery", T("21:20"))],
                needs=[cl("osei-tube/admission")]),
        truth("webb-ferns", "fernery",
              "The tree ferns came over from Tasmania as spores, long before I was born. I talk to them while I mist. Mr Osei says it does no harm."),
        truth("webb-orchid", "orchid",
              "The ghost orchid's the loveliest thing in the house. The flowers hang like little white moths, and at night it smells of lime."),
        truth("webb-osei", "staff",
              "Mr Osei's been head gardener here forty years. He's strict about the Orchid Room; nobody goes in there without him."),
        truth("webb-job", "staff",
              "This is my first Midsummer Show. If Mr Osei thought I'd been careless with the glass, I'd be on the first train home."),
        truth("webb-quill", "rivals",
              "Mrs Quill came second to our orchid last year and the year before. She calls her plants her girls and glares at ours."),
        truth("webb-reyes", "judges",
              "Dr. Reyes looked at the ghost orchid for a moment at six and wrote nothing down. The other judges couldn't leave it alone."),
        truth("webb-label", "label",
              "Our labels are written in black by the stewards. I've never seen a green one on a bench, not once."),
    ],
    "Oh, I don't know about that. Sorry. I'd only be guessing.",
    "Can we talk about the garden instead? I know about the garden.",
    "I'm sorry, I don't know what that means.",
)

osei = suspect(
    "osei", "Bram Osei", "Head gardener",
    persona(
        "Slow and deep-voiced, a gardener of forty years who measures everything in seasons and boiler pressures.",
        "Gruff and proud, bristling at any suggestion his houses are not kept to the letter.",
        ["Look here,", "I'll tell you plain:", "Now,", "Mark me,"],
        "yieldsToPressure"),
    [
        withhold("osei-orchid-room", "orchid-room",
                 "That room is never left open. From nine o'clock I keep its key on me.",
                 "When the boiler bell went at five past nine I ran for the boiler room and left the Orchid Room unlocked. I locked it again at twenty to ten.",
                 [ev("boiler-log")], "f-boiler",
                 truth_places=[at("osei", "orchidRoom", T("21:00"), T("21:05")),
                               at("osei", "boilerRoom", T("21:06"), T("21:39")), at("osei", "orchidRoom", T("21:40"))]),
        withhold("osei-tube", "boiler",
                 "I saw to the boiler myself. It's my job and I don't share it.",
                 "At ten past nine I called up the speaking tube and sent Tansy to the potting shed for the long spanner. She'll have crossed the gallery both ways.",
                 [ev("boiler-log")], "f-tube",
                 truth_places=[at("osei", "boilerRoom", T("21:10"))]),
        guarded("osei-cuff", "judges",
                "I watch the plants, not the judges.",
                "When Mrs Lowther raised the alarm at ten and the judges came across, Dr. Reyes had green ink on his cuff and compost on his shoes. Judges don't go near compost.",
                2),
        truth("osei-boiler", "boiler",
              "That boiler is older than I am and twice as stubborn. If the Orchid Room drops below sixty degrees overnight, there's no show."),
        truth("osei-orchid", "orchid",
              "Nine years I've grown that ghost orchid. It took Best in Show the last two summers, and it would have taken a third."),
        truth("osei-switch", "orchid",
              "The thing on that bench is a common moth orchid with its leaves trimmed to match. Anyone who'd grown the real one would see it in a heartbeat.",
              "f-discovered"),
        truth("osei-quill", "rivals",
              "Exhibitors may not go into the Orchid Room before judging. It's in the rules, and Mrs Quill knows the rules better than anyone."),
        truth("osei-tansy", "staff",
              "Tansy's a good worker and careful with the glass. I'd trust her alone in the fernery any night of the year."),
        truth("osei-passkey", "keys",
              "The judges have two pass keys to the gallery door from the lodge. They sign them out in a register in their own room."),
    ],
    "Can't help you there. I keep to my houses.",
    "Ask me about the garden. That I can answer.",
    "Means nothing to me.",
)

quill = suspect(
    "quill", "Henrietta Quill", "Rival exhibitor",
    persona(
        "Brisk and grand, a lady exhibitor with silver from every show between here and the coast, who calls her plants her girls.",
        "Imperious and quick to take offence, though she flusters when pushed.",
        ["My dear,", "Really,", "I'll have you know,", "Well!"],
        "yieldsToPressure"),
    [
        lie("quill-whereabouts", "whereabouts",
            "I spent the whole evening in the Palm House with my own girls. I never went near the Orchid Room.",
            "Oh, very well. I went into the Orchid Room at twenty to nine to photograph that orchid, and came out at ten to. Exhibitors aren't allowed, and I knew it.",
            [ev("pass-stub")], "f-quill-photo",
            cover_places=[at("quill", "palmHouse", T("20:00"), T("22:00"))],
            truth_places=[at("quill", "palmHouse", T("20:00"), T("20:39")), at("quill", "orchidRoom", T("20:40"), T("20:50")),
                          at("quill", "palmHouse", T("20:51"), T("22:00"))]),
        guarded("quill-photo", "photo",
                "My photographs are my own affair, and none of yours.",
                "My last frame of the ghost orchid was at 8:48. The label beside it was in black ink then. I'd swear to it, and the frame will show it.",
                2, "f-quill-photo",
                truth_places=[at("quill", "orchidRoom", T("20:48"))]),
        truth("quill-rival", "rivals",
              "I have come second to Thornfield's orchid two years running. I mean to beat it fairly, on the bench, in front of everyone."),
        truth("quill-palm", "rivals",
              "My girls are three slipper orchids on bench four in the Palm House. They don't need fussing; they need judging."),
        truth("quill-calloway", "nursery",
              "Calloway Nurseries grew the runner-up this year, a pale little thing. Their people have been at every judge's elbow all week."),
        truth("quill-reyes", "judges",
              "Dr. Reyes barely glanced at the ghost orchid at six. A judge who won't look at the favourite has already made up his mind."),
        truth("quill-orchid", "orchid",
              "It's a pretty plant, I'll grant you. Grown a little soft, if you ask me."),
    ],
    "I couldn't possibly say. I don't concern myself with such things.",
    "Let's not wander, my dear. Ask me something worth answering.",
    "And what is that supposed to mean to me?",
)

evidence = [
    item("bench-label", "Show bench label",
         "The label beside the pot on the Best in Show bench reads THORNFIELD GHOST ORCHID, ENTRY 1. It is written in green ink. Every other label in the house is in the stewards' black."),
    item("boiler-log", "Boiler log",
         "Bell rang 9:05. Attended 9:06. Pressure restored 9:39; a seized valve. Signed B.O.",
         places=[at("osei", "boilerRoom", T("21:06"), T("21:39"))]),
    item("share-cert", "Nursery share certificate",
         "Ten shares in Calloway Nurseries Ltd, registered to Dr. A. Reyes. Calloway grew this year's runner-up for Best in Show."),
    item("key-register", "Judges' pass key register",
         "Pass key 2, for the gallery door from the lodge: signed out at 8:30 by A. Reyes. Not signed back in.",
         places=[at("reyes", "judgesRoom", T("20:30"))]),
    item("scoring-sheets", "Dr. Reyes's scoring sheets",
         "Every entry is timed, as the rules require. Entries at 9:00, 9:02 and 9:04, then nothing until 9:45.",
         places=[at("reyes", "judgesRoom", T("21:00"), T("21:04")), at("reyes", "judgesRoom", T("21:45"), T("22:00"))]),
    item("pass-stub", "Visitor pass stub",
         "Evening viewing pass, H. Quill, exhibitor. Stamped at the Orchid Room door at 8:40. Printed on the back: exhibitors may not view rival entries before judging.",
         places=[at("quill", "orchidRoom", T("20:40"))]),
    item("pot-ring", "Pot ring in the compost",
         "A fresh ring pressed into the compost on the potting bench, as wide as the Orchid Room's blue show pots, with flakes of the white bark only the Orchid Room uses."),
    item("pen", "Green-ink pen",
         "A fountain pen from the judges' set, engraved JUDGE 2 and filled with green ink. It was pushed into the moss of a gallery planter."),
    item("seed-packet", "Seed packet",
         "An opened packet of Calloway Nurseries sweet pea seed on the fernery bench. Half the seed is gone.",
         decoy=True),
    item("trowel", "Dropped trowel",
         "A short trowel left on the gallery floor, its blade dry and clean.",
         decoy=True),
]

contradictions = [
    contradiction("reyes-whereabouts/cover", "webb-gallery/admission",
                  "Dr. Reyes says he stayed in the Judges' Room from nine until ten, but Tansy Webb passed him on the gallery at twenty past nine."),
    contradiction("reyes-gallery/cover", "webb-gallery/admission",
                  "Dr. Reyes says he had no reason to be on the gallery, but Tansy Webb saw him there at twenty past nine with a covered pot."),
    contradiction("webb-fernery/cover", "osei-tube/admission",
                  "Tansy Webb says she misted the fernery all evening, but Bram Osei sent her to the potting shed and the boiler room at ten past nine."),
    contradiction("reyes-keys/cover", "osei-passkey/truth",
                  "Dr. Reyes says judges carry no keys, but Bram Osei says the judges sign two pass keys out of a register in their own room."),
    contradiction("quill-whereabouts/cover", "quill-photo/admission",
                  "Henrietta Quill says she never went near the Orchid Room, yet she photographed the ghost orchid on its bench at 8:48."),
]

sol = solution(
    "reyes",
    "Dr. Reyes holds shares in Calloway Nurseries, whose bloom would take Best in Show with the Thornfield orchid out of the running.",
    "He signed out the judges' pass key, waited until Bram Osei left the Orchid Room unlocked for the boiler, swapped the orchid for a lookalike under a label in his green ink, and hid it in the potting shed cold frame.",
    "Dr. Anton Reyes switched the ghost orchid. With the Orchid Room left unlocked while Bram Osei fought the boiler, he crossed the gallery with a common lookalike, set it on the bench under a label in his own green ink, and carried the true orchid to the potting shed cold frame. Tansy Webb passed him on the gallery at 9:20 and kept quiet over a cracked pane. He holds shares in the nursery that grew the runner-up.",
    [
        group("opportunity", cl("reyes-whereabouts/admission"), cl("reyes-gallery/admission")),
        group("means", ev("key-register"), ev("pen"), cl("reyes-keys/admission"), cl("reyes-label/admission")),
        group("motive", ev("share-cert"), cl("reyes-nursery/admission")),
    ],
    3,
    "Very well. Calloway's bloom deserved its chance, and I deserved some return on my faith in it. The room stood open; Mr Osei's boiler saw to that. The true orchid is in the cold frame, quite comfortable. I would never harm a plant, Detective. Only a result.",
    "You have named the right man, Detective. You have not shown how, and a judge does not mark his own paper.",
)

walkthrough = [
    take("bench-label"), take("boiler-log"), take("share-cert"), take("key-register"), take("scoring-sheets"),
    take("pass-stub"), take("pot-ring"), take("pen"),
    ask("osei", "Was the Orchid Room ever left open tonight?", ["osei-orchid-room/deflection"], tone="pressing"),
    present("osei", ev("boiler-log"), ["osei-orchid-room", "osei-tube"], tone="pressing", opens=["osei-cuff"]),
    pin("osei-tube/admission"),
    ask("webb", "Where were you this evening, Tansy?", ["webb-fernery/cover"], tone="warm"),
    ask("webb", "Tell me about the ferns you look after.", ["webb-ferns/truth"], tone="warm"),
    confront("webb", "osei-tube/admission", ["webb-fernery", "webb-gallery"], tone="warm"),
    pin("webb-gallery/admission"),
    ask("reyes", "Where were you between nine and ten?", ["reyes-whereabouts/cover"]),
    confront("reyes", "webb-gallery/admission", ["reyes-whereabouts", "reyes-gallery"]),
    pin("reyes-whereabouts/admission"),
    present("reyes", ev("pot-ring"), ["reyes-cold-frame"]),
    ask("quill", "Where were you all evening?", ["quill-whereabouts/cover"], tone="pressing"),
    present("quill", ev("pass-stub"), ["quill-whereabouts"], tone="pressing", opens=["quill-photo"]),
    accuse("reyes", [cl("reyes-whereabouts/admission"), ev("key-register"), ev("share-cert")]),
]

CASE = case(
    "ghost-orchid", "The Ghost Orchid",
    "On the eve of the Midsummer Show at Thornfield Botanic Garden, the favourite for Best in Show, a rare ghost orchid, sat on its bench in the Orchid Room. At 10 pm the show organiser, Agnes Lowther, found a common lookalike in its place, with a fresh label beside it. No one was hurt and nothing was broken. Four people had the chance to make the switch. Question them, collect their statements, and show who took the orchid and how.",
    "Thornfield Botanic Garden is closed to the public on the eve of its Midsummer Show, its glasshouses lit for staff, judges and exhibitors. At 10 pm the show organiser found that the favourite for Best in Show, the Thornfield ghost orchid, had been switched on its bench for a common lookalike. A detective is asking everyone about the evening.",
    8,
    meta(order=4, revision=1, location="Thornfield Botanic Garden",
         tagline="The favourite bloom is switched on the eve of the show.",
         difficulty=4, tell=False, par=20, tutorial=False, clock_start=START, clock_end=START + 150,
         rooms=ROOMS, voices={"reyes": "viola", "webb": "clarinet", "osei": "bassoon", "quill": "oboe"}),
    topics, facts, [reyes, webb, osei, quill], evidence, contradictions, sol,
    staging(
        {"bench-label": "orchidRoom", "boiler-log": "boilerRoom", "share-cert": "judgesRoom",
         "key-register": "judgesRoom", "scoring-sheets": "judgesRoom", "pass-stub": "palmHouse",
         "pot-ring": "pottingShed", "pen": "gallery", "seed-packet": "fernery", "trowel": "gallery"},
        {"share-cert": ("judgesCoat", "Dr. Reyes's coat on the judges' coat stand"),
         "pen": ("galleryPlanter", "the moss of a gallery planter"),
         "pot-ring": ("pottingSack", "under a sack on the potting bench")},
        dict(name="The ghost orchid", home="orchidRoom", hidden="pottingShed", container="the cold frame, under a bell jar",
             containerID="coldFrame")),
    walkthrough,
    expect("solved", ["opportunity", "means", "motive"], 3),
)
