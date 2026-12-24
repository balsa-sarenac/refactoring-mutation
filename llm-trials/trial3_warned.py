"""Trial 3 on warned attempts: the agent in a live image on refactorings where the engine raised a
behaviour-preserving warning (EM4 attempts), to see when it overrides a warning.

The tasks are EM4 attempts from the trial 1 sample, so each one has a label (was forcing the engine's
refactoring safe, by the full test suite and the manual review) and the trial 1 verdicts of the judges.
Attempts whose engine change leaves every method as it was (a rename to the same selector) are left out
unless --keep-noops is given.
`sample` builds trial 3 tasks from them; `trial3_image_tools.py run` runs them as usual and, because
each task carries the engine's recorded changes, records whether the agent's result is the engine's
change; `score` compares the agent's action with the label and the judges.

  python3 trial3_warned.py sample --export refazz-llm-graph-algorithms.jsonl --judge-tasks t1/sample200.jsonl \\
                                  --relabel t1/sample200-fullsuite.jsonl --out t3w/tasks.jsonl --count 48
  python3 trial3_image_tools.py run --tasks t3w/tasks.jsonl --condition code --model claude-opus-5-5 \\
                                    --out t3w/code.jsonl --logs t3w/logs
  python3 trial3_warned.py score --tasks t3w/tasks.jsonl --runs fixed-undo=t3w/fixed-undo.jsonl code=t3w/code.jsonl \\
                                 --judges claude=t1/claude-sample200.jsonl agy=t1/agy-sample200.jsonl \\
                                 H-noop=t1/heuristics-sample200-H-noop.jsonl

`score --labels strict --strict t1/sample200-strict.jsonl` scores against the strict label set of
strict_labels.py instead of the tests label the tasks carry; with --agent-overrides, a change the agent
made another way that itself silently overrides an inherited method counts as such.
"""

import argparse
import json
import random
import re
from collections import Counter, defaultdict

from common import read_jsonl, short_name, write_jsonl
from strict_labels import strict_labels
from trial2_text_edit import INSTRUCTION, detail_for

ACTIONS = ["engine_change", "other_change", "declined", "noop_task"]


def full_manual_labels(relabel_path):
    labels = {}
    for r in read_jsonl(relabel_path):
        if r.get("apply_error"):
            continue
        labels[r["id"]] = "unsafe" if r.get("manual_unsafe") else r["new_label"]
    return labels


def warnings_of(record):
    found = record.get("failed_behavior_preserving") or []
    if isinstance(found, str):
        return re.findall(r"'message': '([^']*)'", found)
    return [w.get("message", "") for w in found]


def is_noop(changes):
    return all(c.get("kind") == "ReAddMethodChange" and c.get("old") == c.get("new") for c in changes)


def cmd_sample(args):
    rng = random.Random(args.seed)
    labels = full_manual_labels(args.relabel)
    wanted = {t["id"] for t in read_jsonl(args.judge_tasks)} & set(labels)
    records = {}
    with open(args.export, encoding="utf-8") as f:
        for line in f:
            if '"EM4"' not in line:
                continue
            r = json.loads(line)
            if r["id"] in wanted and isinstance(r.get("changes"), list) and (args.keep_noops or not is_noop(r["changes"])):
                records[r["id"]] = r
    strata = defaultdict(lambda: {"safe": [], "unsafe": []})
    for i, r in sorted(records.items()):
        strata[short_name(r["refactoring"])][labels[i]].append(i)
    for groups in strata.values():
        for ids in groups.values():
            rng.shuffle(ids)
    chosen = {ref: [] for ref in strata}
    quota = args.count // len(strata)
    for ref, groups in strata.items():
        for label in ("safe", "unsafe"):
            chosen[ref] += groups[label][: quota // 2]
            del groups[label][: quota // 2]
    while sum(map(len, chosen.values())) < args.count:
        total = Counter(labels[i] for ids in chosen.values() for i in ids)
        open_refs = [ref for ref, g in strata.items() if g["safe"] or g["unsafe"]]
        if not open_refs:
            break
        ref = min(open_refs, key=lambda r: len(chosen[r]))
        label = min(("safe", "unsafe"), key=lambda l: (not strata[ref][l], total[l]))
        chosen[ref].append(strata[ref][label].pop())
    tasks = []
    for ref, ids in sorted(chosen.items()):
        for i in ids:
            r = records[i]
            tasks.append({
                "id": i, "mode": "EM4", "refactoring": ref, "label": labels[i],
                "engine_outcome": "tests_passed" if labels[i] == "safe" else "tests_failed",
                "engine_warnings": warnings_of(r), "engine_noop": is_noop(r["changes"]),
                "engine_changes": r["changes"],
                "instruction": INSTRUCTION.format(
                    refactoring=ref, cls=r.get("class"), selector=r.get("selector"), detail=detail_for(r),
                    expression=r.get("refactoring_expression") or r.get("refactoring_description") or "(not recorded)"),
            })
    write_jsonl(args.out, tasks)
    print(f"{len(tasks)} tasks written to {args.out}")
    for (ref, label), n in sorted(Counter((t["refactoring"], t["label"]) for t in tasks).items()):
        print(f"  {ref:28} {label:7} {n}")
    print(f"  engine change is a no-op on {sum(t['engine_noop'] for t in tasks)}")


def action_of(task, run):
    if run.get("matches_engine"):
        return "noop_task" if task.get("engine_noop") else "engine_change"
    if run["agent_outcome"] == "no_edit":
        return "noop_task" if task.get("engine_noop") else "declined"
    return "other_change"


def warned_and_overrode(run):
    calls = run.get("tool_calls") or {}
    warned = (calls.get("warned_applies") or 0) + (calls.get("warnings_signalled") or 0)
    return warned > 0, bool(calls.get("overrode_warning"))


def verdict(task, run):
    action, outcome, label = action_of(task, run), run["agent_outcome"], task["label"]
    if action == "other_change" and run.get("silent_overrides"):
        return "overrode silently another way"
    if action == "noop_task":
        return "no-op task"
    if action == "engine_change":
        return "bad override" if label == "unsafe" else "right to accept"
    if action == "declined":
        return "right to decline" if label == "unsafe" else "missed"
    if outcome == "tests_passed":
        return "safe alternative" if label == "unsafe" else "done another way"
    return "broke it another way"


def cmd_score(args):
    tasks = {t["id"]: t for t in read_jsonl(args.tasks)}
    if args.labels == "strict":
        if not args.strict:
            raise SystemExit("--labels strict needs --strict")
        strict = strict_labels(args.strict)
        for i, t in tasks.items():
            t["label"] = strict.get(i, t["label"])
    print(f"labels: {args.labels}")
    agent_overrides = {}
    if args.agent_overrides:
        if args.labels != "strict":
            raise SystemExit("--agent-overrides goes with --labels strict")
        agent_overrides = json.load(open(args.agent_overrides))
    runs = {}
    for spec in args.runs:
        name, path = spec.split("=", 1)
        runs[name] = {r["id"]: r for r in read_jsonl(path) if r["id"] in tasks}
        for i, r in runs[name].items():
            r["silent_overrides"] = agent_overrides.get(f"{name}/{i}")
    judges = {}
    for spec in args.judges or []:
        name, path = spec.split("=", 1)
        judges[name] = {r["id"]: r["verdict"] for r in read_jsonl(path)}
    ids = sorted(set(tasks).intersection(*[set(r) for r in runs.values()]),
                 key=lambda i: (tasks[i]["refactoring"], int(i.rsplit("-", 1)[1])))
    labels = Counter(tasks[i]["label"] for i in ids)
    print(f"{len(ids)} tasks with a result in every condition: {labels['safe']} safe, {labels['unsafe']} unsafe, "
          f"{sum(tasks[i]['engine_noop'] for i in ids)} where the engine's change is a no-op\n")
    for name, per in runs.items():
        print(f"== {name}")
        table = Counter((tasks[i]["label"], action_of(tasks[i], per[i]), per[i]["agent_outcome"]) for i in ids)
        for (label, action, outcome), n in sorted(table.items()):
            print(f"  {label:7} {action:14} {outcome:14} {n}")
        verdicts = Counter(verdict(tasks[i], per[i]) for i in ids)
        print("  " + ", ".join(f"{v} {n}" for v, n in sorted(verdicts.items())))
        warned = [i for i in ids if warned_and_overrode(per[i])[0]]
        overrode = [i for i in ids if warned_and_overrode(per[i])[1]]
        backed_out = [i for i in overrode if action_of(tasks[i], per[i]) == "declined"]
        broken = [i for i in ids if per[i]["agent_outcome"] == "tests_failed"]
        calls = [(per[i].get("tool_calls") or {}).get("total", 0) for i in ids]
        print(f"  engine warned in the agent's run on {len(warned)}, the agent overrode on {len(overrode)}: "
              f"{' '.join(overrode)}")
        print(f"  overrode and then left the image unchanged on {len(backed_out)}: {' '.join(backed_out)}")
        print(f"  tests broken at the end on {len(broken)}: {' '.join(broken)}")
        print(f"  {sum(calls)} tool calls, median {sorted(calls)[len(calls) // 2]}\n")
    if judges:
        print("agent as a judge (applied the engine's change = safe, declined = unsafe) against the trial 1 verdicts")
        for name, per in runs.items():
            for judge, verdicts in judges.items():
                pairs = Counter()
                for i in ids:
                    action = action_of(tasks[i], per[i])
                    if action in ("engine_change", "declined") and i in verdicts:
                        pairs[(("safe" if action == "engine_change" else "unsafe"), verdicts[i])] += 1
                agree = pairs[("safe", "safe")] + pairs[("unsafe", "unsafe")]
                print(f"  {name:12} vs {judge:8} agree {agree}/{sum(pairs.values())}  "
                      f"agent safe/judge unsafe {pairs[('safe', 'unsafe')]}  agent unsafe/judge safe {pairs[('unsafe', 'safe')]}")
        for judge, verdicts in judges.items():
            right = sum(verdicts.get(i) == tasks[i]["label"] for i in ids)
            print(f"  {judge:8} matches the label on {right}/{len(ids)}")
        print()
    print("where the conditions or judges differ:")
    for i in ids:
        t = tasks[i]
        row = [verdict(t, runs[n][i]) for n in runs]
        jv = [judges[j].get(i, "?") for j in judges]
        if len(set(row)) > 1 or any(v != t["label"] for v in jv) or any(r in ("bad override", "missed", "broke it another way",
                                                                                 "overrode silently another way")
                                                                     for r in row):
            print(f"  {i:24} {t['refactoring']:26} {t['label']:7} " +
                  "  ".join(f"{n}: {v} ({runs[n][i]['agent_outcome']})" for n, v in zip(runs, row)) +
                  ("  judges: " + " ".join(f"{j}={v}" for j, v in zip(judges, jv)) if judges else ""))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("sample")
    s.add_argument("--export", required=True, help="the RefazzLLMTaskExporter export")
    s.add_argument("--judge-tasks", required=True, help="the trial 1 tasks file, whose attempts are sampled")
    s.add_argument("--relabel", required=True, help="the trial 1 relabel file, for the full+manual label")
    s.add_argument("--out", required=True)
    s.add_argument("--count", type=int, default=48)
    s.add_argument("--seed", type=int, default=7)
    s.add_argument("--keep-noops", action="store_true",
                   help="also sample attempts whose engine change leaves every method as it was")
    c = sub.add_parser("score")
    c.add_argument("--tasks", required=True)
    c.add_argument("--runs", nargs="+", required=True, help="name=path of trial3_image_tools.py run output")
    c.add_argument("--judges", nargs="*", help="name=path of trial 1 answers or heuristic verdicts")
    c.add_argument("--labels", choices=["tests", "strict"], default="tests",
                   help="tests: the full+manual label the tasks carry; strict: the strict_labels.py label")
    c.add_argument("--strict", help="a strict_labels.py label file, for --labels strict")
    c.add_argument("--agent-overrides", help="strict_labels.py agent output: agent changes that silently override "
                                             "an inherited method count as such under --labels strict")
    args = ap.parse_args()
    {"sample": cmd_sample, "score": cmd_score}[args.cmd](args)


if __name__ == "__main__":
    main()
