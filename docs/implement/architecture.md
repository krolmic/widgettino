# implement architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How the `implement` command is built, as of Nov 7, 2026. The skill text in `skills/implement/SKILL.md` is the source of truth; this page explains how its parts fit together and what the first runs on the demo measured.

## Place in the workflow

```text
init ──► brief ──► design ──► implement
 done     done      done      done
```

`implement <feature>` turns the saved design into the app, one run at a time, and ends with a pull request. There is no plan: the design file, `design-map.yaml`, `tokens.json` and the brief are the spec, and the data contract, the one part the frames do not show, is proposed and confirmed once, on the first run, together with the runs.

| Artifact | Written by the command | Read by |
| --- | --- | --- |
| `.flutteria/progress/<feature>.md` | On the first run from `templates/progress.md`, then after every task | The command on every later run, `scripts/progress-status.sh`, `scripts/next-command.sh` |
| The data contract, the theme, the components | Through the recipes under `skills/implement-screen/references/`, once each | Every screen |
| The screens, the goldens, `.flutteria/verify/<screen>/` | Through `implement-screen` and `verify-screen`, once per screen plus the fix rounds | The pull request |
| `lib/app/router.dart`, `lib/app/app.dart`, the flow test | The navigation task, completing what `implement-screen` registered | The app, CI |
| One commit per task, `feat(<feature>): <task>` | After each task's gate, when `git.commit_per_task` is true | `scripts/progress-status.sh`, the pull request |
| The pull request, or `.flutteria/pr-body.md` | The last run, from `templates/pr-body.md` | The reviewer |

## Parts

| File | Role |
| --- | --- |
| `skills/implement/SKILL.md` | The command: the config gate, the arguments, the brief and the design, the progress file, the run, the screen task, the last run with the checks and the pull request, the commit and the close |
| `scripts/propose-runs.py` | The runs: the data contract, the theme and the components, in dependency order and split past a budget, then the screens grouped up to a budget of states, then the navigation, the checks and the PR |
| `scripts/progress-status.sh` | The next open task, the done tasks without their commit, and the shape of the progress file |
| `templates/progress.md` | The layout of the progress file: runs as phases, tasks with `Status`, `Blocker` and `Assumptions` |
| `templates/pr-body.md` | The layout of the pull request body: screens and states, routes, decisions and assumptions, verdicts with images, evidence, residual differences |
| `skills/implement-screen/SKILL.md`, `skills/verify-screen/SKILL.md` | The primitives the screen task runs, opened with Read, so the lines that open them say what `CLAUDE_PLUGIN_ROOT` and `CLAUDE_SKILL_DIR` stand for |
| `skills/implement-screen/references/data-contract.md`, `theme.md`, `components.md` | The recipes the first run's tasks follow, so `implement-screen` finds their output and skips them |
| `scripts/check-verify-report.sh`, `scripts/flutter.sh`, `scripts/dart.sh` | The checks before the pull request |

## Runs

A run is the unit the user confirms and the unit one context window builds. `propose-runs.py` reads the components from the design file, because the design map lists a component only once `implement-screen` has generated it, and the screens from the design map. The first run holds the data contract, the theme and up to six components; further components fill further runs; then the screens, each run taking screens while their states stay within four, a screen with more states than that alone; then the navigation, the checks and the PR. A screen's states are never split, because they share one Cubit, one state class and one View. These were the default budgets before the first full rehearsal.

The command shows the runs with the data contract and asks once; "merge 2 and 3" or "split 3" changes them, and the confirmed runs become the phases of the progress file. The checks and the PR are steps of the last run and not tasks, because `progress-status.sh`, which the checks start with, requires every task to be done. A later invocation never asks again: it runs `progress-status.sh`, executes the run that holds the first open task, and offers the next run at its end. Between runs the user runs `/clear` and the command again, which is the one action each boundary costs, or replies "continue", which merges the next run into the current one in the progress file.

## Tasks and commits

Each task has a gate: format and analyze for the data contract, the theme and a component; `implement-screen` done, `verify-screen` done and the report valid for a screen; format, analyze and the tests for the navigation. A task whose files existed is still marked done and committed, so the commit holds the progress file and every task has its `feat(<feature>): <task>` commit. A blocked task gets `Status: Blocked` and one `Blocker:` line, the run stops, the progress file is committed under the task's name, and a rerun resumes at the task.

The screen task is `implement-screen`, then `verify-screen`, then at most two fix rounds on a `mismatch`: `implement-screen` with the findings, which may change the theme or a component when a finding is about a shared value, then `verify-screen` with the mismatched states, which judges those and any state whose composite changed and keeps the other verdicts. A round that changes no file, or leaves the same differences, ends the rounds early. The differences left stay in the report and reach the pull request's Residual differences.

## Animations

Since Nov 16, 2026, the design map may list animations that the optional `animate` command drew, each with the places that show it. `implement` adds no task for them, so `propose-runs.py` proposes the same runs with and without them. The `component empty_state` task adds what they need, when the design map lists any: the `lottie` package, both files of each animation as assets, `lib/shared/widgets/app_animation.dart` with its test, and the `illustration` argument of `AppEmptyState`. It also commits the animation files that git does not track yet, because the app does not build without a declared asset. `implement-screen` does the same on its own when a part is missing, and passes `AppAnimation('<id>')` in the states that are an animation's places. The golden shows the animation's first frame, which the test clock holds, and `verify-screen` compares it with the still in the design frame. Without animations in the design map, the app gets no package, no widget and no argument for them.

The app shell reads the scenario of the fake repositories from `--dart-define=FAKE_SCENARIO=<name>`, with `loaded` as the default, so `flutter run --dart-define=FAKE_SCENARIO=empty` shows the empty state with its animation on a device.

## The pull request

The last run runs `progress-status.sh`, `check-verify-report.sh` per screen, analyze and `flutter test --exclude-tags golden`, and stops on the first failure. With `gh` authenticated and `git.open_pr` true, it pushes the current branch and creates the pull request into the default branch, or edits the open one; the images are the committed composites, referenced as `blob/<branch>/…?raw=true` so they render in the body. Without `gh`, or with `git.open_pr` false, the body goes to `.flutteria/pr-body.md`.

## Idempotence

The progress file is written once and then only changed task by task; a rerun with every task done runs the checks and the PR again and edits the pull request body only when it differs. The first run's question is asked once, because the file exists afterwards, and `propose-runs.py` refuses to propose for a feature that has one. The design file's hash is taken at the start and compared at the end: the command never writes it.

## Measured runs (Nov 7, 2026)

Headless `claude -p --plugin-dir` runs on Fable 5.1 with Claude Code 2.1.311, Flutter 3.47.6, Pen.app 1.2.22 with the demo's design open, no plugin other than Flutteria and no MCP server other than pen.dev's. Time is the wall clock, and cost is the list price from the session's `total_cost_usd`. The demo runs are on the `bloc` branch of the Flutteria demo, which already held `habits_list`, its goldens and its report from [implementation](../implement-screen/architecture.md) and [verification](../verify-screen/architecture.md), so run 1 kept most of its tasks. The scratch runs are on a copy of the demo at `main`, with no code, to exercise the paths the demo state could not.

| Run | Result | Time | Cost |
| --- | --- | --- | --- |
| `/flutteria:implement habits` on `bloc`, first turn | Overview of four runs with the existing data contract marked kept, one question, nothing written | 26 s | $0.46 |
| The same session, "ok" | Progress file written; run 1: seven tasks kept, `AppTextField` generated and registered, eight commits `feat(habits): <task>`; the offer, the closing lines and the hand-off; design hash unchanged | 103 s | $1.02 |
| `/flutteria:implement habits`, fresh session | Run 2: `habits_list` kept, verified with four `mismatch`, one fix round (the text theme's line height and letter spacing, outlined icons), re-verified: two `match`, two `mismatch` on icon glyphs; round 2 skipped because it would change nothing; one commit | 431 s | $2.98 |
| `/flutteria:implement habits`, fresh session, killed 90 s after the `habit_detail` commit | Run 3: `habit_detail` built, verified with one fix round and committed; `habit_create` not started; tree clean | 407 s | not reported, the process was stopped |
| `/flutteria:implement habits`, fresh session | Resumed at `habit_create`, `habit_detail` kept as done; built, verified with two fix rounds (the text field's height and inset), two `mismatch` left on icon glyphs; one commit | 595 s | $4.44 |
| `/flutteria:implement habits`, fresh session | Run 4: the router and the app shell kept, the flow test written, one bug fixed; 12 tasks and 12 commits complete, three reports valid, analyze clean, 37 tests pass; `bloc` pushed and a pull request opened with every section and eight images | 211 s | $1.37 |
| `/flutteria:implement --screen habit_detail` on `bloc`, after the pull request | implement-screen kept the screen, verify-screen found the goldens, exports and composites byte-identical and kept the report, one fix round changed nothing; no progress file, no commit, no pull request, `Next: /flutteria:implement habits` | 135 s | $1.25 |
| `/flutteria:implement habits` on a copy of the finished `bloc` with a local bare origin and no `gh` on the PATH | Every task done: the checks ran and passed, the body went to `.flutteria/pr-body.md` with every section, and the command said gh is not installed and how to open the pull request by hand | 147 s | $1.03 |
| The same on the copy at `main`, first turn | Overview of four runs with the data contract proposed from the brief and the frames, one question, nothing written | 48 s | $0.59 |
| The same session, "merge 2 and 3" | Progress file with three runs, run 2 holding the three screens; run 1 from scratch: the packages, the contract, the theme with Fraunces and Inter fetched, six components, eight commits | 422 s | $2.93 |
| `/flutteria:implement habits` on the copy, `fvm flutter test` stubbed to fail | Asked nothing; `habits_list` written, format and analyze clean, the tests failed twice, the task `Blocked` with its `Blocker:` line, the later tasks `Open`, the progress file committed, `Next:` without a hand-off | 287 s | $2.13 |
| The same, fresh session, the real `fvm` again | Resumed at the blocked `habits_list`: kept its files, fixed two failing tests, verified with two fix rounds, three `match`, one `mismatch`; one commit; stopped before `habit_detail` because the context had grown long, with the offer, the closing lines and the hand-off | 495 s | $4.02 |

The whole demo flow, from the first question to the pull request, cost $10.27 plus the interrupted run, in about 30 minutes of wall clock across five invocations.

## What the runs found

- **Material's text geometry.** Every text of the first demo screen was taller and wider than the design: `MaterialApp` runs `ThemeData.localize`, which merges Material's default `height` and `letterSpacing` under every style that leaves them unset, whichever way the text theme went into `ThemeData`. The fix round set each font's own line height and no letter spacing, and the theme recipe now does the same from the `height` line `fetch-fonts.sh` prints. Every other spacing of the three screens then matched within 1 px.
- **Icons are the residual difference.** The design draws lucide icons and the app the closest Material icons; after the outlined variants, what differs is glyphs Material has no twin for, such as footprints and a stroked figure, and the weight of the check mark. The fix loop stops after one round on them, because a second round would change nothing, and the pull request lists them. Decision from the Nov 10, 2026 rehearsal: Pen.app 1.2.22 draws lucide icons as glyphs of the `lucide-static` 0.563.0 icon font, so `scripts/fetch-icons.sh` bundles that font with its license, the icon resolver maps each name to its glyph, and the verify judgment counts any other glyph as a difference.
- **A blocked screen is unregistered.** `implement-screen` registers a screen in the design map only after its checks pass, so a blocked or interrupted screen leaves files without an entry. Its step 5 now treats that as a resume: keep the files, write what is missing, run the checks and register.
- **The branch.** On the copy at `main`, the model created a feature branch on its own. The overview now names the branch, and the command creates and switches no branch.
