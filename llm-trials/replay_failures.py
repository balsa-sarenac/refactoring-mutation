#!/usr/bin/env python3
"""Replay exported attempts whose tests failed, each in a fresh copy of the image, to tell engine defects
from failures caused by state an earlier attempt left in the exporting image.

At most --cap attempts per (refactoring, strategy, mode) are replayed, sampled with a fixed seed. Results are
appended to the output file, one line per attempt, so an interrupted run resumes where it stopped. The image
is replayed once with no changes first; tests that fail there fail on every line.

    TEST_PACKAGES=XML-Parser-Tests python3 replay_failures.py --image c.image --out replay.jsonl 'xml/run*/*.jsonl'

--vm can be a wrapper that caps memory, for example
    exec systemd-run --user --scope -q -p MemoryMax=2G -p MemorySwapMax=0 pharo "$@"
"""

import argparse
import collections
import glob
import json
import os
import random
import subprocess
from concurrent.futures import ThreadPoolExecutor

from trial2_text_edit import replay_engine


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("exports", nargs="+", help="export files or globs")
    ap.add_argument("--image", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--vm", default="pharo")
    ap.add_argument("--cap", type=int, default=12)
    ap.add_argument("--workers", type=int, default=1)
    ap.add_argument("--timeout", type=int, default=900)
    args = ap.parse_args()

    groups = collections.defaultdict(list)
    for path in sorted(p for g in args.exports for p in glob.glob(g)):
        for line in open(path):
            try:
                r = json.loads(line)
            except ValueError:
                continue
            if r.get("outcome") == "tests_failed":
                groups[(r["refactoring"], r["strategy"], r["mode"])].append(r)
    rnd = random.Random(1)
    todo = []
    for _, rs in sorted(groups.items()):
        todo += rs if len(rs) <= args.cap else rnd.sample(rs, args.cap)
    if os.path.exists(args.out):
        done = {json.loads(line)["id"] for line in open(args.out)}
        todo = [r for r in todo if r["id"] not in done]
    print(len(todo), "to replay", flush=True)
    base = replay_engine([], args.image, args.vm, args.timeout)
    print("baseline", base.get("outcome"), base.get("failing_tests"), flush=True)

    def one(r):
        try:
            res = replay_engine(r["changes"], args.image, args.vm, args.timeout)
        except subprocess.TimeoutExpired as e:
            res = {"outcome": "timed_out", "error": str(e)[:300]}
        except Exception as e:
            res = {"outcome": "replay_error", "error": str(e)[:300]}
        return {"id": r["id"], "refactoring": r["refactoring"], "strategy": r["strategy"], "mode": r["mode"],
                "export_failing": r.get("failing_tests"), "baseline_failing": base.get("failing_tests"),
                "replay": res}

    with open(args.out, "a") as f, ThreadPoolExecutor(args.workers) as ex:
        for res in ex.map(one, todo):
            f.write(json.dumps(res) + "\n")
            f.flush()
    print("REPLAY_DONE", flush=True)


if __name__ == "__main__":
    main()
