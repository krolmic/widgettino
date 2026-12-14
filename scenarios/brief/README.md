# Brief scenarios

These scenarios test `/widgettino:brief` with a simulated user. Run them manually as top-level `claude -p --plugin-dir` sessions so the plugin's agents are available. Compare the assertions, time and cost with the baseline. In CI, `scripts/tests/scenarios.test.sh` checks case structure and decodes the reference images without running an interview.

## Layout

| Path | Holds |
| --- | --- |
| `cases/<case>/prompt.md` | The command the user types, and the tools the session may use without asking |
| `cases/<case>/persona.md` | The simulated user's replies, by the moment they answer. `<RUN>` is the run directory |
| `cases/<case>/case.yaml` | The case's name and expected outcome |
| `cases/<case>/assertions.md` | One assertion per `- ` line. `grade.py` checks those it has a check for and has the rest judged from the transcript |
| `cases/<case>/setup.tsv` | Optional: fixture files to copy into the run directory, as `<path in fixtures/>`, a tab and `<path in the run directory>` |
| `fixtures/demo-project/` | The app every run starts from: the demo's scaffold with `.widgettino/config.yaml` and an empty design file |
| `fixtures/images/` | Two photo-free Spots designs |
| `harness.py` | Starting Claude Code, reading its stream-json and a case's assertions, shared by the scripts below |
| `run.py` | One case as a whole brief, resumed once per simulated reply |
| `grade.py` | Grades an iteration and writes its `benchmark.md` |
| `iteration-<n>/` | One iteration's runs. Only `benchmark.md` is committed; the raw output is git-ignored |

A run's session lives in a temporary folder outside this repository, so the repository's `CLAUDE.md` never loads, and other plugins the user enabled are turned off for it. MCP servers are off too (`--strict-mcp-config`). The user's own `~/.claude/CLAUDE.md` and agents still load.

## Reference images

Flutteria generated both pen.dev designs in Spots Trial 6. The plugin ships the [empty list](fixtures/images/02-spots_list-empty.png) as exported and the [new spot form](fixtures/images/07-spot_create-default.webp) as a lossless WebP encoded from `07-spot_create-default.png`.

Both cases check that the brief names the two copies in `design/references/`. In `dropped-paths-recipe-app`, the user pastes the PNG source, drops `downloads/new\ spot.webp` and asks to delete both originals. In `references-in-project-root`, the user points to the project root and asks to keep both originals. The closing lines must report what happened to them.

## Run an iteration

From the repository root. Each command prints one line per run; runs of different cases can go in parallel.

```bash
# Whole briefs, with the working tree and with a Widgettino baseline commit. The iteration 2 benchmark records the original Flutteria runs.
python3 scenarios/brief/run.py scenarios/brief/iteration-3 references-in-project-root with_skill
python3 scenarios/brief/run.py scenarios/brief/iteration-3 references-in-project-root old_skill --plugin-ref <commit>

# The fallback modes, on one case.
python3 scenarios/brief/run.py scenarios/brief/iteration-3 research-finance-no-screenshots generic_subagent --deny "Agent(widgettino:font-scout)"
python3 scenarios/brief/run.py scenarios/brief/iteration-3 research-finance-no-screenshots inline --deny "Agent,Workflow"

# Grade and compare the results with the summaries below.
python3 scenarios/brief/grade.py scenarios/brief/iteration-3
```

## Iterations

These measurements come from Flutteria. The original runs used different reference images. New runs use the two Spots designs above.

| Iteration | Date | How it ran |
| --- | --- | --- |
| [1](iteration-1/benchmark.md) | Oct 23, 2026 | Runner subagents in one session read `SKILL.md` as text and played the persona. Plugin agents did not exist, and no permission prompt or background notification reached a user. The baseline was the skill before the font change |
| [2](iteration-2/benchmark.md) | Oct 26, 2026 | `run.py` as above, after a first stage that ran the font scout alone with `scout.py`, removed once that stage was done. The baseline was the iteration 1 skill. The new skill's runs ran three times, as `-round1`, `-round2` and the final runs; its `benchmark.md` says what changed between them |
