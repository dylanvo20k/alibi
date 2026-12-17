"""Case 5: The Wren Chart. Harrowgate Hall auction rooms, the preview evening before the sale.

Culprit: Mina Sorel, the cataloguer. She ordered a facsimile from the conservator in the
auctioneer's name, had the head porter let her into the strongroom at 7:40 "to check a lot
number", put the copy in the frame while the porter ran an errand, and packed the original in a
map tube for tomorrow's carrier, for a private collector who has paid her a deposit.

Routes (3 of 3 needed; two groups have a single route of depth 2):
- opportunity: Vane's Saleroom story, broken by his paddle or the strongroom register [0] ->
  Finch's post and her guarded memory of who sent her off, opened by Vane's words [1] -> Sorel's
  strongroom admission, broken only by Finch's guarded admission [2].
- means: the workshop order book -> Harrow's "no facsimile" story [0] -> Pike's guarded memory of
  who collected the copy, opened by Harrow's words [1] -> Sorel's facsimile admission, broken only
  by Pike's guarded admission [2].
- motive: the buyer's deposit receipt, or Sorel's admission about it.

Red herrings: Vane (a dealer who sneaked an early look), Harrow (the house is in debt; the bank
letter is a planted decoy), Pike (made the copy in good faith). Finch withholds only.
Guarded: Finch and Pike (required, warmth); Vane on his client and Harrow on seeing Mina come in
from the rain (optional, pressure). No free clock conflicts: every conflict needs an admission.
"""

from caselib import *

START = 18 * 60  # minutes after 6 pm
T = lambda clock: hm(clock, START)

ROOMS = {"saleroom": "hall", "entranceHall": "hall", "library": "study", "gallery": "hall",
         "auctioneersOffice": "study", "strongroom": "vault", "strongroomCorridor": "service",
         "conservationWorkshop": "machinery", "portersLodge": "service", "packingRoom": "service"}

topics = [
    topic("whereabouts", "Where they were", [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "all evening", "all night", "the whole time", "between", "went", "go", "leave", "left", "stay", "stayed",
        "doing", "movements", "this evening", "half past seven", "7:40", "7:45"]),
    topic("chart", "The Wren Chart", [
        "wren chart", "wren", "chart", "sea chart", "map", "lot 12", "original", "missing", "gone", "switched",
        "swapped", "switch", "swap", "stole", "steal", "stolen", "thief", "theft", "took", "take", "taken",
        "who did it", "who took", "culprit", "1677", "found", "discovered", "where is it", "closing check",
        "insurer", "gale", "9:00"]),
    topic("facsimile", "The facsimile", [
        "facsimile", "copy", "copies", "copied", "fake", "forgery", "forged", "replica", "reproduction", "made",
        "make", "watermark", "paper", "mill", "corder", "aged paper"]),
    topic("strongroom", "The strongroom", [
        "strongroom", "strong room", "vault", "safe", "door", "open", "opened", "locked", "lock", "let in",
        "let her in", "lot number", "inside", "register", "strongroom register", "7:30", "went in", "goes in"]),
    topic("lodge", "The porter's lodge", [
        "lodge", "porter", "porters", "post", "duty", "errand", "fetch", "sent", "away", "left your post",
        "catalogue proof", "proof", "empty lodge", "ada"]),
    topic("corridor", "The strongroom corridor", [
        "corridor", "strongroom corridor", "service wing", "downstairs", "paddle", "paddle 27", "early look",
        "private viewing", "viewing", "peek", "see anyone", "saw anyone", "someone", "anyone", "heard", "noise",
        "see", "saw"]),
    topic("workshop", "The workshop and its orders", [
        "workshop", "conservation", "conservator", "order book", "order", "orders", "ordered", "signed",
        "signature", "sign", "handwriting", "initials", "c harrow", "bench", "job", "114", "collected", "collect"]),
    topic("frame", "The frame", [
        "frame", "framed", "screws", "screw", "backing", "glass", "driver", "frame driver", "gallery", "wall",
        "hung", "hang", "spare key", "frame key", "key", "tool marks"]),
    topic("library", "The Library and the catalogue", [
        "library", "catalogue", "cataloguing", "catalogued", "cataloguer", "desk", "desk diary", "diary",
        "entries", "notes", "condition notes", "mina", "sorel"]),
    topic("buyer", "Private buyers", [
        "buyer", "buyers", "collector", "private", "private buyer", "deposit", "receipt", "aske", "client",
        "clients", "bid for", "promised", "sold", "sell", "selling", "abroad", "m s"]),
    topic("debt", "The house's money", [
        "debt", "debts", "bank", "bank letter", "loan", "owe", "owes", "owed", "money", "finances", "creditors",
        "lean", "wages", "motive", "afford", "quarter", "trouble"]),
    topic("packing", "The Packing Room", [
        "packing", "packing room", "tube", "map tube", "carrier", "dispatch", "label", "parcel", "shipped",
        "shipping", "tissue", "rolled", "hide", "hid", "hidden", "hiding", "where is the chart now"]),
    topic("cloakroom", "The cloakroom and the portico", [
        "cloakroom", "coat", "coats", "rain", "wet", "umbrella", "portico", "entrance hall", "late guests",
        "greet", "greeting", "came in", "7:58"]),
    topic("sale", "Tomorrow's sale", [
        "sale", "auction", "tomorrow", "bid", "bidding", "bids", "estimate", "reserve", "rostrum", "preview",
        "record price", "price", "eleven", "lucien", "vane"]),
]

facts = [
    fact("f-preview", "The preview evening opens. Lot 12, the Wren Chart, hangs in its frame in the Gallery.",
         ["chart", "sale"], 0, "Gallery", "gallery", ["harrow"]),
    fact("f-order", "Three weeks ago Mina Sorel left a written order in the workshop for a facsimile of the Wren Chart, signed in Cecily Harrow's name.",
         ["workshop", "facsimile"]),
    fact("f-collected", "Last Thursday Mina Sorel collected the finished facsimile from Jonas Pike.", ["facsimile", "workshop"]),
    fact("f-deposit", "A private collector has paid Mina Sorel a deposit on the Wren Chart.", ["buyer"]),
    fact("f-strongroom-in", "Ada Finch carries Lot 12 down to the strongroom and signs it in.", ["strongroom"],
         T("19:30"), "Strongroom", "strongroom", ["finch"]),
    fact("f-diary", "Mina Sorel makes her last desk diary entry before leaving the Library.", ["library"],
         T("19:35"), "Library", "library", ["sorel"]),
    fact("f-coat", "Mina Sorel takes her coat from the cloakroom and crosses the portico to the service wing.",
         ["cloakroom"], T("19:36"), "Entrance hall", "entranceHall", ["sorel"]),
    fact("f-let-in", "Ada Finch lets Mina Sorel into the strongroom to check a lot number.", ["strongroom", "lodge"],
         T("19:40"), "Strongroom", "strongroom", ["finch", "sorel"]),
    fact("f-errand", "Ada Finch goes up to the Library for a catalogue proof, leaving Mina Sorel alone in the strongroom.",
         ["lodge"], T("19:42"), "Library", "library", ["finch"]),
    fact("f-switch", "Mina Sorel takes the Wren Chart out of its frame and puts the facsimile in its place.",
         ["chart", "facsimile", "frame"], T("19:44"), "Strongroom", "strongroom", ["sorel"]),
    fact("f-vane-corridor", "Lucien Vane comes down the strongroom corridor, sees the door open and the lodge empty, and drops his paddle as he hurries away.",
         ["corridor"], T("19:45"), "Strongroom corridor", "strongroomCorridor", ["vane"]),
    fact("f-packed", "Mina Sorel rolls the original in tissue and puts it in a map tube in the Packing Room.",
         ["packing"], T("19:53"), "Packing Room", "packingRoom", ["sorel"]),
    fact("f-label", "Mina Sorel books the map tube onto tomorrow's carrier on the house account.", ["packing"],
         T("19:55"), "Packing Room", "packingRoom", ["sorel"]),
    fact("f-back", "Mina Sorel comes in from the portico with rain on her coat and passes Cecily Harrow in the Entrance Hall.",
         ["cloakroom"], T("19:58"), "Entrance hall", "entranceHall", ["sorel", "harrow"]),
    fact("f-frame-up", "Ada Finch carries the frame back up to the Gallery for the closing check.", ["frame"],
         T("20:47"), "Gallery", "gallery", ["finch"]),
    fact("f-discovered", "At the closing check the insurer, Mr Gale, finds a modern watermark in the paper and declares the chart a facsimile.",
         ["chart", "facsimile"], T("21:00"), "Gallery", "gallery"),
    fact("f-bank", "The house's bank loan falls due at the end of the quarter.", ["debt"]),
]

vane_breakers = [ev("paddle"), ev("strongroom-register")]
sorel_alibi_breakers = [ev("desk-diary"), ev("cloakroom-register"), ev("dispatch-label"), cl("harrow-sighting/admission")]

sorel = suspect(
    "sorel", "Mina Sorel", "Cataloguer at Harrowgate Hall",
    persona(
        "Soft-spoken and exact, she describes every object by its date, its maker and its condition, as if dictating a catalogue entry.",
        "Patient and courteous, with an archivist's calm.",
        ["Detective,", "To be exact,", "Let me see,", "Quite simply,"],
        "steady"),
    [
        truth("sorel-chart", "chart",
              "The Wren Chart was drawn in 1677, the coast from the Lizard to the Forelands, every sounding in a fine brown ink. It is the best sea chart this house has ever offered."),
        truth("sorel-sale", "sale",
              "Lot 12 opens tomorrow at eleven. The estimate is the highest in the house's history, and every dealer here tonight knows it."),
        lie("sorel-whereabouts", "whereabouts",
            "From seven until half past eight I was in the Library, cataloguing tomorrow's minor lots. I never left my desk.",
            "I left the Library at 7:35. I fetched my coat and crossed the portico to the service wing, and I was back at my desk by eight.",
            sorel_alibi_breakers, "f-coat",
            cover_places=[at("sorel", "library", T("19:00"), T("20:30"))],
            truth_places=[at("sorel", "library", T("19:00"), T("19:36")), at("sorel", "entranceHall", T("19:36")),
                          at("sorel", "library", T("20:00"), T("20:30"))]),
        lie("sorel-strongroom", "strongroom",
            "I haven't set foot in the strongroom tonight. That is Ada's domain, and she keeps it like a dragon.",
            "Ada let me into the strongroom at 7:40 to check a lot number, and I sent her up for a catalogue proof. I was alone with the Wren Chart for ten minutes.",
            [cl("finch-reason/admission")], "f-let-in",
            truth_places=[at("sorel", "strongroom", T("19:40"), T("19:50"))]),
        lie("sorel-facsimile", "facsimile",
            "A facsimile? I catalogue originals, Detective. Copies are the workshop's business, not mine.",
            "I ordered the facsimile in Cecily's name and collected it from Jonas myself. In the strongroom I took the original out of its frame and put his copy in its place.",
            [cl("pike-collected/admission")], "f-switch",
            truth_places=[at("sorel", "strongroom", T("19:44"))]),
        lie("sorel-buyer", "buyer",
            "I have no dealings with private buyers. The house forbids it, and rightly.",
            "That receipt is mine. A collector paid me a deposit on the Wren Chart, the rest to follow when it reaches him.",
            [ev("deposit-receipt")], "f-deposit"),
        withhold("sorel-packing", "packing",
                 "The Packing Room is the porters' concern. I only send them lists.",
                 "The original is in a map tube in the Packing Room, labelled for tomorrow's carrier. It is rolled in tissue and quite unharmed.",
                 [cl("sorel-strongroom/admission"), cl("sorel-facsimile/admission")], "f-packed",
                 truth_places=[at("sorel", "packingRoom", T("19:51"), T("19:56"))]),
        truth("sorel-cecily", "debt",
              "Cecily has carried this house through three hard winters. If anyone needs the Wren Chart to fetch a record price tomorrow, it is she."),
        truth("sorel-pike", "workshop",
              "Jonas is the finest conservator in the county. He can make a torn page whole so that you would never find the seam."),
    ],
    "I have no note of that, and I would rather not guess.",
    "Perhaps we could keep to the evening itself, Detective.",
    "I'm afraid that tells me nothing.",
)

finch = suspect(
    "finch", "Ada Finch", "Head porter",
    persona(
        "Broad and plain-spoken, a head porter of thirty years who calls every lot by its number and every dealer by his surname.",
        "Gruff at first and fiercely loyal to the house.",
        ["Look here,", "Right,", "I'll tell you,", "Well now,"],
        "opensToWarmth"),
    [
        truth("finch-chart", "chart",
              "I carried Lot 12 down from the Gallery to the strongroom at 7:30 and back up at 8:45, same as every star lot. I carry frames; I don't study them.",
              "f-strongroom-in",
              places=[at("finch", "strongroom", T("19:30")), at("finch", "gallery", T("20:47"))]),
        withhold("finch-post", "lodge",
                 "Nobody goes into that strongroom without me. That's the rule in this house, and I keep it.",
                 "All right. I wasn't at my lodge at 7:45. I'd been sent off on an errand, and I left the strongroom with somebody still inside it.",
                 [cl("vane-corridor/admission")], "f-errand"),
        guarded("finch-reason", "strongroom",
                "Ask me what you like about the lots. Who comes and goes is between me and the house.",
                "Miss Sorel asked me to let her into the strongroom at 7:40 to check a lot number. Then she sent me up to the Library for a catalogue proof, and I left her alone in there ten minutes.",
                3, "f-let-in",
                truth_places=[at("finch", "strongroom", T("19:40")), at("sorel", "strongroom", T("19:40")),
                              at("finch", "library", T("19:42"), T("19:48"))],
                needs=[cl("vane-corridor/admission")]),
        truth("finch-vane", "corridor",
              "Mr Vane asked me for a private look at Lot 12 at a quarter to seven. I told him what I tell them all: tomorrow, with everyone else."),
        truth("finch-insurer", "chart",
              "Mr Gale from the insurers put his lamp to the chart at nine and went white. He said the watermark was younger than I am."),
        truth("finch-frame", "frame",
              "Those Gallery frames close with four brass screws at the back. You want a proper frame driver, and there's one on every bench in the workshop."),
        truth("finch-key", "frame",
              "Spare keys? There's a box of them in my lodge. They fit half the display cases in the county and not one picture frame."),
        truth("finch-debt", "debt",
              "There's talk below stairs that the house owes the bank. Mrs Harrow has kept every one of us on, mind, and paid us every Friday."),
        truth("finch-packing", "packing",
              "Anything for tomorrow's carrier goes in the Packing Room with a label on it. I don't open sealed tubes, and nor do my porters."),
    ],
    "Couldn't tell you. That's not my end of the house.",
    "Let's stick to tonight and the lots, shall we?",
    "That's nothing to do with me or my porters.",
)

vane = suspect(
    "vane", "Lucien Vane", "Dealer in maps and charts",
    persona(
        "Silky and amused, a dealer who prices everything he looks at and likes to say the figure aloud.",
        "Relaxed and theatrical, fond of a long pause before a short answer.",
        ["My dear Detective,", "Well,", "Between ourselves,", "Candidly,"],
        "yieldsToPressure"),
    [
        lie("vane-whereabouts", "whereabouts",
            "I was in the Saleroom all evening, from the moment the doors opened. Ask anyone; I am hard to miss.",
            "I wasn't in the Saleroom the whole evening. At 7:43 I slipped down the strongroom corridor for an early look at Lot 12, and I was back upstairs by 7:48.",
            vane_breakers, "f-vane-corridor",
            cover_places=[at("vane", "saleroom", T("18:00"), T("21:00"))],
            truth_places=[at("vane", "saleroom", T("18:00"), T("19:43")),
                          at("vane", "strongroomCorridor", T("19:43"), T("19:48")),
                          at("vane", "saleroom", T("19:48"), T("21:00"))]),
        lie("vane-corridor", "corridor",
            "The service wing? I've never set foot in it. Dealers stay on the carpet, Detective.",
            "At 7:45 the strongroom door stood open and the porter's lodge was empty. I heard someone moving about inside, and I went back upstairs rather quickly.",
            vane_breakers, "f-vane-corridor",
            truth_places=[at("vane", "strongroomCorridor", T("19:45"))]),
        truth("vane-chart", "chart",
              "The Wren Chart is the best thing to come up in twenty years. I would have bid to the ceiling for it, and so would half the room."),
        truth("vane-sale", "sale",
              "Tomorrow at eleven, Lot 12. I hold paddle 27 and I fully intended to use it."),
        guarded("vane-buyer", "buyer",
                "Whom I bid for is between me and my clients.",
                "A collector named Aske asked me to watch Lot 12 and not to bid. He said he had been promised the chart another way, by someone inside this house.",
                2),
        truth("vane-harrow", "debt",
              "Everyone knows the Harrows owe the bank. Cecily needs a record price tomorrow far more than I need the chart."),
        truth("vane-pike", "workshop",
              "Jonas Pike mounted a map for me once. The finest hand with a brush I know, and the worst salesman."),
    ],
    "I couldn't say. I wasn't watching for that.",
    "Let's not wander, Detective. Ask me about the lots.",
    "Charming, but it means nothing to me.",
)

pike = suspect(
    "pike", "Jonas Pike", "Conservator",
    persona(
        "Slow and gentle, a craftsman who talks about paper and paste the way other men talk about their gardens.",
        "Shy and courteous, happiest with his hands busy.",
        ["Well,", "Now,", "Ah, yes,", "Let me think,"],
        "opensToWarmth"),
    [
        truth("pike-whereabouts", "whereabouts",
              "I was in my workshop all evening, from six until the closing bell. Previews aren't for the likes of me.",
              places=[at("pike", "conservationWorkshop", T("18:00"), T("21:00"))]),
        lie("pike-copy", "facsimile",
            "I've made no copy of anything, Detective. I clean and I mount; that's all I do here.",
            "That's my facsimile in the frame. I made it on a written order signed C. Harrow, three weeks of evenings, and I believed the order was hers.",
            [cl("harrow-order/admission"), ev("frame"), ev("watermark")], "f-order"),
        guarded("pike-collected", "facsimile",
                "Once a piece leaves my bench, it isn't mine to talk about.",
                "Miss Sorel came for the facsimile last Thursday. She said Mrs Harrow wanted it kept quiet, so the insurers wouldn't fuss.",
                3, "f-collected", needs=[cl("harrow-order/admission")]),
        truth("pike-order", "workshop",
              "Every job I take goes in the workshop order book, with who asked and who signed. That's been the rule since before my time."),
        truth("pike-frame", "frame",
              "Those Gallery frames close with four brass screws at the back. Any frame driver will turn them, if you're patient and don't mind the noise."),
        truth("pike-chart", "chart",
              "I cleaned the Wren Chart in the spring. Linen-backed paper, a little foxing off the Lizard. A beautiful thing."),
        truth("pike-paper", "facsimile",
              "Old paper is hard to come by. A copy always gives itself away under a lamp, if you know where to look for the watermark."),
        truth("pike-sorel", "library",
              "Miss Sorel sends me the condition notes for every lot. A careful hand, never a word wasted."),
    ],
    "I couldn't say. I don't get out of the workshop much.",
    "I'd rather keep to my own work, if you don't mind.",
    "I don't follow, I'm afraid. That's nothing I know about.",
)

harrow = suspect(
    "harrow", "Cecily Harrow", "Auctioneer and owner of Harrowgate Hall",
    persona(
        "Grand and brisk, an auctioneer who speaks in round numbers and finishes other people's sentences.",
        "Commanding and hospitable, every inch the lady of the house.",
        ["Detective,", "Now,", "Let us be clear,", "My dear,"],
        "yieldsToPressure"),
    [
        truth("harrow-whereabouts", "whereabouts",
              "From seven I was on the rostrum in the Saleroom, showing the lots. At ten to eight I went out to greet late guests in the Entrance Hall.",
              places=[at("harrow", "saleroom", T("19:00"), T("19:50")),
                      at("harrow", "entranceHall", T("19:50"), T("20:05"))]),
        lie("harrow-order", "facsimile",
            "There is no facsimile of the Wren Chart. This house does not deal in copies, and I would know.",
            "That order is not mine. Someone has made a fair try at my signature, but I signed no order for a facsimile, and I never would.",
            [ev("order-book")], "f-order"),
        guarded("harrow-sighting", "cloakroom",
                "I greet guests, Detective. I do not keep a register of their comings and goings.",
                "At about two minutes to eight Mina came in from the portico with rain on her coat. She told me she had been in the Library all evening.",
                2, "f-back",
                truth_places=[at("harrow", "entranceHall", T("19:58")), at("sorel", "entranceHall", T("19:58"))]),
        truth("harrow-debt", "debt",
              "The house has had lean years, and the bank has written more than once. I won't pretend otherwise. I would sooner sell this hall than sell a forged lot."),
        truth("harrow-chart", "chart",
              "Lot 12 is the making of tomorrow. I examined it myself when we hung it at six, and it was right then.",
              places=[at("harrow", "gallery", T("18:00"))]),
        truth("harrow-sorel", "library",
              "Mina keeps the catalogue as if it were scripture. I would trust her with the keys to the house."),
        truth("harrow-vane", "sale",
              "Lucien Vane has wanted that chart since the day it came in. He asked twice for a private viewing, and twice I refused him."),
    ],
    "I couldn't tell you. I had a room full of guests to attend to.",
    "Let us keep to this evening, Detective. I have a sale in the morning.",
    "I fail to see what that has to do with me.",
)

evidence = [
    item("frame", "The Wren Chart in its frame",
         "Lot 12, back on the Gallery wall. The four brass screws on the backing show fresh tool marks, and under a lamp the paper is too white at the edges for 1677."),
    item("paddle", "Bidder's paddle 27",
         "Paddle 27, registered to L. Vane, found on the floor of the strongroom corridor."),
    item("order-book", "Workshop order book",
         "Order 114, three weeks ago: one facsimile of Lot 12 on aged paper, for display while the original stays in the strongroom. Signed C. Harrow. To be collected by hand."),
    item("deposit-receipt", "Buyer's deposit receipt",
         "Received with thanks from a private collector: a deposit on the Wren, the balance due on delivery. Made out to M.S."),
    item("strongroom-register", "Strongroom register",
         "Lot 12 in at 7:30, A.F. Lot 12 out to the Gallery at 8:45, A.F. No other entry tonight. In the margin: L. Vane asked to view Lot 12 privately at 6:45; refused."),
    item("watermark", "The fresh watermark",
         "Behind the frame's backing board the chart's paper shows the watermark of the Corder mill, founded in 1891. A faint pencil mark in the margin reads 114."),
    item("dispatch-label", "Carrier's dispatch label",
         "A label for tomorrow's carrier: one map tube to a forwarding agent abroad, booked on the house account at 7:55 and initialled M.S."),
    item("desk-diary", "Library desk diary",
         "Mina Sorel's cataloguing diary for tonight. Entries every quarter hour from 7:00 to 7:35, then nothing until 8:05.",
         places=[at("sorel", "library", T("19:35"))]),
    item("cloakroom-register", "Cloakroom register",
         "Coat 9, M. Sorel: out at 7:36, back at 7:58. Coat 31, L. Vane: in at 6:05 and not collected."),
    item("bank-letter", "Bank letter to the house",
         "From the house's bank to Mrs C. Harrow: the loan falls due at the end of the quarter, and the bank expects tomorrow's sale to meet it.",
         decoy=True),
    item("second-paddle", "Bidder's paddle 31",
         "A second paddle, number 31, never registered to anyone, left on a chair in the Entrance Hall.",
         decoy=True),
    item("spare-frame-key", "Spare frame key",
         "A small brass key from the lodge's spare box, found on the Gallery windowsill. It fits display cases, not picture frames.",
         decoy=True),
]

contradictions = [
    contradiction("finch-post/deflection", "vane-corridor/admission",
                  "Ada Finch says nobody goes into the strongroom without her, but Lucien Vane found the strongroom door open and her lodge empty at 7:45."),
    contradiction("sorel-strongroom/cover", "finch-reason/admission",
                  "Mina Sorel says she never set foot in the strongroom, but Ada Finch let her in at 7:40 and left her alone there."),
    contradiction("sorel-whereabouts/cover", "harrow-sighting/admission",
                  "Mina Sorel says she never left the Library desk, but Cecily Harrow saw her come in from the portico with rain on her coat at 7:58."),
    contradiction("harrow-order/cover", "pike-copy/admission",
                  "Cecily Harrow says there is no facsimile of the Wren Chart, but Jonas Pike made one on an order signed with her name."),
    contradiction("sorel-facsimile/cover", "pike-collected/admission",
                  "Mina Sorel says copies are none of her business, but Jonas Pike says she collected the facsimile from him herself."),
    contradiction("vane-whereabouts/cover", "vane-corridor/admission",
                  "Lucien Vane says he spent the whole evening in the Saleroom, but he also says he stood in the strongroom corridor at 7:45."),
]

sol = solution(
    "sorel",
    "Mina Sorel had promised the Wren Chart to a private collector and taken his deposit.",
    "She ordered a facsimile from Jonas Pike in Cecily Harrow's name, had Ada Finch let her into the strongroom at 7:40, put the copy in the frame while Ada ran an errand, and packed the original in a map tube for tomorrow's carrier.",
    "Mina Sorel took the Wren Chart. She ordered a facsimile from Jonas Pike over Cecily Harrow's signature and collected it herself. At 7:40 Ada Finch let her into the strongroom, and while Ada fetched a proof she put the copy in the frame. The original waits in a map tube in the Packing Room, labelled for tomorrow's carrier. Lucien Vane saw the open door, and a collector's deposit explains the rest.",
    [
        group("opportunity", cl("sorel-strongroom/admission")),
        group("means", cl("sorel-facsimile/admission")),
        group("motive", ev("deposit-receipt"), cl("sorel-buyer/admission")),
    ],
    3,
    "Yes. A collector offered more than this house will ever pay me, and the chart deserved better than a creditor's sale. I signed Cecily's name, Jonas made the copy, and Ada let me in. The original is rolled in tissue in a map tube. I took great care of it.",
    "You have named me correctly, Detective. But a name is not a case, and I will not finish yours for you.",
)

walkthrough = [
    take("frame"), take("watermark"), take("spare-frame-key"), take("desk-diary"), take("deposit-receipt"),
    take("cloakroom-register"), take("strongroom-register"), take("paddle"), take("dispatch-label"),
    take("order-book"),
    ask("vane", "Where were you this evening?", ["vane-whereabouts/cover"], tone="pressing"),
    present("vane", ev("paddle"), ["vane-whereabouts", "vane-corridor"], tone="pressing", opens=["vane-buyer"]),
    pin("vane-corridor/admission"),
    ask("finch", "Did you leave your lodge, or did anyone go into the strongroom?",
        ["finch-post/deflection", "finch-reason/deflection"], tone="warm"),
    ask("finch", "How long have you kept the porters' lodge?", [], tone="warm"),
    confront("finch", "vane-corridor/admission", ["finch-post", "finch-reason"], tone="warm"),
    pin("finch-reason/admission"),
    confront("sorel", "finch-reason/admission", ["sorel-strongroom"]),
    pin("sorel-strongroom/admission"),
    ask("harrow", "Did the house order a facsimile of the Wren Chart?", ["harrow-order/cover"], tone="pressing"),
    present("harrow", ev("order-book"), ["harrow-order"], tone="pressing", opens=["harrow-sighting"]),
    pin("harrow-order/admission"),
    ask("pike", "Did you make a copy of the chart?", ["pike-copy/cover", "pike-collected/deflection"], tone="warm"),
    ask("pike", "Tell me about your workshop.", [], tone="warm"),
    confront("pike", "harrow-order/admission", ["pike-copy", "pike-collected"], tone="warm"),
    pin("pike-collected/admission"),
    confront("sorel", "pike-collected/admission", ["sorel-facsimile"]),
    pin("sorel-facsimile/admission"),
    present("sorel", ev("deposit-receipt"), ["sorel-buyer"]),
    accuse("sorel", [cl("sorel-strongroom/admission"), cl("sorel-facsimile/admission"), ev("deposit-receipt")]),
]

CASE = case(
    "wren-chart", "The Wren Chart",
    "Harrowgate Hall held its preview evening tonight, from 6 to 9 pm, before tomorrow's sale. The star lot, the Wren Chart, a sea chart drawn in 1677, hung in the Gallery and spent part of the evening in the strongroom. At nine the insurer's closing check found a facsimile in its frame. No one was hurt and nothing was broken, and the original must still be in the building. Five people had the chance to make the switch. Question them, collect their statements, and show who took the chart and how.",
    "Harrowgate Hall auction rooms are holding the preview evening before tomorrow's sale. The star lot is the Wren Chart, a sea chart of 1677. At nine o'clock, at the closing check, the insurer found that the chart in its Gallery frame is a facsimile. A detective is asking everyone about the evening.",
    7,
    meta(order=5, revision=1, location="Harrowgate Hall",
         tagline="The star lot of an auction turns out to be a copy.",
         difficulty=5, tell=False, par=24, tutorial=False, clock_start=START, clock_end=START + 210,
         rooms=ROOMS, voices={"sorel": "viola", "finch": "clarinet", "vane": "horn", "pike": "bassoon",
                              "harrow": "cello"}),
    topics, facts, [sorel, finch, vane, pike, harrow], evidence, contradictions, sol,
    staging(
        {"frame": "gallery", "paddle": "strongroomCorridor", "order-book": "conservationWorkshop",
         "deposit-receipt": "library", "strongroom-register": "portersLodge", "watermark": "gallery",
         "dispatch-label": "packingRoom", "desk-diary": "library", "cloakroom-register": "entranceHall",
         "bank-letter": "auctioneersOffice", "second-paddle": "entranceHall", "spare-frame-key": "gallery"},
        {"deposit-receipt": ("catalogueDeskDrawer", "the drawer of the Library catalogue desk"),
         "dispatch-label": ("labelDrawer", "the Packing Room label drawer"),
         "order-book": ("workshopBenchDrawer", "the drawer of the workshop bench"),
         "watermark": ("frameBacking", "behind the frame's backing board")},
        dict(name="The Wren Chart", home="gallery", hidden="packingRoom",
             container="a map tube labelled for tomorrow's carrier", containerID="mapTube")),
    walkthrough,
    expect("solved", ["opportunity", "means", "motive"], 3),
)
