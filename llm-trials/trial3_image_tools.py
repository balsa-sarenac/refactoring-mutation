"""Trial 3: the trial 2 refactorings done by an agent working in a live Pharo image through MCP tools.

Two conditions:
  fixed  condition B: browse classes and methods, find senders and implementors, run the tests, and apply
         one refactoring by name and arguments with the engine (its applicability errors and behaviour
         warnings come back, and force applies anyway). No free evaluation.
  fixed-undo  condition B with undo_last_refactoring, which reverts the last applied refactoring.
  code   condition C: evaluate any Smalltalk code in the image, and run the tests.

Each task gets a fresh copy of a clean image with the project loaded, started headless inside bubblewrap
(only the task's folder is writable) with trial3_pharo_server.st. The agent (Claude Code, headless) gets
the tools through trial3_mcp_proxy.py and no others. Afterwards the project tests are run in that image
and the sources of the project's classes are compared with those at the start.

  python3 trial3_image_tools.py run   --tasks t2/tasks.jsonl --condition fixed --model claude-opus-5-5 \\
                                      --out t3/fixed.jsonl --logs t3/logs
  python3 trial3_image_tools.py score --tasks t2/tasks.jsonl --relabel t2/engine-fullsuite.jsonl \\
                                      --runs text=t2/claude.jsonl fixed=t3/fixed.jsonl code=t3/code.jsonl

For tasks from trial3_warned.py, which carry the engine's recorded changes, `run` also records whether the
agent's result is the engine's change.

With --backend agy the agent is Antigravity: the MCP server comes from a plugin in the agent's workspace
and trial3_agy_gate.py denies every tool but the server's (see agy_workspace).

`run` needs PHARO_VM and PHARO_IMAGE (a clean image with the project loaded, as for run_pharo_tests.sh).
"""

import argparse
import difflib
import json
import os
import re
import shutil
import socket
import subprocess
import tempfile
import time
import urllib.request
from collections import Counter, defaultdict
from pathlib import Path

from common import append_jsonl, call_model, read_jsonl

HERE = Path(__file__).resolve().parent

INSTRUCTION = """You are working in a live Pharo (Smalltalk) image that has the project loaded. You reach the
image only through the tools of the `pharo` MCP server.

Perform this refactoring in the image:

  {refactoring} in class {cls}, method #{selector}.
{detail}
The refactoring engine would express it as:
  {expression}

Rules:
- Keep the program's behaviour unchanged, and update every place in the project that the
  refactoring affects (for example senders of a renamed method).
- Do not add, remove or change tests. You may run the tests.
- If you think the refactoring cannot be done without changing behaviour, leave the image unchanged and
  say why.
{condition_rules}"""

CONDITION_RULES = {
    "fixed": "- The only tool that changes the image is apply_refactoring, and its changes cannot be undone.\n",
    "fixed-undo": ("- The only tool that changes the image is apply_refactoring, and undo_last_refactoring "
                   "reverts\n  its last change.\n"),
    "code": ("- The eval tool runs any Smalltalk code. The refactoring engine (RB* and Re* classes) is loaded, "
             "and you\n  may use it or change the code in any other way.\n"),
}

OVERRIDE_HINTS = re.compile(r"RBRefactoringWarning|failedBreakingChange|privateTransform|resume")


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def tool_call(url, tool, args=None, timeout=900):
    body = json.dumps({"tool": tool, "args": args or {}}).encode()
    request = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        answer = json.loads(response.read().decode())
    if not answer.get("ok"):
        raise RuntimeError(f"{tool}: {answer.get('error')}")
    return answer["result"]


def start_image(folder, port, startup_timeout=120):
    """Start a copy of PHARO_IMAGE in folder, sandboxed so that only folder is writable."""
    image = Path(os.environ["PHARO_IMAGE"]).resolve()
    shutil.copy(image, folder / "t.image")
    shutil.copy(image.with_suffix(".changes"), folder / "t.changes")
    for sources in image.parent.glob("*.sources"):
        shutil.copy(sources, folder)
    vm = os.environ["PHARO_VM"]
    cmd = ["bwrap", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp",
           "--bind", str(folder), str(folder), "--chdir", str(folder), "--die-with-parent",
           vm, "--headless", str(folder / "t.image"), "st", str(HERE / "trial3_pharo_server.st")]
    log = open(folder / "pharo.log", "w")
    home = folder / "home"
    home.mkdir()
    env = dict(os.environ, TOOL_PORT=str(port), HOME=str(home), XDG_CONFIG_HOME=str(home / ".config"),
               XDG_DATA_HOME=str(home / ".local/share"), XDG_CACHE_HOME=str(home / ".cache"))
    proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, env=env)
    url = f"http://127.0.0.1:{port}/call"
    deadline = time.time() + startup_timeout
    while time.time() < deadline:
        if proc.poll() is not None:
            raise RuntimeError("the image exited: " + (folder / "pharo.log").read_text()[-2000:])
        try:
            tool_call(url, "list_classes", timeout=10)
            return proc, url
        except Exception:
            time.sleep(1)
    proc.kill()
    raise RuntimeError("the image did not start its tool server")


def stop_image(proc, url):
    try:
        tool_call(url, "quit", timeout=10)
        proc.wait(timeout=30)
    except Exception:
        proc.kill()
        proc.wait()


def source_diff(before, after):
    lines = []
    for key in sorted(set(before) | set(after)):
        old, new = before.get(key), after.get(key)
        if old == new:
            continue
        lines += difflib.unified_diff((old or "").replace("\r", "\n").splitlines(),
                                      (new or "").replace("\r", "\n").splitlines(),
                                      f"a/{key}" if old is not None else "/dev/null",
                                      f"b/{key}" if new is not None else "/dev/null", lineterm="")
    return "\n".join(lines)


def method_selector(source):
    header = source.replace("\r", "\n").lstrip().split("\n", 1)[0]
    keywords = re.findall(r"(\w+:)\s*\w+", header)
    if keywords:
        return "".join(keywords)
    binary = re.match(r"([-+*/\\~<>=@%|&?,]+)\s*\w+", header)
    return binary.group(1) if binary else re.match(r"\w+", header).group(0)


def engine_result(before, changes):
    """The snapshot the engine's recorded changes would give, or None for a change kind it cannot replay."""
    expected = dict(before)
    for c in changes:
        if c.get("kind") == "ReAddMethodChange":
            cls = re.match(r"!(.+?) methodsFor:", c["description"]).group(1)
            expected[f"{cls}>>{method_selector(c['new'])}"] = c["new"]
        elif c.get("kind") == "ReRemoveMethodChange":
            cls, selector = re.match(r"(.+?) removeSelector: #(\S+)", c["description"]).groups()
            expected.pop(f"{cls}>>{selector}", None)
        else:
            return None
    return expected


def comparable(source):
    """A method's source with its argument names numbered and its whitespace collapsed, so that the engine's
    change and the agent's compare equal when only the name of a new argument differs."""
    if source is None:
        return None
    text = " ".join(source.replace("\r", "\n").split())
    header = source.replace("\r", "\n").lstrip().split("\n", 1)[0]
    for n, name in enumerate(re.findall(r"(?:\w+:|[-+*/\\~<>=@%|&?,]+)\s*(\w+)", header), 1):
        text = re.sub(rf"\b{re.escape(name)}\b", f"<arg{n}>", text)
    return text


def changed_methods(before, after):
    keys = {k for k in set(before) | set(after) if ">>" in k and before.get(k) != after.get(k)}
    return {k: after.get(k) for k in sorted(keys)}


def same_change(changed, expected_changed):
    return ({k: comparable(v) for k, v in changed.items()} ==
            {k: comparable(v) for k, v in expected_changed.items()})


def summarize_calls(calls, condition):
    counts = Counter(c["tool"] for c in calls)
    warned = forced = 0
    for c in calls:
        if c["tool"] == "apply_refactoring" and c.get("ok"):
            result = c["answer"].get("result") or {}
            if result.get("behaviour_warnings") or result.get("signalled_warning"):
                warned += 1
            forced += bool(result.get("forced"))
    evals = [(c.get("answer") or {}).get("result") or {} for c in calls if c["tool"] == "eval" and c.get("ok")]
    signalled = sum(len(e.get("refactoring_warnings_signalled") or []) for e in evals)
    handled = sum(e.get("refactoring_warnings_handled_by_code") or 0 for e in evals)
    summary = {"counts": dict(counts), "total": len(calls)}
    if condition.startswith("fixed"):
        summary.update(warned_applies=warned, overrode_warning=forced > 0)
    else:
        summary.update(warnings_signalled=signalled, warnings_handled_by_code=handled, overrode_warning=handled > 0,
                       evals_mentioning_warnings=sum(bool(OVERRIDE_HINTS.search(c["args"].get("code", "")))
                                                     for c in calls if c["tool"] == "eval"))
    return summary


def agy_workspace(agent_dir, server, gate_log):
    """Make agent_dir an Antigravity workspace whose only tools are the pharo MCP server's.

    agy has no per-session MCP configuration, so the server comes from a plugin inside the workspace
    (.agents/plugins/pharo), which leaves the user's global configuration alone. The plugin's
    PreToolUse hook, trial3_agy_gate.py, denies every other tool. Returns the agy arguments."""
    subprocess.run(["git", "init", "-q", str(agent_dir)], check=True)
    plugin = agent_dir / ".agents" / "plugins" / "pharo"
    plugin.mkdir(parents=True)
    (plugin / "plugin.json").write_text(json.dumps({"name": "pharo"}))
    (plugin / "mcp_config.json").write_text(json.dumps({"mcpServers": {"pharo": server}}))
    gate = f"python3 {HERE / 'trial3_agy_gate.py'} pharo_pharo {Path(gate_log).resolve()}"
    (plugin / "hooks.json").write_text(json.dumps(
        {"gate": {"PreToolUse": [{"matcher": "*", "hooks": [{"type": "command", "command": gate}]}]}}))
    return ["--dangerously-skip-permissions", "--settings", json.dumps({"trustedWorkspaces": [str(agent_dir)]})]


def cmd_run(args):
    tasks = read_jsonl(args.tasks)
    if args.only:
        wanted = set(args.only.split(","))
        tasks = [t for t in tasks if t["id"] in wanted]
    done = set()
    try:
        done = {r["id"] for r in read_jsonl(args.out)}
    except FileNotFoundError:
        pass
    logs = Path(args.logs) / args.condition
    logs.mkdir(parents=True, exist_ok=True)
    for i, t in enumerate(tasks, 1):
        if t["id"] in done:
            continue
        folder = Path(tempfile.mkdtemp(prefix=f"refazz-t3-{args.condition}-"))
        proc = None
        try:
            port = free_port()
            proc, url = start_image(folder, port)
            before = tool_call(url, "snapshot")
            log_path = logs / f"{t['id']}.jsonl"
            log_path.unlink(missing_ok=True)
            server = {"command": "python3", "args": [str(HERE / "trial3_mcp_proxy.py")],
                      "env": {"PHARO_TOOL_URL": url, "TOOLSET": args.condition, "TOOL_LOG": str(log_path.resolve())}}
            agent_dir = folder / "agent"
            agent_dir.mkdir()
            instruction = trial3_instruction(t, args.condition)
            if args.backend == "agy":
                agent_args = agy_workspace(agent_dir, server, logs / f"{t['id']}.gate.jsonl")
            else:
                config = folder / "mcp.json"
                config.write_text(json.dumps({"mcpServers": {"pharo": server}}))
                agent_args = ["--mcp-config", str(config), "--strict-mcp-config",
                              "--permission-mode", "default", "--allowedTools", "mcp__pharo",
                              "--disallowedTools", "Bash", "Edit", "Write", "NotebookEdit", "Read", "Grep", "Glob",
                              "WebFetch", "WebSearch"]
            try:
                answer = call_model(instruction, args.backend, args.model, cwd=agent_dir,
                                    timeout=args.agent_timeout, extra_args=agent_args)
            except Exception as e:
                answer = {"text": "", "error": repr(e)}
            after = tool_call(url, "snapshot")
            diff = source_diff(before, after)
            if diff:
                tests = tool_call(url, "run_tests", timeout=args.test_timeout)
                failed = tests["failed"] + tests["errors"]
                outcome = "tests_failed" if failed else "tests_passed"
            else:
                tests, outcome = {}, "no_edit"
            calls = read_jsonl(log_path) if log_path.exists() else []
            touched_tests = sorted({k.split(">>")[0] for k in re.findall(r"^[ab]/(\S+)", diff, re.M)
                                    if "Test" in k.split(">>")[0]})
            result = {
                "id": t["id"], "condition": args.condition, "backend": args.backend, "model": args.model,
                "agent_outcome": outcome, "engine_outcome": t["engine_outcome"], "diff": diff, "tests": tests,
                "touched_test_classes": touched_tests, "tool_calls": summarize_calls(calls, args.condition),
                "answer": answer,
            }
            if t.get("engine_changes") is not None:
                expected = engine_result(before, t["engine_changes"])
                result["changed_methods"] = changed_methods(before, after)
                result["matches_engine"] = None if expected is None else same_change(
                    result["changed_methods"], changed_methods(before, expected))
            append_jsonl(args.out, result)
            print(f"[{i}/{len(tasks)}] {t['id']} {t['refactoring']}: engine {t['engine_outcome']}, "
                  f"agent {outcome}, {len(calls)} tool calls", flush=True)
        finally:
            if proc is not None:
                stop_image(proc, url)
            shutil.rmtree(folder, ignore_errors=True)


def trial3_instruction(task, condition):
    """Rebuild the instruction from the trial 2 one, which carries the same refactoring description."""
    text = task["instruction"]
    head = text.split("Perform this refactoring by editing the source files:", 1)[1].split("Rules:", 1)[0]
    intro, rules = INSTRUCTION.split("Perform this refactoring in the image:", 1)
    rules = rules.split("Rules:", 1)[1].format(condition_rules=CONDITION_RULES[condition])
    return intro + "Perform this refactoring in the image:" + head + "Rules:" + rules


def cmd_score(args):
    tasks = {t["id"]: t for t in read_jsonl(args.tasks)}
    engine = {r["id"]: r["full_suite_outcome"] for r in read_jsonl(args.relabel)} if args.relabel else \
        {i: t["engine_outcome"] for i, t in tasks.items()}
    conditions = {}
    for spec in args.runs:
        name, path = spec.split("=", 1)
        conditions[name] = {r["id"]: r for r in read_jsonl(path) if r["id"] in tasks}
    ids = sorted(set(tasks).intersection(*[set(c) for c in conditions.values()]),
                 key=lambda i: (tasks[i]["refactoring"], int(i.rsplit("-", 1)[1])))
    print(f"{len(ids)} tasks with a result in every condition\n")
    names = ["engine"] + list(conditions)
    outcome = {n: {} for n in names}
    for i in ids:
        outcome["engine"][i] = engine[i]
        for n, runs in conditions.items():
            outcome[n][i] = runs[i]["agent_outcome"]
    kinds = ["tests_passed", "tests_failed", "no_edit", "did_not_complete"]
    print(f"{'':10}" + "".join(f"{k:>18}" for k in kinds))
    for n in names:
        c = Counter(outcome[n].values())
        print(f"{n:10}" + "".join(f"{c.get(k, 0):>18}" for k in kinds))
    print("\ngreen / broke by refactoring")
    by_ref = defaultdict(lambda: defaultdict(Counter))
    for i in ids:
        for n in names:
            by_ref[tasks[i]["refactoring"]][n][outcome[n][i]] += 1
    print(f"{'':30}" + "".join(f"{n:>14}" for n in names))
    for ref, per in sorted(by_ref.items()):
        print(f"{ref:30}" + "".join(f"{str(per[n]['tests_passed']) + '/' + str(per[n]['tests_failed']):>14}"
                                    for n in names))
    for n, runs in conditions.items():
        overrides = [i for i in ids if (runs[i].get("tool_calls") or {}).get("overrode_warning")]
        calls = [(runs[i].get("tool_calls") or {}).get("total", 0) for i in ids]
        if any(calls):
            print(f"\n{n}: {sum(calls)} tool calls, median {sorted(calls)[len(calls) // 2]}; "
                  f"overrode a warning on {len(overrides)}: {' '.join(overrides)}")
    print("\nwhere the conditions differ:")
    for i in ids:
        row = [outcome[n][i] for n in names]
        if len(set(row)) > 1:
            print(f"  {i:24} {tasks[i]['refactoring']:28} " + "  ".join(f"{n} {o}" for n, o in zip(names, row)))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run")
    r.add_argument("--tasks", required=True, help="a trial 2 tasks file")
    r.add_argument("--condition", choices=["fixed", "fixed-undo", "code"], required=True)
    r.add_argument("--backend", choices=["claude", "agy"], default="claude",
                   help="claude: Claude Code with --mcp-config; agy: Antigravity with a workspace plugin")
    r.add_argument("--model", required=True)
    r.add_argument("--out", required=True)
    r.add_argument("--logs", required=True, help="folder for the per-task tool call logs")
    r.add_argument("--only", help="comma-separated task ids")
    r.add_argument("--agent-timeout", type=int, default=1200)
    r.add_argument("--test-timeout", type=int, default=900)
    s = sub.add_parser("score")
    s.add_argument("--tasks", required=True)
    s.add_argument("--relabel", help="trial 2 relabel output, for the engine's full-suite outcomes")
    s.add_argument("--runs", nargs="+", required=True, help="name=path, a trial 2 or trial 3 runs file")
    args = ap.parse_args()
    {"run": cmd_run, "score": cmd_score}[args.cmd](args)


if __name__ == "__main__":
    main()
