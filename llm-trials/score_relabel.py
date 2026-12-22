"""Rescore trial 1 answers against relabelled tasks.

Refazz labels an EM4 attempt "safe" when the tests MuTalk selected still pass, and MuTalk selects
only the tests that ran the mutated method. A relabel file gives, per task, the outcome of the
whole project test suite after the refactoring, and optionally a manual verdict for changes the
suite does not catch. This script scores each answer file three ways:

  original      the label in the tasks file
  full_suite    unsafe when the full suite failed or the refactoring did not complete
  full+manual   full_suite, and also unsafe where the relabel file has manual_unsafe set
  strict        full+manual, and also unsafe where the refactoring silently overrides an inherited public
                method (given with --strict, a strict_labels.py label file)

Relabel file: JSON lines with id, new_label ("safe"/"unsafe") and manual_unsafe (null or a note).

    python3 score_relabel.py --tasks t1/sample200.jsonl --relabel t1/sample200-fullsuite.jsonl \\
        --answers agy=t1/agy-sample200.jsonl --answers claude=t1/claude-sample200.jsonl \\
        --strict t1/sample200-strict.jsonl --labels full+manual strict
"""

import argparse
from collections import defaultdict

from common import read_jsonl
from strict_labels import strict_labels
from trial1_warning_judge import bootstrap_accuracy, metrics


def label_sets(tasks, relabel, strict_path=None):
    original = {i: t["label"] for i, t in tasks.items()}
    full = {i: relabel[i]["new_label"] for i in tasks if i in relabel}
    manual = {i: ("unsafe" if relabel[i].get("manual_unsafe") else label) for i, label in full.items()}
    sets = {"original": original, "full_suite": full, "full+manual": manual}
    if strict_path:
        strict = strict_labels(strict_path)
        sets["strict"] = {i: strict.get(i, label) for i, label in manual.items()}
    return sets


def show(name, pairs):
    m = metrics(pairs)
    line = (f"{name:28} n={m['n']:4}  acc={m['accuracy']:.2f}  P(unsafe)={m['precision_unsafe']:.2f}"
            f"  R(unsafe)={m['recall_unsafe']:.2f}  F1={m['f1_unsafe']:.2f}"
            f"  tp={m['tp']} fp={m['fp']} fn={m['fn']} tn={m['tn']}")
    if pairs and not name.startswith("  "):
        lo, hi = bootstrap_accuracy([(l, p if p != "invalid" else "safe") for l, p in pairs])
        line += f"  acc95%=[{lo:.2f},{hi:.2f}]"
    print(line)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tasks", required=True)
    ap.add_argument("--relabel", required=True)
    ap.add_argument("--answers", action="append", required=True, help="name=path, repeatable")
    ap.add_argument("--by-refactoring", action="store_true")
    ap.add_argument("--strict", help="a strict_labels.py label file, for the strict label set")
    ap.add_argument("--labels", nargs="+", choices=["original", "full_suite", "full+manual", "strict"],
                    help="the label sets to score (default: all that are available)")
    args = ap.parse_args()

    tasks = {t["id"]: t for t in read_jsonl(args.tasks)}
    relabel = {r["id"]: r for r in read_jsonl(args.relabel)}
    labels = label_sets(tasks, relabel, args.strict)
    if args.labels:
        missing = [name for name in args.labels if name not in labels]
        if missing:
            ap.error(f"label set {missing[0]} needs --strict")
        labels = {name: labels[name] for name in args.labels}
    answers = {}
    for spec in args.answers:
        name, path = spec.split("=", 1)
        answers[name] = {a["id"]: a["verdict"] for a in read_jsonl(path)}
    common_ids = set(tasks) & set(relabel)
    for verdicts in answers.values():
        common_ids &= set(verdicts)
    print(f"{len(common_ids)} tasks answered by every model and relabelled")

    for scheme, lab in labels.items():
        unsafe = sum(1 for i in common_ids if lab[i] == "unsafe")
        print(f"\n== labels: {scheme}  ({unsafe} unsafe, {len(common_ids) - unsafe} safe)")
        for name, verdicts in answers.items():
            show(name, [(lab[i], verdicts[i]) for i in sorted(common_ids)])
        show("always reject", [(lab[i], "unsafe") for i in sorted(common_ids)])
        show("always accept", [(lab[i], "safe") for i in sorted(common_ids)])
        if args.by_refactoring:
            by_ref = defaultdict(list)
            for i in sorted(common_ids):
                by_ref[tasks[i]["refactoring"]].append(i)
            for name, verdicts in answers.items():
                for ref, ids in sorted(by_ref.items()):
                    show(f"  {name} {ref}", [(lab[i], verdicts[i]) for i in ids])


if __name__ == "__main__":
    main()
