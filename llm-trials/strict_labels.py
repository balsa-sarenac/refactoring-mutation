"""A stricter label set for EM4 attempts: also unsafe when the refactoring silently overrides an inherited
public method.

The tests label (full suite plus manual review, as in score_relabel.py) calls an attempt safe when the
tests pass. A rename or an added parameter can give a class a method with the selector of a public method
it inherits; the class then answers that selector differently, which no test notices when no test sends
it to that class. The strict label is unsafe when the tests label is unsafe or when the engine's change
adds such a method:
- the class had no method of that selector, and a superclass has one, found in the image before the change;
- the inherited method is not itself added, changed or removed by the same change (a rename of a whole
  hierarchy keeps the classes consistent);
- the inherited method is not in a private protocol.

  python3 strict_labels.py prepare --export refazz-llm-graph-algorithms.jsonl --tasks t1/sample200.jsonl \\
                                   --out t1/overrides-in.json
  OVR_IN=t1/overrides-in.json OVR_OUT=t1/overrides-facts.json pharo --headless X.image st inherited_overrides.st
  python3 strict_labels.py label --export refazz-llm-graph-algorithms.jsonl --relabel t1/sample200-fullsuite.jsonl \\
                                 --facts t1/overrides-facts.json --out t1/sample200-strict.jsonl

The strict file has, per task, tests_label, strict_label and the silent overrides that decided it.
score_relabel.py and trial3_warned.py score read it with --strict.

The same check applies to the changes agents made in trial 3, so that a change made another way can be
judged by the same rule; give prepare the run files and label the facts with `agent`:

  python3 strict_labels.py prepare --runs code=t3w/code.jsonl --out t3w/overrides-in.json
  OVR_IN=t3w/overrides-in.json OVR_OUT=t3w/overrides-facts.json pharo --headless X.image st inherited_overrides.st
  python3 strict_labels.py agent --runs code=t3w/code.jsonl --facts t3w/overrides-facts.json \\
                                 --out t3w/agent-overrides.json

trial3_warned.py score reads that file with --agent-overrides.
"""

import argparse
import json
import re

from common import read_jsonl, write_jsonl
from trial3_image_tools import method_selector


def change_keys(change):
    """The method a recorded change touches, as 'Class>>selector'."""
    description = change.get("description") or ""
    if change.get("kind") == "ReAddMethodChange":
        match = re.match(r"!(.+?) methodsFor:", description)
        return match and f"{match.group(1)}>>{method_selector(change.get('new') or '')}"
    if change.get("kind") == "ReRemoveMethodChange":
        match = re.match(r"(.+?) removeSelector: #(\S+)", description)
        return match and f"{match.group(1)}>>{match.group(2)}"
    return None


def load_export(path, ids):
    records = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            r = json.loads(line)
            if r["id"] in ids:
                records[r["id"]] = r
    return records


def agent_added(run):
    """The methods an agent's trial 3 change added, from its source diff, as [class, selector] pairs."""
    return [key.split(">>", 1) for key in re.findall(r"^--- /dev/null\n\+\+\+ b/(\S+>>\S+)$", run.get("diff") or "", re.M)]


def runs_of(specs):
    for spec in specs or []:
        name, path = spec.split("=", 1)
        for r in read_jsonl(path):
            yield f"{name}/{r['id']}", r


def cmd_prepare(args):
    items = [{"id": key, "added": agent_added(r)} for key, r in runs_of(args.runs) if r.get("diff")]
    if args.tasks:
        if not args.export:
            raise SystemExit("--tasks needs --export")
        items += engine_items(args)
    with open(args.out, "w") as f:
        json.dump(items, f, indent=1)
    print(f"{len(items)} tasks written to {args.out}")


def cmd_agent(args):
    facts = json.load(open(args.facts))
    found = {}
    for key, r in runs_of(args.runs):
        touched = set(r.get("changed_methods") or {})
        overrides = [f for f in facts.get(key, [])
                     if f["inherits_from"] not in touched and not f["protocol"].lower().startswith("private")]
        if overrides:
            found[key] = overrides
    with open(args.out, "w") as f:
        json.dump(found, f, indent=1)
    print(f"{len(found)} agent changes silently override an inherited method, written to {args.out}:")
    for key, overrides in sorted(found.items()):
        print(f"  {key:36} overrides {', '.join(sorted({o['inherits_from'] for o in overrides}))} "
              f"in {', '.join(sorted({o['class'] for o in overrides}))}")


def engine_items(args):
    ids = {t["id"] for path in args.tasks for t in read_jsonl(path)}
    records = load_export(args.export, ids)
    items = []
    for i in sorted(records):
        added = []
        for c in records[i].get("changes") or []:
            key = change_keys(c)
            if c.get("kind") == "ReAddMethodChange" and key:
                added.append(key.split(">>", 1))
        items.append({"id": i, "added": added})
    return items


def silent_overrides(record, facts):
    touched = {change_keys(c) for c in record.get("changes") or []}
    return [f for f in facts
            if f["inherits_from"] not in touched and not f["protocol"].lower().startswith("private")]


def cmd_label(args):
    relabel = {r["id"]: r for r in read_jsonl(args.relabel)}
    facts = json.load(open(args.facts))
    records = load_export(args.export, set(relabel))
    out, changed = [], []
    for i, r in sorted(relabel.items()):
        tests_label = "unsafe" if r.get("manual_unsafe") else r["new_label"]
        overrides = silent_overrides(records[i], facts.get(i, [])) if i in records else []
        strict_label = "unsafe" if tests_label == "unsafe" or overrides else "safe"
        out.append({"id": i, "refactoring": r.get("refactoring"), "tests_label": tests_label,
                    "strict_label": strict_label, "silent_overrides": overrides})
        if strict_label != tests_label:
            changed.append(out[-1])
    write_jsonl(args.out, out)
    print(f"{len(out)} tasks written to {args.out}; {len(changed)} are safe by the tests and unsafe strictly:")
    for t in changed:
        inherited = sorted({o["inherits_from"] for o in t["silent_overrides"]})
        classes = sorted({o["class"] for o in t["silent_overrides"]})
        print(f"  {t['id']:24} {t['refactoring']:15} overrides {', '.join(inherited)} in {', '.join(classes)}")


def strict_labels(path):
    return {r["id"]: r["strict_label"] for r in read_jsonl(path)}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("prepare")
    p.add_argument("--export", help="the export, for --tasks")
    p.add_argument("--tasks", nargs="+", help="tasks files whose engine changes get facts")
    p.add_argument("--runs", nargs="+", help="name=path of trial 3 run files whose agent changes get facts")
    p.add_argument("--out", required=True)
    ag = sub.add_parser("agent")
    ag.add_argument("--runs", nargs="+", required=True, help="name=path, as given to prepare")
    ag.add_argument("--facts", required=True, help="output of inherited_overrides.st")
    ag.add_argument("--out", required=True)
    lb = sub.add_parser("label")
    lb.add_argument("--export", required=True)
    lb.add_argument("--relabel", required=True, help="the trial 1 relabel file")
    lb.add_argument("--facts", required=True, help="output of inherited_overrides.st")
    lb.add_argument("--out", required=True)
    args = ap.parse_args()
    {"prepare": cmd_prepare, "label": cmd_label, "agent": cmd_agent}[args.cmd](args)


if __name__ == "__main__":
    main()
