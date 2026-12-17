"""Case 1: The Halley Lens. Pinecrest Observatory, donor gala. The tutorial.

Ported from scripts/gen_case.py. Added for the campaign: meta, temperaments, whereabouts, fact
rooms, the confession, staging and the walkthrough, and to meet the difficulty row:
- guarded (optional): Theo Park, asked warmly twice, admits he saw Mr. Bell collect a camera bag
  at 8:48 (topic "coat-check", where he had no memory before). Colour for the Bell red herring; no
  proof group uses it.
- free clock conflicts: Bell's "reception all evening" against Park's sighting on the east stairs,
  and Vance's "gift shop until 9:15" against Bell seeing her come up from the service corridor at
  9:05 (a new truthful memory of Bell's on the archive topic). Vance's two gift-shop stories make
  one mark on the clock.
- The setting is trimmed to 60 words; it says the same.

One waiver stays, for the owner to accept (docs/specs/ENG-engine.md): the display case is used by no
proof. It is the tutorial's first tap and must stay inert: the scene's tell makes a suspect nervous
while the player holds an unshown proof against them, and the tutorial's opening must be calm.
"""

from caselib import *

START = 19 * 60  # Fact.minute counts from 7 pm

ROOMS = {"domeRoom": "machinery", "archive": "vault", "reception": "hall", "giftShop": "service",
         "keyNook": "service", "eastStairs": "hall"}

topics = [
    topic("whereabouts", "Where they were", [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "after the toast", "all evening", "all night", "the whole time", "during", "between", "went", "go", "leave",
        "left", "stay", "stayed", "doing", "timeline", "movements", "8:35", "8:40", "8:45", "8:50", "9:00", "9:05", "9:10"]),
    topic("toast", "The 8:30 toast", [
        "toast", "speech", "glass", "raised", "cheers", "champagne", "8:30", "last seen", "last saw", "gala", "party",
        "celebration", "guests"]),
    topic("lens", "The Halley Lens", [
        "lens", "halley", "telescope", "brass", "antique", "comet", "missing", "gone", "disappeared", "vanished",
        "stole", "steal", "stolen", "thief", "theft", "took", "take", "taken", "who did it", "who took", "culprit",
        "9:15", "found", "discovered", "where is it"]),
    topic("display-case", "The display case", [
        "display case", "case", "display", "cabinet glass", "glass case", "opened", "open", "forced", "broken",
        "scratched", "velvet", "stand", "lock", "locked"]),
    topic("gift-shop", "The gift shop", [
        "gift shop", "shop", "till", "till log", "register", "cash", "counting", "count", "counted", "souvenir",
        "store", "shutter", "closed", "drawer", "receipts", "volunteer", "8:20"]),
    topic("keys", "The master key", [
        "key", "master key", "key cabinet", "key log", "keyring", "belt", "borrow", "borrowed", "lend", "lent",
        "loan", "signed out", "sign out", "signed", "initials", "unlock", "unlocked", "access", "t p"]),
    topic("sale", "The sale", [
        "sale", "sell", "selling", "sold", "buyer", "buy", "bought", "offer", "bid", "board", "memo", "sale memo",
        "money", "price", "auction", "vote", "voted", "private collection", "motive", "objection", "objected"]),
    topic("stairs", "The stairs and corridors", [
        "stairs", "staircase", "east stairs", "steps", "upstairs", "landing", "corridor", "hallway", "round",
        "rounds", "patrol", "see anyone", "saw anyone", "seen anyone", "see", "saw", "seen", "notice", "noticed",
        "anyone", "someone", "somebody", "hurry", "8:55"]),
    topic("archive", "The archive", [
        "archive", "archives", "storage", "store room", "storeroom", "basement", "downstairs", "service corridor",
        "hide", "hid", "hidden", "hiding", "box", "star charts", "charts", "where is the lens now"]),
    topic("coat-check", "The coat check", [
        "coat", "coat check", "cloakroom", "ticket", "ticket 41", "camera", "camera bag", "bag", "photo",
        "photograph", "photographs", "picture", "pictures", "8:48"]),
]

facts = [
    fact("f-gala-opens", "The donor gala opens in the reception hall.", ["toast"], 0, "Reception hall", "reception"),
    fact("f-shop-closes", "A volunteer counts the till and closes the gift shop for the night.", ["gift-shop"],
         80, "Gift shop", "giftShop"),
    fact("f-toast", "Dr. Vance gives the toast beside the Halley Lens, which is in its display case. Most guests then go down to the reception hall.",
         ["toast", "lens"], 90, "Dome Room", "domeRoom", ["vance", "park", "bell"]),
    fact("f-key-lent", "Theo Park signs the master key out of the key cabinet and lends it to Dr. Vance, against the rules.",
         ["keys"], 95, "Key cabinet", "keyNook", ["park", "vance"]),
    fact("f-lens-taken", "Dr. Vance opens the display case with the master key and takes the lens.",
         ["lens", "display-case", "whereabouts"], 98, "Dome Room", "domeRoom", ["vance"]),
    fact("f-lens-hidden", "Dr. Vance puts the lens in a box of star charts in the archive.", ["archive", "lens"],
         103, "Archive", "archive", ["vance"]),
    fact("f-park-shop", "On his round, Theo Park passes the gift shop and sees it dark with the shutter down.",
         ["gift-shop", "stairs"], 105, "Gift shop", "giftShop", ["park"]),
    fact("f-bell-camera", "Marcus Bell collects his camera bag from the coat check.", ["coat-check"],
         108, "Coat check", "reception", ["bell"]),
    fact("f-bell-dome", "Marcus Bell slips into the Dome Room to photograph the lens and finds the case already empty.",
         ["whereabouts", "display-case"], 110, "Dome Room", "domeRoom", ["bell"]),
    fact("f-park-sees-bell", "Theo Park sees Marcus Bell hurrying down the east stairs.", ["stairs"],
         115, "East stairs", "eastStairs", ["park", "bell"]),
    fact("f-key-returned", "Dr. Vance returns the master key to Theo Park, who signs it back in.", ["keys"],
         125, "Front doors", "reception", ["vance", "park"]),
    fact("f-discovered", "A guest finds the display case open and the lens gone.", ["lens", "display-case"],
         135, "Dome Room", "domeRoom"),
    fact("f-sale-vote", "The board has voted to sell the lens to a private buyer next Monday. Dr. Vance objected.",
         ["sale"], None, "Board room"),
]

vance_alibi_breakers = [ev("till-log"), cl("park-gift-shop/truth")]
bell_breakers = [ev("coat-ticket"), cl("park-stairs/truth")]

vance = suspect(
    "vance", "Dr. Imogen Vance", "Curator of Pinecrest Observatory",
    persona(
        "Precise and a little formal, like someone who has given a thousand museum tours. She speaks about the observatory's collection with obvious love.",
        "Composed and polite, with little patience for small talk.",
        ["Detective,", "As I said,", "Let me be precise.", "Very well."],
        "yieldsToPressure"),
    [
        truth("vance-toast", "toast", "I gave the toast in the Dome Room at 8:30, standing right beside the lens. It was in its case when I raised my glass.", "f-toast",
              places=[at("vance", "domeRoom", 90)]),
        truth("vance-lens", "lens", "The Halley Lens was ground in 1910 for the comet's return, and I have looked after it for twelve years. I would know it anywhere."),
        truth("vance-sale", "sale", "The board voted to sell the lens to a private buyer next Monday. I argued against it at every meeting, because it belongs here where the public can see it.", "f-sale-vote"),
        lie("vance-whereabouts", "whereabouts",
            "Right after the toast I went down to the gift shop to count the till. I was there until 9:15, when I heard people calling from the Dome Room.",
            "All right, I wasn't in the gift shop; it was already closed. After the toast I stayed behind in the Dome Room on my own for a while, and then I went downstairs.",
            vance_alibi_breakers, "f-lens-taken",
            cover_places=[at("vance", "giftShop", 91, 135)],
            truth_places=[at("vance", "domeRoom", 96, 102), at("vance", "archive", 103, 110)]),
        lie("vance-gift-shop", "gift-shop",
            "I counted the gift shop till myself tonight, from 8:30 until 9:15. The volunteers had gone home and someone had to do it.",
            "The gift shop closed at 8:20, so I never counted anything. I mentioned the till because I didn't want to talk about where I really was.",
            vance_alibi_breakers, "f-shop-closes",
            cover_places=[at("vance", "giftShop", 91, 135)]),
        lie("vance-keys", "keys",
            "I never touched the master key tonight. Theo keeps it on his belt, and that's where it belongs.",
            "Yes, I asked Theo for the master key at 8:35. I told him I needed something from the archive, and I gave it back to him at 9:05.",
            [cl("park-keys/admission")], "f-key-lent",
            truth_places=[at("vance", "keyNook", 95), at("vance", "reception", 125)]),
        withhold("vance-archive", "archive",
                 "The archive is just old star charts and dusty boxes. There's nothing down there that would interest you tonight.",
                 "I opened the display case with the master key and carried the lens down to the archive. It is in a box of star charts, perfectly safe, and no one can sell what no one can find.",
                 [cl("park-keys/admission"), cl("vance-keys/admission")], "f-lens-hidden",
                 truth_places=[at("vance", "archive", 103)]),
    ],
    "I'm afraid I can't help you there. I didn't see anything about that.",
    "I'd rather keep to the evening itself, Detective. Ask me about the gala.",
    "I don't see what that has to do with me.",
)

park = suspect(
    "park", "Theo Park", "Night caretaker",
    persona(
        "Plain-spoken and practical, with short sentences and the odd dry joke. He knows every door and light switch in the building.",
        "Friendly and eager to help, a little nervous around important guests.",
        ["Well,", "Honestly,", "Right,", "Thing is,"],
        "opensToWarmth"),
    [
        truth("park-whereabouts", "whereabouts", "After the toast I did my round of the ground floor, past the gift shop and then up the east stairs. From 9:00 I stood by the front doors until the shouting started at 9:15.",
              places=[at("park", "giftShop", 105), at("park", "eastStairs", 115), at("park", "reception", 120, 135)]),
        truth("park-toast", "toast", "I stood at the back of the Dome Room for the toast at 8:30. The lens was sitting in its case, plain as day.", "f-toast",
              places=[at("park", "domeRoom", 90)]),
        truth("park-gift-shop", "gift-shop", "I walked past the gift shop on my round at about 8:45. The lights were off and the shutter was down, so nobody was in there.", "f-park-shop",
              places=[at("park", "giftShop", 105)]),
        truth("park-stairs", "stairs", "Around 8:55 I saw Mr. Bell coming down the east stairs from the Dome Room in a hurry. Guests aren't meant to go up there after the toast.", "f-park-sees-bell",
              places=[at("park", "eastStairs", 115), at("bell", "eastStairs", 115)]),
        truth("park-display", "display-case", "That display case has a proper lock, and the glass won't lift without a key. Whoever opened it tonight had a key, because there isn't a scratch on it."),
        truth("park-archive", "archive", "The archive is at the end of the service corridor downstairs. You need the master key to get in, same as for the display case."),
        truth("park-sale", "sale", "Word is the board wants to sell the lens to some private buyer. Dr. Vance was upset about it all week.", "f-sale-vote"),
        guarded("park-coat", "coat-check",
                "The coat check's the volunteers' patch, not mine. I couldn't tell you who came and went.",
                "Since you ask nicely: I cut through the reception hall at 8:48 and saw Mr. Bell take a camera bag from the coat check. He went off toward the east stairs with it.",
                2, "f-bell-camera",
                truth_places=[at("park", "reception", 108), at("bell", "reception", 108)]),
        withhold("park-keys", "keys",
                 "Keys are my job, and I keep a close eye on them. Every one of them was back where it belongs by the end of the night.",
                 "All right, I'll own it. Dr. Vance asked me for the master key at 8:35 and I signed it out for her; she handed it back at 9:05, and I know I shouldn't have lent it.",
                 [ev("key-log")], "f-key-lent",
                 truth_places=[at("park", "keyNook", 95), at("park", "reception", 125)]),
    ],
    "Couldn't tell you. I wasn't around for that part.",
    "I'd rather stick to what happened tonight, if it's all the same.",
    "Doesn't ring any bells for me, sorry.",
)

bell = suspect(
    "bell", "Marcus Bell", "Private collector and gala guest",
    persona(
        "Smooth and talkative, fond of dropping the names of famous instruments. He sounds like a man used to getting his way at auctions.",
        "Charming and confident, and fond of talking about himself.",
        ["My dear detective,", "Look,", "Frankly,", "I assure you,"],
        "steady"),
    [
        truth("bell-toast", "toast", "I was in the Dome Room for the toast at 8:30, near the back. Dr. Vance spoke about that lens as if it were a member of her family.", "f-toast",
              places=[at("bell", "domeRoom", 90)]),
        truth("bell-lens", "lens", "The Halley Lens is one of only three like it in the world. I wrote to the observatory twice asking to photograph it up close, and they said no both times."),
        truth("bell-sale", "sale", "I made an offer for the lens myself, but the board chose another buyer. Disappointing, but that is how these things go.", "f-sale-vote"),
        truth("bell-keys", "keys", "I know nothing about the observatory's keys. I'm a guest here, not the staff."),
        truth("bell-archive", "archive", "I've never been down to the archive. I did see Dr. Vance come up from the service corridor at 9:05, though, and hand Theo something at the front doors.", "f-key-returned",
              places=[at("vance", "reception", 125), at("bell", "reception", 125)]),
        lie("bell-whereabouts", "whereabouts",
            "After the toast I went back down to the reception hall and stayed there all evening. I was by the dessert table, chatting with the other guests.",
            "Fine, I slipped up to the Dome Room at about 8:50 to photograph the lens. The case was already open and empty, so I left at once, because I knew exactly how it would look.",
            bell_breakers, "f-bell-dome",
            cover_places=[at("bell", "reception", 91, 135)],
            truth_places=[at("bell", "domeRoom", 110)]),
        lie("bell-coat-check", "coat-check",
            "I checked my coat when I arrived and I'll collect it when I leave. There's nothing more to it.",
            "I collected my camera bag from the coat check at 8:48. I wanted one good photograph of the lens before it disappeared into a private collection.",
            bell_breakers, "f-bell-camera",
            truth_places=[at("bell", "reception", 108)]),
        lie("bell-stairs", "stairs",
            "I never went near the stairs tonight. Why would I?",
            "Yes, that was me on the east stairs just before 9:00. I was coming down from the Dome Room after finding the case empty.",
            bell_breakers, "f-park-sees-bell",
            truth_places=[at("bell", "eastStairs", 115)]),
    ],
    "I'm sure I couldn't say. I don't keep track of such things.",
    "Let's not go down that road. Ask me something about the evening.",
    "Interesting, I'm sure, but it means nothing to me.",
)

evidence = [
    item("display-case", "Display case", "The Dome Room display case was opened with a key. The lock is unmarked, the glass is intact, and the velvet stand is empty."),
    item("till-log", "Gift shop till log", "The register was counted and closed at 8:20 pm by a volunteer. No entries after that time."),
    item("key-log", "Key cabinet log", "Master key signed out at 8:35 pm and returned at 9:05 pm. Initials: T.P."),
    item("coat-ticket", "Coat-check ticket", "Ticket 41, Marcus Bell. Camera bag collected at 8:48 pm.",
         places=[at("bell", "reception", 108)]),
    item("sale-memo", "Board sale memo", "The board approves selling the Halley Lens to a private buyer next Monday. Minutes note that Dr. Vance objected and asked for her vote to be recorded."),
]

contradictions = [
    contradiction("vance-whereabouts/cover", "park-gift-shop/truth", "Dr. Vance says she was counting the till in the gift shop after the toast, but Theo Park found the shop dark and shuttered at 8:45."),
    contradiction("vance-gift-shop/cover", "park-gift-shop/truth", "Dr. Vance says she counted the gift shop till from 8:30 to 9:15, but Theo Park saw the shop dark and shuttered at 8:45."),
    contradiction("vance-keys/cover", "park-keys/admission", "Dr. Vance says she never touched the master key, but Theo Park says he lent it to her from 8:35 to 9:05."),
    contradiction("bell-whereabouts/cover", "park-stairs/truth", "Marcus Bell says he stayed in the reception hall all evening, but Theo Park saw him coming down the east stairs from the Dome Room around 8:55."),
    contradiction("bell-stairs/cover", "park-stairs/truth", "Marcus Bell says he never went near the stairs, but Theo Park saw him on the east stairs around 8:55."),
]

sol = solution(
    "vance",
    "Dr. Vance could not bear to see the lens sold to a private buyer and taken away from the observatory.",
    "She borrowed Theo Park's master key at 8:35, opened the display case, and hid the lens in a box of star charts in the archive, then said she had been counting the gift shop till.",
    "Dr. Imogen Vance took the Halley Lens. After her 8:30 toast she borrowed the master key from Theo Park, opened the display case and carried the lens down to the archive, where it sits in a box of star charts. Her gift shop story fell apart because the shop closed at 8:20. Marcus Bell did sneak up for a photograph at 8:50, but the case was already empty. She did it to stop the sale.",
    [
        group("opportunity", cl("vance-whereabouts/admission"), cl("vance-gift-shop/admission"), cl("vance-archive/admission")),
        group("means", cl("park-keys/admission"), cl("vance-keys/admission")),
        group("motive", ev("sale-memo"), cl("vance-sale/truth"), cl("park-sale/truth")),
    ],
    2,
    "Very well. I borrowed Theo's key, opened the case and carried the lens down to the archive myself. The board meant to sell it to a stranger's shelf, where no one would ever look through it again. It is quite safe among the star charts. I would rather it stayed here.",
    "You have the right person, Detective, and we both know it. But you have not shown how, and I will not do it for you.",
)

walkthrough = [
    take("display-case"), take("till-log"), take("key-log"), take("coat-ticket"), take("sale-memo"),
    ask("vance", "Where were you after the toast?", ["vance-whereabouts/cover"]),
    present("vance", ev("till-log"), ["vance-whereabouts", "vance-gift-shop"], tone="pressing"),
    pin("vance-whereabouts/admission"),
    ask("park", "Who has the master key tonight?", ["park-keys/deflection"], tone="warm"),
    present("park", ev("key-log"), ["park-keys"], tone="warm", opens=["park-coat"]),
    pin("park-keys/admission"),
    accuse("vance", [cl("vance-whereabouts/admission"), cl("park-keys/admission"), ev("sale-memo")]),
]

CASE = case(
    "halley-lens", "The Halley Lens",
    "Tonight Pinecrest Observatory held its donor gala, from 7 to 10 pm. The Halley Lens, an antique brass telescope lens, sat in its display case in the Dome Room during the 8:30 toast. At 9:15 a guest found the case open and the lens gone. No one was hurt and nothing was broken. Three people had the chance to take it. Question them, collect their statements, and show who took the lens and how.",
    "Pinecrest Observatory is holding its donor gala tonight, from 7 to 10 pm. Guests mingle in the reception hall, and the toast was given in the Dome Room at 8:30, beside the Halley Lens, an antique brass telescope lens. At 9:15 a guest found the display case open and the lens gone. A detective is asking everyone about the evening.",
    10,
    meta(order=1, revision=1, location="Pinecrest Observatory", tagline="A brass lens vanishes during a donor gala.",
         difficulty=1, tell=True, par=14, tutorial=True, clock_start=START, clock_end=22 * 60,
         rooms=ROOMS, voices={"vance": "cello", "park": "clarinet", "bell": "vibraphone"}),
    topics, facts, [vance, park, bell], evidence, contradictions, sol,
    staging(
        {"display-case": "domeRoom", "till-log": "giftShop", "key-log": "keyNook", "coat-ticket": "reception",
         "sale-memo": "archive"},
        {},
        dict(name="The Halley Lens", home="domeRoom", hidden="archive", container="the box of star charts",
             containerID="starChartBox")),
    walkthrough,
    expect("solved", ["opportunity", "means", "motive"], 3),
    lint_waivers={"unused:display-case"},
)
