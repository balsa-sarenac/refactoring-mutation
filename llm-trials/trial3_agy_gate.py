"""PreToolUse hook for Antigravity (agy) in trial 3: allow only the tools of one MCP server.

agy reaches MCP tools through call_mcp_tool, after reading each tool's schema with read_file from
~/.gemini/antigravity-cli/mcp/<server>/, and it reads a long tool result back with read_file from the
conversation's .system_generated folder under ~/.gemini/antigravity-cli/brain/. Those are allowed;
every other tool (shell, file edits, browsing) is denied. Each decision is appended to the log file, if one is given.

  hooks.json: {"gate": {"PreToolUse": [{"matcher": "*", "hooks": [{"type": "command",
               "command": "python3 trial3_agy_gate.py pharo_pharo /path/to/gate.log"}]}]}}
"""

import json
import os
import sys


def main():
    server = sys.argv[1]
    log = sys.argv[2] if len(sys.argv) > 2 else None
    payload = json.load(sys.stdin)
    call = payload.get("toolCall") or {}
    name, args = call.get("name", ""), call.get("args") or {}
    root = os.path.expanduser("~/.gemini/antigravity-cli")
    schemas = os.path.join(root, "mcp", server) + os.sep
    path = os.path.realpath(str(args.get("Path") or args.get("AbsolutePath") or args.get("FilePath") or ""))
    tool_output = path.startswith(os.path.join(root, "brain") + os.sep) and "/.system_generated/" in path
    allowed = (name == "call_mcp_tool" and args.get("ServerName") == server) or \
              (name in ("read_file", "view_file") and (path.startswith(schemas) or tool_output))
    if log:
        with open(log, "a") as f:
            f.write(json.dumps({"tool": name, "args": args, "allowed": allowed}) + "\n")
    print(json.dumps({"decision": "allow"} if allowed else
                     {"decision": "deny", "reason": "only the tools of the pharo MCP server are available"}))


if __name__ == "__main__":
    main()
