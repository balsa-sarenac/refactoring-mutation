"""Relabel trial 1 tasks by replaying the engine's recorded changes and running the whole test suite.

Refazz runs only the tests MuTalk selected. This replays each task's recorded changes in a throwaway copy
of PHARO_IMAGE with replay_engine_changes.st and runs every test in TEST_PACKAGES (without EXCLUDE_TESTS),
then writes the relabel file score_relabel.py reads. An attempt the engine did not complete, or whose
changes cannot be applied, is unsafe. manual_unsafe is left empty: there is no manual review here.

    PHARO_VM=... PHARO_IMAGE=art/a.image TEST_PACKAGES=Artefact-Core-Tests \\
        python3 trial1_relabel.py --tasks t1a/sample200.jsonl --export refazz-llm-artefact.jsonl \\
        --out t1a/sample200-fullsuite.jsonl --jobs 4
"""

import argparse
import os
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

from common import append_jsonl, read_jsonl
from trial2_text_edit import replay_engine


def relabel_one(task, record, image, vm, timeout):
    if record["outcome"] == "did_not_complete":
        result = {"outcome": "did_not_complete", "note": "the engine did not complete it"}
    else:
        result = replay_engine(record.get("changes") or [], image, vm, timeout)
    failing = result.get("failing_tests") or []
    return {"id": task["id"], "refactoring": task["refactoring"], "refazz_outcome": task["outcome"],
            "old_label": task["label"], "full_suite_outcome": result["outcome"],
            "new_label": "safe" if result["outcome"] == "tests_passed" else "unsafe",
            "failing_tests": failing, "apply_error": (result.get("apply_error") or "")[:300] or None,
            "manual_unsafe": None}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--tasks", required=True)
    p.add_argument("--export", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--jobs", type=int, default=2)
    p.add_argument("--test-timeout", type=int, default=1800)
    args = p.parse_args()
    vm, image = os.environ.get("PHARO_VM"), os.environ.get("PHARO_IMAGE")
    if not (vm and image):
        raise SystemExit("set PHARO_VM and PHARO_IMAGE (an image with the project at the same version loaded)")
    tasks = read_jsonl(args.tasks)
    ids = {t["id"] for t in tasks}
    export = {r["id"]: r for r in read_jsonl(args.export) if r["id"] in ids}
    try:
        done = {r["id"] for r in read_jsonl(args.out)}
    except FileNotFoundError:
        done = set()
    baseline = replay_engine([], image, vm, args.test_timeout)
    print(f"no changes: {baseline.get('outcome')} {baseline}", flush=True)
    if baseline["outcome"] != "tests_passed":
        raise SystemExit("the image does not pass its tests without changes; fix that first")
    todo = [t for t in tasks if t["id"] not in done]
    with ThreadPoolExecutor(args.jobs) as pool:
        futures = [(t, pool.submit(relabel_one, t, export[t["id"]], image, vm, args.test_timeout)) for t in todo]
        for n, (t, f) in enumerate(futures, 1):
            row = f.result()
            append_jsonl(args.out, row)
            print(f"[{n}/{len(todo)}] {t['id']} {t['refactoring']}: refazz {t['outcome']}, "
                  f"full suite {row['full_suite_outcome']}", flush=True)
    rows = [r for r in read_jsonl(args.out) if r["id"] in ids]
    print(Counter((r["refazz_outcome"], r["full_suite_outcome"]) for r in rows))


if __name__ == "__main__":
    main()
