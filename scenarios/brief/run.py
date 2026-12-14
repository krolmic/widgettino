#!/usr/bin/env python3
"""Runs one case of /widgettino:brief as a top-level Claude Code session with a simulated user.

Usage: python3 scenarios/brief/run.py <iteration dir> <case> <config> [options]

  <iteration dir>  such as scenarios/brief/iteration-2
  <case>           a folder in scenarios/brief/cases/
  <config>         the run's name in the case, such as with_skill or old_skill

Options:
  --plugin-ref <commit>     run the plugin as it was at a local commit, such as HEAD, instead of the working tree
  --deny <rules>            passed to --disallowedTools, such as "Agent,Workflow" or "Agent(widgettino:font-scout)"
  --model <model>           the session's model (default: opus)
  --persona-model <model>   the simulated user's model (default: sonnet)
  --max-replies <n>         stop after this many replies (default: 20)

Each reply is a new `claude -p --resume` call in the same session, so the plugin's agents
exist as they do for a user, and CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0 lets a long
background agent finish. The session runs in a temporary folder outside this repository,
so the repository's CLAUDE.md never loads. At the end the run is copied to
<iteration dir>/<case>/<config>/: outputs/ (transcript.md, brief.md, files.txt),
metrics.json, timing.json, raw/ (one stream-json file per call), project/ and downloads/.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness  # noqa: E402

PERSONA_SYSTEM = (
    "You play the user in a scripted test of a command-line assistant. Reply with only the text the user "
    "types: no quotes around it, no explanation, nothing else.")
PERSONA_PROMPT = """The persona file:

{persona}

The conversation so far, oldest first:

{transcript}

Write the user's reply to the last assistant message.
- When the persona has a reply for this moment, use it verbatim.
- When the persona gives a rule instead of text, write the short reply a real user would type under that rule.
- When the persona has no reply for this moment, reply "ok".
- When the last message asks the user nothing and ends the command, reply DONE."""


def frontmatter_list(text, key):
    m = re.search(rf"^{key}:\s*\[(.*)\]\s*$", text, re.M)
    return [t.strip() for t in m.group(1).split(",")] if m else []


def plugin_dir(iteration, ref):
    if not ref:
        return harness.REPO
    target = os.path.join(iteration, "plugins", ref)
    if not os.path.isdir(target):
        os.makedirs(target)
        archive = subprocess.run(["git", "-C", harness.REPO, "archive", ref], capture_output=True, check=True).stdout
        subprocess.run(["tar", "-x", "-C", target], input=archive, check=True)
    return target


def describe(name, i):
    """One italic transcript line per tool call of the main agent."""
    if name == "Bash":
        return "ran " + i.get("command", "").strip().splitlines()[0][:160]
    if name in ("Agent", "Task"):
        return (f"started agent {i.get('subagent_type')}, name {i.get('name') or 'none'}, "
                f"{'background' if i.get('run_in_background') else 'foreground'}")
    if name == "WebSearch":
        return f"searched \"{i.get('query', '')}\""
    if name == "WebFetch":
        return f"read {i.get('url', '')}"
    if name == "Read":
        return f"read {i.get('file_path', '')}"
    if name == "Skill":
        return f"loaded skill {i.get('skill', '')}"
    return name


def render(entries):
    out = []
    for role, text in entries:
        if role == "tool":
            out.append(f"_{text}_\n")
        else:
            out.append(f"### {role}\n\n{text.strip()}\n")
    return "\n".join(out)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("iteration")
    p.add_argument("case")
    p.add_argument("config")
    p.add_argument("--plugin-ref")
    p.add_argument("--deny")
    p.add_argument("--model", default="opus")
    p.add_argument("--persona-model", default="sonnet")
    p.add_argument("--max-replies", type=int, default=20)
    a = p.parse_args()

    iteration = os.path.abspath(a.iteration)
    case_dir = os.path.join(harness.HERE, "cases", a.case)
    out = os.path.join(iteration, a.case, a.config)
    if os.path.exists(out):
        sys.exit(f"{out} exists; remove it to run again")
    with open(os.path.join(case_dir, "prompt.md")) as f:
        prompt_md = f.read()
    with open(os.path.join(case_dir, "persona.md")) as f:
        persona_md = f.read()
    command = next(l for l in prompt_md.splitlines() if l.startswith("/widgettino:"))
    allowed = ",".join(frontmatter_list(prompt_md, "allowed_tools"))

    run = tempfile.mkdtemp(prefix=f"widgettino-{a.case}-")
    project = os.path.join(run, "project")
    shutil.copytree(os.path.join(harness.HERE, "fixtures", "demo-project"), project)
    setup = os.path.join(case_dir, "setup.tsv")
    if os.path.isfile(setup):
        with open(setup) as f:
            for line in f:
                if line.strip():
                    source, dest = line.rstrip("\n").split("\t")
                    os.makedirs(os.path.dirname(os.path.join(run, dest)), exist_ok=True)
                    shutil.copy2(os.path.join(harness.HERE, "fixtures", source), os.path.join(run, dest))
    persona = persona_md.replace("<RUN>", run)

    raw = os.path.join(out, "raw")
    os.makedirs(raw)
    args = ["--plugin-dir", plugin_dir(iteration, a.plugin_ref), "--model", a.model, "--allowedTools", allowed]
    if a.deny:
        args += ["--disallowedTools", a.deny]

    entries, turns, sid, message, persona_cost = [], [], None, command, 0.0
    for n in range(a.max_replies + 1):
        call = args + (["--resume", sid] if sid else [])
        events, seconds = harness.claude_stream(message, project, os.path.join(raw, f"turn-{n:02d}.jsonl"), call)
        sid = sid or harness.session_id(events)
        entries.append(("User", message))
        for item in harness.visible(events):
            if item[0] == "text":
                entries.append(("Assistant", item[1]))
            else:
                entries.append(("tool", describe(item[1], item[2])))
        result = harness.final_result(events)
        started = harness.agents(events)
        # A resumed call reports the session's running total, so a call's own cost is the difference.
        session_cost = result.get("total_cost_usd", 0.0)
        before = turns[-1]["session_cost_usd"] if turns else 0.0
        turns.append({
            "turn": n, "message": message, "seconds": round(seconds, 1),
            "cost_usd": round(max(0.0, session_cost - before), 4), "session_cost_usd": session_cost,
            "session_model_usage": result.get("modelUsage", {}),
            "main_tool_uses": dict(harness.main_tool_uses(events)), "init": harness.init_info(events) if n == 0 else None,
            "agents": [{k: v for k, v in ag.items() if k != "corpus"} | {"corpus_chars": len("".join(ag["corpus"]))}
                       for ag in started.values()],
            "is_error": result.get("is_error", True), "result": result.get("result", ""),
        })
        if not sid or not result:
            break
        last = result.get("result", "")
        if re.search(r"^Next: /widgettino:", last, re.M):
            break
        reply, cost = harness.claude_text(PERSONA_PROMPT.format(persona=persona, transcript=render(entries)),
                                          PERSONA_SYSTEM, a.persona_model, run)
        persona_cost += cost
        reply = reply.strip()
        if not reply or reply == "DONE":
            break
        message = reply

    os.makedirs(os.path.join(out, "outputs"))
    with open(os.path.join(out, "outputs", "transcript.md"), "w") as f:
        f.write(render(entries))
    brief = os.path.join(project, ".widgettino", "brief.md")
    if os.path.isfile(brief):
        shutil.copy2(brief, os.path.join(out, "outputs", "brief.md"))
    files = subprocess.run("find project/design downloads -type f 2>/dev/null | sort; ls -A project",
                           shell=True, cwd=run, capture_output=True, text=True).stdout
    with open(os.path.join(out, "outputs", "files.txt"), "w") as f:
        f.write(files)
    shutil.copytree(project, os.path.join(out, "project"))
    if os.path.isdir(os.path.join(run, "downloads")):
        shutil.copytree(os.path.join(run, "downloads"), os.path.join(out, "downloads"))
    else:
        os.makedirs(os.path.join(out, "downloads"))

    metrics = {"case": a.case, "config": a.config, "plugin_ref": a.plugin_ref or "working tree", "model": a.model,
               "deny": a.deny, "session_id": sid, "run_dir": run, "persona_cost_usd": round(persona_cost, 4),
               "turns": turns}
    with open(os.path.join(out, "metrics.json"), "w") as f:
        json.dump(metrics, f, indent=2)
    total_seconds = sum(t["seconds"] for t in turns)
    with open(os.path.join(out, "timing.json"), "w") as f:
        json.dump({"total_duration_seconds": round(total_seconds, 1), "duration_ms": int(total_seconds * 1000),
                   "total_cost_usd": round(turns[-1]["session_cost_usd"] if turns else 0.0, 4)}, f, indent=2)
    with open(os.path.join(iteration, a.case, "eval_metadata.json"), "w") as f:
        json.dump({"eval_name": a.case, "prompt": f"{command}\n\n(simulated user)\n{persona_md}",
                   "assertions": harness.assertions(a.case)}, f, indent=2)
    print(f"{a.case}/{a.config}: {len(turns)} calls, {total_seconds / 60:.1f} min, "
          f"${turns[-1]['session_cost_usd'] if turns else 0.0:.2f}, session {sid}")


if __name__ == "__main__":
    main()
