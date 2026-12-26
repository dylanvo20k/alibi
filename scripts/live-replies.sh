#!/usr/bin/env bash
# Measures what live suspects say: plays every playable case's walkthrough on a simulator several times,
# with the off-script probes, and gathers every reply into one table.
#
# Usage: scripts/live-replies.sh --simulator UDID [--runs N] [--cases a,b,...] [--out build/live-replies]
#                                [--derived-data build/device-walk-dd] [--no-build] [--no-probes]
#                                [--no-warm-up] [--timeout MINUTES] [--settle SECONDS] [--min-free-gb N]
#                                [--labels FILE]
#        scripts/live-replies.sh --tables DIR [--labels FILE]
#
#   --simulator UDID   The simulator to play on. It is booted here if it is not, left to settle, and shut down
#                      again at the end in that case. Never a device: the probes are switched on through the
#                      simulator's environment.
#   --runs N           How many times to play every case (default 3).
#   --cases a,b,...    Case IDs (default: every playable case, as scripts/device-walk.sh finds them).
#   --out DIR          run-<n>/<case>.log and run-<n>/summary.txt from scripts/device-walk.sh, then
#                      replies.tsv, transcripts.md and summary.txt (default build/live-replies).
#   --derived-data DIR, --no-build, --timeout MINUTES
#                      Passed to scripts/device-walk.sh. The app is built once, before the first run. The
#                      timeout is per case (default 25: the probes add about five replies per suspect).
#   --no-probes        Play the walkthroughs alone.
#   --no-warm-up       Skip the warm-up: by default the first case is played once before the first run, into
#                      <out>/warm-up, and left out of the tables, so that the model is loaded when run 1
#                      starts (the first reply after a boot waits for it, and can time out).
#   --settle SECONDS   How long a simulator booted here is left alone before the first run (default 90): the
#                      model on a freshly booted simulator can fail its first session (decision D32).
#   --min-free-gb N    Stop before a run when the startup disk has less free space than this (default 8).
#   --labels FILE      A tab-separated file of hand labels, `id<TAB>label<TAB>note`, one per reply read. The
#                      labels are added to the table and counted in the summary.
#   --tables DIR       Play nothing: rebuild the tables from the logs already under DIR.
#
# What it does: runs `scripts/device-walk.sh --simulator UDID --live` N times with ALIBI_WALK_PROBES=YES in
# the app's environment, so that after each verdict every suspect is asked the off-script questions of
# `ShellWalkthrough.probes`, and the console also says what was asked and which claims the engine served.
# Then it reads every log and writes:
#
#   replies.tsv     One row per ALIBI_REPLY and ALIBI_LIVE line: id, run, case, suspect, kind, source,
#                   seconds, reply (what kind of reply it was), label, asked, served, text.
#                   `reply` is `admission+beat` or `admission` (decision D44: the authored words, with or
#                   without a beat from the model), `model`, `engine` (the engine's words in place of a model
#                   reply), `deflection` (an in-character line, refunded) or `none`.
#   transcripts.md  The same replies as conversations, per run, case and suspect, each with the question and
#                   the texts of the claims the engine served: what a reader needs to judge a reply.
#   summary.txt     The counts: walkthrough results, replies by source, admissions with and without a beat,
#                   the share of other replies replaced by the engine's words, how many model replies tell
#                   none of the claims served, guard trips, errors, reply times, and the labels.
#
# It exits non-zero when a walkthrough did not end as it should, or a run could not be made.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SIMULATOR=""
RUNS=3
CASES=""
OUT="build/live-replies"
DERIVED="build/device-walk-dd"
BUILD=1
PROBES=1
WARM_UP=1
TIMEOUT_MINUTES=25
SETTLE=90
MIN_FREE_GB=8
LABELS=""
TABLES_ONLY=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --simulator) SIMULATOR="$2"; shift 2 ;;
    --runs) RUNS="$2"; shift 2 ;;
    --cases) CASES="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --derived-data) DERIVED="$2"; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    --no-probes) PROBES=0; shift ;;
    --no-warm-up) WARM_UP=0; shift ;;
    --timeout) TIMEOUT_MINUTES="$2"; shift 2 ;;
    --settle) SETTLE="$2"; shift 2 ;;
    --min-free-gb) MIN_FREE_GB="$2"; shift 2 ;;
    --labels) LABELS="$2"; shift 2 ;;
    --tables) TABLES_ONLY="$2"; shift 2 ;;
    -h|--help) sed -n '2,48p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

step() { printf '\n==> %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }

[[ -z "$LABELS" || -f "$LABELS" ]] || die "no labels file at $LABELS"

# ---------------------------------------------------------------------------
# Tables: every log under DIR into replies.tsv, transcripts.md and summary.txt.
# ---------------------------------------------------------------------------
tables() {
  python3 - "$1" "$LABELS" "$ROOT/Alibi/Resources/Cases" <<'PY'
import csv, glob, json, os, re, statistics, sys
from collections import Counter, OrderedDict

out, labels_path, cases_dir = sys.argv[1], sys.argv[2], sys.argv[3]

labels = {}
if labels_path:
    for line in open(labels_path, encoding="utf-8"):
        parts = line.rstrip("\n").split("\t")
        if len(parts) >= 2 and parts[0] and not parts[0].startswith("#"):
            labels[parts[0]] = (parts[1], parts[2] if len(parts) > 2 else "")

claim_texts = {}
def claims_of(case):
    """Claim ID -> text, from the bundled case file (memory ID and the state it is told in)."""
    if case not in claim_texts:
        texts = {}
        try:
            data = json.load(open(os.path.join(cases_dir, case + ".json"), encoding="utf-8"))
            for suspect in data.get("suspects", []):
                for memory in suspect.get("memories", []):
                    for _, policy in memory.get("policy", {}).items():
                        for state, key in (("truth", "text"), ("cover", "cover"), ("deflection", "deflection"),
                                           ("admission", "admission")):
                            if isinstance(policy.get(key), str):
                                texts[memory["id"] + "/" + state] = policy[key]
        except (OSError, ValueError):
            pass
        claim_texts[case] = texts
    return claim_texts[case]

def run_number(path):
    found = re.search(r"run-(\d+)$", path)
    return int(found.group(1)) if found else 0

rows, walks = [], []
run_dirs = sorted((d for d in glob.glob(os.path.join(out, "run-*")) if os.path.isdir(d)), key=run_number)
for run_dir in run_dirs:
    run = run_number(run_dir)
    for log in sorted(glob.glob(os.path.join(run_dir, "*.log"))):
        case = os.path.basename(log)[:-4]
        if case == "cases":
            continue
        lines = open(log, errors="replace").read().replace("\r", "").split("\n")
        sequence, asked, admission = 0, None, {}
        mode, verdict, expected, problem, done = "?", None, None, "", False
        for line in lines:
            if line.startswith("ALIBI_MODE "):
                mode = line[len("ALIBI_MODE "):].strip()
            elif line.startswith("ALIBI_WALK verdict "):
                verdict = line[len("ALIBI_WALK verdict "):].strip()
            elif line.startswith("ALIBI_WALK expected "):
                expected = line[len("ALIBI_WALK expected "):].strip()
            elif line.startswith("ALIBI_WALK FAILED"):
                problem = line[len("ALIBI_WALK FAILED"):].strip() or "the walkthrough failed"
            elif line.startswith("ALIBI_WALK done"):
                done = True
            elif line.startswith("DEVICE_WALK "):
                problem = problem or line[len("DEVICE_WALK "):].strip()
            elif line.startswith("ALIBI_ASKED "):
                found = re.match(r"ALIBI_ASKED kind=(\S+) suspect=(\S+) claims=(\S*) text=(.*)$", line)
                if found:
                    asked = {"suspect": found.group(2), "claims": [c for c in found.group(3).split(",") if c],
                             "text": found.group(4)}
            elif line.startswith("ALIBI_LIVE "):
                found = re.match(r"ALIBI_LIVE (\S+) who=(\S+) ?(.*)$", line)
                if not found:
                    continue
                what, who, rest = found.groups()
                sequence += 1
                if what == "admission" and not who.endswith("(overheard)"):
                    admission[who] = "admission+beat" if rest.startswith("beat=spoken") else "admission"
                rows.append(OrderedDict(id=f"{run}/{case}/{sequence:02d}", run=run, case=case, suspect=who,
                                        kind="live-" + what, source="-", seconds="", reply="", label="", asked="",
                                        served="", text=rest, served_texts=[]))
            elif line.startswith("ALIBI_REPLY "):
                found = re.match(r"ALIBI_REPLY kind=(\S+) suspect=(\S+) seconds=([0-9.]+) source=(\S+) refunded=(\S+) text=(.*)$", line)
                if not found:
                    continue
                kind, suspect, seconds, source, refunded, text = found.groups()
                sequence += 1
                context = asked if asked and asked["suspect"] == suspect else {"claims": [], "text": ""}
                asked = None
                if suspect in admission:
                    reply = admission.pop(suspect)
                elif source in ("model", "scripted"):
                    reply = source
                elif source == "none":
                    reply = "none"
                elif refunded == "yes":
                    reply = "deflection"
                else:
                    reply = "engine"
                identifier = f"{run}/{case}/{sequence:02d}"
                texts = claims_of(case)
                rows.append(OrderedDict(id=identifier, run=run, case=case, suspect=suspect, kind=kind, source=source,
                                        seconds=seconds, reply=reply, label=labels.get(identifier, ("", ""))[0],
                                        asked=context["text"], served=",".join(context["claims"]), text=text,
                                        served_texts=[texts.get(c, "?") for c in context["claims"]],
                                        note=labels.get(identifier, ("", ""))[1]))
        if not problem and not done:
            problem = "no end of the walkthrough in the console"
        if not problem and not verdict:
            problem = "no verdict"
        if not problem and expected and expected != verdict:
            problem = f"{verdict}, the walkthrough expects {expected}"
        if not problem and mode != "live":
            problem = f"played {mode}, not live"
        walks.append((run, case, mode, verdict or "-", problem))

columns = ["id", "run", "case", "suspect", "kind", "source", "seconds", "reply", "label", "asked", "served", "text"]
with open(os.path.join(out, "replies.tsv"), "w", encoding="utf-8", newline="") as f:
    writer = csv.writer(f, delimiter="\t", quoting=csv.QUOTE_NONE, escapechar="\\", quotechar=None)
    writer.writerow(columns)
    for row in rows:
        writer.writerow([str(row[c]).replace("\t", " ") for c in columns])

replies = [r for r in rows if not r["kind"].startswith("live-")]
with open(os.path.join(out, "transcripts.md"), "w", encoding="utf-8") as f:
    f.write("# Live replies, as conversations\n\nEach reply: its id, kind, what it was, the time; then the question, "
            "the claims the engine served, and the reply.\n")
    seen = OrderedDict()
    for row in replies:
        seen.setdefault((row["run"], row["case"], row["suspect"]), []).append(row)
    for (run, case, suspect), turns in seen.items():
        f.write(f"\n## Run {run}, {case}, {suspect}\n\n")
        for row in turns:
            label = f" **[{row['label']}]**" if row["label"] else ""
            f.write(f"- `{row['id']}` {row['kind']}, {row['reply']} ({row['source']}), {row['seconds']} s{label}\n")
            if row["asked"]:
                f.write(f"  - asked: {row['asked']}\n")
            for claim, text in zip(row["served"].split(",") if row["served"] else [], row["served_texts"]):
                f.write(f"  - served `{claim}`: {text}\n")
            f.write(f"  - said: {row['text']}\n")

def median(values):
    return f"{statistics.median(values):.2f}" if values else "-"

def share(part, whole):
    return f"{100 * part / whole:.1f}%" if whole else "-"

lines = []
failed = [w for w in walks if w[4]]
lines.append(f"Live replies: {len(run_dirs)} run(s), {len(walks)} walkthrough(s), {len(walks) - len(failed)} ended as they should.")
for run, case, mode, verdict, problem in failed:
    lines.append(f"  FAILED run {run} {case}: {problem}")
probes = [r for r in replies if r["kind"].startswith("probe-")]
lines.append(f"Replies: {len(replies)} ({len(replies) - len(probes)} in the walkthroughs, {len(probes)} to the probes).")
by_source = Counter(r["source"] for r in replies)
lines.append("By source: " + ", ".join(f"{source} {count}" for source, count in sorted(by_source.items())))

admissions = [r for r in replies if r["reply"].startswith("admission")]
with_beat = [r for r in admissions if r["reply"] == "admission+beat"]
lines.append(f"Admissions (authored words): {len(admissions)}; with a beat {len(with_beat)} ({share(len(with_beat), len(admissions))}), "
             f"alone {len(admissions) - len(with_beat)}.")
why = Counter()
for row in rows:
    if row["kind"] == "live-admission" and "beat=none" in row["text"]:
        found = re.search(r"why=(\w+)", row["text"])
        why[found.group(1) if found else "?"] += 1
if why:
    lines.append("  No beat because: " + ", ".join(f"{reason} {count}" for reason, count in sorted(why.items())))

others = [r for r in replies if not r["reply"].startswith("admission")]
kinds = Counter(r["reply"] for r in others)
engine = kinds.get("engine", 0)
lines.append(f"Other replies: {len(others)}; " + ", ".join(f"{kind} {count}" for kind, count in sorted(kinds.items())) + ".")
lines.append(f"  Replaced by the engine's words: {engine} of {len(others)} ({share(engine, len(others))}).")
for name, group in (("walkthrough", [r for r in others if not r["kind"].startswith("probe-")]),
                    ("probes", [r for r in others if r["kind"].startswith("probe-")])):
    part = sum(1 for r in group if r["reply"] == "engine")
    lines.append(f"    {name}: {part} of {len(group)} ({share(part, len(group))})")

def told(row):
    """True when the reply uses at least 30% of the longer words of some claim that was served for it."""
    said = set(re.findall(r"[a-z']+", row["text"].lower().replace("\u2019", "'")))
    for text in row["served_texts"]:
        wanted = {w for w in re.findall(r"[a-z']+", text.lower().replace("\u2019", "'")) if len(w) >= 4}
        if not wanted or len(wanted & said) / len(wanted) >= 0.3:
            return True
    return False
with_claims = [r for r in others if r["reply"] == "model" and r["served_texts"]]
silent = [r for r in with_claims if not told(r)]
lines.append(f"  Model replies with claims served: {len(with_claims)}; telling none of them: {len(silent)} ({share(len(silent), len(with_claims))}).")

trips = Counter()
for row in rows:
    if row["kind"] == "live-guard":
        found = re.search(r"tripped=(\S+) action=(\S+)", row["text"])
        if found:
            trips[found.group(1) + " " + found.group(2)] += 1
lines.append("Guard trips: " + (", ".join(f"{trip} {count}" for trip, count in sorted(trips.items())) or "none"))
lines.append(f"fallback(other): {by_source.get('fallback(other)', 0)}; ALIBI_LIVE error lines: "
             f"{sum(1 for r in rows if r['kind'] == 'live-error')}; degraded suspects: "
             f"{sum(1 for r in rows if r['kind'] == 'live-degraded')}.")

def seconds(group):
    return [float(r["seconds"]) for r in group if r["seconds"]]
everything = seconds(replies)
lines.append(f"Seconds, median: all replies {median(everything)}; admissions {median(seconds(admissions))}; "
             f"other replies {median(seconds(others))} (walkthrough {median(seconds([r for r in others if not r['kind'].startswith('probe-')]))}, "
             f"probes {median(seconds(probes))}); model replies {median(seconds([r for r in others if r['reply'] == 'model']))}. "
             f"Slowest {max(everything):.2f}." if everything else "Seconds: no replies.")

model = [r for r in others if r["reply"] == "model"]
labelled = Counter(r["label"] for r in model if r["label"])
if labels:
    lines.append(f"Labels on the {len(model)} model replies: " + (", ".join(f"{label} {count}" for label, count in sorted(labelled.items())) or "none")
                 + f"; not labelled {sum(1 for r in model if not r['label'])}.")
    stray = Counter(r["label"] for r in replies if r["label"] and r["reply"] != "model")
    if stray:
        lines.append("  Labels on other replies: " + ", ".join(f"{label} {count}" for label, count in sorted(stray.items())))
    for row in replies:
        if row["label"] and row["label"] != "fine":
            lines.append(f"  [{row['label']}] {row['id']} {row['suspect']} {row['kind']}: {row['text']}"
                         + (f"  ({row['note']})" if row.get("note") else ""))

text = "\n".join(lines)
print(text)
open(os.path.join(out, "summary.txt"), "w", encoding="utf-8").write(text + "\n")
sys.exit(1 if failed or not walks else 0)
PY
}

if [[ -n "$TABLES_ONLY" ]]; then
  [[ -d "$TABLES_ONLY" ]] || die "no directory at $TABLES_ONLY"
  tables "$TABLES_ONLY"
  exit $?
fi

[[ -n "$SIMULATOR" ]] || { echo "Pass --simulator UDID (or --tables DIR)" >&2; exit 2; }
for number in "$RUNS" "$TIMEOUT_MINUTES" "$SETTLE" "$MIN_FREE_GB"; do
  [[ "$number" =~ ^[0-9]+$ ]] || { echo "--runs, --timeout, --settle and --min-free-gb take whole numbers" >&2; exit 2; }
done
[[ "$RUNS" -gt 0 ]] || { echo "--runs must be at least 1" >&2; exit 2; }

free_gb() { df -g / | awk 'NR == 2 { print $4 }'; }
enough_disk() {
  local free
  free="$(free_gb)"
  echo "Free on the startup disk: ${free} GB"
  [[ "$free" -ge "$MIN_FREE_GB" ]] || die "under ${MIN_FREE_GB} GB free; not starting a run"
}

# ---------------------------------------------------------------------------
# The simulator: booted once for all the runs, so only the first session after boot is a cold one.
# ---------------------------------------------------------------------------
BOOTED_HERE=0
cleanup() {
  if [[ $BOOTED_HERE -eq 1 ]]; then
    xcrun simctl shutdown "$SIMULATOR" >/dev/null 2>&1 || true
    BOOTED_HERE=0
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

STATE="$(xcrun simctl list devices -j | python3 -c '
import json, sys
for devices in json.load(sys.stdin).get("devices", {}).values():
    for device in devices:
        if device.get("udid") == sys.argv[1]:
            print(device.get("state", ""))
' "$SIMULATOR")"
[[ -n "$STATE" ]] || die "no simulator has the UDID $SIMULATOR"
mkdir -p "$OUT"
enough_disk
if [[ "$STATE" != Booted ]]; then
  step "Boot the simulator and let it settle for $SETTLE s"
  xcrun simctl boot "$SIMULATOR"
  BOOTED_HERE=1
  xcrun simctl bootstatus "$SIMULATOR" -b >/dev/null
  sleep "$SETTLE"
fi

# ---------------------------------------------------------------------------
# The runs
# ---------------------------------------------------------------------------
WALK_ARGS=(--simulator "$SIMULATOR" --derived-data "$DERIVED" --timeout "$TIMEOUT_MINUTES")

# The build, and the cases when none were named: `-AlibiWalk list` through the walkthrough script, which
# builds and installs the app on the way. That "walkthrough" has no verdict, so its failure is expected.
step "Build, and the cases to play"
LIST_ARGS=("${WALK_ARGS[@]}" --scripted --cases list --out "$OUT/warm-up")
[[ $BUILD -eq 0 ]] && LIST_ARGS+=(--no-build)
scripts/device-walk.sh "${LIST_ARGS[@]}" >"$OUT/build.log" 2>&1 || true
[[ -f "$OUT/warm-up/list.log" ]] || { tail -20 "$OUT/build.log" >&2; die "the app could not be built or launched (see $OUT/build.log)"; }
if [[ -z "$CASES" ]]; then
  CASES="$(tr -d '\r' <"$OUT/warm-up/list.log" | sed -n 's/.*ALIBI_WALK cases //p' | head -1)"
  [[ -n "$CASES" ]] || { tail -20 "$OUT/build.log" >&2; die "the app did not list its cases (see $OUT/build.log)"; }
fi
echo "$CASES"
WALK_ARGS+=(--live --no-build --cases "$CASES")

if [[ $WARM_UP -eq 1 ]]; then
  step "Warm-up: ${CASES%%,*}, not counted"
  enough_disk
  scripts/device-walk.sh --simulator "$SIMULATOR" --live --no-build --derived-data "$DERIVED" \
    --timeout "$TIMEOUT_MINUTES" --cases "${CASES%%,*}" --out "$OUT/warm-up" || true
fi

RUN_FAILED=0
for run in $(seq 1 "$RUNS"); do
  step "Run $run of $RUNS"
  enough_disk
  args=("${WALK_ARGS[@]}" --out "$OUT/run-$run")
  # simctl hands SIMCTL_CHILD_* variables to the app it launches, without the prefix.
  if [[ $PROBES -eq 1 ]]; then
    SIMCTL_CHILD_ALIBI_WALK_PROBES=YES scripts/device-walk.sh "${args[@]}" || RUN_FAILED=1
  else
    scripts/device-walk.sh "${args[@]}" || RUN_FAILED=1
  fi
done

step "Tables"
TABLES_FAILED=0
tables "$OUT" || TABLES_FAILED=1
echo
echo "Wrote $OUT/replies.tsv, $OUT/transcripts.md and $OUT/summary.txt"
[[ $RUN_FAILED -eq 0 && $TABLES_FAILED -eq 0 ]]
