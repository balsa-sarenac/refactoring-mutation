"""Shared helpers for the Refazz LLM trials: reading exported attempts and calling models."""

import json
import re
import os
import shutil
import subprocess
import time
from pathlib import Path

UNSAFE_OUTCOMES = {"tests_failed", "did_not_complete"}


def read_jsonl(path):
    with open(path, encoding="utf-8") as f:
        return [json.loads(line) for line in f if line.strip()]


def write_jsonl(path, records):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        for r in records:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")


def append_jsonl(path, record):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps(record, ensure_ascii=False) + "\n")


def short_name(refactoring_class):
    """ReRenameMethodRefactoring -> Rename Method."""
    name = refactoring_class or "Unknown"
    for prefix in ("Re", "RB"):
        if name.startswith(prefix) and name[len(prefix):len(prefix) + 1].isupper():
            name = name[len(prefix):]
            break
    name = name.removesuffix("Refactoring")
    words, current = [], ""
    for ch in name:
        if ch.isupper() and current:
            words.append(current)
            current = ch
        else:
            current += ch
    words.append(current)
    return " ".join(words)


class UsageLimitReached(SystemExit):
    """The CLI answered with its usage-limit message instead of doing the task. A SystemExit, so the
    runners' `except Exception` does not record it as an answer: the run stops and resumes later."""


USAGE_LIMIT = re.compile(r"You've hit your .{0,40}limit|out of usage credits")


def call_model(prompt, backend, model, cwd=None, timeout=900, extra_args=None):
    """Run one prompt and return a dict with the text answer and what the backend reported.

    Backends:
      claude      Claude Code CLI in headless mode (uses your Claude subscription or API key)
      gemini      Gemini CLI in headless mode (uses your Google account or API key)
      agy         Google Antigravity CLI in print mode (uses your Antigravity account)
      anthropic   Anthropic API through the anthropic package, needs ANTHROPIC_API_KEY
      google      Gemini API through the google-genai package, needs GEMINI_API_KEY
    The CLI backends can edit files in cwd, which trial 2 relies on.
    """
    started = time.time()
    if backend in ("claude", "gemini", "agy"):
        exe = shutil.which(backend)
        if not exe:
            raise RuntimeError(f"{backend} CLI not found on PATH")
        if backend == "claude":
            cmd = [exe, "-p", prompt, "--output-format", "json", "--model", model]
        elif backend == "agy":
            cmd = [exe, "-p", prompt, "--output-format", "json", "--model", model]
        else:
            cmd = [exe, "-p", prompt, "--output-format", "json", "-m", model]
        cmd += extra_args or []
        proc = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout)
        raw = proc.stdout
        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError:
            parsed = None
        if isinstance(parsed, dict):
            text = parsed.get("result") or parsed.get("response") or ""
        else:
            text = raw
        if USAGE_LIMIT.search(text or ""):
            raise UsageLimitReached(text.strip()[:200])
        reported = None
        if isinstance(parsed, dict):
            reported = parsed.get("model") or list((parsed.get("modelUsage") or {}).keys()) or None
        return {
            "text": text,
            "model_reported": reported,
            "raw": parsed if parsed is not None else raw,
            "stderr": proc.stderr[-4000:],
            "returncode": proc.returncode,
            "seconds": round(time.time() - started, 1),
        }
    if backend == "anthropic":
        import anthropic  # pip install anthropic

        client = anthropic.Anthropic()
        msg = client.messages.create(
            model=model, max_tokens=2048, messages=[{"role": "user", "content": prompt}]
        )
        text = "".join(block.text for block in msg.content if block.type == "text")
        return {"text": text, "raw": {"model": msg.model, "usage": msg.usage.model_dump()},
                "seconds": round(time.time() - started, 1)}
    if backend == "google":
        from google import genai  # pip install google-genai

        client = genai.Client(api_key=os.environ.get("GEMINI_API_KEY"))
        resp = client.models.generate_content(model=model, contents=prompt)
        return {"text": resp.text or "", "raw": {"model": model, "usage": str(resp.usage_metadata)},
                "seconds": round(time.time() - started, 1)}
    raise ValueError(f"unknown backend {backend}")


def extract_json(text):
    """Return the last JSON object found in a model answer, or None."""
    end = text.rfind("}")
    while end != -1:
        start = text.rfind("{", 0, end)
        while start != -1:
            try:
                return json.loads(text[start:end + 1])
            except json.JSONDecodeError:
                start = text.rfind("{", 0, start)
        end = text.rfind("}", 0, end)
    return None
