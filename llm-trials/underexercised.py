#!/usr/bin/env python3
"""Tables for "what the Refazz runs leave underexercised", from the outputs of precondition_census.st,
engine_coverage.st and feature_census.st, and the trial exports.

Each project is given as name=dir, where dir holds census.jsonl, coverage.jsonl and features.json, plus
--export name=path for its export. Prints markdown.

    python3 underexercised.py --project graph=work/graph --export graph=refazz-llm-graph-algorithms.jsonl ...
"""

import argparse
import collections
import json
import re
from pathlib import Path

MODES = ["EM1", "EM2", "EM3", "EM4"]

SHORT = {
    "RBAddParameterRefactoring": "Add Parameter",
    "RBExtractMethodRefactoring": "Extract Method",
    "RBInlineMethodRefactoring": "Inline Method",
    "ReCompositeExtractMethodRefactoring": "Composite Extract",
    "ReRenameArgumentOrTemporaryRefactoring": "Rename Arg/Temp",
    "ReRenameClassRefactoring": "Rename Class",
    "ReRenameMethodRefactoring": "Rename Method",
}


def family(strategy):
    s = strategy or ""
    if "Interval" in s:
        return "intervals"
    if "Permutation" in s or "Swap" in s:
        return "permutations"
    return "names"


def condition_name(name):
    name = re.sub(r"^(a |an )", "", name)
    return name.replace("RBCondition in ", "block in ").replace("ReBlockCondition in ", "block in ")


def read_jsonl(path):
    with open(path) as f:
        for line in f:
            if line.strip():
                yield json.loads(line)


def census_tables(projects):
    counts = collections.Counter()
    evaluated = collections.Counter()
    inputs = collections.Counter()
    prepare_rejected = collections.Counter()
    conditions = collections.defaultdict(set)
    signatures = collections.defaultdict(set)
    strategy_inputs = collections.Counter()
    strategy_prepare = collections.Counter()
    for project, d in projects.items():
        for r in read_jsonl(Path(d) / "census.jsonl"):
            ref, mode = r["refactoring"], r["mode"]
            inputs[(ref, project, mode)] += 1
            key = (ref, r["strategy"], mode)
            strategy_inputs[(project,) + key] += 1
            if r["prepare"] != "ok":
                prepare_rejected[(ref, project, mode)] += 1
                strategy_prepare[(project,) + key] += 1
            failed = []
            for kind, field in (("applicability", "applicability"), ("breaking change", "breaking_change")):
                for name, value in r[field] or []:
                    c = (ref, kind, condition_name(name))
                    conditions[ref].add(c)
                    evaluated[c + (project, mode)] += 1
                    if value != "pass":
                        counts[c + (project, mode)] += 1
                        failed.append(c[2] + (" (error)" if value.startswith("error") else ""))
            if r["prepare"] != "ok":
                failed.append("prepareForExecution: " + r["prepare"])
            signatures[(project,) + key].add(tuple(sorted(set(failed))))
    return dict(counts=counts, evaluated=evaluated, inputs=inputs, prepare=prepare_rejected, conditions=conditions,
                signatures=signatures, strategy_inputs=strategy_inputs, strategy_prepare=strategy_prepare)


def print_matrix(t, projects):
    names = list(projects)
    print("### Precondition hit matrix\n")
    print("Failures (including errors raised while checking) per project and mode, over the inputs the run methods "
          "generate before any filter. A cell reads failed/evaluated.\n")
    never, only_one = [], []
    for ref in sorted(t["conditions"]):
        print(f"#### {SHORT.get(ref, ref)}\n")
        header = "| condition | kind | " + " | ".join(f"{p} {m}" for p in names for m in MODES) + " |"
        print(header)
        print("|" + "---|" * (2 + len(names) * len(MODES)))
        row = "| inputs | | " + " | ".join(str(t["inputs"][(ref, p, m)]) for p in names for m in MODES) + " |"
        print(row)
        row = "| rejected in prepareForExecution | | " + " | ".join(
            str(t["prepare"][(ref, p, m)]) for p in names for m in MODES) + " |"
        print(row)
        for c in sorted(t["conditions"][ref], key=lambda c: (c[1], c[2])):
            cells = []
            per_project = collections.Counter()
            for p in names:
                for m in MODES:
                    f, e = t["counts"][c + (p, m)], t["evaluated"][c + (p, m)]
                    per_project[p] += f
                    cells.append(f"{f}/{e}" if e else "")
            print(f"| {c[2]} | {c[1]} | " + " | ".join(cells) + " |")
            failing = [p for p in names if per_project[p]]
            if not failing:
                never.append(c)
            elif len(failing) == 1:
                only_one.append((c, failing[0]))
        print()
    print("Conditions that never fail on any project:\n")
    for c in never:
        print(f"- {SHORT.get(c[0], c[0])}: {c[2]} ({c[1]})")
    print("\nConditions that fail on one project only:\n")
    for c, p in only_one:
        print(f"- {SHORT.get(c[0], c[0])}: {c[2]} ({c[1]}), only on {p}")
    print()


def export_signatures(exports):
    sig = collections.defaultdict(set)
    attempts = collections.Counter()
    outcomes = collections.Counter()
    for project, path in exports.items():
        for r in read_jsonl(path):
            key = (project, r["refactoring"], r["strategy"], r["mode"])
            attempts[key] += 1
            outcomes[key + (r["outcome"],)] += 1
            tests = tuple(sorted(r.get("failing_tests") or []))
            sig[key].add((r["outcome"], tests))
    return sig, attempts, outcomes


def print_strategies(t, exports, projects):
    sig, attempts, outcomes = export_signatures(exports)
    print("### Strategy yield\n")
    print("Per refactoring and strategy, summed over the projects: inputs generated (census), inputs the run kept "
          "(export), distinct precondition-failure signatures (census) and distinct test outcomes (export: outcome plus "
          "the set of failing tests). 'new' counts the signatures not already produced by the EM1 strategies of the same "
          "refactoring on the same project.\n")
    print("| refactoring | family | strategy | modes | generated | rejected in prepare | kept | condition signatures (new) | test signatures (new) |")
    print("|---|---|---|---|---|---|---|---|---|")
    rows = collections.defaultdict(lambda: collections.Counter())
    modes = collections.defaultdict(set)
    for (project, ref, strategy, mode), n in t["strategy_inputs"].items():
        k = (ref, strategy)
        rows[k]["generated"] += n
        rows[k]["prepare"] += t["strategy_prepare"][(project, ref, strategy, mode)]
        modes[k].add(mode)
    for (project, ref, strategy, mode), n in attempts.items():
        rows[(ref, strategy)]["kept"] += n
        modes[(ref, strategy)].add(mode)
    for (ref, strategy) in rows:
        for project in projects:
            em1_c = set().union(*[t["signatures"][(project, ref, s, "EM1")] for (r2, s) in rows if r2 == ref]) if rows else set()
            em1_t = set().union(*[sig[(project, ref, s, "EM1")] for (r2, s) in rows if r2 == ref])
            for mode in MODES:
                cs = t["signatures"].get((project, ref, strategy, mode), set())
                ts = sig.get((project, ref, strategy, mode), set())
                rows[(ref, strategy)]["csig"] += len(cs)
                rows[(ref, strategy)]["tsig"] += len(ts)
                if mode != "EM1":
                    rows[(ref, strategy)]["cnew"] += len(cs - em1_c)
                    rows[(ref, strategy)]["tnew"] += len(ts - em1_t)
    for (ref, strategy), c in sorted(rows.items(), key=lambda kv: (kv[0][0], family(kv[0][1]), kv[0][1] or "")):
        print(f"| {SHORT.get(ref, ref)} | {family(strategy)} | {strategy} | {' '.join(sorted(modes[(ref, strategy)]))} | "
              f"{c['generated']} | {c['prepare']} | {c['kept']} | {c['csig']} ({c['cnew']}) | {c['tsig']} ({c['tnew']}) |")
    print()


FEATURES = ["class_side", "pragma", "cascade", "non_local_return", "this_context", "reflective_send", "dnu_override",
            "super_send", "subclass_responsibility", "class_variable_ref", "class_side_ivar_ref", "extension",
            "overrides_outside", "trait_method"]


def print_features(projects, exports):
    print("### Language-feature census\n")
    totals = {p: json.load(open(Path(d) / "features.json")) for p, d in projects.items()}
    keys = sorted({k for d in totals.values() for k in d["totals"]})
    print("| | " + " | ".join(projects) + " |")
    print("|---|" + "---|" * len(projects))
    for k in keys:
        print(f"| {k} | " + " | ".join(str(totals[p]["totals"].get(k, "")) for p in projects) + " |")
    print()
    print("Methods with each feature, and how many of them the exported attempts touched (any refactoring, any mode):\n")
    print("| feature | " + " | ".join(f"{p} methods | {p} attempted" for p in projects) + " |")
    print("|---|" + "---|---|" * len(projects))
    attempted = {}
    for p, path in exports.items():
        attempted[p] = {(r["class"], r["selector"]) for r in read_jsonl(path)}
    for feat in FEATURES + ["polymorphic (selector implemented 2+ times in the project)", "all methods"]:
        cells = []
        for p in projects:
            rows = totals[p]["methods"]
            bag = collections.Counter(r["selector"] for r in rows)
            if feat.startswith("polymorphic"):
                sel = [r for r in rows if bag[r["selector"]] > 1]
            elif feat == "all methods":
                sel = rows
            else:
                sel = [r for r in rows if r.get(feat) is True]
            hit = sum(1 for r in sel if (r["class"], r["selector"]) in attempted.get(p, set()))
            cells += [str(len(sel)), str(hit)]
        print(f"| {feat} | " + " | ".join(cells) + " |")
    print()


def print_coverage(projects):
    print("### Engine coverage\n")
    per_run = collections.defaultdict(dict)
    for p, d in projects.items():
        f = Path(d) / "coverage.jsonl"
        if not f.exists():
            continue
        for r in read_jsonl(f):
            per_run[r["run"]][p] = r
    print("| run | " + " | ".join(f"{p} inputs | {p} covered methods" for p in projects) + " | covered on any project |")
    print("|---|" + "---|---|" * len(projects) + "---|")
    for run in sorted(per_run):
        cells, union = [], set()
        for p in projects:
            r = per_run[run].get(p)
            cells += [str(r["inputs"]) if r else "", str(len(r["covered"])) if r else ""]
            if r:
                union |= set(r["covered"])
        print(f"| {run} | " + " | ".join(cells) + f" | {len(union)} |")
    print()
    for run in sorted(per_run):
        rs = per_run[run]
        covered_any = set().union(*[set(r["covered"]) for r in rs.values()])
        uncovered_all = set.intersection(*[set(r["uncovered_in_touched_classes"]) for r in rs.values()]) - covered_any
        refs = set().union(*[set(r["refactorings"]) for r in rs.values()])
        own = sorted(m for m in uncovered_all if any(m.startswith(ref + ">>") or m.startswith(ref + " class>>") for ref in refs))
        nodes = collections.defaultdict(set)
        for r in rs.values():
            for method, kind, src in r["uncovered_nodes_in_covered_methods"]:
                nodes[(method, src)].add(id(r))
        shared_nodes = sorted(k for k, v in nodes.items() if len(v) == len(rs))
        print(f"#### {run}\n")
        print(f"Methods of the refactoring class itself that no input reached on any project ({len(own)}): "
              + (", ".join(f"`{m}`" for m in own) if own else "none") + "\n")
        print(f"Unreached branches inside reached methods, on every project ({len(shared_nodes)}):\n")
        for method, src in shared_nodes[:40]:
            print(f"- `{method}`: `{src}`")
        if len(shared_nodes) > 40:
            print(f"- and {len(shared_nodes) - 40} more")
        print()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--project", action="append", required=True, help="name=dir")
    ap.add_argument("--export", action="append", required=True, help="name=path")
    ap.add_argument("--only", choices=["matrix", "strategies", "features", "coverage"], action="append")
    args = ap.parse_args()
    projects = dict(a.split("=", 1) for a in args.project)
    exports = dict(a.split("=", 1) for a in args.export)
    only = set(args.only or ["matrix", "strategies", "features", "coverage"])
    t = census_tables(projects) if only & {"matrix", "strategies"} else None
    if "matrix" in only:
        print_matrix(t, projects)
    if "strategies" in only:
        print_strategies(t, exports, projects)
    if "features" in only:
        print_features(projects, exports)
    if "coverage" in only:
        print_coverage(projects)


if __name__ == "__main__":
    main()
