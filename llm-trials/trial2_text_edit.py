"""Trial 2: the same refactorings done by a coding agent editing source files instead of the engine.

Input: the EM1 and EM2 attempts exported by RefazzLLMTaskExporter. For each sampled attempt the
engine's outcome is already known. A coding agent (Claude Code or Gemini CLI, headless) gets the
same refactoring as an instruction, edits the Tonel files in a fresh copy of the project, and the
project tests are run on the result with run_pharo_tests.sh.

  python3 trial2_text_edit.py sample --export refazz-llm-graph-algorithms.jsonl --out t2/tasks.jsonl --per-refactoring 4
  python3 trial2_text_edit.py run    --tasks t2/tasks.jsonl --repo ~/src/graph-algorithms --ref v1.2.7 \\
                                     --backend claude --model claude-opus-5-5 --out t2/runs-claude.jsonl
  python3 trial2_text_edit.py score  --tasks t2/tasks.jsonl --runs t2/runs-claude.jsonl

`run` needs PHARO_VM and PHARO_IMAGE set for run_pharo_tests.sh (see README.md).
"""

import argparse
import json
import os
import random
import shutil
import subprocess
import tempfile
from collections import Counter, defaultdict
from pathlib import Path

from common import UNSAFE_OUTCOMES, append_jsonl, call_model, read_jsonl, short_name, write_jsonl

HERE = Path(__file__).resolve().parent

INSTRUCTION = """You are working in a git checkout of a Pharo (Smalltalk) project stored in Tonel format
(one .class.st file per class under src/).

Perform this refactoring by editing the source files:

  {refactoring} in class {cls}, method #{selector}.
{detail}
The refactoring engine would express it as:
  {expression}

Rules:
- Keep the program's behaviour unchanged, and update every place in the project that the
  refactoring affects (for example senders of a renamed method).
- Edit files only. Do not run Pharo, do not add or remove tests, and do not commit.
- If you think the refactoring cannot be done without changing behaviour, make no edits and say why.
"""


def detail_for(record):
    node = record.get("node_source")
    if node and record.get("refactoring", "").endswith(("ExtractMethodRefactoring", "InlineMethodRefactoring",
                                                        "TemporaryRefactoring", "ArgumentRefactoring")):
        return f"  It applies to this code in that method:\n```\n{node}\n```\n"
    return ""


def cmd_sample(args):
    rng = random.Random(args.seed)
    records = [r for r in read_jsonl(args.export) if r.get("mode") in ("EM1", "EM2")]
    by_ref = defaultdict(lambda: {"ok": [], "bad": []})
    for r in records:
        by_ref[r.get("refactoring")]["bad" if r["outcome"] in UNSAFE_OUTCOMES else "ok"].append(r)
    tasks = []
    for ref, groups in sorted(by_ref.items()):
        # every attempt where the engine broke the tests is interesting; add as many passing ones
        bad = groups["bad"][:]
        rng.shuffle(bad)
        ok = groups["ok"][:]
        rng.shuffle(ok)
        chosen = bad[: args.per_refactoring] + ok[: args.per_refactoring]
        for r in chosen:
            tasks.append({
                "id": r["id"],
                "mode": r["mode"],
                "refactoring": short_name(r.get("refactoring")),
                "engine_outcome": r["outcome"],
                "instruction": INSTRUCTION.format(
                    refactoring=short_name(r.get("refactoring")),
                    cls=r.get("class"),
                    selector=r.get("selector"),
                    detail=detail_for(r),
                    expression=r.get("refactoring_expression") or r.get("refactoring_description") or "(not recorded)",
                ),
            })
    write_jsonl(args.out, tasks)
    counts = Counter((t["refactoring"], t["engine_outcome"]) for t in tasks)
    print(f"{len(tasks)} tasks written to {args.out}")
    for (ref, outcome), n in sorted(counts.items()):
        print(f"  {ref:28} engine {outcome:17} {n}")


def git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, check=True).stdout


def run_tests(checkout, timeout):
    proc = subprocess.run([str(HERE / "run_pharo_tests.sh"), str(checkout)],
                          capture_output=True, text=True, timeout=timeout)
    result = None
    for line in proc.stdout.splitlines():
        if line.startswith("REFAZZ_RESULT "):
            result = json.loads(line[len("REFAZZ_RESULT "):])
    if result is None:
        return {"outcome": "did_not_complete", "log": (proc.stdout + proc.stderr)[-4000:]}
    failed = result.get("failed", 0) + result.get("errors", 0)
    result["outcome"] = "tests_failed" if failed else "tests_passed"
    return result


def cmd_run(args):
    tasks = read_jsonl(args.tasks)
    repo = Path(args.repo).expanduser().resolve()
    done = set()
    try:
        done = {r["id"] for r in read_jsonl(args.out)}
    except FileNotFoundError:
        pass
    work = Path(tempfile.mkdtemp(prefix="refazz-t2-"))

    if not args.skip_sanity:
        clean = work / "clean"
        git(repo, "worktree", "add", "--detach", str(clean), args.ref)
        sanity = run_tests(clean, args.test_timeout)
        git(repo, "worktree", "remove", "--force", str(clean))
        print(f"unmodified project: {sanity.get('outcome')} {sanity}")
        if sanity.get("outcome") != "tests_passed":
            raise SystemExit("the unmodified project does not pass its tests; fix the setup first")

    for i, t in enumerate(tasks, 1):
        if t["id"] in done:
            continue
        checkout = work / t["id"]
        git(repo, "worktree", "add", "--detach", str(checkout), args.ref)
        try:
            answer = call_model(t["instruction"], args.backend, args.model, cwd=checkout,
                                timeout=args.agent_timeout, extra_args=args.agent_arg)
        except Exception as e:
            answer = {"text": "", "error": repr(e)}
        git(checkout, "add", "--intent-to-add", "--all")
        diff = git(checkout, "diff")
        if diff.strip():
            tests = run_tests(checkout, args.test_timeout)
            outcome = tests["outcome"]
        else:
            tests, outcome = {}, "no_edit"
        append_jsonl(args.out, {
            "id": t["id"], "backend": args.backend, "model": args.model,
            "agent_outcome": outcome, "engine_outcome": t["engine_outcome"],
            "diff": diff, "tests": tests, "answer": answer,
        })
        print(f"[{i}/{len(tasks)}] {t['id']} {t['refactoring']}: engine {t['engine_outcome']}, agent {outcome}")
        git(repo, "worktree", "remove", "--force", str(checkout))
    shutil.rmtree(work, ignore_errors=True)


def cmd_score(args):
    tasks = {t["id"]: t for t in read_jsonl(args.tasks)}
    runs = [r for r in read_jsonl(args.runs) if r["id"] in tasks]
    table = Counter((r["engine_outcome"], r["agent_outcome"]) for r in runs)
    print(f"{len(runs)} runs\n")
    print(f"{'engine outcome':20} {'agent outcome':20} count")
    for (engine, agent), n in sorted(table.items()):
        print(f"{engine:20} {agent:20} {n}")
    print("\nby refactoring: agent kept tests green / runs where it edited")
    by_ref = defaultdict(lambda: [0, 0, 0])
    for r in runs:
        stats = by_ref[tasks[r["id"]]["refactoring"]]
        if r["agent_outcome"] == "no_edit":
            stats[2] += 1
            continue
        stats[1] += 1
        stats[0] += r["agent_outcome"] == "tests_passed"
    for ref, (green, edited, declined) in sorted(by_ref.items()):
        print(f"  {ref:28} {green}/{edited} green, {declined} declined")
    engine_green = sum(1 for r in runs if r["engine_outcome"] == "tests_passed")
    agent_green = sum(1 for r in runs if r["agent_outcome"] == "tests_passed")
    print(f"\nengine green on {engine_green}/{len(runs)}, agent green on {agent_green}/{len(runs)}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("sample")
    s.add_argument("--export", required=True)
    s.add_argument("--out", required=True)
    s.add_argument("--per-refactoring", type=int, default=4,
                   help="up to this many engine failures and this many engine passes per refactoring")
    s.add_argument("--seed", type=int, default=7)
    r = sub.add_parser("run")
    r.add_argument("--tasks", required=True)
    r.add_argument("--repo", required=True, help="a git clone of the project")
    r.add_argument("--ref", default="v1.2.7", help="the version Refazz ran on")
    r.add_argument("--backend", choices=["claude", "gemini", "agy"], required=True)
    r.add_argument("--model", required=True)
    r.add_argument("--out", required=True)
    r.add_argument("--agent-arg", action="append", default=[],
                   help="extra CLI argument for the agent, repeatable, e.g. a permission flag")
    r.add_argument("--agent-timeout", type=int, default=900)
    r.add_argument("--test-timeout", type=int, default=1800)
    r.add_argument("--skip-sanity", action="store_true")
    c = sub.add_parser("score")
    c.add_argument("--tasks", required=True)
    c.add_argument("--runs", required=True)
    args = ap.parse_args()
    {"sample": cmd_sample, "run": cmd_run, "score": cmd_score}[args.cmd](args)


if __name__ == "__main__":
    main()
