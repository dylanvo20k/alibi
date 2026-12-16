#!/usr/bin/env python3
"""Checks the App Store metadata drafts in docs/appstore/ against Apple's length limits.

Usage: scripts/store_lint.py   (exit 1 on any violation)

Fields are the fenced blocks in docs/appstore/*.md whose info string names the field (```subtitle ...```).
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIMITS = {
    "name": 30,
    "name-fallback": 30,
    "subtitle": 30,
    "promo": 170,
    "description": 4000,
    "keywords": 100,
    "whats-new": 4000,
    "testflight-what-to-test": 4000,
    "review-notes": 4000,
    "review-notes-voice": 4000,
}
# Apple marks must not appear in these fields (guidelines 2.3.7 and 5.2.5).
NO_APPLE_MARKS = {"name", "name-fallback", "subtitle", "keywords", "promo"}

fields = {}
for path in sorted((ROOT / "docs" / "appstore").glob("*.md")):
    for match in re.finditer(r"^```([a-z-]+)\n(.*?)\n```", path.read_text(), re.S | re.M):
        fields[match.group(1)] = (path.name, match.group(2).strip())

failures = 0
for key, limit in LIMITS.items():
    if key not in fields:
        print(f"FAIL: {key}: missing")
        failures += 1
        continue
    source, text = fields[key]
    n = len(text)
    status = "ok:  " if n <= limit else "FAIL:"
    failures += n > limit
    print(f"{status} {key:<24} {n:>4} / {limit}  ({source})")
    if key in NO_APPLE_MARKS and re.search(r"Apple|iPhone|Intelligence", text) and key != "promo":
        print(f"FAIL: {key} uses an Apple mark")
        failures += 1

kw = fields.get("keywords", ("", ""))[1]
if " ," in kw or ", " in kw:
    print("FAIL: keywords have spaces around commas (they count against the 100)")
    failures += 1
taken = set(re.findall(r"[a-z]+", (fields.get("name", ("", ""))[1] + " " + fields.get("subtitle", ("", ""))[1]).lower()))
dupes = [k for k in kw.split(",") if k in taken]
if dupes:
    print(f"FAIL: keywords repeat words from the name or subtitle: {', '.join(dupes)}")
    failures += 1

sys.exit(1 if failures else 0)
