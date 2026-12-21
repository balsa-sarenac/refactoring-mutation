"""Non-LLM baselines for trial 1: decide from facts the engine could compute itself.

  prepare  write the input for heuristics_facts.st from the export and a tasks file
  answer   read the facts and write one answer file per rule, in the format of trial 1 answers

Rules, for Add Parameter and Rename Method, whose warnings say that the new selector is already
defined in the hierarchy:
  H-send          unsafe if the new selector is sent anywhere in the project, tests included
                  (senders by selector name, as the engine finds them)
  H-send-nontest  unsafe if it is sent outside the test classes
  H-reached       unsafe if a method that a new definition replaces or shadows is executed by the
                  project test suite
  H-noop          safe if no change alters any source (every added method has the source it
                  replaces and nothing is removed), else unsafe; for every refactoring
  H-noop-reached  safe if H-noop says safe, else H-reached
Fallback for the other refactorings (Composite Extract Method, Inline Method), whose warnings
name no selector to look up: trust the warning, so every such task is unsafe. Their scores are
therefore the "always reject" baseline for those refactorings.

    python3 heuristics_baseline.py prepare --export refazz-llm-graph-algorithms.jsonl \\
        --tasks t1/sample200.jsonl --out t1/heuristics-in.json
    HEUR_IN=t1/heuristics-in.json HEUR_OUT=t1/heuristics-facts.json \\
        HEUR_PACKAGES=AI-Algorithms-Graph,AI-Algorithms-Graph-Components,AI-Algorithms-Graph-Tests \\
        pharo --headless Refazz.image st heuristics_facts.st
    python3 heuristics_baseline.py answer --export refazz-llm-graph-algorithms.jsonl --tasks t1/sample200.jsonl --facts t1/heuristics-facts.json \\
        --out-prefix t1/heuristics-sample200
"""

import argparse
import json
import re

from common import append_jsonl, read_jsonl, short_name

SELECTOR_RULES = ("Add Parameter", "Rename Method")
RULES = ("H-send", "H-send-nontest", "H-reached", "H-noop", "H-noop-reached")


def defining_classes(record, selector):
    """Classes, as 'Foo' or 'Foo class', that the changes give a method named selector."""
    keyword = selector if ":" not in selector else selector.split(":")[0] + ":"
    classes = []
    for change in record.get("changes") or []:
        if change.get("kind") != "ReAddMethodChange":
            continue
        header = (change.get("description") or "").lstrip("!")
        cls = header.split(" methodsFor:")[0].strip()
        first_line = (change.get("new") or "").replace("\r", "\n").split("\n")[0].strip()
        if first_line.split(" ")[0] in (selector, keyword):
            classes.append(cls)
    return sorted(set(classes))


def is_noop(record):
    changes = record.get("changes") or []
    return bool(changes) and all(
        c.get("kind") == "ReAddMethodChange" and (c.get("old") or "") == (c.get("new") or "") for c in changes)


def new_selector(record):
    match = re.search(r"newSelector: #(\S+?)\. ", record.get("refactoring_expression") or "")
    return match.group(1) if match else None


def cmd_prepare(args):
    export = {r["id"]: r for r in read_jsonl(args.export)}
    items = []
    for t in read_jsonl(args.tasks):
        r = export[t["id"]]
        if short_name(r["refactoring"]) not in SELECTOR_RULES:
            continue
        sel = new_selector(r)
        items.append({"id": t["id"], "newSelector": sel, "defClasses": defining_classes(r, sel)})
    with open(args.out, "w") as f:
        json.dump(items, f, indent=1)
    print(f"{len(items)} tasks with a selector to look up written to {args.out}")


def verdicts(task, record, facts):
    if task["refactoring"] in SELECTOR_RULES:
        f = facts[task["id"]]
        v = {
            "H-send": "unsafe" if f["senders"] or f["test_senders"] else "safe",
            "H-send-nontest": "unsafe" if f["senders"] else "safe",
            "H-reached": "unsafe" if f["shadowed_executed"] else "safe",
        }
    else:
        v = {rule: "unsafe" for rule in ("H-send", "H-send-nontest", "H-reached")}
    v["H-noop"] = "safe" if is_noop(record) else "unsafe"
    v["H-noop-reached"] = "safe" if is_noop(record) else v["H-reached"]
    return v


def cmd_answer(args):
    export = {r["id"]: r for r in read_jsonl(args.export)}
    facts = json.load(open(args.facts))
    tasks = read_jsonl(args.tasks)
    for rule in RULES:
        path = f"{args.out_prefix}-{rule}.jsonl"
        open(path, "w").close()
        for t in tasks:
            v = verdicts(t, export[t["id"]], facts)[rule]
            append_jsonl(path, {"id": t["id"], "backend": "heuristic", "model": rule, "verdict": v,
                                "facts": facts.get(t["id"])})
        print(f"{rule}: {path}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("prepare")
    p.add_argument("--export", required=True)
    p.add_argument("--tasks", required=True)
    p.add_argument("--out", required=True)
    a = sub.add_parser("answer")
    a.add_argument("--export", required=True)
    a.add_argument("--tasks", required=True)
    a.add_argument("--facts", required=True)
    a.add_argument("--out-prefix", required=True)
    args = ap.parse_args()
    {"prepare": cmd_prepare, "answer": cmd_answer}[args.cmd](args)


if __name__ == "__main__":
    main()
