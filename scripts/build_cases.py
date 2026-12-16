#!/usr/bin/env python3
"""Build the bundled case files from content/cases/*.py.

    scripts/build_cases.py            lint every case, then write
                                      Alibi/Resources/Cases/<id>.json and
                                      Alibi/Resources/Walkthroughs/<id>-walkthrough.json
    scripts/build_cases.py --check    lint, and fail if any written file is missing or stale
    scripts/build_cases.py --report   print each case's measured difficulty row

Walkthrough files carry a suffix because XcodeGen copies resources into the bundle root, where
two files named <id>.json would collide. Exit status 1 on any lint error or stale file.
"""

import argparse
import importlib.util
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "content"
CASES_OUT = ROOT / "Alibi/Resources/Cases"
WALKS_OUT = ROOT / "Alibi/Resources/Walkthroughs"

sys.path.insert(0, str(CONTENT))
sys.dont_write_bytecode = True
import caselib  # noqa: E402


def load(path):
    spec = importlib.util.spec_from_file_location(f"case_{path.stem.replace('-', '_')}", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    built = getattr(module, "CASE", None)
    if built is None:
        raise SystemExit(f"{path}: module defines no CASE")
    if built["case"]["id"] != path.stem:
        raise SystemExit(f"{path}: case id {built['case']['id']!r} does not match the file name")
    return built


def dump(value):
    return json.dumps(value, indent=2, ensure_ascii=False) + "\n"


def outputs(built):
    cid = built["case"]["id"]
    return {
        CASES_OUT / f"{cid}.json": dump(built["case"]),
        WALKS_OUT / f"{cid}-walkthrough.json": dump(built["walkthrough"]),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if a generated file is stale")
    parser.add_argument("--report", action="store_true", help="print measured difficulty rows")
    args = parser.parse_args()

    modules = sorted((CONTENT / "cases").glob("*.py"))
    if not modules:
        raise SystemExit("no case modules in content/cases")
    failed = False
    expected_files = set()
    orders = {}
    for path in modules:
        built = load(path)
        cid = built["case"]["id"]
        order = built["case"]["meta"]["order"]
        if order in orders:
            print(f"{cid}: meta.order {order} is also used by {orders[order]}")
            failed = True
        orders[order] = cid
        errors = caselib.lint(built)
        for e in errors:
            print(f"{cid}: {e}")
        failed |= bool(errors)
        if args.report and not errors:
            m = caselib.measure(built["case"])
            row = ", ".join(f"{k}={v}" for k, v in m.items())
            print(f"{cid}: {row}; concealed={len(built['walkthrough']['staging']['concealed'])}")
        for out, text in outputs(built).items():
            expected_files.add(out)
            if args.check:
                if not out.exists() or out.read_text() != text:
                    print(f"stale: {out.relative_to(ROOT)} (run scripts/build_cases.py)")
                    failed = True
            elif not errors:
                out.parent.mkdir(parents=True, exist_ok=True)
                if not out.exists() or out.read_text() != text:
                    out.write_text(text)
                    print(f"wrote {out.relative_to(ROOT)}")
    # Generated files with no module behind them.
    for folder, pattern in ((CASES_OUT, "*.json"), (WALKS_OUT, "*-walkthrough.json")):
        for extra in sorted(set(folder.glob(pattern)) - expected_files):
            print(f"orphan: {extra.relative_to(ROOT)} has no module in content/cases")
            failed = True
    if failed:
        sys.exit(1)
    if args.check:
        print(f"ok: {len(modules)} cases lint clean and are up to date")


if __name__ == "__main__":
    main()
