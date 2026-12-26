"""Shared authoring DSL, lints and measurements for Alibi case files.

A case is one module in content/cases/<id>.py that builds its parts with the helpers below and
ends with `CASE = case(...)`. scripts/build_cases.py turns every module into
Alibi/Resources/Cases/<id>.json (the CaseFile the app decodes) and
Alibi/Resources/Walkthroughs/<id>-walkthrough.json (the reference solution).

The generator emits every field of the contracts (PLAN-GAME section 8.2), so the Swift side stays on
synthesized Codable:

    CaseFile.meta                Persona.temperament
    Evidence.isDecoy             Evidence.whereabouts
    Memory.coverPlaces           Memory.truthPlaces
    Fact.room                    Fact.who
    Solution.confession          Solution.nonConfession

The one field left out when it is absent is `Evidence.pieces` (torn evidence, docs/DECISIONS.md D33):
only a torn item carries it, so the files of cases without one are byte for byte what they were.

Guarded memories (SF1) are a `withhold` plus `"guarded": {"opensAt": n}`. One opens once the
suspect's rapport reaches `opensAt` and, when it lists proofs, one of them has been shown to the
suspect; with no proofs, rapport alone opens it. The engine rules (Engine/Approach.swift,
Engine/SuspectMind.swift) are mirrored below in `rapport_delta`, `proof_costs` and `simulate`.
"""

from __future__ import annotations

import itertools
import re
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# PLAN-GAME 2.2, one row per campaign position (rows 6 and up: docs/DECISIONS.md, D16). `difficulty`
# is the case's pips, checked against meta.difficulty; `rooms` is the diorama's room count (it is
# checked against meta.audio.rooms); `chainDepth` is the depth the cheapest solution is forced
# through, and `deepGroups` how many needed groups sit at that depth ("2, twice" is 2 and 2).
DIFFICULTY = {
    1: dict(difficulty=1, suspects=3, rooms=6, genuine=5, decoys=0, redHerrings=1, chainDepth=0,
            deepGroups=None, questions=10, groupsNeeded=2, tell=True, tutorial=True, par=14, guarded=1,
            guardedRequired=0, concealed=0, freeConflicts=2),
    2: dict(difficulty=2, suspects=3, rooms=5, genuine=6, decoys=1, redHerrings=1, chainDepth=0,
            deepGroups=None, questions=9, groupsNeeded=2, tell=True, tutorial=False, par=15, guarded=2,
            guardedRequired=0, concealed=1, freeConflicts=2),
    3: dict(difficulty=3, suspects=4, rooms=6, genuine=7, decoys=1, redHerrings=2, chainDepth=1,
            deepGroups=None, questions=8, groupsNeeded=2, tell=True, tutorial=False, par=18, guarded=2,
            guardedRequired=0, concealed=2, freeConflicts=1),
    4: dict(difficulty=4, suspects=4, rooms=8, genuine=8, decoys=2, redHerrings=2, chainDepth=2,
            deepGroups=None, questions=8, groupsNeeded=3, tell=False, tutorial=False, par=20, guarded=3,
            guardedRequired=1, concealed=3, freeConflicts=1),
    5: dict(difficulty=5, suspects=5, rooms=10, genuine=9, decoys=3, redHerrings=3, chainDepth=2,
            deepGroups=2, questions=7, groupsNeeded=3, tell=False, tutorial=False, par=24, guarded=4,
            guardedRequired=2, concealed=4, freeConflicts=0),
    6: dict(difficulty=4, suspects=4, rooms=6, genuine=8, decoys=2, redHerrings=2, chainDepth=1,
            deepGroups=None, questions=8, groupsNeeded=3, tell=False, tutorial=False, par=18, guarded=3,
            guardedRequired=1, concealed=3, freeConflicts=1),
    7: dict(difficulty=4, suspects=5, rooms=6, genuine=9, decoys=2, redHerrings=3, chainDepth=2,
            deepGroups=1, questions=8, groupsNeeded=3, tell=False, tutorial=False, par=22, guarded=3,
            guardedRequired=1, concealed=3, freeConflicts=1),
}

ROOM_TONES = {"hall", "study", "service", "machinery", "stage", "glass", "vault", "carriage", "outdoors"}
VOICE_TAGS = {"cello", "clarinet", "vibraphone", "oboe", "horn", "harp", "viola", "bassoon"}
TEMPERAMENTS = {"opensToWarmth", "yieldsToPressure", "steady"}
APPROACHES = {"warm", "neutral", "pressing"}

# SF1, mirrored from Engine/Approach.swift. Rapport runs from 0 to 4. The favoured approach gains 1,
# the opposite one loses 1; a steady suspect gains only from a neutral question asked after one of
# their stories broke, and never loses.
RAPPORT_CAP = 4
FAVOURED = {"opensToWarmth": "warm", "yieldsToPressure": "pressing", "steady": "neutral"}
OPPOSITE = {"warm": "pressing", "pressing": "warm"}


def rapport_delta(temperament, tone, story_broken):
    favoured = FAVOURED[temperament]
    if temperament == "steady":
        return 1 if story_broken and tone == favoured else 0
    if tone == favoured:
        return 1
    return -1 if tone == OPPOSITE[favoured] else 0

# Word limits (PLAN-GAME 5.3).
LIMITS = {"setting": 60, "narrative": 80, "claim": 45, "confession": 60, "tagline_chars": 60}

# Torn evidence (D33), mirrored from Engine/CaseValidator.swift: pieces per torn item, torn items per case.
PIECES_PER_ITEM = (2, 4)
TORN_ITEMS_PER_CASE = 2


# ---------------------------------------------------------------------------
# Proofs and places
# ---------------------------------------------------------------------------

def ev(evidence_id):
    """A piece of evidence as a proof."""
    return {"evidence": {"_0": evidence_id}}


def cl(claim_id):
    """A claim (`<memoryID>/<truth|cover|deflection|admission>`) as a proof."""
    return {"claim": {"_0": claim_id}}


def at(who, room, start, end=None):
    """Whereabouts: `who` was in `room` from `start` to `end` (minutes after meta.clockStart).
    A single minute when `end` is omitted."""
    return {"who": who, "room": room, "from": start, "to": start if end is None else end}


def hm(clock, start):
    """Minutes after `start` (minutes after midnight) for a 24-hour "HH:MM" string. Times past
    midnight may be written as "24:10"."""
    h, m = clock.split(":")
    return int(h) * 60 + int(m) - start


# ---------------------------------------------------------------------------
# Content builders
# ---------------------------------------------------------------------------

def meta(order, revision, location, tagline, difficulty, tell, par, tutorial, clock_start, clock_end,
         rooms, voices):
    """`rooms`: {RoomID: RoomTone}. `voices`: {SuspectID: VoiceTag}."""
    return {
        "order": order, "revision": revision, "location": location, "tagline": tagline,
        "difficulty": difficulty, "tellAllowed": tell, "parQuestions": par, "isTutorial": tutorial,
        "clockStart": clock_start, "clockEnd": clock_end,
        "audio": {"rooms": dict(rooms), "voices": dict(voices)},
    }


def topic(topic_id, label, keywords):
    return {"id": topic_id, "label": label, "keywords": list(keywords)}


def fact(fact_id, text, topics, minute=None, place=None, room=None, who=()):
    return {"id": fact_id, "minute": minute, "place": place, "text": text, "topics": list(topics),
            "room": room, "who": list(who)}


def _memory(mid, topic_id, policy, about, cover_places, truth_places, guarded=None):
    m = {"id": mid, "topic": topic_id, "about": about, "policy": policy,
         "coverPlaces": list(cover_places), "truthPlaces": list(truth_places)}
    if guarded is not None:
        m["guarded"] = guarded
    return m


def truth(mid, topic_id, text, about=None, places=()):
    """A memory the suspect tells straight. `places` hold in every state."""
    return _memory(mid, topic_id, {"truthful": {"text": text}}, about, places, places)


def lie(mid, topic_id, cover, admission, broken_by, about=None, cover_places=(), truth_places=()):
    """Says `cover` until any proof in `broken_by` is presented, then `admission`."""
    policy = {"lie": {"cover": cover, "admission": admission, "brokenBy": list(broken_by)}}
    return _memory(mid, topic_id, policy, about, cover_places, truth_places)


def withhold(mid, topic_id, deflection, admission, unlocked_by, about=None, cover_places=(), truth_places=()):
    """Deflects until any proof in `unlocked_by` is presented, then `admission`."""
    policy = {"withhold": {"deflection": deflection, "admission": admission, "unlockedBy": list(unlocked_by)}}
    return _memory(mid, topic_id, policy, about, cover_places, truth_places)


def guarded(mid, topic_id, deflection, admission, opens_at, about=None, cover_places=(), truth_places=(),
            needs=()):
    """SF1: deflects until the suspect's rapport reaches `opens_at` (1...4), then admits. With
    `needs`, one of those proofs must also have been shown to the suspect (a witness who talks only
    to someone they trust, and only once they know what was seen)."""
    policy = {"withhold": {"deflection": deflection, "admission": admission, "unlockedBy": list(needs)}}
    return _memory(mid, topic_id, policy, about, cover_places, truth_places, guarded={"opensAt": opens_at})


def persona(voice, demeanor, openers, temperament):
    return {"voice": voice, "demeanor": demeanor, "openers": list(openers), "temperament": temperament}


def suspect(suspect_id, name, role, persona_, memories, dont_know, deflect, no_effect):
    return {"id": suspect_id, "name": name, "role": role, "persona": persona_, "memories": list(memories),
            "fallbackLines": {"dontKnow": dont_know, "deflect": deflect, "noEffect": no_effect}}


def item(evidence_id, title, detail, places=(), decoy=False):
    """Evidence. Every item is found in the diorama, so none is available at the start."""
    return {"id": evidence_id, "title": title, "detail": detail, "availableAtStart": False,
            "isDecoy": decoy, "whereabouts": list(places)}


def piece(piece_id, title, detail):
    """One piece of a torn item: its own short title and its own fragment of a description."""
    return {"id": piece_id, "title": title, "detail": detail}


def torn(evidence_id, title, detail, pieces, places=()):
    """Evidence torn into pieces (D33). `title` and `detail` describe the whole item, which exists only
    once every piece has been taken; `pieces` are two to four `piece(...)`, each found in its own room
    (`staging(..., piece_rooms=...)`). A decoy is never torn."""
    whole = item(evidence_id, title, detail, places)
    whole["pieces"] = list(pieces)
    return whole


def contradiction(a, b, explanation):
    return {"a": a, "b": b, "explanation": explanation}


def group(kind, *proofs):
    return {"id": kind, "anyOf": list(proofs)}


def solution(culprit, motive, method, narrative, groups, needed, confession, non_confession):
    return {"culprit": culprit, "motive": motive, "method": method, "narrative": narrative,
            "requiredProof": list(groups), "groupsNeededToSolve": needed,
            "confession": confession, "nonConfession": non_confession}


def staging(evidence_rooms, concealed, prize, piece_rooms=None):
    """Where the diorama should put things, for the DIO authors, the planner and the walkthrough test.
    `concealed`: {EvidenceID or PieceID: (containerID, description)}; a container ID names the opening
    that hides the item or the piece (`EvidencePlacement.concealedIn`, `SceneLayout.containers`).
    `prize`: dict(name, home, hidden, container, containerID); `containerID` is the hiding place's
    opening (`SceneLayout.hidingContainer`). Emits `concealed` as descriptions and `containers` as
    IDs, so readers of the descriptions are unchanged.
    `piece_rooms`: {PieceID: room} for a case with torn evidence (D33), emitted as `pieceRooms`; the
    pieces of one item lie in different rooms. A torn item is never concealed itself (a piece may be),
    and `evidence_rooms` never lists it: the item has no place of its own, it is in hand when its last
    piece is, and the planner takes the rooms of its pieces (D38)."""
    out = {"evidenceRooms": dict(evidence_rooms),
           "concealed": {eid: desc for eid, (_, desc) in concealed.items()},
           "containers": {eid: cid for eid, (cid, _) in concealed.items()},
           "prize": dict(prize)}
    if piece_rooms:
        out["pieceRooms"] = dict(piece_rooms)
    return out


# ---------------------------------------------------------------------------
# Walkthrough moves
# ---------------------------------------------------------------------------

def take(evidence_id):
    """Take an item, or one piece of a torn item by its piece ID. A torn item is taken piece by piece;
    it joins the notebook with its last piece."""
    return {"move": "take", "evidence": evidence_id}


def ask(suspect_id, text, expect, tone="neutral", opens=()):
    """A question. `expect`: claim IDs that must be among the served claims. `opens`: guarded
    memory IDs the question's approach opens (they open before the answer is recalled)."""
    return {"move": "ask", "suspect": suspect_id, "text": text, "tone": tone, "expect": list(expect),
            "opens": list(opens)}


def present(suspect_id, proof, breaks=(), tone="neutral", opens=()):
    """Show a taken item or a pinned statement. `breaks`: memory IDs the proof must flip.
    `opens`: guarded memory IDs the move's approach opens."""
    return {"move": "present", "suspect": suspect_id, "proof": proof, "tone": tone, "breaks": list(breaks),
            "opens": list(opens)}


def confront(suspect_id, claim_id, breaks=(), tone="neutral", opens=()):
    """SF2: present another suspect's pinned statement. Today this is `present(.claim)`."""
    return {"move": "confront", "suspect": suspect_id, "proof": cl(claim_id), "tone": tone,
            "breaks": list(breaks), "opens": list(opens)}


def pin(claim_id):
    """Pin the latest reply that served `claim_id`."""
    return {"move": "pin", "claim": claim_id}


def accuse(culprit, cite):
    """`cite`: proofs; evidence must be taken, claims must be in a pinned statement."""
    return {"move": "accuse", "culprit": culprit, "cite": list(cite)}


def expect(outcome, groups, stars):
    return {"outcome": outcome, "groups": sorted(groups), "stars": stars}


def case(case_id, title, briefing, setting, questions_per_suspect, meta_, topics, facts, suspects, evidence,
         contradictions, solution_, staging_, walkthrough, expected, lint_waivers=()):
    """The module's result. Waivers, all listed in the walkthrough's "pending" so the Swift tests
    skip exactly the same checks: "setting-words" allows a long setting; "row:<knob>" marks a
    difficulty knob as not yet authored; "unused:<evidenceID>" allows an item no proof uses."""
    case_json = {
        "id": case_id, "title": title, "briefing": briefing, "setting": setting,
        "meta": meta_, "topics": list(topics), "facts": list(facts), "suspects": list(suspects),
        "evidence": list(evidence), "contradictions": list(contradictions), "solution": solution_,
        "questionsPerSuspect": questions_per_suspect,
    }
    # Difficulty knobs this case does not meet yet; CaseCatalogTests skips exactly these.
    pending = sorted(lint_waivers)
    walk_json = {"caseID": case_id, "staging": staging_, "pending": pending, "moves": list(walkthrough),
                 "expected": expected}
    return {"case": case_json, "walkthrough": walk_json, "waivers": set(lint_waivers)}


# ---------------------------------------------------------------------------
# Engine mirrors (TopicMatcher, ClaimRendering, CaseValidator cost)
# ---------------------------------------------------------------------------

def tokenize(text):
    folded = unicodedata.normalize("NFKD", text.lower())
    folded = "".join(ch for ch in folded if not unicodedata.combining(ch))
    return re.findall(r"[^\W_]+", folded)


def _word_matches(token, word):
    return token == word or token == word + "s" or token == word + "es"


def _contains(tokens, keyword):
    n = len(keyword)
    for start in range(0, len(tokens) - n + 1):
        if all(_word_matches(tokens[start + i], keyword[i]) for i in range(n)):
            return True
    return False


def match_topics(topics, text, limit=3):
    tokens = tokenize(text)
    if not tokens or limit <= 0:
        return []
    scored = []
    for index, t in enumerate(topics):
        seen, score = set(), 0
        for kw in t["keywords"]:
            toks = tuple(tokenize(kw))
            if not toks or toks in seen:
                continue
            seen.add(toks)
            if _contains(tokens, list(toks)):
                score += len(toks)
        if score:
            scored.append((-score, index, t["id"]))
    scored.sort()
    return [s[2] for s in scored[:limit]]


def policy_kind(memory):
    return next(iter(memory["policy"]))


def breakers(memory):
    p = memory["policy"]
    if "lie" in p:
        return p["lie"]["brokenBy"]
    if "withhold" in p:
        return p["withhold"]["unlockedBy"]
    return []


def render(memory, disclosed):
    p = memory["policy"]
    if "truthful" in p:
        return f'{memory["id"]}/truth', p["truthful"]["text"]
    if "lie" in p:
        return (f'{memory["id"]}/admission', p["lie"]["admission"]) if disclosed \
            else (f'{memory["id"]}/cover', p["lie"]["cover"])
    key = "withhold" if "withhold" in p else "guarded"
    return (f'{memory["id"]}/admission', p[key]["admission"]) if disclosed \
        else (f'{memory["id"]}/deflection', p[key]["deflection"])


def all_claims(c):
    out = {}
    for s in c["suspects"]:
        for m in s["memories"]:
            states = [False] if policy_kind(m) == "truthful" else [False, True]
            for d in states:
                cid, text = render(m, d)
                out[cid] = (s["id"], m, text)
    return out


def pieces_of(e):
    """The pieces of a torn item; empty for an item that is not torn."""
    return e.get("pieces") or []


def piece_owners(c):
    """{pieceID: evidenceID} over every torn item (the first owner, when an ID is repeated)."""
    out = {}
    for e in c["evidence"]:
        for p in pieces_of(e):
            out.setdefault(p["id"], e["id"])
    return out


def proof_key(p):
    if "evidence" in p:
        return ("evidence", p["evidence"]["_0"])
    return ("claim", p["claim"]["_0"])


def opens_at(memory):
    """The rapport threshold of a guarded memory, else None."""
    return memory["guarded"]["opensAt"] if "guarded" in memory else None


def proof_costs(c, unopenable=()):
    """Cheapest questions per suspect for every reachable proof, every item discoverable (the
    additive fixpoint SolutionPlanner starts from). Cost = {suspect: questions}. A guarded admission
    costs `opensAt` questions in the favoured approach (the last of them asks the topic); a steady
    suspect must first have a story broken."""
    costs = {}
    for e in c["evidence"]:
        costs[("evidence", e["id"])] = {}
    for s in c["suspects"]:
        for m in s["memories"]:
            cid, _ = render(m, False)
            costs[("claim", cid)] = {s["id"]: 1}
    total = lambda cost: sum(cost.values())
    changed = True
    while changed:
        changed = False
        for s in c["suspects"]:
            for m in s["memories"]:
                if policy_kind(m) == "truthful" or m["id"] in unopenable:
                    continue
                target = ("claim", f'{m["id"]}/admission')
                threshold = opens_at(m)
                # Questions to this suspect: the move that opens it, plus warm-ups for a guarded memory.
                moves = {s["id"]: 1 if threshold is None else max(1, threshold)}
                if threshold is not None and s["persona"]["temperament"] == "steady":
                    breaks = [costs[("claim", f'{o["id"]}/admission')] for o in s["memories"]
                              if o is not m and opens_at(o) is None and ("claim", f'{o["id"]}/admission') in costs]
                    if not breaks:
                        continue
                    moves = _merge(min(breaks, key=total), moves)
                if breakers(m):
                    options = [_merge(costs[proof_key(b)], moves) for b in breakers(m) if proof_key(b) in costs]
                else:
                    options = [moves] if threshold is not None else []
                if not options:
                    continue
                cand = min(options, key=total)
                if target in costs and total(costs[target]) <= total(cand):
                    continue
                costs[target] = cand
                changed = True
    return costs


def proof_depths(c, unopenable=()):
    """Chain depth of each reachable proof: evidence and first-heard claims are 0; an admission is
    0 when something other than an admission breaks it, else 1 + the breaking admission's depth.
    Rapport opens a guarded memory at depth 0 (a steady suspect's at the depth of its first break)."""
    depth = {}
    for e in c["evidence"]:
        depth[("evidence", e["id"])] = 0
    for s in c["suspects"]:
        for m in s["memories"]:
            depth[("claim", render(m, False)[0])] = 0
    changed = True
    while changed:
        changed = False
        for s in c["suspects"]:
            for m in s["memories"]:
                if policy_kind(m) == "truthful" or m["id"] in unopenable:
                    continue
                target = ("claim", f'{m["id"]}/admission')
                options = []
                for b in breakers(m):
                    k = proof_key(b)
                    if k in depth:
                        options.append(depth[k] + 1 if k[0] == "claim" and k[1].endswith("/admission") else 0)
                if opens_at(m) is not None and not breakers(m):
                    if s["persona"]["temperament"] == "steady":
                        options += [depth[("claim", f'{o["id"]}/admission')] for o in s["memories"]
                                    if o is not m and opens_at(o) is None
                                    and ("claim", f'{o["id"]}/admission') in depth]
                    else:
                        options.append(0)
                if not options:
                    continue
                best = min(options)
                if target not in depth or best < depth[target]:
                    depth[target] = best
                    changed = True
    return depth


def _merge(a, b):
    out = dict(a)
    for k, v in b.items():
        out[k] = out.get(k, 0) + v
    return out


def solvable(c, unopenable=()):
    costs = proof_costs(c, unopenable)
    groups = c["solution"]["requiredProof"]
    reachable = [g for g in groups if any(proof_key(p) in costs for p in g["anyOf"])]
    return len(reachable) >= c["solution"]["groupsNeededToSolve"]


def measure(c):
    """The numbers CaseCatalogTests asserts against the difficulty row."""
    costs = proof_costs(c)
    depths = proof_depths(c)
    total = lambda cost: sum(cost.values())
    sol = c["solution"]
    needed = sol["groupsNeededToSolve"]
    group_cost, group_depth = {}, {}
    for g in sol["requiredProof"]:
        keys = [proof_key(p) for p in g["anyOf"] if proof_key(p) in costs]
        if keys:
            group_cost[g["id"]] = min((costs[k] for k in keys), key=total)
            group_depth[g["id"]] = min(depths[k] for k in keys)
    cheapest, best_depth, deep_groups = None, None, None
    for combo in itertools.combinations(sorted(group_cost), needed):
        merged = {}
        for g in combo:
            merged = _merge(merged, group_cost[g])
        cost = total(merged)
        if cheapest is None or cost < cheapest:
            cheapest = cost
        d = max(group_depth[g] for g in combo)
        n = sum(1 for g in combo if group_depth[g] == d)
        if best_depth is None or (d, n) < (best_depth, deep_groups):
            best_depth, deep_groups = d, n
    culprit = sol["culprit"]
    innocents = [s for s in c["suspects"] if s["id"] != culprit]
    guarded_ids = [m["id"] for s in c["suspects"] for m in s["memories"] if "guarded" in m]
    required_guarded = [g for g in guarded_ids if not solvable(c, unopenable={g})]
    rooms = c["meta"]["audio"]["rooms"]
    return {
        "difficulty": c["meta"]["difficulty"],
        "suspects": len(c["suspects"]),
        "rooms": len(rooms),
        "genuine": sum(1 for e in c["evidence"] if not e["isDecoy"]),
        "decoys": sum(1 for e in c["evidence"] if e["isDecoy"]),
        "redHerrings": sum(1 for s in innocents if any(policy_kind(m) == "lie" for m in s["memories"])),
        "chainDepth": best_depth,
        "deepGroups": deep_groups,
        "questions": c["questionsPerSuspect"],
        "groupsNeeded": needed,
        "tell": c["meta"]["tellAllowed"],
        "tutorial": c["meta"]["isTutorial"],
        "par": c["meta"]["parQuestions"],
        "guarded": len(guarded_ids),
        "guardedRequired": len(required_guarded),
        "freeConflicts": len(free_conflicts(c)),
        "cheapest": cheapest,
        "maxDepth": max(depths.values()) if depths else 0,
    }


# ---------------------------------------------------------------------------
# Whereabouts
# ---------------------------------------------------------------------------

def _span(w):
    return (w["from"], w["to"] if w["to"] > w["from"] else w["from"] + 1)


def _overlap(a, b):
    (a0, a1), (b0, b1) = _span(a), _span(b)
    return a0 < b1 and b0 < a1


def free_sources(c):
    """Whereabouts the player can collect without breaking anyone: every item, and every claim
    as first heard."""
    sources = []
    for e in c["evidence"]:
        if e["whereabouts"]:
            sources.append((f'evidence {e["id"]}', e["whereabouts"]))
    for s in c["suspects"]:
        for m in s["memories"]:
            if m["coverPlaces"]:
                sources.append((render(m, False)[0], m["coverPlaces"]))
    return sources


def free_conflicts(c):
    """The Evening Clock's marks that need no admission: one per person, minute and pair of rooms
    where two free sources disagree (Engine/Timeline.swift `marks`). Two statements telling the same
    story against one sighting make one mark. Returns [(source, source, (place, place))]."""
    found, marks = [], set()
    sources = free_sources(c)
    for (na, wa), (nb, wb) in itertools.combinations(sources, 2):
        for x in wa:
            for y in wb:
                if x["who"] != y["who"] or x["room"] == y["room"] or not _overlap(x, y):
                    continue
                mark = (x["who"], max(_span(x)[0], _span(y)[0]), frozenset((x["room"], y["room"])))
                if mark not in marks:
                    marks.add(mark)
                    found.append((na, nb, (x, y)))
    return found


def truth_places(c):
    out = []
    for f in c["facts"]:
        if f["room"] and f["minute"] is not None:
            out += [(f"fact {f['id']}", at(w, f["room"], f["minute"])) for w in f["who"]]
    for e in c["evidence"]:
        if not e["isDecoy"]:
            out += [(f"evidence {e['id']}", w) for w in e["whereabouts"]]
    for s in c["suspects"]:
        for m in s["memories"]:
            out += [(m["id"], w) for w in m["truthPlaces"]]
    return out


# ---------------------------------------------------------------------------
# Lints
# ---------------------------------------------------------------------------

def banned_words():
    """CaseVocabulary.bannedWords, read from the Swift source so the two never drift."""
    src = (ROOT / "Alibi/Engine/CaseVocabulary.swift").read_text()
    block = re.search(r"bannedWords:\s*\[String\]\s*=\s*\[(.*?)\]", src, re.S).group(1)
    return re.findall(r'"([^"]+)"', block)


# Words the live instructions must never carry (SuspectPromptBuilderTests).
INSTRUCTION_BANNED = ["secret", "interrogat"]


def mentions(text, term):
    t, k = tokenize(text), tokenize(term)
    return bool(k) and _contains_exact(t, k)


def _contains_exact(tokens, keyword):
    n = len(keyword)
    return any(tokens[i:i + n] == keyword for i in range(0, len(tokens) - n + 1))


def words(text):
    return len(text.split())


def authored_texts(c, walk):
    """(label, text) for every string that can be shown or reach the model."""
    out = [("title", c["title"]), ("briefing", c["briefing"]), ("setting", c["setting"]),
           ("meta.location", c["meta"]["location"]), ("meta.tagline", c["meta"]["tagline"])]
    out += [(f"topic {t['id']} label", t["label"]) for t in c["topics"]]
    out += [(f"fact {f['id']}", (f["place"] or "") + " " + f["text"]) for f in c["facts"]]
    out += [(f"evidence {e['id']}", e["title"] + " " + e["detail"]) for e in c["evidence"]]
    out += [(f"piece {p['id']}", p["title"] + " " + p["detail"]) for e in c["evidence"] for p in pieces_of(e)]
    out += [(f"contradiction {x['a']}", x["explanation"]) for x in c["contradictions"]]
    sol = c["solution"]
    for key in ("motive", "method", "narrative", "confession", "nonConfession"):
        out.append((f"solution.{key}", sol[key]))
    for s in c["suspects"]:
        p = s["persona"]
        for label, text in [("name", s["name"]), ("role", s["role"]), ("voice", p["voice"]),
                            ("demeanor", p["demeanor"])] + [("opener", o) for o in p["openers"]] \
                + list(s["fallbackLines"].items()):
            out.append((f"suspect {s['id']} {label}", text))
    for cid, (_, _, text) in all_claims(c).items():
        out.append((f"claim {cid}", text))
    for mv in walk["moves"]:
        if mv["move"] == "ask":
            out.append((f"walkthrough question", mv["text"]))
    return out


def lint(built):
    c, walk, waivers = built["case"], built["walkthrough"], built["waivers"]
    errors = []
    err = errors.append
    meta_ = c["meta"]
    rooms = set(meta_["audio"]["rooms"])
    suspects = {s["id"]: s for s in c["suspects"]}
    evidence = {e["id"]: e for e in c["evidence"]}
    topics = {t["id"] for t in c["topics"]}
    facts = {f["id"] for f in c["facts"]}
    claims = all_claims(c)

    # Vocabulary.
    banned = banned_words()
    for label, text in authored_texts(c, walk):
        for w in banned:
            if mentions(text, w):
                err(f"banned word '{w}' in {label}")
    for s in c["suspects"]:
        prompt_text = " ".join([c["setting"], s["name"], s["role"], s["persona"]["voice"], s["persona"]["demeanor"]])
        for w in INSTRUCTION_BANNED:
            if w in prompt_text.lower():
                err(f"'{w}' would reach {s['id']}'s instructions")

    # Lengths.
    if words(c["setting"]) > LIMITS["setting"] and "setting-words" not in waivers:
        err(f"setting is {words(c['setting'])} words; at most {LIMITS['setting']}")
    if words(c["solution"]["narrative"]) > LIMITS["narrative"]:
        err(f"narrative is {words(c['solution']['narrative'])} words; at most {LIMITS['narrative']}")
    for key in ("confession", "nonConfession"):
        if not c["solution"][key]:
            err(f"solution.{key} is empty")
        elif words(c["solution"][key]) > LIMITS["confession"]:
            err(f"solution.{key} is {words(c['solution'][key])} words; at most {LIMITS['confession']}")
    for cid, (_, _, text) in claims.items():
        if words(text) > LIMITS["claim"]:
            err(f"claim {cid} is {words(text)} words; at most {LIMITS['claim']}")
    if len(meta_["tagline"]) > LIMITS["tagline_chars"]:
        err(f"tagline is {len(meta_['tagline'])} characters; at most {LIMITS['tagline_chars']}")

    # Meta.
    row = DIFFICULTY.get(meta_["order"])
    if row is None:
        err(f"no difficulty row for order {meta_['order']}")
    if not 1 <= meta_["difficulty"] <= 5:
        err("meta.difficulty must be 1...5")
    for r, tone in meta_["audio"]["rooms"].items():
        if tone not in ROOM_TONES:
            err(f"room {r} has unknown tone {tone}")
    if set(meta_["audio"]["voices"]) != set(suspects):
        err("meta.audio.voices must name every suspect exactly once")
    for sid, tag in meta_["audio"]["voices"].items():
        if tag not in VOICE_TAGS:
            err(f"suspect {sid} has unknown voice {tag}")
    if len(set(meta_["audio"]["voices"].values())) != len(suspects):
        err("two suspects share a voice tag")
    if not meta_["clockStart"] < meta_["clockEnd"]:
        err("clockStart must be before clockEnd")
    span = meta_["clockEnd"] - meta_["clockStart"]

    # Topics and keywords.
    owners = {}
    for t in c["topics"]:
        for kw in t["keywords"]:
            if kw != kw.lower() or not tokenize(kw):
                err(f"topic {t['id']} keyword '{kw}' must be lowercase and non-empty")
            owners.setdefault(tuple(tokenize(kw)), set()).add(t["id"])
    for kw, ts in owners.items():
        if len(ts) > 2:
            err(f"keyword '{' '.join(kw)}' is shared by {len(ts)} topics: {sorted(ts)}")

    # References.
    def check_proof(p, ctx):
        k = proof_key(p)
        if k[0] == "evidence" and k[1] not in evidence:
            err(f"{ctx} references unknown evidence {k[1]}")
        if k[0] == "claim" and k[1] not in claims:
            err(f"{ctx} references unknown claim {k[1]}")

    def check_place(w, ctx):
        if w["who"] not in suspects:
            err(f"{ctx}: whereabouts for unknown suspect {w['who']}")
        if w["room"] not in rooms:
            err(f"{ctx}: whereabouts in unknown room {w['room']}")
        if not 0 <= w["from"] <= w["to"] <= span:
            err(f"{ctx}: whereabouts {w['from']}..{w['to']} outside the clock")

    for f in c["facts"]:
        for t in f["topics"]:
            if t not in topics:
                err(f"fact {f['id']} has unknown topic {t}")
        if f["room"] is not None and f["room"] not in rooms:
            err(f"fact {f['id']} in unknown room {f['room']}")
        for w in f["who"]:
            if w not in suspects:
                err(f"fact {f['id']} names unknown suspect {w}")
        if f["minute"] is not None and not 0 <= f["minute"] <= span:
            err(f"fact {f['id']} minute {f['minute']} outside the clock")
    memory_ids = [m["id"] for s in c["suspects"] for m in s["memories"]]
    for mid in {m for m in memory_ids if memory_ids.count(m) > 1}:
        err(f"duplicate memory id {mid}")
    for s in c["suspects"]:
        if s["persona"]["temperament"] not in TEMPERAMENTS:
            err(f"suspect {s['id']} has unknown temperament")
        for m in s["memories"]:
            if m["topic"] not in topics:
                err(f"memory {m['id']} has unknown topic {m['topic']}")
            if m["about"] is not None and m["about"] not in facts:
                err(f"memory {m['id']} has unknown fact {m['about']}")
            for b in breakers(m):
                check_proof(b, f"memory {m['id']}")
            if policy_kind(m) != "truthful" and not breakers(m) and "guarded" not in m:
                err(f"memory {m['id']} can never be opened")
            if "guarded" in m and policy_kind(m) == "truthful":
                err(f"memory {m['id']} is guarded but has nothing to admit")
            for w in m["coverPlaces"] + m["truthPlaces"]:
                check_place(w, f"memory {m['id']}")
            if "guarded" in m and not 1 <= m["guarded"]["opensAt"] <= 4:
                err(f"memory {m['id']} opensAt must be 1...4")
    for e in c["evidence"]:
        for w in e["whereabouts"]:
            check_place(w, f"evidence {e['id']}")
        if e["isDecoy"] and e["whereabouts"]:
            err(f"decoy {e['id']} must carry no whereabouts")
    # Torn evidence (D33), the rules of CaseValidator.checkTorn.
    torn_items = [e for e in c["evidence"] if "pieces" in e]
    piece_owner = piece_owners(c)
    if len(torn_items) > TORN_ITEMS_PER_CASE:
        err(f"{len(torn_items)} items are torn; at most {TORN_ITEMS_PER_CASE}")
    piece_ids = [p["id"] for e in torn_items for p in pieces_of(e)]
    for pid in sorted({x for x in piece_ids if piece_ids.count(x) > 1}):
        err(f"duplicate piece id {pid}")
    for pid in sorted(set(piece_ids) & set(evidence)):
        err(f"piece id {pid} is also an evidence id")
    fold = lambda text: " ".join(tokenize(text))
    for e in torn_items:
        ps = pieces_of(e)
        if not PIECES_PER_ITEM[0] <= len(ps) <= PIECES_PER_ITEM[1]:
            err(f"torn item {e['id']} has {len(ps)} pieces; it must have {PIECES_PER_ITEM[0]} to {PIECES_PER_ITEM[1]}")
        if e["isDecoy"]:
            err(f"decoy {e['id']} is torn; a decoy is never torn")
        if e["availableAtStart"]:
            err(f"torn item {e['id']} is available at the start; its pieces are found")
        seen_fragments = set()
        for p in ps:
            if not p["id"] or not fold(p["title"]):
                err(f"a piece of {e['id']} has no id or no title")
            if not fold(p["detail"]):
                err(f"piece {p['id']} has no fragment text")
            elif fold(p["detail"]) in seen_fragments:
                err(f"piece {p['id']} repeats another piece's fragment text")
            elif fold(e["detail"]) and fold(e["detail"]) in fold(p["detail"]):
                err(f"piece {p['id']} contains the whole detail of {e['id']}")
            seen_fragments.add(fold(p["detail"]))
    for x in c["contradictions"]:
        check_proof(cl(x["a"]), "contradiction")
        check_proof(cl(x["b"]), "contradiction")
    sol = c["solution"]
    if sol["culprit"] not in suspects:
        err("culprit is not a suspect")
    for g in sol["requiredProof"]:
        for p in g["anyOf"]:
            check_proof(p, f"group {g['id']}")

    # Evidence usage: every genuine item is used by a proof or a group; decoys by nothing.
    used = set()
    for s in c["suspects"]:
        for m in s["memories"]:
            used |= {proof_key(b) for b in breakers(m)}
    for g in sol["requiredProof"]:
        used |= {proof_key(p) for p in g["anyOf"]}
    for e in c["evidence"]:
        if e["isDecoy"] and ("evidence", e["id"]) in used:
            err(f"decoy {e['id']} is referenced by a proof")
        if not e["isDecoy"] and ("evidence", e["id"]) not in used and f"unused:{e['id']}" not in waivers:
            err(f"evidence {e['id']} is never used by a proof or a group")

    # Every innocent has something to hide.
    for s in c["suspects"]:
        if s["id"] != sol["culprit"] and all(policy_kind(m) == "truthful" for m in s["memories"]):
            err(f"innocent suspect {s['id']} has no lie or withhold")

    # Truth timeline: nobody in two rooms at once.
    places = truth_places(c)
    for (na, a), (nb, b) in itertools.combinations(places, 2):
        if a["who"] == b["who"] and a["room"] != b["room"] and _overlap(a, b):
            err(f"truth puts {a['who']} in {a['room']} ({na}) and {b['room']} ({nb}) at once")

    # Staging.
    st = walk["staging"]
    whole_items = {eid for eid, e in evidence.items() if "pieces" not in e}
    for eid in sorted(set(st["evidenceRooms"]) - whole_items):
        if eid in evidence:
            err(f"staging.evidenceRooms lists torn item {eid}; a torn item has no room, its pieces do (pieceRooms)")
    if set(st["evidenceRooms"]) - set(evidence) or whole_items - set(st["evidenceRooms"]):
        err("staging.evidenceRooms must place every item that is not torn, and nothing else")
    for eid, r in st["evidenceRooms"].items():
        if r not in rooms:
            err(f"staging puts {eid} in unknown room {r}")
    for eid in st["concealed"]:
        if eid not in evidence and eid not in piece_owner:
            err(f"staging conceals unknown item {eid}")
        if eid in evidence and "pieces" in evidence[eid]:
            err(f"staging conceals torn item {eid}; conceal a piece instead")
    piece_rooms = st.get("pieceRooms", {})
    if set(piece_rooms) != set(piece_owner):
        err("staging.pieceRooms must place every piece, and nothing else")
    for pid, r in piece_rooms.items():
        if r not in rooms:
            err(f"staging puts piece {pid} in unknown room {r}")
    for e in torn_items:
        placed = [piece_rooms.get(p["id"]) for p in pieces_of(e)]
        if len(set(placed)) != len(placed):
            err(f"the pieces of {e['id']} must lie in different rooms")
    ident = re.compile(r"^[a-z][A-Za-z0-9]*$")
    containers = list(st["containers"].values()) + [st["prize"].get("containerID", "")]
    for cid in containers:
        if not ident.match(cid):
            err(f"container ID '{cid}' must be a camelCase identifier")
        if cid in rooms:
            err(f"container ID '{cid}' is also a room ID")
    if len(set(containers)) != len(containers):
        err("two concealed items or the prize share a container ID")
    for key in ("home", "hidden"):
        if st["prize"].get(key) not in rooms:
            err(f"prize {key} room {st['prize'].get(key)} is not a room")

    if errors:
        return errors

    # Difficulty row.
    m = measure(c)
    if row:
        for key, want in row.items():
            if f"row:{key}" in walk["pending"]:
                continue
            if key == "concealed":
                got = len(st["concealed"])
            elif key == "deepGroups" and want is None:
                continue
            else:
                got = m[key]
            if got != want:
                err(f"difficulty: {key} is {got}, row says {want}")
    if m["cheapest"] is None:
        err("the case cannot be solved")
    elif not (1.25 * m["cheapest"] <= meta_["parQuestions"] <= c["questionsPerSuspect"] * len(suspects)):
        err(f"par {meta_['parQuestions']} is not between 1.25 x cheapest ({m['cheapest']}) and the cap")

    # Walkthrough.
    errors += simulate(c, walk)
    return errors



# ---------------------------------------------------------------------------
# Walkthrough simulation (mirrors the scripted path)
# ---------------------------------------------------------------------------

def simulate(c, walk):
    errors = []
    suspects = {s["id"]: s for s in c["suspects"]}
    disclosed = {sid: set() for sid in suspects}
    rapport = {sid: 0 for sid in suspects}
    shown = {sid: set() for sid in suspects}
    used = {sid: 0 for sid in suspects}
    taken, pinned, replies = set(), [], []
    owners = piece_owners(c)
    torn_items = {e["id"]: [p["id"] for p in pieces_of(e)] for e in c["evidence"] if pieces_of(e)}
    found = set()
    cap = c["questionsPerSuspect"]

    def register(where, sid, mv):
        """SuspectMind.register: once per question, before the answer. Returns guarded memories it opened."""
        if mv.get("tone") not in APPROACHES:
            errors.append(f"{where}: unknown tone {mv.get('tone')}")
            return []
        temperament = suspects[sid]["persona"]["temperament"]
        rapport[sid] = min(RAPPORT_CAP, max(0, rapport[sid] + rapport_delta(temperament, mv["tone"],
                                                                            bool(disclosed[sid]))))
        opened = [m["id"] for m in suspects[sid]["memories"]
                  if opens_at(m) is not None and m["id"] not in disclosed[sid] and opens_at(m) <= rapport[sid]
                  and (not breakers(m) or shown[sid] & {proof_key(b) for b in breakers(m)})]
        disclosed[sid] |= set(opened)
        if sorted(opened) != sorted(mv.get("opens", [])):
            errors.append(f"{where}: the {mv['tone']} approach to {sid} opened {opened}, expected {mv.get('opens', [])}")
        return opened

    for n, mv in enumerate(walk["moves"], 1):
        where = f"walkthrough move {n} ({mv['move']})"
        kind = mv["move"]
        if kind == "take":
            target = mv["evidence"]
            if target in owners:
                # GameState.collect(piece:): the last piece makes the item whole.
                found.add(target)
                if set(torn_items[owners[target]]) <= found:
                    taken.add(owners[target])
            elif target in torn_items:
                errors.append(f"{where}: {target} is torn; take its pieces")
            elif target not in {e["id"] for e in c["evidence"]}:
                errors.append(f"{where}: unknown item {target}")
            else:
                taken.add(target)
        elif kind == "ask":
            sid = mv["suspect"]
            register(where, sid, mv)
            used[sid] += 1
            served = []
            for tid in match_topics(c["topics"], mv["text"]):
                for m in suspects[sid]["memories"]:
                    if m["topic"] == tid:
                        cid, _ = render(m, m["id"] in disclosed[sid])
                        if cid not in served:
                            served.append(cid)
            served = served[:3]
            for e in mv["expect"]:
                if e not in served:
                    errors.append(f"{where}: '{mv['text']}' to {sid} served {served}, not {e}")
            replies.append(served)
        elif kind in ("present", "confront"):
            sid = mv["suspect"]
            k = proof_key(mv["proof"])
            if k[0] == "evidence" and k[1] not in taken:
                errors.append(f"{where}: {k[1]} presented before it was taken")
            if k[0] == "claim" and not any(k[1] in st for st in pinned):
                errors.append(f"{where}: {k[1]} presented before it was pinned")
            register(where, sid, mv)
            used[sid] += 1
            shown[sid].add(k)
            broke = []
            for m in suspects[sid]["memories"]:
                if m["id"] not in disclosed[sid] and policy_kind(m) != "truthful" \
                        and k in {proof_key(b) for b in breakers(m)} \
                        and (opens_at(m) is None or opens_at(m) <= rapport[sid]):
                    disclosed[sid].add(m["id"])
                    broke.append(m["id"])
            if sorted(broke) != sorted(mv["breaks"]):
                errors.append(f"{where}: presenting {k[1]} to {sid} broke {broke}, expected {mv['breaks']}")
            replies.append([f"{b}/admission" for b in broke])
        elif kind == "pin":
            hit = next((r for r in reversed(replies) if mv["claim"] in r), None)
            if hit is None:
                errors.append(f"{where}: no reply served {mv['claim']}")
            else:
                pinned.append(set(hit))
        elif kind == "accuse":
            for sid, q in used.items():
                if q > cap:
                    errors.append(f"walkthrough uses {q} questions with {sid}; cap {cap}")
            cited = set()
            if not 1 <= len(mv["cite"]) <= 4:
                errors.append(f"{where}: cite 1 to 4 entries")
            for p in mv["cite"]:
                k = proof_key(p)
                if k[0] == "evidence" and k[1] not in taken:
                    errors.append(f"{where}: cites {k[1]} which was never taken")
                if k[0] == "claim" and not any(k[1] in st for st in pinned):
                    errors.append(f"{where}: cites {k[1]} which was never pinned")
                cited.add(k)
            # A cited statement carries every claim pinned with it.
            for st in pinned:
                if any(("claim", x) in cited for x in st):
                    cited |= {("claim", x) for x in st}
            satisfied = sorted(g["id"] for g in c["solution"]["requiredProof"]
                               if cited & {proof_key(p) for p in g["anyOf"]})
            if mv["culprit"] != c["solution"]["culprit"]:
                outcome = "wrongCulprit"
            elif len(satisfied) >= c["solution"]["groupsNeededToSolve"]:
                outcome = "solved"
            else:
                outcome = "rightCulpritWeakCase"
            exp = walk["expected"]
            if outcome != exp["outcome"] or satisfied != exp["groups"]:
                errors.append(f"walkthrough ends {outcome} with {satisfied}; expected {exp['outcome']} with {exp['groups']}")
            total = sum(used.values())
            genuine = {e["id"] for e in c["evidence"] if not e["isDecoy"]}
            stars = 0
            if outcome == "rightCulpritWeakCase":
                stars = 1
            elif outcome == "solved":
                stars = 2
                if len(satisfied) == len(c["solution"]["requiredProof"]) and total <= c["meta"]["parQuestions"] \
                        and genuine <= taken:
                    stars = 3
            if stars != exp["stars"]:
                errors.append(f"walkthrough earns {stars} stars ({total} questions, par {c['meta']['parQuestions']}); expected {exp['stars']}")
        else:
            errors.append(f"{where}: unknown move")
    if not walk["moves"] or walk["moves"][-1]["move"] != "accuse":
        errors.append("walkthrough must end with an accusation")
    return errors
