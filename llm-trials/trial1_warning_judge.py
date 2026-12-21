"""Trial 1: can an LLM tell which behaviour-preserving warnings are real?

Input: the EM4 attempts exported by RefazzLLMTaskExporter. Each one is a refactoring that the
engine warned about and that Refazz then forced through. The project tests give the label:
tests_failed or did_not_complete means the warning was justified; tests_passed means no behaviour
change was observed (a weaker label, since the tests cover only part of the behaviour).

  python3 trial1_warning_judge.py tasks  --export refazz-llm-graph-algorithms.jsonl --out t1/tasks.jsonl
  python3 trial1_warning_judge.py run    --tasks t1/tasks.jsonl --backend claude --model claude-opus-5-5 --out t1/answers-claude.jsonl
  python3 trial1_warning_judge.py score  --tasks t1/tasks.jsonl --answers t1/answers-claude.jsonl
"""

import argparse
import random
from collections import Counter, defaultdict

from common import UNSAFE_OUTCOMES, append_jsonl, call_model, extract_json, read_jsonl, short_name, write_jsonl

PROMPT = """You are reviewing an automated refactoring in Pharo (Smalltalk) before it is applied.
The refactoring engine checked its behaviour-preserving preconditions and raised the warnings below.
Pharo is dynamically typed, so some checks are approximations (for example, senders are found by
selector name only). Decide whether applying this refactoring would change the program's behaviour.

Refactoring: {refactoring}
Engine expression: {expression}
Class: {cls}
Method: {selector}

Method source before the refactoring:
```
{method_source}
```
{node_part}
Warnings raised by the engine:
{warnings}

Changes the engine would make:
{changes}

Answer with one JSON object and nothing after it:
{{"verdict": "safe" or "unsafe", "confidence": a number from 0 to 1, "reason": "one sentence"}}
"""


def format_warnings(conditions):
    if not conditions:
        return "(the engine raised a warning but did not keep its description)"
    lines = []
    for c in conditions:
        violators = ", ".join(c.get("violators") or [])
        line = f"- {c.get('message') or c.get('condition')}"
        if violators:
            line += f" (violators: {violators})"
        lines.append(line)
    return "\n".join(lines)


def format_changes(changes, limit=6000):
    if not changes:
        return "(not recorded)"
    parts = []
    for ch in changes:
        part = f"- {ch.get('description') or ch.get('kind')}"
        if ch.get("new"):
            part += f"\n  new source:\n```\n{ch['new']}\n```"
        parts.append(part)
    text = "\n".join(parts)
    return text if len(text) <= limit else text[:limit] + "\n(truncated)"


# Pharo 15 warns on a rename that shadows an instance variable, where Pharo 13 rejected it,
# so these tasks have no Pharo 13 counterpart.
DEFAULT_EXCLUDED_REFACTORINGS = ("Rename Argument Or Temporary",)


def stratified_sample(tasks, limit, seed):
    """Equal numbers per (refactoring, label) cell where possible, leftovers from the largest cells."""
    rng = random.Random(seed)
    cells = defaultdict(list)
    for t in tasks:
        cells[(t["refactoring"], t["label"])].append(t)
    for key in sorted(cells):
        rng.shuffle(cells[key])
    if not limit or limit >= len(tasks):
        return [t for key in sorted(cells) for t in cells[key]]
    share = limit // len(cells)
    taken = {key: min(share, len(cells[key])) for key in cells}
    left = limit - sum(taken.values())
    while left > 0:
        key = max(sorted(cells), key=lambda k: len(cells[k]) - taken[k])
        if len(cells[key]) == taken[key]:
            break
        taken[key] += 1
        left -= 1
    sample = [t for key in sorted(cells) for t in cells[key][: taken[key]]]
    rng.shuffle(sample)
    return sample


def cmd_tasks(args):
    records = [r for r in read_jsonl(args.export) if r.get("mode") == "EM4"]
    tasks = []
    for r in records:
        node = r.get("node_source")
        node_part = f"\nCode the refactoring applies to:\n```\n{node}\n```\n" if node else ""
        prompt = PROMPT.format(
            refactoring=short_name(r.get("refactoring")),
            expression=r.get("refactoring_expression") or r.get("refactoring_description") or "(not recorded)",
            cls=r.get("class"),
            selector=r.get("selector"),
            method_source=r.get("method_source") or "(not recorded)",
            node_part=node_part,
            warnings=format_warnings(r.get("failed_behavior_preserving")),
            changes=format_changes(r.get("changes")),
        )
        tasks.append({
            "id": r["id"],
            "refactoring": short_name(r.get("refactoring")),
            "outcome": r["outcome"],
            "label": "unsafe" if r["outcome"] in UNSAFE_OUTCOMES else "safe",
            "prompt": prompt,
        })
    if args.stratify:
        excluded = set(DEFAULT_EXCLUDED_REFACTORINGS) - set(args.include_refactoring)
        tasks = [t for t in tasks if t["refactoring"] not in excluded]
        tasks = stratified_sample(tasks, args.limit, args.seed)
    elif args.limit and len(tasks) > args.limit:
        random.Random(args.seed).shuffle(tasks)
        tasks = tasks[: args.limit]
    write_jsonl(args.out, tasks)
    counts = Counter((t["refactoring"], t["label"]) for t in tasks)
    print(f"{len(tasks)} tasks written to {args.out}")
    for (ref, label), n in sorted(counts.items()):
        print(f"  {ref:28} {label:7} {n}")


def cmd_run(args):
    tasks = read_jsonl(args.tasks)
    done = set()
    try:
        done = {a["id"] for a in read_jsonl(args.out)}
    except FileNotFoundError:
        pass
    for i, t in enumerate(tasks, 1):
        if t["id"] in done:
            continue
        try:
            answer = call_model(t["prompt"], args.backend, args.model)
        except Exception as e:  # keep going, record the failure
            answer = {"text": "", "error": repr(e)}
        parsed = extract_json(answer.get("text", "")) or {}
        verdict = str(parsed.get("verdict", "")).lower()
        append_jsonl(args.out, {
            "id": t["id"],
            "backend": args.backend,
            "model": args.model,
            "verdict": verdict if verdict in ("safe", "unsafe") else "invalid",
            "confidence": parsed.get("confidence"),
            "reason": parsed.get("reason"),
            "answer": answer,
        })
        print(f"[{i}/{len(tasks)}] {t['id']} -> {verdict or 'invalid'}")


def metrics(pairs):
    """pairs: list of (label, prediction), positive class = unsafe."""
    tp = sum(1 for l, p in pairs if l == "unsafe" and p == "unsafe")
    fp = sum(1 for l, p in pairs if l == "safe" and p == "unsafe")
    fn = sum(1 for l, p in pairs if l == "unsafe" and p != "unsafe")
    tn = sum(1 for l, p in pairs if l == "safe" and p != "unsafe")
    n = len(pairs) or 1
    precision = tp / (tp + fp) if tp + fp else 0.0
    recall = tp / (tp + fn) if tp + fn else 0.0
    f1 = 2 * precision * recall / (precision + recall) if precision + recall else 0.0
    return {"n": len(pairs), "accuracy": (tp + tn) / n, "precision_unsafe": precision,
            "recall_unsafe": recall, "f1_unsafe": f1, "tp": tp, "fp": fp, "fn": fn, "tn": tn}


def bootstrap_accuracy(pairs, rounds=2000, seed=1):
    rng = random.Random(seed)
    values = []
    for _ in range(rounds):
        sample = [rng.choice(pairs) for _ in pairs]
        values.append(sum(1 for l, p in sample if l == p) / len(sample))
    values.sort()
    return values[int(0.025 * rounds)], values[int(0.975 * rounds)]


def cmd_score(args):
    tasks = {t["id"]: t for t in read_jsonl(args.tasks)}
    answers = [a for a in read_jsonl(args.answers) if a["id"] in tasks]
    pairs = [(tasks[a["id"]]["label"], a["verdict"]) for a in answers]
    invalid = sum(1 for _, p in pairs if p == "invalid")
    print(f"{len(pairs)} answers, {invalid} invalid (counted as 'safe')")

    def show(name, m):
        print(f"{name:30} n={m['n']:4}  acc={m['accuracy']:.2f}  P(unsafe)={m['precision_unsafe']:.2f}"
              f"  R(unsafe)={m['recall_unsafe']:.2f}  F1={m['f1_unsafe']:.2f}"
              f"  tp={m['tp']} fp={m['fp']} fn={m['fn']} tn={m['tn']}")

    show("model", metrics(pairs))
    if pairs:
        lo, hi = bootstrap_accuracy([(l, p if p != "invalid" else "safe") for l, p in pairs])
        print(f"{'':22} accuracy 95% CI {lo:.2f} to {hi:.2f}")
    show("always reject", metrics([(l, "unsafe") for l, _ in pairs]))
    show("always accept", metrics([(l, "safe") for l, _ in pairs]))
    by_ref = defaultdict(list)
    for a in answers:
        t = tasks[a["id"]]
        by_ref[t["refactoring"]].append((t["label"], a["verdict"]))
    print("\nby refactoring")
    for ref, ps in sorted(by_ref.items()):
        show(f"  {ref}", metrics(ps))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("tasks")
    t.add_argument("--export", required=True)
    t.add_argument("--out", required=True)
    t.add_argument("--limit", type=int, default=0, help="random sample size, 0 for all")
    t.add_argument("--seed", type=int, default=7)
    t.add_argument("--stratify", action="store_true",
                   help="sample --limit tasks evenly over (refactoring, label) cells, without Rename Argument Or Temporary")
    t.add_argument("--include-refactoring", action="append", default=[],
                   help="with --stratify, keep a refactoring excluded by default, e.g. 'Rename Argument Or Temporary'")
    r = sub.add_parser("run")
    r.add_argument("--tasks", required=True)
    r.add_argument("--backend", choices=["claude", "gemini", "agy", "anthropic", "google"], required=True)
    r.add_argument("--model", required=True)
    r.add_argument("--out", required=True)
    s = sub.add_parser("score")
    s.add_argument("--tasks", required=True)
    s.add_argument("--answers", required=True)
    args = ap.parse_args()
    {"tasks": cmd_tasks, "run": cmd_run, "score": cmd_score}[args.cmd](args)


if __name__ == "__main__":
    main()
