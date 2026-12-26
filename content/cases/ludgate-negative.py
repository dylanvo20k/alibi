"""Case 7: The Ludgate Negative. The Ludgate Print Works, the night of a big edition.

Culprit: Clement Ashby, advertising manager of the Ludgate Dispatch and the proprietor's nephew. He
is in tomorrow's front-page photograph himself, holding the door of the contractor's motor car: he
arranged the meeting the alderman swore had never happened. Left alone in the night editor's office
at 10:05, with the darkroom standing empty, he took the glass negative off the drying rack in one of
the photographer's plate holders, tore the only print from the newsroom board into three, and went
by the back stair, the composing room and the press hall to the dock, shedding a piece in each of
the three rooms on the way and sliding the holder into the returns hamper.

New here: torn evidence (docs/DECISIONS.md D33). The print is one item in three pieces; it can be
shown to nobody until all three are found, and the three rooms they lie in are his route.

Routes (all 3 groups needed):
- opportunity (single route, chain depth 2): page schedule -> Barnaby Stroud admits the night editor
  stood at the stone with him -> Augusta Thorne, pressed (guarded, required), admits she left Ashby
  alone at her desk -> Ashby's office story breaks.
- means: the fixer-stained gloves in his motoring coat, or his admissions about the darkroom (the
  gloves), the advertising dummy (the dummy) and the returns hamper (the returns ticket), or Ned
  Pruett's sighting at the hamper (guarded, warmth).
- motive: the whole print shown to Ashby, or Iris Calloway's account of the third man on her plate
  (guarded, pressure): a witness, not a document.

Red herrings: Stroud (said he made up page one alone), Calloway (said she never left the darkroom;
she was on the telephone to a wire agency) and Pruett (said he never left his press; he stepped out
on the dock). Thorne only withholds. Free clock conflict: Calloway "in the darkroom" against the
trunk call docket. Decoys: the contractor's advertising contract (a planted motive that points at
the advertising side) and a scrap of blank newsprint in the press hall, which is not a piece.
"""

from caselib import *

START = 21 * 60  # minutes after 9 pm
T = lambda clock: hm(clock, START)

# Upper storey left to right, then the lower storey.
ROOMS = {"editorsOffice": "study", "newsroom": "hall", "darkroom": "vault",
         "composingRoom": "service", "pressHall": "machinery", "dispatchDock": "outdoors"}

topics = [
    topic("whereabouts", "Where they were", [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "all evening", "the whole time", "between", "went", "go", "leave", "stay", "stayed", "doing", "movements",
        "this evening", "tonight", "ten", "half past", "10:00", "10:30"]),
    topic("negative", "The glass negative", [
        "negative", "glass negative", "plate", "glass plate", "glass", "half plate", "missing", "gone", "took",
        "taken", "who took", "who did it", "culprit", "stole", "steal", "stolen", "thief", "theft", "vanished",
        "found", "whole", "broken"]),
    topic("picture", "The depot picture", [
        "picture", "photograph", "photo", "print", "contact print", "board", "newsroom board", "pinned",
        "handshake", "shaking hands", "shake hands", "motor", "motor car", "car", "car door", "third man",
        "background", "in the picture", "torn", "tore", "tear", "pieces", "piece", "scrap", "scraps",
        "who is in it", "recognise", "recognize"]),
    topic("depot", "The tram depot this afternoon", [
        "depot", "tram depot", "tram", "trams", "afternoon", "this afternoon", "lunch", "lunched",
        "half past three", "3:30", "alderman", "greaves", "contractor", "dunmore", "meeting", "arranged",
        "never met", "council", "corporation"]),
    topic("darkroom", "The darkroom", [
        "darkroom", "dark room", "safelight", "red light", "red lamp", "rack", "drying rack", "drying", "dried",
        "dry", "clip", "clips", "holder", "holders", "plate holder", "fixer", "developer", "developed",
        "develop", "chemicals", "shelf", "bench", "sink"]),
    topic("office", "The editor's office", [
        "office", "editor's office", "glass office", "desk", "your desk", "her desk", "left alone", "by yourself",
        "with the editor", "sat", "chair", "basket", "wastepaper", "wastepaper basket", "drawer"]),
    topic("dummy", "The advertising dummy", [
        "dummy", "advertising dummy", "pasted", "paste", "fold", "folded", "damp", "under his arm",
        "page by page", "sheet", "folded sheet"]),
    topic("stone", "The stone and page one", [
        "stone", "the stone", "forme", "front page", "page one", "headline", "head", "re-set", "reset", "type",
        "spent type", "box of spent type", "schedule", "page schedule", "locked", "unlocked", "proof",
        "blue pencil", "pencil", "composing", "composing room", "compositor", "made up", "make up"]),
    topic("order", "The standing order", [
        "standing order", "order", "orders", "proprietor", "sir hubert", "hubert", "uncle", "consent",
        "written consent", "against orders", "name the alderman", "named", "policy", "framed"]),
    topic("stair", "The back stair", [
        "stair", "stairs", "back stair", "back stairs", "staircase", "steps", "footsteps", "route", "way down",
        "way to the dock", "hatch", "racks", "case racks", "without crossing", "crossing the newsroom",
        "passage", "heard", "hear", "walk", "walked"]),
    topic("telephone", "The newsroom telephone", [
        "telephone", "phone", "telephone box", "call", "called", "calls", "trunk", "trunk call", "docket",
        "exchange", "wire", "wire agency", "agency", "press agency", "duplicate", "sell", "sold", "selling",
        "offer", "offered", "newsroom", "news desks", "reporters", "copy closed"]),
    topic("press", "The press", [
        "press", "press hall", "rotary", "running", "run", "reel", "reels", "reel stand", "web", "web break",
        "folder", "machine", "noise", "newsprint", "blank"]),
    topic("dock", "The dispatch dock", [
        "dock", "dispatch dock", "van", "morning van", "hoist", "bundles", "hamper", "hampers", "returns",
        "returns hamper", "returns ticket", "ticket", "unsold", "count", "friday", "air", "fresh air", "outside",
        "mug", "tea", "lid", "hide", "hid", "hidden", "hiding", "where is it", "where is the negative"]),
    topic("gloves", "The coat and the gloves", [
        "glove", "gloves", "kid gloves", "coat", "motoring coat", "check coat", "check", "overcoat", "coat stand",
        "pocket", "stain", "stained", "stains", "buttonhole", "carnation", "flower", "dress", "dressed", "wears",
        "wearing", "clothes"]),
    topic("advertising", "The advertising side", [
        "advertising", "advertisement", "advertisements", "advertiser", "advertisers", "adverts", "contract",
        "renewal", "renew", "column", "columns", "account", "accounts", "revenue", "department", "manager",
        "advertising manager", "dunmore and sons", "money", "why", "motive"]),
    topic("edition", "Tonight's edition", [
        "edition", "tonight's edition", "paper", "dispatch", "deadline", "11:30", "half past eleven",
        "go to press", "story", "scoop", "cannot run", "trains", "copies", "career"]),
    topic("staff", "The people of the Works", [
        "ashby", "clement", "thorne", "augusta", "miss thorne", "stroud", "barnaby", "calloway", "iris",
        "miss calloway", "pruett", "ned", "editor", "night editor", "photographer", "foreman", "nephew", "staff",
        "colleague", "colleagues", "trust"]),
]

facts = [
    fact("f-plate", "Iris Calloway hangs the depot negative on the darkroom drying rack and pins the only print to the newsroom board.",
         ["negative", "picture"], T("21:00"), "Darkroom", "darkroom", ["calloway"]),
    fact("f-recognised", "Clement Ashby stops at the newsroom board and sees himself in the print, holding the door of the contractor's motor car.",
         ["picture"], T("21:40"), "Newsroom", "newsroom", ["ashby"]),
    fact("f-dummy", "Clement Ashby brings the advertising dummy up to Augusta Thorne's office and they begin to go through it.",
         ["dummy", "office"], T("22:00"), "Editor's office", "editorsOffice", ["ashby", "thorne"]),
    fact("f-stone", "Augusta Thorne comes down the back stair to the stone and has Barnaby Stroud unlock page one to re-set the headline. Clement Ashby is left alone at her desk.",
         ["stone", "office"], T("22:05"), "Composing room", "composingRoom", ["thorne", "stroud"]),
    fact("f-call", "Iris Calloway shuts herself in the newsroom telephone box to offer a duplicate print to a wire agency. The darkroom stands empty.",
         ["telephone", "darkroom"], T("22:05"), "Newsroom", "newsroom", ["calloway"]),
    fact("f-taken", "Clement Ashby lifts the wet negative off the drying rack and slides it into a plate holder from the darkroom shelf.",
         ["negative", "darkroom"], T("22:09"), "Darkroom", "darkroom", ["ashby"]),
    fact("f-unpinned", "Clement Ashby unpins the only print from the newsroom board.", ["picture"], T("22:11"),
         "Newsroom", "newsroom", ["ashby"]),
    fact("f-torn", "Clement Ashby tears the print in three, drops one piece in the wastepaper basket and folds the advertising dummy over the plate holder.",
         ["picture", "dummy"], T("22:12"), "Editor's office", "editorsOffice", ["ashby"]),
    fact("f-stair", "Clement Ashby comes down the back stair behind the case racks and drops a second piece into the box of spent type.",
         ["stair", "picture"], T("22:13"), "Composing room", "composingRoom", ["ashby"]),
    fact("f-reels", "Clement Ashby crosses the press hall behind the reels and lets the third piece fall by the reel stand.",
         ["press", "picture"], T("22:14"), "Press hall", "pressHall", ["ashby"]),
    fact("f-hamper", "Ned Pruett, out by the hoist for air, watches Clement Ashby lift the lid of the returns hamper and slide the plate holder inside.",
         ["dock"], T("22:15"), "Dispatch dock", "dispatchDock", ["ashby", "pruett"]),
    fact("f-back", "Clement Ashby is back in the chair at the night editor's desk with the dummy open in front of him.",
         ["office"], T("22:19"), "Editor's office", "editorsOffice", ["ashby"]),
    fact("f-discovered", "Iris Calloway turns to the drying rack and finds the depot negative gone. The print is gone from the newsroom board as well.",
         ["negative"], T("22:20"), "Darkroom", "darkroom", ["calloway"]),
    fact("f-thorne-back", "Augusta Thorne comes back up the back stair and finds Clement Ashby where she left him.",
         ["office"], T("22:21"), "Editor's office", "editorsOffice", ["thorne"]),
    fact("f-in-picture", "Clement Ashby drove the alderman to the tram depot and arranged his meeting with the contractor. He is in the photograph, at the car door.",
         ["depot", "picture"]),
    fact("f-order", "Augusta Thorne's new headline names the alderman, against the proprietor's standing order.",
         ["order", "stone"]),
    fact("f-wire", "Iris Calloway's contract forbids her to sell the Dispatch's pictures to anyone else.", ["telephone"]),
    fact("f-foreman", "A press foreman may not leave a running press.", ["press"]),
]

left_alone = [cl("thorne-left/admission")]

ashby = suspect(
    "ashby", "Clement Ashby", "Advertising manager of the Ludgate Dispatch",
    persona(
        "Smooth and unhurried, a salesman who talks in columns, rates and accounts and calls every man 'my dear fellow'.",
        "Affable and perfectly at ease, as though the detective were a client to be kept sweet.",
        ["My dear fellow,", "Between ourselves,", "Let me put it this way:", "Naturally,"],
        "steady"),
    [
        truth("ashby-side", "advertising",
              "I manage the advertising of the Dispatch. Forty columns a week pay for every word the news side prints. Sir Hubert, the proprietor, is my uncle, and I do not trade on it."),
        lie("ashby-whereabouts", "whereabouts",
            "From ten until half past I sat in Miss Thorne's office with her, going over the advertising dummy page by page. I did not leave the room.",
            "Very well. Miss Thorne went down at five past ten and I was alone. I crossed to the darkroom, took the plate, went down the back stair to the dock, and was back in her chair before she was.",
            left_alone, "f-taken",
            cover_places=[at("ashby", "editorsOffice", T("22:00"), T("22:30")),
                          at("thorne", "editorsOffice", T("22:00"), T("22:30"))],
            truth_places=[at("ashby", "newsroom", T("21:40")), at("ashby", "editorsOffice", T("22:00"), T("22:08")),
                          at("ashby", "newsroom", T("22:08")), at("ashby", "darkroom", T("22:09"), T("22:11")),
                          at("ashby", "newsroom", T("22:11")), at("ashby", "editorsOffice", T("22:12")),
                          at("ashby", "composingRoom", T("22:13")), at("ashby", "pressHall", T("22:14")),
                          at("ashby", "dispatchDock", T("22:15"), T("22:17")), at("ashby", "pressHall", T("22:17")),
                          at("ashby", "composingRoom", T("22:18")),
                          at("ashby", "editorsOffice", T("22:19"), T("22:30"))]),
        lie("ashby-office", "office",
            "Miss Thorne and I were at her desk the whole half hour. Ask her. An editor does not walk out on tomorrow's advertising.",
            "She left me at her desk at five past ten and came back after twenty past. For a quarter of an hour that office was mine, and nobody could say where I was.",
            left_alone, "f-stone",
            truth_places=[at("thorne", "composingRoom", T("22:05"), T("22:20"))]),
        lie("ashby-depot", "depot",
            "I lunched with an advertiser in town and was back at my desk by three. I was nowhere near the tram depot today.",
            "Yes. That is my coat, and my hand on Mr Dunmore's door. I drove the alderman to the depot myself; I arranged that meeting. On the front page, that picture would have finished me.",
            [ev("depot-print"), cl("calloway-plate/admission")], "f-in-picture"),
        lie("ashby-darkroom", "darkroom",
            "I have not set foot in the darkroom in a year. The chemicals ruin a good cuff, and Miss Calloway guards the place like a strongroom.",
            "Those are my gloves, and that is her fixer on them. I lifted the plate off the rack wet and slid it into one of her holders. Glass keeps, if it is carried properly.",
            [ev("gloves")], "f-taken",
            truth_places=[at("ashby", "darkroom", T("22:09"))]),
        lie("ashby-dummy", "dummy",
            "The dummy never left Miss Thorne's desk. It is only pasted paper, my dear fellow: tomorrow's advertisements, column by column.",
            "The holder went downstairs folded inside the dummy. Nobody looks twice at an advertising man with a dummy under his arm.",
            [ev("ad-dummy")], "f-torn"),
        lie("ashby-returns", "dock",
            "The dock is the circulation side's affair. I could not tell you one hamper from another.",
            "I sign the returns count every Friday. That hamper leaves on the morning van, and nobody lifts its lid before the count. I knew exactly how long I had.",
            [ev("returns-ticket")], "f-hamper"),
        withhold("ashby-hamper", "dock",
                 "If I knew where it was, I should have told Miss Thorne an hour ago and saved the edition.",
                 "The negative is in the returns hamper on the dock, in its holder, under the unsold copies. There is not a scratch on it. It was only ever meant to miss one edition.",
                 [cl("ashby-whereabouts/admission"), cl("pruett-hamper/admission")], "f-hamper",
                 truth_places=[at("ashby", "dispatchDock", T("22:15"))]),
        truth("ashby-contract", "advertising",
              "Dunmore and Sons take a full column weekly, and the contract is up for renewal on the first. Half the builders in the county advertise with us. It shows only that builders advertise."),
        truth("ashby-picture", "picture",
              "I saw the print on the board, as everyone did. The alderman and Mr Dunmore shaking hands. A fine picture, and a costly one: Dunmore and Sons are our largest account."),
        truth("ashby-negative", "negative",
              "A glass negative, half-plate, and the only one. I am told it was drying in the darkroom. Glass is fragile; for Miss Calloway's sake I hope it is found whole."),
        truth("ashby-edition", "edition",
              "Without a picture, page one is a column of assertion, and the alderman's solicitors will have it for breakfast. Miss Thorne knows that as well as I do."),
        truth("ashby-order", "order",
              "My uncle's standing order is plain: no member of the Corporation is named on page one without his written consent. Miss Thorne has had it framed, which is not the same as obeying it."),
        truth("ashby-dress", "gloves",
              "One dresses for the advertisers. A check motoring coat, kid gloves and a flower in the buttonhole: it is half the business."),
        truth("ashby-thorne", "staff",
              "Miss Thorne is the best night editor in the county and the least obliging. She would print her own grandmother if the story stood up."),
    ],
    "I could not say, my dear fellow. That is not on my side of the house.",
    "Shall we keep to the evening? I have accounted for mine.",
    "I do not see that it has anything to do with me.",
)

thorne = suspect(
    "thorne", "Augusta Thorne", "Night editor",
    persona(
        "Clipped and exact, an editor who cuts her own sentences as she speaks and has no patience for a wasted word.",
        "Brisk and guarded, with one eye on the clock; she gives ground only when she is pushed.",
        ["Briefly:", "For the record,", "Put it this way.", "Very well."],
        "yieldsToPressure"),
    [
        guarded("thorne-left", "whereabouts",
                "I was in my office with the edition, where a night editor belongs. Mr Ashby brought the dummy up at ten.",
                "At five past ten I left Mr Ashby alone at my desk and went down the back stair to the stone. I was there until twenty past. When I came up he was in the same chair.",
                2, "f-stone",
                cover_places=[at("thorne", "editorsOffice", T("22:00"), T("22:30"))],
                truth_places=[at("thorne", "editorsOffice", T("22:00"), T("22:05")),
                              at("thorne", "composingRoom", T("22:05"), T("22:20")),
                              at("thorne", "editorsOffice", T("22:21"), T("22:30")),
                              at("ashby", "editorsOffice", T("22:00"), T("22:05"))],
                needs=[cl("stroud-alone/admission")]),
        withhold("thorne-headline", "stone",
                 "Page one is made up as it was passed at nine. I do not discuss a headline before it is printed.",
                 "That is my blue pencil. I had the head re-set to name the alderman, against Sir Hubert's standing order. If he reads it before it prints, I am finished here.",
                 [ev("stone-proof")], "f-order"),
        truth("thorne-picture", "picture",
              "The print went up on the board at nine: the alderman and Mr Dunmore shaking hands at the depot, and a motor behind them. I looked at the two faces. I looked at nothing else."),
        truth("thorne-negative", "negative",
              "One negative and one print; there was no time for a second. At twenty past ten Miss Calloway raised the alarm, and the print was gone from the board as well."),
        truth("thorne-edition", "edition",
              "We go to press at half past eleven. Without that picture the story is one reporter's word against an alderman's, and I cannot run it."),
        truth("thorne-order", "order",
              "Sir Hubert's standing order hangs on my wall. No member of the Corporation is named on page one without his written consent. He dines with half of them."),
        truth("thorne-ashby", "staff",
              "Mr Ashby is the proprietor's nephew and never lets the news side forget who pays for it. He came in at half past four today in that check motoring coat, with a carnation in it."),
        truth("thorne-stair", "stair",
              "The back stair runs from my office down to the composing room, so that an editor can reach the stone without crossing the newsroom. Editors and compositors use it. Nobody else has call to."),
        truth("thorne-dummy", "dummy",
              "The advertising dummy shows where tomorrow's advertisements fall, so that I know what room is left for news. Mr Ashby brings it up every night at ten."),
        truth("thorne-darkroom", "darkroom",
              "Miss Calloway developed the plate herself and hung it on her rack. It is her darkroom. Nobody else works in it."),
        truth("thorne-newsroom", "telephone",
              "Copy closed at ten and the reporters went home. After that the newsroom was empty, apart from whoever wanted the telephone."),
    ],
    "No idea. It never crossed my desk.",
    "Ask me about the edition. That I can answer.",
    "That tells me nothing. Next.",
)

stroud = suspect(
    "stroud", "Barnaby Stroud", "Head compositor",
    persona(
        "Slow and kindly, a craftsman of thirty years who measures everything in picas and points and speaks of his type as 'the old metal'.",
        "Gentle and loyal, in no hurry; he warms to anyone who takes an interest in the trade.",
        ["Well now,", "I'll tell you,", "Bless you,", "Thirty years,"],
        "opensToWarmth"),
    [
        lie("stroud-alone", "stone",
            "I made up page one by myself, same as every night. Locked the forme at ten to ten, and nobody's touched it since.",
            "Miss Thorne stood at the stone with me from five past ten till twenty past, and we re-set the head together. I said I was alone because that headline could cost her the chair.",
            [ev("page-schedule")], "f-stone",
            cover_places=[at("stroud", "composingRoom", T("21:00"), T("22:30"))],
            truth_places=[at("stroud", "composingRoom", T("21:00"), T("22:30")),
                          at("thorne", "composingRoom", T("22:05"), T("22:20"))]),
        truth("stroud-whereabouts", "whereabouts",
              "At my stone in the composing room since six, and there I'll be till the formes go down. A compositor doesn't wander on a night like this.",
              places=[at("stroud", "composingRoom", T("21:00"), T("22:30"))]),
        truth("stroud-stair", "stair",
              "The editor's back stair comes down behind my case racks, by the box of spent type. From there it's through the hatch to the press hall and out onto the dock. You'd never cross the newsroom."),
        truth("stroud-racks", "stair",
              "From the stone you can't see the foot of that stair for the case racks. And with the press running you'd not hear a brass band come down it."),
        truth("stroud-spent", "stone",
              "The box by the stair takes spent type and floor sweepings for the melting pot. It's emptied Fridays. Nobody but my apprentice ever looks in it."),
        truth("stroud-picture", "picture",
              "A block was to be made from that plate at eleven and dropped into page one. There's a hole six inches by four in my forme, waiting for it."),
        truth("stroud-order", "order",
              "Old Sir Hubert's order? Every man in the building knows it. No naming the Corporation on page one. It's cost us better stories than this one."),
        truth("stroud-thorne", "staff",
              "Miss Thorne's the best editor this paper's had. She came up from the reporters' room, and she reads a proof faster than I can pull one."),
        truth("stroud-ashby", "advertising",
              "Mr Ashby's down here most nights, fussing over where his advertisements sit. He knows this building better than the reporters do, back stair and all."),
        truth("stroud-press", "press",
              "Ned Pruett's press shakes my cases from nine till it stops. You learn to set the old metal to the beat of it."),
        truth("stroud-negative", "negative",
              "I never saw the plate itself. Glass stays upstairs with Miss Calloway till the block's made."),
    ],
    "Couldn't tell you. That's not composing room business.",
    "Ask me about the stone or the old metal. Those I know.",
    "That means nothing to me, I'm afraid.",
)

calloway = suspect(
    "calloway", "Iris Calloway", "Staff photographer",
    persona(
        "Quick and sharp-eyed, a press photographer who talks in exposures, light and seconds and notices what people wear.",
        "Proud of her work and prickly about it; she bristles first and bends when she is pushed.",
        ["Look,", "I'll say this once:", "Honestly,", "All right,"],
        "yieldsToPressure"),
    [
        lie("calloway-darkroom", "whereabouts",
            "I never left the darkroom while that plate dried. From nine o'clock I was at my bench with the door shut, until I turned to the rack at twenty past ten.",
            "All right. From five past ten to a quarter past I was shut in the newsroom telephone box, offering a duplicate print to a wire agency. My contract forbids it. The darkroom stood empty for ten minutes.",
            [ev("trunk-docket")], "f-call",
            cover_places=[at("calloway", "darkroom", T("21:00"), T("22:20"))],
            truth_places=[at("calloway", "darkroom", T("21:00"), T("22:05")),
                          at("calloway", "newsroom", T("22:05"), T("22:15")),
                          at("calloway", "darkroom", T("22:15"), T("22:30"))]),
        guarded("calloway-plate", "picture",
                "I photograph what is in front of the lens. Who they are is the caption writer's business.",
                "There is a third man on that plate, at the motor's door, in a check coat and pale gloves. It is Mr Ashby. I saw him at the depot this afternoon, and he never saw my camera.",
                2, "f-in-picture", needs=[ev("trunk-docket")]),
        truth("calloway-print", "picture",
              "I made one contact print for the board, so the editor could see what she had. The alderman and Mr Dunmore shaking hands, the motor behind them. I pinned it up at nine."),
        withhold("calloway-rack", "darkroom",
                 "The plate was on the rack and then it was not. That is all a rack can tell anybody.",
                 "The fifth clip was hung back on its bar, closed, and a plate holder is gone from my shelf. Whoever took that negative knew a wet plate travels in a holder, and knew my darkroom.",
                 [ev("drying-rack")], "f-taken"),
        truth("calloway-safelight", "darkroom",
              "The darkroom has one red safelight, and its door opens onto the newsroom, three steps from the telephone box. After ten there was nobody at the news desks to see who went in."),
        truth("calloway-negative", "negative",
              "A half-plate glass negative, exposed at the tram depot at half past three. I developed it at eight and hung it to dry at nine. There is no second plate."),
        truth("calloway-telephone", "telephone",
              "There is one telephone, in a box in the newsroom with a door that shuts. Trunk calls go through the exchange, and the docket comes back on a slip."),
        truth("calloway-edition", "edition",
              "A picture like that comes once in a career. The alderman told the council he had never met Mr Dunmore, and there they are with their hands clasped."),
        truth("calloway-gloves", "gloves",
              "You handle a wet plate by its edges, and fixer stains whatever touches it brown. I keep cotton gloves by the rack. Mine are all here."),
        truth("calloway-ashby", "staff",
              "Mr Ashby brings the advertisers' plates up to me himself, and carries them better than the reporters do. He passes my expenses, so I keep on the right side of him."),
    ],
    "No idea. I wasn't looking that way.",
    "Ask me about the plate or the light. I know those.",
    "I can't see what that has to do with me.",
)

pruett = suspect(
    "pruett", "Ned Pruett", "Press foreman",
    persona(
        "Loud and plain, a pressman who shouts from habit over a machine that is not always running and calls the press 'she'.",
        "Cheerful and blunt; he clams up when he is barked at and talks freely to anyone civil.",
        ["Right,", "I'll tell you straight:", "Listen,", "Fair enough,"],
        "opensToWarmth"),
    [
        lie("pruett-press", "whereabouts",
            "I never left my press. She's been running since nine, and a foreman don't walk away from a running press. Not for a minute.",
            "I stepped out on the dock for air, near enough a quarter past ten, and I was back inside five minutes. A foreman's not to leave a running press. That's my mug by the hoist.",
            [ev("foreman-mug")], "f-hamper",
            cover_places=[at("pruett", "pressHall", T("21:00"), T("22:30"))],
            truth_places=[at("pruett", "pressHall", T("21:00"), T("22:13")),
                          at("pruett", "dispatchDock", T("22:13"), T("22:18")),
                          at("pruett", "pressHall", T("22:18"), T("22:30"))]),
        guarded("pruett-hamper", "dock",
                "The dock's for the van men. I've a press to mind. I don't go counting hampers.",
                "At a quarter past ten Mr Ashby came out on the dock with a big folded sheet under his arm, lifted the lid of the returns hamper and slid something flat down inside. He never looked my way.",
                3, "f-hamper",
                truth_places=[at("pruett", "dispatchDock", T("22:15")), at("ashby", "dispatchDock", T("22:15"))],
                needs=[ev("foreman-mug")]),
        truth("pruett-returns", "dock",
              "The returns hamper takes the unsold copies. It goes out on the morning van at half past five, and nobody opens it till the Friday count."),
        truth("pruett-reels", "press",
              "The reel stand's at the dock end of the hall. When she's running I'm at the folder, the far end, with my back to it. A man could walk behind the reels and I'd never know."),
        truth("pruett-web", "press",
              "We had a web break at half past nine. When the paper tears there's scraps of blank newsprint round the folder for a week."),
        truth("pruett-ashby", "gloves",
              "Mr Ashby's the only man in the works who wears a flower to it. Check motoring coat, pale gloves, a carnation every day. The lads call him the bridegroom."),
        truth("pruett-floor", "stair",
              "There's a hatch between the composing room and my press hall for the formes, and the dock doors at the far end. Composing room, press hall, dock: one floor, all in a row."),
        truth("pruett-edition", "edition",
              "Half past eleven she's meant to start on page one. Every minute after that is a train missed, and there's eleven thousand copies to run."),
        truth("pruett-stroud", "staff",
              "Barnaby Stroud's had that stone thirty years. He'd no more leave it than I'd leave my press."),
        truth("pruett-negative", "negative",
              "Photographs are upstairs business. All I know is there's a hole in page one and no block to fill it."),
    ],
    "Couldn't tell you. I mind the press, that's all.",
    "Ask me about the press or the run. That's what I know.",
    "Means nothing to me, that.",
)

evidence = [
    item("drying-rack", "Drying rack",
         "Five spring clips on a bar over the darkroom sink. Four hold plates from the flower show. The fifth hangs closed and empty, labelled DEPOT, 3:30 PM. On the shelf below, a row of wooden plate holders has one gap."),
    torn("depot-print", "Depot photograph",
         "The three scraps fit along their tears: a contact print of this afternoon's plate. Before the new tram depot the alderman and the contractor shake hands. Behind them a tall man in a check motoring coat, a flower in his buttonhole, holds the door of the contractor's motor car in a pale gloved hand, his face half turned from the camera.",
         [piece("print-piece-a", "Print scrap: two men",
                "A torn third of a photographic print. Two men in overcoats shake hands in front of a brick doorway. The tear runs down through the shoulder of the man on the right."),
          piece("print-piece-b", "Print scrap: a motor car",
                "A torn third of a photographic print. The bonnet and front door of a motor car, and on the door handle a hand in a pale glove. The arm is torn off at a cuff of check cloth."),
          piece("print-piece-c", "Print scrap: a turned head",
                "A torn third of a photographic print. The head and shoulders of a tall man, turned away from the camera, with a flower in his buttonhole. Below the lapel the picture is torn away.")]),
    item("page-schedule", "Page schedule",
         "The stone's schedule for tonight, in Barnaby Stroud's pencil. Page one: forme locked 9:50. Unlocked 10:06, headline re-set by order. Locked 10:19. No other page was opened after ten."),
    item("stone-proof", "Page one proof",
         "A damp proof of page one, folded small. The headline NEW TRAM DEPOT NEARLY READY is struck through in blue pencil. Above it, in the same pencil: ALDERMAN GREAVES AND THE CONTRACTOR HE NEVER MET. Initialled A.T."),
    item("trunk-docket", "Trunk call docket",
         "The exchange's docket for the newsroom telephone. Trunk call to the Central Press Agency, picture desk: connected 10:06 pm, cleared 10:14 pm. Booked in the name of Miss Calloway.",
         places=[at("calloway", "newsroom", T("22:06"), T("22:14"))]),
    item("foreman-mug", "Foreman's mug",
         "An enamel mug stencilled FOREMAN, PRESS HALL, on the sill beside the dock hoist. There is a finger of cold tea in it, and no dust on the sill beneath."),
    item("gloves", "Kid gloves",
         "A pair of dove-grey kid gloves in the pocket of a check motoring coat on the newsroom coat stand; there is a carnation in the coat's buttonhole. The fingertips of the right glove are stained brown and smell of darkroom fixer."),
    item("ad-dummy", "Advertising dummy",
         "Tomorrow's pages with the advertisements pasted in, open on the night editor's desk. It has been folded hard across the middle, and inside the fold the paper is cockled by a damp square the size of a half-plate holder. The damp smells of fixer."),
    item("returns-ticket", "Returns ticket",
         "The ticket wired to the returns hamper on the dock. UNSOLD COPIES. By morning van, 5:30 am. Not to be opened before Friday's count. Each week's count is signed for the advertising department: C. Ashby."),
    item("ad-contract", "Advertising contract",
         "Dunmore and Sons, Contractors: one full column weekly for twelve months, due for renewal on the first of next month. A note is clipped to it: 'Renewal will depend on fair treatment in your news columns.'",
         decoy=True),
    item("newsprint-scrap", "Scrap of newsprint",
         "A hand-sized scrap of blank newsprint under the folder, torn off when the web broke. There is nothing on either side of it.",
         decoy=True),
]

contradictions = [
    contradiction("ashby-whereabouts/cover", "thorne-left/admission",
                  "Clement Ashby says he sat with the night editor from ten until half past, but Augusta Thorne left him alone at her desk at five past ten."),
    contradiction("ashby-office/cover", "thorne-left/admission",
                  "Clement Ashby says the night editor was at her desk the whole half hour, but Augusta Thorne was down at the stone until twenty past ten."),
    contradiction("thorne-left/deflection", "stroud-alone/admission",
                  "Augusta Thorne says she was in her office with the edition, but Barnaby Stroud had her at the stone from five past ten until twenty past."),
    contradiction("ashby-depot/cover", "thorne-ashby/truth",
                  "Clement Ashby says he was back at his desk by three, but Augusta Thorne saw him come in at half past four in his motoring coat."),
    contradiction("ashby-depot/cover", "calloway-plate/admission",
                  "Clement Ashby says he was nowhere near the tram depot, but Iris Calloway saw him there and has him on her plate, at the door of the motor car."),
    contradiction("ashby-returns/cover", "pruett-hamper/admission",
                  "Clement Ashby says he cannot tell one hamper from another, but Ned Pruett watched him lift the lid of the returns hamper at a quarter past ten."),
]

sol = solution(
    "ashby",
    "Clement Ashby is in the photograph himself, holding the door of the contractor's motor car. He arranged the meeting the alderman swore had never happened, and on the front page the picture would have finished him.",
    "Left alone in the night editor's office while the darkroom stood empty, he lifted the negative off the drying rack into a plate holder, tore up the only print, carried the holder down the back stair inside the advertising dummy and slid it into the returns hamper on the dock.",
    "Clement Ashby took the Ludgate negative. He is in the picture himself, holding the contractor's car door. When the night editor went down to the stone and the photographer to the telephone, he lifted the plate off the rack and tore the only print in three, leaving a scrap in the office, the composing room and the press hall on his way down to the dock. The negative is in the returns hamper, whole.",
    [
        group("opportunity", cl("ashby-whereabouts/admission"), cl("ashby-office/admission")),
        group("means", ev("gloves"), cl("ashby-darkroom/admission"), cl("ashby-dummy/admission"),
              cl("ashby-returns/admission"), cl("pruett-hamper/admission")),
        group("motive", cl("ashby-depot/admission"), cl("calloway-plate/admission")),
    ],
    3,
    "Very well. I drove the alderman to that depot; a handshake between friends seemed good business. Then I saw myself on the board, door in hand. Glass keeps, my dear fellow, and I broke nothing. It is in the returns hamper, in its holder. I only wanted the picture to miss one edition. It has made a better one.",
    "You have the right name, my dear fellow, and nothing set in type behind it. Bring me a proof and I will read it. Until then the Dispatch does not print a guess.",
)

walkthrough = [
    take("drying-rack"), take("print-piece-a"), take("ad-dummy"), take("stone-proof"), take("trunk-docket"),
    take("gloves"), take("page-schedule"), take("print-piece-b"), take("print-piece-c"), take("foreman-mug"),
    take("returns-ticket"),
    ask("stroud", "Who made up the front page tonight?", ["stroud-alone/cover"], tone="warm"),
    present("stroud", ev("page-schedule"), ["stroud-alone"], tone="warm"),
    pin("stroud-alone/admission"),
    ask("thorne", "Where were you between ten and half past?", ["thorne-left/deflection"], tone="pressing"),
    confront("thorne", "stroud-alone/admission", ["thorne-left"], tone="pressing"),
    pin("thorne-left/admission"),
    present("thorne", ev("stone-proof"), ["thorne-headline"], tone="pressing"),
    ask("ashby", "Where were you from ten o'clock?", ["ashby-whereabouts/cover"]),
    confront("ashby", "thorne-left/admission", ["ashby-whereabouts", "ashby-office"]),
    pin("ashby-whereabouts/admission"),
    present("ashby", ev("depot-print"), ["ashby-depot"]),
    pin("ashby-depot/admission"),
    ask("calloway", "Where were you while the plate dried?", ["calloway-darkroom/cover"], tone="pressing"),
    present("calloway", ev("trunk-docket"), ["calloway-darkroom", "calloway-plate"], tone="pressing"),
    present("calloway", ev("drying-rack"), ["calloway-rack"], tone="pressing"),
    ask("pruett", "Where were you this evening, Ned?", ["pruett-press/cover"], tone="warm"),
    ask("pruett", "Tell me about your press.", ["pruett-reels/truth"], tone="warm"),
    present("pruett", ev("foreman-mug"), ["pruett-press", "pruett-hamper"], tone="warm"),
    accuse("ashby", [cl("ashby-whereabouts/admission"), ev("gloves"), cl("ashby-depot/admission")]),
]

CASE = case(
    "ludgate-negative", "The Ludgate Negative",
    "On the night of its biggest edition the Ludgate Dispatch had one picture for its front page: Alderman Greaves at the new tram depot, shaking hands with the contractor he swore he had never met. The glass negative was drying in the darkroom, and the only print was pinned to the newsroom board. At 10:20 pm both were gone. No one was hurt and nothing was broken. The edition goes to press at 11:30, and without the picture the front page cannot run. Five people had the chance to take it. Question them, collect their statements, and show who took the negative and how.",
    "The Ludgate Print Works, on the night of a big edition. The Ludgate Dispatch's front page was to carry a photograph of an alderman at the new tram depot with a contractor he swore he had never met. At 10:20 pm the glass negative and its only print were gone. A detective is asking everyone about the evening.",
    8,
    meta(order=7, revision=1, location="Ludgate Print Works",
         tagline="The front page has no picture, and the press is waiting.",
         difficulty=4, tell=False, par=22, tutorial=False, clock_start=START, clock_end=START + 150,
         rooms=ROOMS,
         voices={"ashby": "cello", "thorne": "oboe", "stroud": "bassoon", "calloway": "clarinet", "pruett": "horn"}),
    topics, facts, [ashby, thorne, stroud, calloway, pruett], evidence, contradictions, sol,
    staging(
        {"drying-rack": "darkroom", "depot-print": "pressHall", "page-schedule": "composingRoom",
         "stone-proof": "editorsOffice", "trunk-docket": "newsroom", "foreman-mug": "dispatchDock",
         "gloves": "newsroom", "ad-dummy": "editorsOffice", "returns-ticket": "dispatchDock",
         "ad-contract": "newsroom", "newsprint-scrap": "pressHall"},
        {"gloves": ("motoringCoat", "the pocket of the check motoring coat on the newsroom coat stand"),
         "stone-proof": ("editorsDrawer", "the top drawer of the night editor's desk"),
         "print-piece-b": ("spentTypeBox", "the box of spent type at the foot of the back stair")},
        dict(name="The Ludgate negative", home="darkroom", hidden="dispatchDock",
             container="the returns hamper, under the unsold copies", containerID="returnsHamper"),
        piece_rooms={"print-piece-a": "editorsOffice", "print-piece-b": "composingRoom",
                     "print-piece-c": "pressHall"}),
    walkthrough,
    expect("solved", ["opportunity", "means", "motive"], 3),
)
