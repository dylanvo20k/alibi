import json, sys

def ev(i): return {"evidence": {"_0": i}}
def cl(i): return {"claim": {"_0": i}}
def truth(mid, topic, text, about=None):
    m = {"id": mid, "topic": topic, "policy": {"truthful": {"text": text}}}
    if about: m["about"] = about
    return m
def lie(mid, topic, cover, admission, broken, about=None):
    m = {"id": mid, "topic": topic, "policy": {"lie": {"cover": cover, "admission": admission, "brokenBy": broken}}}
    if about: m["about"] = about
    return m
def withhold(mid, topic, deflection, admission, unlocked, about=None):
    m = {"id": mid, "topic": topic, "policy": {"withhold": {"deflection": deflection, "admission": admission, "unlockedBy": unlocked}}}
    if about: m["about"] = about
    return m

topics = [
    {"id": "whereabouts", "label": "Where they were", "keywords": [
        "where were you", "where did you go", "what were you doing", "whereabouts", "alibi", "where", "were you",
        "after the toast", "all evening", "all night", "the whole time", "during", "between", "went", "go", "leave",
        "left", "stay", "stayed", "doing", "timeline", "movements", "8:35", "8:40", "8:45", "8:50", "9:00", "9:05", "9:10"]},
    {"id": "toast", "label": "The 8:30 toast", "keywords": [
        "toast", "speech", "glass", "raised", "cheers", "champagne", "8:30", "last seen", "last saw", "gala", "party",
        "celebration", "guests"]},
    {"id": "lens", "label": "The Halley Lens", "keywords": [
        "lens", "halley", "telescope", "brass", "antique", "comet", "missing", "gone", "disappeared", "vanished",
        "stole", "steal", "stolen", "thief", "theft", "took", "take", "taken", "who did it", "who took", "culprit",
        "9:15", "found", "discovered", "where is it"]},
    {"id": "display-case", "label": "The display case", "keywords": [
        "display case", "case", "display", "cabinet glass", "glass case", "opened", "open", "forced", "broken",
        "scratched", "velvet", "stand", "lock", "locked"]},
    {"id": "gift-shop", "label": "The gift shop", "keywords": [
        "gift shop", "shop", "till", "till log", "register", "cash", "counting", "count", "counted", "souvenir",
        "store", "shutter", "closed", "drawer", "receipts", "volunteer", "8:20"]},
    {"id": "keys", "label": "The master key", "keywords": [
        "key", "master key", "key cabinet", "key log", "keyring", "belt", "borrow", "borrowed", "lend", "lent",
        "loan", "signed out", "sign out", "signed", "initials", "unlock", "unlocked", "access", "t p"]},
    {"id": "sale", "label": "The sale", "keywords": [
        "sale", "sell", "selling", "sold", "buyer", "buy", "bought", "offer", "bid", "board", "memo", "sale memo",
        "money", "price", "auction", "vote", "voted", "private collection", "motive", "objection", "objected"]},
    {"id": "stairs", "label": "The stairs and corridors", "keywords": [
        "stairs", "staircase", "east stairs", "steps", "upstairs", "landing", "corridor", "hallway", "round",
        "rounds", "patrol", "see anyone", "saw anyone", "seen anyone", "see", "saw", "seen", "notice", "noticed",
        "anyone", "someone", "somebody", "hurry", "8:55"]},
    {"id": "archive", "label": "The archive", "keywords": [
        "archive", "archives", "storage", "store room", "storeroom", "basement", "downstairs", "service corridor",
        "hide", "hid", "hidden", "hiding", "box", "star charts", "charts", "where is the lens now"]},
    {"id": "coat-check", "label": "The coat check", "keywords": [
        "coat", "coat check", "cloakroom", "ticket", "ticket 41", "camera", "camera bag", "bag", "photo",
        "photograph", "photographs", "picture", "pictures", "8:48"]},
]

facts = [
    {"id": "f-gala-opens", "minute": 0, "place": "Reception hall", "text": "The donor gala opens in the reception hall.", "topics": ["toast"]},
    {"id": "f-shop-closes", "minute": 80, "place": "Gift shop", "text": "A volunteer counts the till and closes the gift shop for the night.", "topics": ["gift-shop"]},
    {"id": "f-toast", "minute": 90, "place": "Dome Room", "text": "Dr. Vance gives the toast beside the Halley Lens, which is in its display case. Most guests then go down to the reception hall.", "topics": ["toast", "lens"]},
    {"id": "f-key-lent", "minute": 95, "place": "Key cabinet", "text": "Theo Park signs the master key out of the key cabinet and lends it to Dr. Vance, against the rules.", "topics": ["keys"]},
    {"id": "f-lens-taken", "minute": 98, "place": "Dome Room", "text": "Dr. Vance opens the display case with the master key and takes the lens.", "topics": ["lens", "display-case", "whereabouts"]},
    {"id": "f-lens-hidden", "minute": 103, "place": "Archive", "text": "Dr. Vance puts the lens in a box of star charts in the archive.", "topics": ["archive", "lens"]},
    {"id": "f-park-shop", "minute": 105, "place": "Gift shop", "text": "On his round, Theo Park passes the gift shop and sees it dark with the shutter down.", "topics": ["gift-shop", "stairs"]},
    {"id": "f-bell-camera", "minute": 108, "place": "Coat check", "text": "Marcus Bell collects his camera bag from the coat check.", "topics": ["coat-check"]},
    {"id": "f-bell-dome", "minute": 110, "place": "Dome Room", "text": "Marcus Bell slips into the Dome Room to photograph the lens and finds the case already empty.", "topics": ["whereabouts", "display-case"]},
    {"id": "f-park-sees-bell", "minute": 115, "place": "East stairs", "text": "Theo Park sees Marcus Bell hurrying down the east stairs.", "topics": ["stairs"]},
    {"id": "f-key-returned", "minute": 125, "place": "Front doors", "text": "Dr. Vance returns the master key to Theo Park, who signs it back in.", "topics": ["keys"]},
    {"id": "f-discovered", "minute": 135, "place": "Dome Room", "text": "A guest finds the display case open and the lens gone.", "topics": ["lens", "display-case"]},
    {"id": "f-sale-vote", "place": "Board room", "text": "The board has voted to sell the lens to a private buyer next Monday. Dr. Vance objected.", "topics": ["sale"]},
]

vance_alibi_breakers = [ev("till-log"), cl("park-gift-shop/truth")]
bell_breakers = [ev("coat-ticket"), cl("park-stairs/truth")]

vance = {
    "id": "vance", "name": "Dr. Imogen Vance", "role": "Curator of Pinecrest Observatory",
    "persona": {
        "voice": "Precise and a little formal, like someone who has given a thousand museum tours. She speaks about the observatory's collection with obvious love.",
        "demeanor": "Composed and polite, with little patience for small talk.",
        "openers": ["Detective,", "As I said,", "Let me be precise.", "Very well."],
    },
    "memories": [
        truth("vance-toast", "toast", "I gave the toast in the Dome Room at 8:30, standing right beside the lens. It was in its case when I raised my glass.", "f-toast"),
        truth("vance-lens", "lens", "The Halley Lens was ground in 1910 for the comet's return, and I have looked after it for twelve years. I would know it anywhere."),
        truth("vance-sale", "sale", "The board voted to sell the lens to a private buyer next Monday. I argued against it at every meeting, because it belongs here where the public can see it.", "f-sale-vote"),
        lie("vance-whereabouts", "whereabouts",
            "Right after the toast I went down to the gift shop to count the till. I was there until 9:15, when I heard people calling from the Dome Room.",
            "All right, I wasn't in the gift shop; it was already closed. After the toast I stayed behind in the Dome Room on my own for a while, and then I went downstairs.",
            vance_alibi_breakers, "f-lens-taken"),
        lie("vance-gift-shop", "gift-shop",
            "I counted the gift shop till myself tonight, from 8:30 until 9:15. The volunteers had gone home and someone had to do it.",
            "The gift shop closed at 8:20, so I never counted anything. I mentioned the till because I didn't want to talk about where I really was.",
            vance_alibi_breakers, "f-shop-closes"),
        lie("vance-keys", "keys",
            "I never touched the master key tonight. Theo keeps it on his belt, and that's where it belongs.",
            "Yes, I asked Theo for the master key at 8:35. I told him I needed something from the archive, and I gave it back to him at 9:05.",
            [cl("park-keys/admission")], "f-key-lent"),
        withhold("vance-archive", "archive",
            "The archive is just old star charts and dusty boxes. There's nothing down there that would interest you tonight.",
            "I opened the display case with the master key and carried the lens down to the archive. It is in a box of star charts, perfectly safe, and no one can sell what no one can find.",
            [cl("park-keys/admission"), cl("vance-keys/admission")], "f-lens-hidden"),
    ],
    "fallbackLines": {
        "dontKnow": "I'm afraid I can't help you there. I didn't see anything about that.",
        "deflect": "I'd rather keep to the evening itself, Detective. Ask me about the gala.",
        "noEffect": "I don't see what that has to do with me.",
    },
}

park = {
    "id": "park", "name": "Theo Park", "role": "Night caretaker",
    "persona": {
        "voice": "Plain-spoken and practical, with short sentences and the odd dry joke. He knows every door and light switch in the building.",
        "demeanor": "Friendly and eager to help, a little nervous around important guests.",
        "openers": ["Well,", "Honestly,", "Right,", "Thing is,"],
    },
    "memories": [
        truth("park-whereabouts", "whereabouts", "After the toast I did my round of the ground floor, past the gift shop and then up the east stairs. From 9:00 I stood by the front doors until the shouting started at 9:15."),
        truth("park-toast", "toast", "I stood at the back of the Dome Room for the toast at 8:30. The lens was sitting in its case, plain as day.", "f-toast"),
        truth("park-gift-shop", "gift-shop", "I walked past the gift shop on my round at about 8:45. The lights were off and the shutter was down, so nobody was in there.", "f-park-shop"),
        truth("park-stairs", "stairs", "Around 8:55 I saw Mr. Bell coming down the east stairs from the Dome Room in a hurry. Guests aren't meant to go up there after the toast.", "f-park-sees-bell"),
        truth("park-display", "display-case", "That display case has a proper lock, and the glass won't lift without a key. Whoever opened it tonight had a key, because there isn't a scratch on it."),
        truth("park-archive", "archive", "The archive is at the end of the service corridor downstairs. You need the master key to get in, same as for the display case."),
        truth("park-sale", "sale", "Word is the board wants to sell the lens to some private buyer. Dr. Vance was upset about it all week.", "f-sale-vote"),
        withhold("park-keys", "keys",
            "Keys are my job, and I keep a close eye on them. Every one of them was back where it belongs by the end of the night.",
            "All right, I'll own it. Dr. Vance asked me for the master key at 8:35 and I signed it out for her; she handed it back at 9:05, and I know I shouldn't have lent it.",
            [ev("key-log")], "f-key-lent"),
    ],
    "fallbackLines": {
        "dontKnow": "Couldn't tell you. I wasn't around for that part.",
        "deflect": "I'd rather stick to what happened tonight, if it's all the same.",
        "noEffect": "Doesn't ring any bells for me, sorry.",
    },
}

bell = {
    "id": "bell", "name": "Marcus Bell", "role": "Private collector and gala guest",
    "persona": {
        "voice": "Smooth and talkative, fond of dropping the names of famous instruments. He sounds like a man used to getting his way at auctions.",
        "demeanor": "Charming and confident, and fond of talking about himself.",
        "openers": ["My dear detective,", "Look,", "Frankly,", "I assure you,"],
    },
    "memories": [
        truth("bell-toast", "toast", "I was in the Dome Room for the toast at 8:30, near the back. Dr. Vance spoke about that lens as if it were a member of her family.", "f-toast"),
        truth("bell-lens", "lens", "The Halley Lens is one of only three like it in the world. I wrote to the observatory twice asking to photograph it up close, and they said no both times."),
        truth("bell-sale", "sale", "I made an offer for the lens myself, but the board chose another buyer. Disappointing, but that is how these things go.", "f-sale-vote"),
        truth("bell-keys", "keys", "I know nothing about the observatory's keys. I'm a guest here, not the staff."),
        lie("bell-whereabouts", "whereabouts",
            "After the toast I went back down to the reception hall and stayed there all evening. I was by the dessert table, chatting with the other guests.",
            "Fine, I slipped up to the Dome Room at about 8:50 to photograph the lens. The case was already open and empty, so I left at once, because I knew exactly how it would look.",
            bell_breakers, "f-bell-dome"),
        lie("bell-coat-check", "coat-check",
            "I checked my coat when I arrived and I'll collect it when I leave. There's nothing more to it.",
            "I collected my camera bag from the coat check at 8:48. I wanted one good photograph of the lens before it disappeared into a private collection.",
            bell_breakers, "f-bell-camera"),
        lie("bell-stairs", "stairs",
            "I never went near the stairs tonight. Why would I?",
            "Yes, that was me on the east stairs just before 9:00. I was coming down from the Dome Room after finding the case empty.",
            bell_breakers, "f-park-sees-bell"),
    ],
    "fallbackLines": {
        "dontKnow": "I'm sure I couldn't say. I don't keep track of such things.",
        "deflect": "Let's not go down that road. Ask me something about the evening.",
        "noEffect": "Interesting, I'm sure, but it means nothing to me.",
    },
}

evidence = [
    {"id": "display-case", "title": "Display case", "detail": "The Dome Room display case was opened with a key. The lock is unmarked, the glass is intact, and the velvet stand is empty.", "availableAtStart": False},
    {"id": "till-log", "title": "Gift shop till log", "detail": "The register was counted and closed at 8:20 pm by a volunteer. No entries after that time.", "availableAtStart": False},
    {"id": "key-log", "title": "Key cabinet log", "detail": "Master key signed out at 8:35 pm and returned at 9:05 pm. Initials: T.P.", "availableAtStart": False},
    {"id": "coat-ticket", "title": "Coat-check ticket", "detail": "Ticket 41, Marcus Bell. Camera bag collected at 8:48 pm.", "availableAtStart": False},
    {"id": "sale-memo", "title": "Board sale memo", "detail": "The board approves selling the Halley Lens to a private buyer next Monday. Minutes note that Dr. Vance objected and asked for her vote to be recorded.", "availableAtStart": False},
]

contradictions = [
    {"a": "vance-whereabouts/cover", "b": "park-gift-shop/truth", "explanation": "Dr. Vance says she was counting the till in the gift shop after the toast, but Theo Park found the shop dark and shuttered at 8:45."},
    {"a": "vance-gift-shop/cover", "b": "park-gift-shop/truth", "explanation": "Dr. Vance says she counted the gift shop till from 8:30 to 9:15, but Theo Park saw the shop dark and shuttered at 8:45."},
    {"a": "vance-keys/cover", "b": "park-keys/admission", "explanation": "Dr. Vance says she never touched the master key, but Theo Park says he lent it to her from 8:35 to 9:05."},
    {"a": "bell-whereabouts/cover", "b": "park-stairs/truth", "explanation": "Marcus Bell says he stayed in the reception hall all evening, but Theo Park saw him coming down the east stairs from the Dome Room around 8:55."},
    {"a": "bell-stairs/cover", "b": "park-stairs/truth", "explanation": "Marcus Bell says he never went near the stairs, but Theo Park saw him on the east stairs around 8:55."},
]

solution = {
    "culprit": "vance",
    "motive": "Dr. Vance could not bear to see the lens sold to a private buyer and taken away from the observatory.",
    "method": "She borrowed Theo Park's master key at 8:35, opened the display case, and hid the lens in a box of star charts in the archive, then said she had been counting the gift shop till.",
    "narrative": "Dr. Imogen Vance took the Halley Lens. After her 8:30 toast she borrowed the master key from Theo Park, opened the display case and carried the lens down to the archive, where it sits in a box of star charts. Her gift shop story fell apart because the shop closed at 8:20. Marcus Bell did sneak up for a photograph at 8:50, but the case was already empty. She did it to stop the sale.",
    "requiredProof": [
        {"id": "opportunity", "anyOf": [cl("vance-whereabouts/admission"), cl("vance-gift-shop/admission"), cl("vance-archive/admission")]},
        {"id": "means", "anyOf": [cl("park-keys/admission"), cl("vance-keys/admission")]},
        {"id": "motive", "anyOf": [ev("sale-memo"), cl("vance-sale/truth"), cl("park-sale/truth")]},
    ],
    "groupsNeededToSolve": 2,
}

case = {
    "id": "halley-lens",
    "title": "The Halley Lens",
    "briefing": "Tonight Pinecrest Observatory held its donor gala, from 7 to 10 pm. The Halley Lens, an antique brass telescope lens, sat in its display case in the Dome Room during the 8:30 toast. At 9:15 a guest found the case open and the lens gone. No one was hurt and nothing was broken. Three people had the chance to take it. Question them, collect their statements, and show who took the lens and how.",
    "setting": "Pinecrest Observatory is holding its donor gala this evening, from 7 to 10 pm. Guests mingle in the reception hall, and the toast was given in the Dome Room at 8:30, beside the Halley Lens, an antique brass telescope lens on display there. At 9:15 a guest found the display case open and the lens gone. A detective is now asking everyone about the evening.",
    "topics": topics, "facts": facts, "suspects": [vance, park, bell], "evidence": evidence,
    "contradictions": contradictions, "solution": solution, "questionsPerSuspect": 10,
}

with open(sys.argv[1], "w") as f:
    json.dump(case, f, indent=2, ensure_ascii=False)
    f.write("\n")
