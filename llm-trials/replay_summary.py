#!/usr/bin/env python3
"""Per-strategy table of an export and its replay_failures.py output: attempts per mode, how many failed
tests in the exporting image, and how many of the replayed ones still fail in a fresh image. A test that
failed when the unchanged image was replayed is not counted.

    python3 replay_summary.py --replay replay.jsonl 'xml/run*/*.jsonl'
"""

import argparse
import collections
import glob
import json

from underexercised import SHORT


def read(path):
    for line in open(path):
        try:
            yield json.loads(line)
        except ValueError:
            pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("exports", nargs="+")
    ap.add_argument("--replay", required=True)
    args = ap.parse_args()

    replays = {r["id"]: r for r in read(args.replay)}
    rows = collections.defaultdict(collections.Counter)
    for path in sorted(p for g in args.exports for p in glob.glob(g)):
        for r in read(path):
            c = rows[(SHORT.get(r["refactoring"], r["refactoring"]), r["strategy"].replace("Strategy", ""))]
            mode = r["mode"]
            c["n"] += 1
            c[mode] += 1
            if r["outcome"] == "tests_failed":
                c["failed" + mode] += 1
            rep = replays.get(r["id"])
            if rep and rep["replay"].get("outcome") in ("tests_passed", "tests_failed"):
                c["replayed" + mode] += 1
                baseline = set(rep.get("baseline_failing") or [])
                if set(rep["replay"].get("failing_tests") or []) - baseline:
                    c["still" + mode] += 1
    print("| refactoring | strategy | attempts | EM1/EM2/EM3/EM4 | EM1 failed: still failing of replayed | EM2 failed: still failing of replayed |")
    print("|---|---|---|---|---|---|")
    for k in sorted(rows):
        c = rows[k]
        print(f"| {k[0]} | {k[1]} | {c['n']} | {c['EM1']}/{c['EM2']}/{c['EM3']}/{c['EM4']} "
              f"| {c['failedEM1']}: {c['stillEM1']} of {c['replayedEM1']} | {c['failedEM2']}: {c['stillEM2']} of {c['replayedEM2']} |")


if __name__ == "__main__":
    main()
