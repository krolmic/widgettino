"""Shared parts of the brief's scenario runs: starting Claude Code and reading its stream-json.

run.py and grade.py import this file. It needs only the Python standard library
and the `claude` CLI.
"""
import json
import os
import re
import subprocess
import time
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WEB_TOOLS = ("WebSearch", "WebFetch")


def assertions(case):
    """The assertions of a case: one per "- " line of cases/<case>/assertions.md."""
    with open(os.path.join(HERE, "cases", case, "assertions.md")) as f:
        return [line[2:].strip() for line in f if line.startswith("- ")]


def no_other_plugins():
    """A --settings value that turns off every plugin the user enabled, so only --plugin-dir loads."""
    try:
        with open(os.path.expanduser("~/.claude/settings.json")) as f:
            enabled = json.load(f).get("enabledPlugins", {})
    except (OSError, ValueError):
        enabled = {}
    return json.dumps({"enabledPlugins": {name: False for name in enabled}})


def claude_stream(prompt, cwd, out_path, args, env=None):
    """Runs `claude -p <prompt> <args>` with stream-json output saved to out_path.

    The prompt comes first, because a variadic flag such as --allowedTools takes every
    word after it. Returns the parsed events and the wall clock in seconds.
    """
    cmd = ["claude", "-p", prompt, "--output-format", "stream-json", "--verbose",
           "--strict-mcp-config", "--settings", no_other_plugins()] + args
    run_env = dict(os.environ, CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS="0", **(env or {}))
    start = time.time()
    with open(out_path, "w") as out, open(out_path + ".stderr", "w") as err:
        subprocess.run(cmd, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out, stderr=err, env=run_env)
    seconds = time.time() - start
    return read_events(out_path), seconds


def claude_text(prompt, system, model, cwd):
    """One answer from a model with no tools, such as the simulated user or the judge."""
    cmd = ["claude", "-p", prompt, "--output-format", "json", "--model", model, "--tools", "",
           "--system-prompt", system, "--strict-mcp-config", "--settings", no_other_plugins(),
           "--no-session-persistence", "--disable-slash-commands"]
    p = subprocess.run(cmd, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, text=True)
    try:
        data = json.loads(p.stdout)
    except ValueError:
        raise RuntimeError(f"claude -p failed: {p.stdout[-500:]} {p.stderr[-500:]}")
    return data.get("result", ""), data.get("total_cost_usd", 0.0)


def read_events(path):
    events = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line.startswith("{"):
                try:
                    events.append(json.loads(line))
                except ValueError:
                    pass
    return events


def session_id(events):
    for e in events:
        if e.get("type") == "system" and e.get("subtype") == "init":
            return e.get("session_id")
    return None


def init_info(events):
    """The agents and plugins the session loaded."""
    for e in events:
        if e.get("type") == "system" and e.get("subtype") == "init":
            return {"agents": e.get("agents", []), "plugins": [p.get("name") for p in e.get("plugins", [])],
                    "model": e.get("model")}
    return {}


def final_result(events):
    """The last result event: its total_cost_usd and modelUsage cover the whole invocation."""
    results = [e for e in events if e.get("type") == "result"]
    return results[-1] if results else {}


def _blocks(event):
    content = event.get("message", {}).get("content", [])
    return content if isinstance(content, list) else [{"type": "text", "text": content}]


def result_text(block):
    """The text of a tool_result block, whose content is a string or a list of blocks."""
    content = block.get("content", "")
    if isinstance(content, str):
        return content
    return "\n".join(b.get("text", "") for b in content if isinstance(b, dict))


def visible(events):
    """What the user sees, in order: ("text", str) and ("tool", name, input) of the main agent."""
    items = []
    for e in events:
        if e.get("type") != "assistant" or e.get("parent_tool_use_id"):
            continue
        for b in _blocks(e):
            if b.get("type") == "text" and b.get("text", "").strip():
                items.append(("text", b["text"]))
            elif b.get("type") == "tool_use":
                items.append(("tool", b.get("name"), b.get("input", {})))
    return items


def main_tool_uses(events):
    """Counts of the main agent's own tool calls by name."""
    return Counter(item[1] for item in visible(events) if item[0] == "tool")


def agents(events):
    """Every agent the main agent started, with what it did, keyed by the Agent call's id."""
    found = {}
    for e in events:
        if e.get("type") == "assistant" and not e.get("parent_tool_use_id"):
            for b in _blocks(e):
                if b.get("type") == "tool_use" and b.get("name") in ("Agent", "Task"):
                    i = b.get("input", {})
                    found[b["id"]] = {
                        "subagent_type": i.get("subagent_type"), "name": i.get("name"),
                        "background": bool(i.get("run_in_background")), "prompt": i.get("prompt", ""),
                        "tool_uses": Counter(), "messages": {}, "corpus": [], "texts": [],
                        "notification": None,
                    }
    for e in events:
        parent = e.get("parent_tool_use_id")
        if parent in found:
            a = found[parent]
            if e.get("type") == "assistant":
                msg = e.get("message", {})
                a["messages"][msg.get("id")] = (msg.get("model"), msg.get("usage", {}))
                for b in _blocks(e):
                    if b.get("type") == "tool_use":
                        a["tool_uses"][b.get("name")] += 1
                        a["corpus"].append(json.dumps(b.get("input", {})))
                    elif b.get("type") == "text" and b.get("text", "").strip():
                        a["texts"].append(b["text"])
            elif e.get("type") == "user":
                for b in _blocks(e):
                    if b.get("type") == "tool_result":
                        a["corpus"].append(result_text(b))
        if e.get("type") == "system" and e.get("subtype") == "task_notification" and e.get("tool_use_id") in found:
            found[e["tool_use_id"]]["notification"] = {k: e.get(k) for k in ("status", "summary", "usage")}
    for a in found.values():
        tokens = Counter()
        for model, usage in a["messages"].values():
            tokens[model] += sum(usage.get(k, 0) or 0 for k in (
                "input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens"))
        a["model_turns"] = len(a["messages"])
        a["tokens_processed"] = dict(tokens)
        a["web_calls"] = sum(a["tool_uses"][t] for t in WEB_TOOLS)
        a["result"] = a["texts"][-1] if a["texts"] else ""
        a["tool_uses"] = dict(a["tool_uses"])
        del a["messages"], a["texts"]
    return found


def table_rows(text):
    """The body rows of the first markdown table in text, as lists of cells."""
    rows, in_table = [], False
    for line in text.splitlines():
        line = line.strip()
        if line.startswith("|") and line.endswith("|"):
            cells = [c.strip() for c in line[1:-1].split("|")]
            if all(re.fullmatch(r":?-{3,}:?", c) for c in cells if c):
                continue
            if not in_table:
                in_table = True
                continue
            rows.append(cells)
        elif in_table:
            break
    return rows


_URL = re.compile(r"https?://[^\s|)>\]`'\"]+")
_DOMAIN = re.compile(r"\b(?:[a-z0-9-]+\.)+(?:com|co|io|app|org|net|design|dev|me|ai|money|uk|de)\b", re.I)


def _norm(url):
    url = re.sub(r"^https?://", "", url.lower())
    url = re.sub(r"^www\.", "", url)
    return url.rstrip("/.,;:")


def sources(cell):
    """The URLs, or failing those the domains, that a Source cell names."""
    urls = [_norm(u) for u in _URL.findall(cell)]
    if urls:
        return urls
    return [_norm(d) for d in _DOMAIN.findall(cell)]


def names_typeface(cell):
    """Whether a typeface cell names the app's typeface, at least for its headings or its body."""
    t = cell.lower().replace("*", "").strip()
    return bool(t) and not t.startswith("unconfirmed") and "app: unconfirmed" not in t


def _raw(url):
    """A GitHub file page as the raw URL that a scout may have fetched instead."""
    m = re.match(r"github\.com/([^/]+/[^/]+)/blob/(.+)$", url)
    return f"raw.githubusercontent.com/{m.group(1)}/{m.group(2)}" if m else url


def confirmed(typeface, source, corpus):
    """A row is confirmed when it names a typeface for the app and its source appears in the scout's own tool calls or results."""
    if not names_typeface(typeface):
        return False
    text = re.sub(r"https?://(www\.)?", "", corpus.lower())
    return any(s and (s in text or _raw(s) in text) for s in sources(source))
