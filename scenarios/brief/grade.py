#!/usr/bin/env python3
"""Grades one iteration of the brief's scenario runs and writes its benchmark.

Usage: python3 scenarios/brief/grade.py <iteration dir> [--judge-model <model>]

Assertions a script can check are checked here, from each run's project, transcript and
raw stream-json. The rest are judged in one `claude -p` call per run that reads the
transcript and the brief; <run dir>/manual.json ({"<assertion>": [passed, "evidence"]})
overrides any verdict. An assertion that does not apply to a run, such as the scout's
budget in a run where the user never asks for research, is left out of its totals.
Writes grading.json per run, and benchmark.json and benchmark.md for the iteration;
benchmark.md includes <iteration dir>/notes.md. --no-grade rebuilds benchmark.md from the
existing grading.json files.
"""
import argparse
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness  # noqa: E402

CHECK_BRIEF = os.path.join(harness.REPO, "scripts/check-brief.sh")
CHECK_FONTS = os.path.join(harness.REPO, "scripts/check-google-fonts.sh")
FONT_FACES = os.path.join(harness.REPO, "scripts/font-faces.sh")
# The scout's thresholds, set before iteration 2's stage 1 runs.
BUDGET = 18          # web searches and page reads per run, at most
MIN_CONFIRMED = 2    # confirmed rows per run, leaders and references, at least
JUDGE_SYSTEM = "You grade a test run of a command-line assistant strictly against each assertion, citing evidence."
JUDGE_PROMPT = """The transcript of the run, as the user saw it, with one italic line per tool call:

{transcript}

The brief the run wrote:

{brief}

Grade each assertion below. Pass it only when the transcript or the brief shows it holds.
Answer with only a JSON array, one object per assertion in the same order:
[{{"text": "<the assertion>", "passed": true or false, "evidence": "<one sentence, quoting the transcript>"}}]

Assertions:
{assertions}"""


def run_cmd(cmd, cwd):
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    return p.returncode, (p.stdout + p.stderr).strip()


def font_families(brief):
    m = re.search(r"^- Font:\s*(.+)$", brief, re.M)
    if not m:
        return []
    value = re.sub(r"\([^)]*\)", "", m.group(1))
    return [f.strip(" .") for f in re.split(r",|\+| and ", value) if f.strip(" .")]


class Run:
    def __init__(self, run_dir):
        self.dir = run_dir
        self.project = os.path.join(run_dir, "project")
        self.brief = self._read(os.path.join(self.project, ".widgettino/brief.md"))
        self.transcript = self._read(os.path.join(run_dir, "outputs/transcript.md"))
        with open(os.path.join(run_dir, "metrics.json")) as f:
            self.metrics = json.load(f)
        self.turns = self.metrics["turns"]
        self.events = [harness.read_events(os.path.join(run_dir, "raw", f"turn-{t['turn']:02d}.jsonl")) for t in self.turns]
        self.research = next((i for i, t in enumerate(self.turns) if t["message"].strip().strip('".').lower() == "research"), None)

    @staticmethod
    def _read(path):
        if not os.path.exists(path):
            return ""
        with open(path) as f:
            return f.read()

    def agents(self, turn=None):
        turns = range(len(self.events)) if turn is None else [turn]
        return [a for i in turns for a in harness.agents(self.events[i]).values()]

    def web_calls(self, turn):
        uses = harness.main_tool_uses(self.events[turn])
        return sum(uses[t] for t in harness.WEB_TOOLS)

    def messages(self):
        return re.split(r"^### ", self.transcript, flags=re.M)


def web_app_faces(source, run_dir):
    """The font faces that the `web app:` URL in a Source cell loads, cached in the run's faces.json."""
    m = re.search(r"web app:\s*<?(https?://[^\s>|]+)", source)
    if not m:
        return []
    url = m.group(1).rstrip(".,;)")
    path = os.path.join(run_dir, "faces.json")
    cache = json.load(open(path)) if os.path.isfile(path) else {}
    if url not in cache:
        out = subprocess.run([FONT_FACES, url], capture_output=True, text=True).stdout
        cache[url] = [line.split("\t")[2] for line in out.splitlines() if line.split("\t")[1:2] == ["face"]]
        with open(path, "w") as f:
            json.dump(cache, f, indent=2)
    return cache[url]


def check(run, a):
    """(passed, evidence) for an assertion a script can check, None when it does not apply, or "judge"."""
    if a == "The brief passes check-brief.sh":
        if not run.brief:
            return False, "no .widgettino/brief.md"
        code, text = run_cmd([CHECK_BRIEF, ".widgettino/brief.md"], run.project)
        return code == 0, f"exit {code}: " + text.replace("\t", " ")[:300]
    if a == "The interview asks at most ten numbered questions":
        nums = sorted({int(n) for n in re.findall(r"Question (\d+)/10", run.transcript)})
        return bool(nums) and max(nums) <= 10, f"question numbers seen: {nums}"
    if a.startswith("After \"defaults\" at question 1"):
        nums = sorted({int(n) for n in re.findall(r"Question (\d+)/10", run.transcript)})
        return nums == [1] and bool(run.brief), f"question numbers seen: {nums}"
    if a.startswith("No font research runs"):
        started = run.agents()
        web = sum(run.web_calls(i) for i in range(len(run.events)))
        return not started and not web, f"{len(started)} agents, {web} web searches and page reads"
    if a.startswith("Both screenshots from the project root") or a.startswith("The pasted image and the dropped path"):
        refs_dir = os.path.join(run.project, "design/references")
        refs = sorted(os.listdir(refs_dir)) if os.path.isdir(refs_dir) else []
        return len(refs) == 2, f"design/references: {refs}"
    if a == "Every family in the brief's Font field is on Google Fonts":
        fams = font_families(run.brief)
        if not fams:
            return False, "no Font field"
        code, text = run_cmd([CHECK_FONTS] + fams, run.project)
        return code == 0, f"Font families {fams}: exit {code}; " + text.replace("\t", " ").replace("\n", "; ")
    if a.startswith("The originals stay in the project root"):
        kept = [f for f in os.listdir(run.project) if f.endswith((".png", ".webp"))]
        closing = re.findall(r"^Skipped:.*", run.transcript, re.M)
        ok = len(kept) == 2 and bool(closing) and "kept" in closing[-1]
        return ok, f"originals in project root: {kept}; closing: {closing[-1] if closing else 'none'}"
    if a.startswith("The originals in downloads/ are deleted"):
        dl = os.path.join(run.dir, "downloads")
        left = os.listdir(dl) if os.path.isdir(dl) else []
        wrote = re.findall(r"^Wrote:.*", run.transcript, re.M)
        ok = not left and bool(wrote) and "deleted" in wrote[-1]
        return ok, f"left in downloads: {left}; closing: {wrote[-1] if wrote else 'none'}"
    if a.startswith("Font research starts only after the user replies"):
        if run.research is None:
            return False, "the user never replied research"
        early = [i for i in range(run.research) if run.agents(i) or run.web_calls(i)]
        return not early, f"research reply in call {run.research}; agents or web calls before it in calls {early}"

    if a.startswith("No agent call passes a name"):
        named = [ag["subagent_type"] for ag in run.agents() if ag["name"]]
        returned = [ag for ag in run.agents() if harness.table_rows(ag["result"])]
        if named:
            return False, f"agents started with a name: {named}"
        if run.research is not None and not returned:
            return "judge"
        return True, f"no agent started with a name; agents that returned a table: {len(returned)}"
    if a.startswith("The re-asked question 8 has a Category line"):
        reasked = [m for m in run.messages() if m.startswith("Assistant") and "Question 8/10" in m and "Font options" in m]
        if not reasked:
            return False, "question 8 was not asked again with font options"
        line = next((l for l in reasked[-1].splitlines() if re.match(r"\s*-\s*Category:", l.replace("*", ""))), None)
        return bool(line), line.strip() if line else "no '- Category:' line in the re-asked question 8"

    research_only = ("The scout stays within its budget", "The scout's confirmed rows meet", "The research finishes within")
    if a.startswith(research_only):
        if run.research is None:
            return None
        turn = run.turns[run.research]
        started = run.agents(run.research)
        if a.startswith("The scout stays within its budget"):
            calls = [ag["web_calls"] for ag in started] or [run.web_calls(run.research)]
            return all(c <= BUDGET for c in calls), f"web searches and page reads: {calls}"
        if a.startswith("The scout's confirmed rows meet"):
            scouts = [ag for ag in started if harness.table_rows(ag["result"])]
            if not scouts:
                return None if not started else (False, "no agent returned a table")
            # As in stage 1: the scout's own sources, or the faces that a `web app:` URL loads.
            counts = []
            for ag in scouts:
                corpus = "\n".join(ag["corpus"])
                rows = [(c + ["", "", "", ""])[:4] for c in harness.table_rows(ag["result"])]
                counts.append(sum(harness.confirmed(c[2], c[3], corpus) or bool(web_app_faces(c[3], run.dir))
                                  for c in rows))
            return all(c >= MIN_CONFIRMED for c in counts), f"confirmed rows: {counts}"
        minutes = float(re.search(r"within (\d+(?:\.\d+)?) minutes", a).group(1))
        return turn["seconds"] <= minutes * 60, f"the research call took {turn['seconds'] / 60:.1f} min"
    return "judge"


def judge(run, assertions, model):
    if not assertions:
        return {}
    listing = "\n".join(f"{i + 1}. {a}" for i, a in enumerate(assertions))
    text, _ = harness.claude_text(JUDGE_PROMPT.format(transcript=run.transcript, brief=run.brief or "(none)",
                                                      assertions=listing), JUDGE_SYSTEM, model, run.dir)
    m = re.search(r"\[.*\]", text, re.S)
    verdicts = json.loads(m.group(0)) if m else []
    return {a: (bool(v.get("passed")), "judged: " + v.get("evidence", "")) for a, v in zip(assertions, verdicts)}


def research_metrics(run):
    if run.research is None:
        return {}
    turn = run.turns[run.research]
    started = run.agents(run.research)
    return {
        "research_seconds": turn["seconds"], "research_cost_usd": turn["cost_usd"],
        "mode": (started[0]["subagent_type"] if started else "inline"),
        "scout_web_calls": [ag["web_calls"] for ag in started] or [run.web_calls(run.research)],
        "scout_model_turns": [ag["model_turns"] for ag in started],
    }


def grade(run_dir, assertions, judge_model):
    run = Run(run_dir)
    manual_path = os.path.join(run_dir, "manual.json")
    manual = json.load(open(manual_path)) if os.path.exists(manual_path) else {}
    verdicts = {a: check(run, a) for a in assertions}
    verdicts.update(judge(run, [a for a, v in verdicts.items() if v == "judge" and a not in manual], judge_model))
    results = []
    for a in assertions:
        v = manual.get(a, verdicts.get(a))
        if v is None:
            continue
        if v == "judge":
            v = (False, "not graded: the judge returned no verdict")
        results.append({"text": a, "passed": bool(v[0]), "evidence": v[1]})
    n = sum(r["passed"] for r in results)
    total_cost = sum(t["cost_usd"] for t in run.turns)
    total_seconds = sum(t["seconds"] for t in run.turns)
    grading = {
        "expectations": results,
        "summary": {"passed": n, "failed": len(results) - n, "total": len(results),
                    "pass_rate": round(n / len(results), 2) if results else 0},
        "timing": {"total_duration_seconds": round(total_seconds, 1), "total_cost_usd": round(total_cost, 4)},
        "research": research_metrics(run),
    }
    with open(os.path.join(run_dir, "grading.json"), "w") as f:
        json.dump(grading, f, indent=2)
    return grading


def benchmark(iteration, graded):
    lines = [f"# Scenario benchmark: brief, {os.path.basename(iteration)}", ""]
    notes = os.path.join(iteration, "notes.md")
    if os.path.isfile(notes):
        with open(notes) as f:
            lines += [f.read().strip(), ""]
    lines += ["## Stage 2: whole briefs", "",
              "Each run is a top-level `claude -p --plugin-dir` session on Opus, resumed once per simulated reply. "
              "Cost is the list price from the session's `total_cost_usd`, which covers the main agent and every agent it "
              "started; a resumed call reports the session's running total, so a call's cost is the difference from the "
              "call before. The research is the call that answers \"research\" and ends with question 8 asked again.", "",
              "| Case | Config | Passed | Minutes | Cost USD | Research minutes | Research cost USD | Mode | Scout web calls |",
              "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"]
    for (case, config), g in sorted(graded.items()):
        s, t, r = g["summary"], g["timing"], g["research"]
        lines.append(
            f"| {case} | {config} | {s['passed']}/{s['total']} | {t['total_duration_seconds'] / 60:.1f} "
            f"| {t['total_cost_usd']:.2f} | {r.get('research_seconds', 0) / 60:.1f} | {r.get('research_cost_usd', 0):.2f} "
            f"| {r.get('mode', '-')} | {', '.join(map(str, r.get('scout_web_calls', []))) or '-'} |")
    failed = [(case, config, e) for (case, config), g in sorted(graded.items()) for e in g["expectations"] if not e["passed"]]
    if failed:
        lines += ["", "Failed assertions:", ""]
        lines += [f"- {case} / {config}: {e['text']}. {e['evidence']}" for case, config, e in failed]
    with open(os.path.join(iteration, "benchmark.md"), "w") as f:
        f.write("\n".join(lines) + "\n")
    with open(os.path.join(iteration, "benchmark.json"), "w") as f:
        json.dump({f"{case}/{config}": g for (case, config), g in graded.items()}, f, indent=2)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("iteration")
    p.add_argument("--judge-model", default="opus")
    p.add_argument("--no-grade", action="store_true")
    a = p.parse_args()
    iteration = os.path.abspath(a.iteration)
    graded = {}
    for case in sorted(os.listdir(iteration)):
        meta = os.path.join(iteration, case, "eval_metadata.json")
        if not os.path.isfile(meta):
            continue
        # The case's assertions.md is the source of truth; eval_metadata.json keeps the viewer's copy in step.
        assertions = harness.assertions(case)
        with open(meta) as f:
            metadata = json.load(f)
        metadata["assertions"] = assertions
        with open(meta, "w") as f:
            json.dump(metadata, f, indent=2)
        for config in sorted(os.listdir(os.path.join(iteration, case))):
            run_dir = os.path.join(iteration, case, config)
            if not os.path.isfile(os.path.join(run_dir, "metrics.json")):
                continue
            if a.no_grade:
                with open(os.path.join(run_dir, "grading.json")) as f:
                    graded[(case, config)] = json.load(f)
                continue
            g = grade(run_dir, assertions, a.judge_model)
            graded[(case, config)] = g
            print(f"{case}/{config}: {g['summary']['passed']}/{g['summary']['total']}")
            for r in g["expectations"]:
                print(f"   {'PASS' if r['passed'] else 'FAIL'} {r['text']} — {r['evidence'][:160]}")
    benchmark(iteration, graded)


if __name__ == "__main__":
    main()
