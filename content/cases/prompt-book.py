"""Case 3: The Prompt Book. The Orpheum Theatre, opening night of The Lantern Bride.

Culprit: Hugo Marchetti, the producer. At 7:05, with the stage manager front of house, he took the
prompt book from the prompt desk, crossed the prop store, took the trap room key from the props
master's board and hid the book in the harp case under the stage. Advance sales are poor, and his
cancellation cover pays a full house if opening night is lost for technical reasons.

Routes (2 of 3 needed):
- opportunity: Hugo's office story, or his admission about the harp case. Only Nell Okafor's
  admission breaks either (the required Face to Face, chain depth 1).
- means: Hugo's admission that he took the trap room key, again broken only by Nell's words.
- motive: the cancellation cover letter, or Hugo's admissions about sales (the office cash sheet)
  and about the policy.
Nell opens to the prop store sign-out sheet (door wedged at 6:50) or to the trap room key found in
the black overcoat on her store hook.

Red herrings: Corin Vale (says he was in make-up; was out of the stage door with a film agent, and
would be free for a picture if the show folds) and Pia Lark (says she ran lines in the dressing
room; was in the forbidden fly gallery, and lost the lead to Corin). Lark's gallery view narrows the
window (desk empty at 7:08, office dark at 7:10) but breaks nobody.
Guarded (optional): Lark on the office light (warmth), Vale on the film offer (pressure).
Free clock conflict: Lark "in the dressing room" against the fly gallery call sheet.
"""

from caselib import *

START = 18 * 60 + 30  # minutes after 6:30 pm
T = lambda clock: hm(clock, START)

ROOMS = {"trapRoom": "machinery", "propStore": "service", "stage": "stage", "dressingRooms": "hall",
         "flyGallery": "machinery", "producersOffice": "study"}

topics = [
    topic("whereabouts", "Where they were", [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "all evening", "the whole time", "between", "went", "go", "leave", "left", "stay", "stayed", "doing",
        "movements", "seven", "quarter to seven", "before curtain", "dressing room", "dressing rooms", "make up",
        "makeup", "mirror", "6:45", "6:55", "7:05", "7:20"]),
    topic("prompt-book", "The prompt book", [
        "prompt book", "book", "cues", "cue", "pages", "missing", "gone", "vanished", "disappeared", "stole",
        "steal", "stolen", "thief", "theft", "took", "take", "taken", "who did it", "who took", "culprit",
        "where is it", "found", "discovered", "maud", "ferrier", "stage manager", "only copy", "green ink"]),
    topic("prompt-desk", "The prompt desk", [
        "prompt desk", "desk", "prompt corner", "corner", "cue light", "cue lights", "pencil", "7:08",
        "empty desk", "looked down", "view", "see anything", "saw anything"]),
    topic("prop-store", "The prop store", [
        "prop store", "store", "props", "props master", "paint", "throne", "wedge", "wedged", "wedged open",
        "fumes", "fire rules", "sign out sheet", "sheet", "locked", "come through", "came through", "through",
        "see anyone", "saw anyone", "anyone", "someone", "nobody", "7:10", "6:50"]),
    topic("trap-room", "The trap room and its key", [
        "trap room", "trap", "trapdoor", "under the stage", "below", "basement", "downstairs", "key", "keys",
        "key tag", "tag", "board", "key board", "borrow", "borrowed", "overcoat", "coat", "hook", "pocket"]),
    topic("harp", "The harp case", [
        "harp", "harp case", "harpist", "case", "hide", "hid", "hidden", "hiding", "where is the book now",
        "where is the prompt book now"]),
    topic("office", "The producer's office", [
        "office", "producers office", "producer s office", "light", "lights", "light on", "dark", "glass door",
        "ledger", "counting", "count", "counted", "upstairs", "7:00", "7:30"]),
    topic("money", "Ticket sales", [
        "money", "sales", "advance", "advance sales", "tickets", "ticket sales", "sold", "box office",
        "full house", "seats", "cash sheet", "cash", "takings", "412", "motive", "poor", "debt", "debts",
        "figures"]),
    topic("cover", "The cancellation cover", [
        "insurance", "cover", "cancellation", "cancellation cover", "policy", "assurance", "albion", "letter",
        "pays", "pay out", "payout", "technical reasons", "abandoned", "cancel", "cancelled", "solicitor",
        "papers", "drawer"]),
    topic("stage-door", "The stage door", [
        "stage door", "doorkeeper", "visitor book", "visitors", "visitor", "signed out", "sign out", "signed in",
        "alley", "outside", "went out", "slipped out", "sam"]),
    topic("film", "The film offer", [
        "film", "films", "picture", "pictures", "agent", "film agent", "daley", "studio", "contract", "march",
        "offer", "career", "future", "screen", "card"]),
    topic("fly-gallery", "The fly gallery", [
        "fly gallery", "flies", "fly", "gallery", "flymen", "fly foreman", "ropes", "up there", "above",
        "call sheet", "rail", "not allowed", "permitted"]),
    topic("understudy", "Casting and the lead", [
        "understudy", "part", "role", "lead", "lamplighter", "casting", "cast", "go on", "chance", "jealous",
        "grievance", "rival", "lines", "running lines", "rehearse", "rehearsing", "pia", "lark"]),
    topic("curtain", "Curtain up", [
        "curtain", "opening night", "opening", "show", "first night", "critics", "half past seven", "audience",
        "alarm", "shouting", "lantern bride", "play", "review", "reviews"]),
    topic("producer", "Hugo Marchetti", [
        "producer", "hugo", "marchetti", "boss", "wage", "wages", "salary", "paid", "management", "get on"]),
]

facts = [
    fact("f-tally", "Hugo Marchetti tallies the advance in his office: 412 seats sold of 1,180.", ["money", "office"],
         T("18:40"), "Producer's office", "producersOffice", ["marchetti"]),
    fact("f-vale-in", "Corin Vale sits down in make-up.", ["whereabouts"], T("18:45"), "Dressing rooms",
         "dressingRooms", ["vale"]),
    fact("f-wedge", "Nell Okafor wedges the prop store door open to air the throne paint, against the fire rules.",
         ["prop-store"], T("18:50"), "Prop store", "propStore", ["okafor"]),
    fact("f-maud-leaves", "Maud Ferrier leaves the prompt book on the prompt desk and goes front of house.",
         ["prompt-book", "prompt-desk"], T("18:55"), "Prompt corner", "stage"),
    fact("f-lark-up", "Pia Lark climbs to the fly gallery to run her lines, where understudies are not allowed.",
         ["fly-gallery", "understudy"], T("18:55"), "Fly gallery", "flyGallery", ["lark"]),
    fact("f-vale-out", "Corin Vale signs out at the stage door to meet the film agent R. Daley in the alley.",
         ["stage-door", "film"], T("19:00"), "Stage door", "dressingRooms", ["vale"]),
    fact("f-book-taken", "Hugo Marchetti takes the prompt book from the prompt desk.", ["prompt-book", "prompt-desk"],
         T("19:05"), "Prompt corner", "stage", ["marchetti"]),
    fact("f-lark-desk", "From the fly gallery Pia Lark sees the prompt desk empty.", ["prompt-desk", "fly-gallery"],
         T("19:08"), "Fly gallery", "flyGallery", ["lark"]),
    fact("f-key", "Hugo Marchetti crosses the open prop store and takes the trap room key from the board. Nell Okafor sees him.",
         ["prop-store", "trap-room"], T("19:10"), "Prop store", "propStore", ["marchetti", "okafor"]),
    fact("f-office-dark", "Pia Lark sees the producer's office dark.", ["office"], T("19:10"), "Fly gallery",
         "flyGallery", ["lark"]),
    fact("f-discovered", "Maud Ferrier returns to the prompt corner and finds the book gone.", ["prompt-book", "curtain"],
         T("19:10"), "Prompt corner", "stage"),
    fact("f-hidden", "Hugo Marchetti puts the prompt book in the harp case in the trap room.", ["harp", "trap-room"],
         T("19:13"), "Trap room", "trapRoom", ["marchetti"]),
    fact("f-coat", "Hugo Marchetti drops the trap room key into his overcoat on the prop store hook.",
         ["trap-room"], T("19:14"), "Prop store", "propStore", ["marchetti"]),
    fact("f-vale-back", "Corin Vale signs back in at the stage door.", ["stage-door"], T("19:20"), "Stage door",
         "dressingRooms", ["vale"]),
    fact("f-lark-down", "The fly foreman sends Pia Lark down from the gallery.", ["fly-gallery"], T("19:25"),
         "Fly gallery", "flyGallery", ["lark"]),
    fact("f-policy", "Hugo Marchetti's cancellation cover pays a full house if opening night is abandoned for technical reasons.",
         ["cover"]),
]

okafor_breaks = [cl("okafor-store/admission")]

marchetti = suspect(
    "marchetti", "Hugo Marchetti", "Producer of The Lantern Bride",
    persona(
        "Expansive and theatrical, a showman's baritone that rounds every sentence off with a flourish. He speaks of the Orpheum as if she were a grand old lady.",
        "Gracious and unhurried, every inch the host on opening night.",
        ["My friend,", "Believe me,", "Dear Detective,", "Let me tell you,"],
        "steady"),
    [
        truth("marchetti-curtain", "curtain",
              "Curtain was called for half past seven. A full house of first-nighters, they tell me, and the critics from both papers. It should have been a triumph."),
        truth("marchetti-prompt-book", "prompt-book",
              "Maud Ferrier's prompt book holds every cue in the show, every light and every flown cloth. There is no copy. Without it, we are a room full of people in costume."),
        lie("marchetti-whereabouts", "whereabouts",
            "From seven until the alarm I was in my office counting the advance, door shut, ledger open. I never came downstairs.",
            "I did come down. At five past seven I went to the prompt corner, and from there through the prop store to the trap room. I was back in my office by a quarter past.",
            okafor_breaks, "f-book-taken",
            cover_places=[at("marchetti", "producersOffice", T("19:00"), T("19:30"))],
            truth_places=[at("marchetti", "producersOffice", T("18:40"), T("19:05")),
                          at("marchetti", "stage", T("19:05"), T("19:07")),
                          at("marchetti", "propStore", T("19:08"), T("19:11")),
                          at("marchetti", "trapRoom", T("19:11"), T("19:14")),
                          at("marchetti", "propStore", T("19:14")),
                          at("marchetti", "producersOffice", T("19:15"), T("19:30"))]),
        lie("marchetti-trap", "trap-room",
            "I haven't a key to the trap room and no reason to want one. That is Nell's kingdom down there.",
            "I took the trap room key off Nell's board at ten past seven and went down. Coming back, I dropped it in my overcoat pocket on her hook.",
            okafor_breaks, "f-key",
            truth_places=[at("marchetti", "propStore", T("19:10")), at("marchetti", "trapRoom", T("19:11"))]),
        withhold("marchetti-harp", "harp",
                 "The harp case? Our harpist went home with a cold, poor girl, and her case waits for her in the trap room.",
                 "The prompt book is in the harp case in the trap room, under the cover. Not a page is out of place.",
                 [cl("okafor-store/admission"), cl("marchetti-trap/admission")], "f-hidden",
                 truth_places=[at("marchetti", "trapRoom", T("19:13"))]),
        lie("marchetti-sales", "money",
            "Advance sales are splendid. We shall be sold out for a month; ask anyone in the box office.",
            "Sales are poor. We had sold barely a third of the house by tonight. The figures were in front of me at twenty to seven.",
            [ev("cash-sheet")], "f-tally",
            truth_places=[at("marchetti", "producersOffice", T("18:40"))]),
        withhold("marchetti-cover", "cover",
                 "Every production carries the usual papers. My solicitor reads them so that I needn't.",
                 "The cancellation cover pays the value of a full house if opening night is abandoned for technical reasons. With sales as they are, a lost night is worth more than a played one.",
                 [ev("cover-letter"), cl("marchetti-sales/admission")], "f-policy"),
        truth("marchetti-lark", "understudy",
              "Pia Lark wanted the Lamplighter and made no bones about it. I gave the part to Corin because his name sells tickets. That is the trade."),
        truth("marchetti-vale", "film",
              "Corin is a fine actor with one eye always on the pictures. He has been taking telephone calls from studios all week."),
    ],
    "I'm afraid that passed me by entirely.",
    "Let us keep to tonight, my friend. Tonight is what matters.",
    "Charming, but it has nothing to do with me.",
)

okafor = suspect(
    "okafor", "Nell Okafor", "Props master",
    persona(
        "Brisk and practical, with a carpenter's vocabulary and a laugh that comes out of nowhere. She talks about every prop as if it were a colleague.",
        "Busy and warm, forever wiping paint from her hands.",
        ["Look,", "Right then,", "Honest truth,", "Listen,"],
        "opensToWarmth"),
    [
        truth("okafor-whereabouts", "whereabouts",
              "I was in the prop store from ten to seven until the shouting, touching up the throne for act two. Wet gold paint everywhere.",
              places=[at("okafor", "propStore", T("18:50"), T("19:30"))]),
        withhold("okafor-store", "prop-store",
                 "The store was locked, same as every show. Nobody came through it.",
                 "I had the store door wedged open for the paint fumes, which I shouldn't. At ten past seven Mr Marchetti came through from the stage, took the trap room key off my board and went down.",
                 [ev("sign-out-sheet"), ev("key-tag")], "f-key",
                 truth_places=[at("okafor", "propStore", T("19:10")), at("marchetti", "propStore", T("19:10"))]),
        truth("okafor-trap", "trap-room",
              "The trap room is under the stage, and the only way down is through my store. Its key lives on the board by my door."),
        truth("okafor-coat", "trap-room",
              "There's a black overcoat on my store hook tonight that isn't one of mine. Wardrobe says it isn't theirs either."),
        truth("okafor-harp", "harp",
              "The harp case has sat in the trap room since Thursday. Our harpist went down with a cold and left the harp at home."),
        truth("okafor-prompt-book", "prompt-book",
              "Maud's prompt book never leaves that desk. She'd sooner leave her own head behind."),
        truth("okafor-lark", "understudy",
              "Pia's a sweetheart, but she sulked all week after losing the Lamplighter to Corin. I'd have sulked too."),
    ],
    "Couldn't tell you. I had my head in a paint pot.",
    "Let's stick to tonight, love. I've a throne drying.",
    "Doesn't mean a thing to me, sorry.",
)

vale = suspect(
    "vale", "Corin Vale", "Leading actor",
    persona(
        "Rich, practised and a little too loud, an actor who cannot quite stop performing. He quotes his own notices.",
        "Charming and restless, forever glancing at the clock.",
        ["Detective!", "Darling,", "Let's be frank,", "Well now,"],
        "yieldsToPressure"),
    [
        lie("vale-whereabouts", "whereabouts",
            "I've been in make-up since a quarter to seven. You don't rush a face like this on opening night.",
            "I slipped out of the stage door at seven to meet a film agent in the alley, and I was back at twenty past. I never went near the stage.",
            [ev("visitor-book")], "f-vale-out",
            cover_places=[at("vale", "dressingRooms", T("18:45"), T("19:30"))],
            truth_places=[at("vale", "dressingRooms", T("18:45"), T("19:00")),
                          at("vale", "dressingRooms", T("19:20"), T("19:30"))]),
        lie("vale-stage-door", "stage-door",
            "The stage door? I haven't set foot near it since I arrived.",
            "I signed out at the stage door at seven and back in at twenty past. Old Sam the doorkeeper made me write it down.",
            [ev("visitor-book")], "f-vale-back",
            truth_places=[at("vale", "dressingRooms", T("19:00")), at("vale", "dressingRooms", T("19:20"))]),
        guarded("vale-agent", "film",
                "My future is my agent's affair, Detective.",
                "Mr Daley offered me a picture that starts filming in March. If this show folds early, I'm free to take it. I'd rather it ran, mind you.",
                2),
        truth("vale-grievance", "producer",
              "Hugo pays me half what the posters are worth and reminds me of it twice a night. We do not love each other."),
        truth("vale-lark", "understudy",
              "Pia knows every line of mine better than I do. Tonight would have been her big chance, if I'd missed the curtain."),
        truth("vale-prompt-book", "prompt-book",
              "Without Maud's book there's no show. Every lighting change, every flown cloth, every sound cue is in it."),
        truth("vale-curtain", "curtain",
              "Curtain was half past seven, and the house was already filling when Maud started shouting about her book."),
    ],
    "I really couldn't say. I was thinking about my first entrance.",
    "Let's talk about tonight, darling. Ask me anything about tonight.",
    "Fascinating, I'm sure, but it's nothing to do with me.",
)

lark = suspect(
    "lark", "Pia Lark", "Understudy",
    persona(
        "Soft and quick, her words tumbling out in a rush and then stopping short. She knows everybody's lines, including the ones they forget.",
        "Eager to please and a little starstruck by the whole business.",
        ["Oh,", "Um, well,", "The thing is,", "Honestly,"],
        "opensToWarmth"),
    [
        lie("lark-whereabouts", "whereabouts",
            "From five to seven I was running lines in the understudies' dressing room, on my own with the door shut, the way I always do.",
            "I wasn't in the dressing room. I was up in the fly gallery from five to seven until twenty-five past, running lines where nobody could hear. Understudies aren't allowed up there.",
            [ev("call-sheet")], "f-lark-up",
            cover_places=[at("lark", "dressingRooms", T("18:55"), T("19:25"))],
            truth_places=[at("lark", "flyGallery", T("18:55"), T("19:25")),
                          at("lark", "dressingRooms", T("19:26"), T("19:30"))]),
        withhold("lark-desk", "prompt-desk",
                 "I didn't see anything worth telling.",
                 "From the fly gallery you look straight down on the prompt corner. At 7:08 the desk was empty and the book was gone. Maud wasn't there either.",
                 [ev("call-sheet"), ev("prompt-desk")], "f-lark-desk",
                 truth_places=[at("lark", "flyGallery", T("19:08"))]),
        guarded("lark-office", "office",
                "I don't keep track of who's in which office.",
                "The producer's office light was out at ten past seven. You can see its glass door from the gallery, and Mr Marchetti always works with it blazing.",
                2, "f-office-dark",
                truth_places=[at("lark", "flyGallery", T("19:10"))]),
        truth("lark-part", "understudy",
              "I was meant to open as the Lamplighter. Three weeks ago Mr Marchetti gave the part to Corin, because his name sells tickets."),
        truth("lark-motive", "curtain",
              "Everyone keeps looking at me, because I'd have gone on if Corin missed the curtain. But I wanted my chance, not his part on a bad night."),
        truth("lark-vale", "film",
              "Corin had a card from a film studio tucked in his mirror all week. He showed it to everyone who came past."),
        truth("lark-prompt-book", "prompt-book",
              "Maud's book is beautiful, every cue in green ink and every page tabbed. I've read it twice, when she wasn't looking."),
    ],
    "I don't know, sorry. I wasn't paying attention to that.",
    "Can we talk about tonight instead? I'll tell you anything about tonight.",
    "I don't understand what that has to do with me.",
)

evidence = [
    item("prompt-desk", "Prompt desk",
         "The stage manager's desk in the prompt corner: cue light switches, a hooded lamp and an empty space where the prompt book lay. Maud Ferrier's pencil is still on the ledge. It is in plain view of the fly gallery."),
    item("cover-letter", "Cancellation cover letter",
         "From the Albion Assurance Company to H. Marchetti: the policy pays the value of a full house should opening night be abandoned for technical reasons."),
    item("sign-out-sheet", "Prop store sign-out sheet",
         "Tonight's sheet in Nell Okafor's hand. 6:50: store door wedged open to air the throne paint. N.O.",
         places=[at("okafor", "propStore", T("18:50"))]),
    item("key-tag", "Trap room key tag",
         "A brass tag stamped TRAP ROOM, with its key, found in the pocket of a black overcoat on the prop store hook. The key belongs on the board by the store door."),
    item("visitor-book", "Stage door visitor book",
         "7:00, C. Vale, out, to see Mr R. Daley. 7:20, C. Vale, in. Each line initialled by the doorkeeper."),
    item("call-sheet", "Fly gallery call sheet",
         "The fly foreman's sheet. Flymen on at 6:45. In the margin: P. Lark in the gallery from 6:55, sent down 7:25. Not permitted.",
         places=[at("lark", "flyGallery", T("18:55"), T("19:25"))]),
    item("cash-sheet", "Office cash sheet",
         "The advance, tallied at 6:40 and signed H.M.: 412 seats sold of 1,180. Nothing is added after 6:40.",
         places=[at("marchetti", "producersOffice", T("18:40"))]),
    item("ticket-stub", "Torn ticket stub",
         "Half of a ticket for tonight, row F, seat 9, found under the prompt desk. The other half is nowhere on the stage.",
         decoy=True),
]

contradictions = [
    contradiction("marchetti-whereabouts/cover", "okafor-store/admission",
                  "Hugo Marchetti says he never left his office after seven, but Nell Okafor saw him come through the prop store at 7:10."),
    contradiction("marchetti-whereabouts/cover", "lark-office/admission",
                  "Hugo Marchetti says he was counting the advance in his office, but Pia Lark saw the office dark at 7:10."),
    contradiction("marchetti-trap/cover", "okafor-store/admission",
                  "Hugo Marchetti says he has no key to the trap room, but Nell Okafor saw him take it off her board at 7:10."),
    contradiction("okafor-store/deflection", "marchetti-whereabouts/admission",
                  "Nell Okafor says nobody came through the prop store, but Hugo Marchetti says he crossed it on his way to the trap room."),
    contradiction("vale-whereabouts/cover", "vale-stage-door/admission",
                  "Corin Vale says he sat in make-up from a quarter to seven, but he also says he signed out at the stage door at seven."),
]

sol = solution(
    "marchetti",
    "Advance sales were poor, and Hugo Marchetti's cancellation cover paid the value of a full house if opening night was abandoned for technical reasons.",
    "At 7:05 he took the prompt book from the prompt desk, crossed the prop store, took the trap room key from Nell Okafor's board and hid the book in the harp case in the trap room, then said he had been counting the advance in his office.",
    "Hugo Marchetti took the prompt book. At 7:05, with Maud Ferrier front of house, he lifted it from the prompt desk, crossed the prop store Nell Okafor had wedged open, took her trap room key and hid the book in the harp case below the stage. With a third of the house sold, his cancellation cover would pay more than the play. Corin Vale was out meeting a film agent; Pia Lark was in the fly gallery.",
    [
        group("opportunity", cl("marchetti-whereabouts/admission"), cl("marchetti-harp/admission")),
        group("means", cl("marchetti-trap/admission")),
        group("motive", ev("cover-letter"), cl("marchetti-sales/admission"), cl("marchetti-cover/admission")),
    ],
    2,
    "Yes. A third of a house on opening night, and a policy that pays for a full one if the curtain never rises. I carried Maud's book through Nell's store and laid it in the harp case. Not a page is harmed. The play would have closed in a week regardless.",
    "You have the right man, Detective, and a fine instinct for theatre. But you have not shown how it was done, and I never give a performance for free.",
)

walkthrough = [
    take("prompt-desk"), take("cover-letter"), take("sign-out-sheet"), take("key-tag"), take("visitor-book"),
    take("call-sheet"), take("cash-sheet"),
    ask("marchetti", "Where were you between seven and the alarm?", ["marchetti-whereabouts/cover"]),
    ask("okafor", "Did anyone come through the prop store tonight?", ["okafor-store/deflection"], tone="warm"),
    present("okafor", ev("sign-out-sheet"), ["okafor-store"], tone="warm"),
    pin("okafor-store/admission"),
    confront("marchetti", "okafor-store/admission", ["marchetti-whereabouts", "marchetti-trap", "marchetti-harp"]),
    pin("marchetti-whereabouts/admission"),
    ask("lark", "Where were you before curtain?", ["lark-whereabouts/cover"], tone="warm"),
    present("lark", ev("call-sheet"), ["lark-whereabouts", "lark-desk"], tone="warm", opens=["lark-office"]),
    ask("vale", "Where were you after a quarter to seven?", ["vale-whereabouts/cover"], tone="pressing"),
    present("vale", ev("visitor-book"), ["vale-whereabouts", "vale-stage-door"], tone="pressing", opens=["vale-agent"]),
    present("marchetti", ev("cash-sheet"), ["marchetti-sales"]),
    accuse("marchetti", [cl("marchetti-whereabouts/admission"), ev("cover-letter")]),
]

CASE = case(
    "prompt-book", "The Prompt Book",
    "Opening night at the Orpheum Theatre. At 7:10, twenty minutes before curtain, the stage manager Maud Ferrier came back to the prompt corner and found her prompt book gone: the only copy of every light, sound and scenery cue in the show. Without it the curtain cannot go up. No one was hurt and nothing was broken. Four people had the chance to take it. Question them, collect their statements, and show who took the prompt book and why.",
    "The Orpheum Theatre opens a new play, The Lantern Bride, tonight, with curtain up at 7:30. At 7:10 the stage manager, Maud Ferrier, found her prompt book gone from the prompt desk. It is the only copy of every cue, and the show cannot start without it. A detective is asking the company about the evening.",
    8,
    meta(order=3, revision=1, location="The Orpheum Theatre",
         tagline="The only prompt book vanishes before opening night.",
         difficulty=3, tell=True, par=18, tutorial=False, clock_start=START, clock_end=START + 90,
         rooms=ROOMS, voices={"marchetti": "cello", "okafor": "clarinet", "vale": "horn", "lark": "harp"}),
    topics, facts, [marchetti, okafor, vale, lark], evidence, contradictions, sol,
    staging(
        {"prompt-desk": "stage", "cover-letter": "producersOffice", "sign-out-sheet": "propStore",
         "key-tag": "propStore", "visitor-book": "dressingRooms", "call-sheet": "flyGallery",
         "cash-sheet": "producersOffice", "ticket-stub": "stage"},
        {"cover-letter": ("producersDeskDrawer", "a drawer of the producer's desk"),
         "key-tag": ("blackOvercoat", "the black overcoat on the prop store hook")},
        dict(name="The prompt book", home="stage", hidden="trapRoom", container="the harp case",
             containerID="harpCase")),
    walkthrough,
    expect("solved", ["opportunity", "means", "motive"], 3),
)
