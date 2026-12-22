"""Trial 3: a stdio MCP server that forwards tool calls to trial3_pharo_server.st in a Pharo image.

Environment:
  PHARO_TOOL_URL  the image's tool server, e.g. http://127.0.0.1:8761/call
  TOOLSET         fixed (condition B: browse, senders, implementors, tests, apply a refactoring),
                  fixed-undo (the same and undo_last_refactoring)
                  or code (condition C: evaluate Smalltalk code, tests)
  TOOL_LOG        a JSONL file that gets one line per tool call
"""

import json
import os
import sys
import time
import urllib.request

CLASS = {"type": "string", "description": "class name; append ' class' for the class side, e.g. 'AIGraph class'"}
SELECTOR = {"type": "string", "description": "a selector, e.g. 'runFrom:to:'"}
NO_ARGS = {"type": "object", "properties": {}}

RUN_TESTS = {
    "name": "run_tests",
    "description": "Run the project's test suite in the image and return the passed, failed and errored counts "
                   "with the names of the failing tests.",
    "inputSchema": NO_ARGS,
}

FIXED_TOOLS = [
    {"name": "list_classes", "description": "List the project's packages and the classes in each.",
     "inputSchema": NO_ARGS},
    {"name": "get_class",
     "description": "A class's definition, comment, superclasses, subclasses and selectors (instance and class side).",
     "inputSchema": {"type": "object", "properties": {"class": CLASS}, "required": ["class"]}},
    {"name": "get_method",
     "description": "The source of the method a class answers for a selector (looked up through superclasses), "
                    "and the class that defines it. Source intervals in refactorings count characters in this "
                    "source, starting at 1.",
     "inputSchema": {"type": "object", "properties": {"class": CLASS, "selector": SELECTOR},
                     "required": ["class", "selector"]}},
    {"name": "senders_of",
     "description": "The project methods that send a selector, and how many senders there are outside the project.",
     "inputSchema": {"type": "object", "properties": {"selector": SELECTOR}, "required": ["selector"]}},
    {"name": "implementors_of", "description": "The methods in the whole image that implement a selector.",
     "inputSchema": {"type": "object", "properties": {"selector": SELECTOR}, "required": ["selector"]}},
    RUN_TESTS,
    {"name": "apply_refactoring",
     "description": (
         "Apply one refactoring with Pharo's refactoring engine. The engine first checks its applicability "
         "preconditions (if any fail, nothing is changed and they are returned as applicability_errors) and "
         "then its behaviour-preserving preconditions (if any fail, they are returned as behaviour_warnings and "
         "nothing is changed unless force is true). Arguments by refactoring:\n"
         "  rename_method: class, selector, new_selector, optional permutation (positions of the old arguments)\n"
         "  add_parameter: class, selector, new_selector, permutation (old argument positions, -1 for the new "
         "argument), new_args [{name, value}] (value is Smalltalk source for the default sent by callers)\n"
         "  inline_method: class, selector (the method containing the send), interval [start, stop] of the send\n"
         "  extract_method: class, selector, interval of the code to extract, new_selector\n"
         "  composite_extract_method: class, selector, interval, new_selector\n"
         "  rename_temporary: class, selector, interval of the variable, new_name\n"
         "  rename_class: class, new_name\n"
         "The changes are applied to the image at once. There is no undo."),
     "inputSchema": {"type": "object", "properties": {
         "refactoring": {"type": "string", "enum": ["rename_method", "add_parameter", "inline_method",
                                                    "extract_method", "composite_extract_method",
                                                    "rename_temporary", "rename_class"]},
         "class": CLASS, "selector": SELECTOR,
         "new_selector": {"type": "string"}, "new_name": {"type": "string"},
         "interval": {"type": "array", "items": {"type": "integer"}, "minItems": 2, "maxItems": 2},
         "permutation": {"type": "array", "items": {"type": ["integer", "null"]}},
         "new_args": {"type": "array", "items": {"type": "object", "properties": {
             "name": {"type": "string"}, "value": {"type": "string"}}}},
         "force": {"type": "boolean", "description": "apply even if behaviour-preserving preconditions fail"},
     }, "required": ["refactoring", "class"]}},
]

UNDO_TOOL = {
    "name": "undo_last_refactoring",
    "description": "Undo the last refactoring that apply_refactoring applied, restoring the code as it was. "
                   "Call it again to undo earlier ones.",
    "inputSchema": NO_ARGS,
}


def tools_for(toolset):
    if toolset == "code":
        return CODE_TOOLS
    if toolset == "fixed-undo":
        return [dict(t, description=t["description"].replace(
            "There is no undo.", "undo_last_refactoring reverts it.")) for t in FIXED_TOOLS] + [UNDO_TOOL]
    return FIXED_TOOLS


CODE_TOOLS = [
    {"name": "eval",
     "description": ("Evaluate Smalltalk code in the Pharo image (as a doit) and return the printString of its "
                     "value, or the error and the top of the stack. The image has the project loaded and the "
                     "whole refactoring engine (RB* and Re* classes) available; changes to the image are kept. "
                     "A refactoring warning that your code does not handle stops the evaluation and is returned."),
     "inputSchema": {"type": "object", "properties": {"code": {"type": "string"}}, "required": ["code"]}},
    RUN_TESTS,
]


def call_pharo(tool, args):
    body = json.dumps({"tool": tool, "args": args}).encode()
    request = urllib.request.Request(os.environ["PHARO_TOOL_URL"], data=body,
                                     headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=600) as response:
        return json.loads(response.read().decode())


def log(entry):
    path = os.environ.get("TOOL_LOG")
    if path:
        with open(path, "a") as f:
            f.write(json.dumps(entry) + "\n")


def handle(message, tools):
    method = message.get("method")
    if method == "initialize":
        return {"protocolVersion": message.get("params", {}).get("protocolVersion", "2025-06-18"),
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "pharo-refazz", "version": "1"}}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": tools}
    if method == "tools/call":
        params = message.get("params", {})
        name = params.get("name")
        args = params.get("arguments") or {}
        started = time.time()
        if name not in {t["name"] for t in tools}:
            answer = {"ok": False, "error": f"unknown tool {name}"}
        else:
            try:
                answer = call_pharo(name, args)
            except Exception as e:
                answer = {"ok": False, "error": f"the image did not answer: {e!r}"}
        log({"time": started, "seconds": round(time.time() - started, 2), "tool": name, "args": args,
             "ok": answer.get("ok"), "answer": answer})
        text = json.dumps(answer.get("result") if answer.get("ok") else
                          {"error": answer.get("error"), "stack": answer.get("stack")}, indent=1)
        return {"content": [{"type": "text", "text": text}], "isError": not answer.get("ok")}
    raise KeyError(method)


def main():
    tools = tools_for(os.environ.get("TOOLSET"))
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        message = json.loads(line)
        if "id" not in message:
            continue
        try:
            reply = {"jsonrpc": "2.0", "id": message["id"], "result": handle(message, tools)}
        except KeyError:
            reply = {"jsonrpc": "2.0", "id": message["id"],
                     "error": {"code": -32601, "message": f"method not found: {message.get('method')}"}}
        sys.stdout.write(json.dumps(reply) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
