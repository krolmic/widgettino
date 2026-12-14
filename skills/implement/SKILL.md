---
name: implement
description: Builds the app from the saved design, one run at a time, with the Bloc profile. The first run proposes the runs with scripts/propose-runs.py and the data contract from the brief and every screen's filled or default frame, asks once, and writes .widgettino/progress/<feature>.md. Each run executes its tasks in order, the data contract, the theme from .widgettino/tokens.json, the shared components, each screen through implement-screen and verify-screen with at most two fix rounds on a mismatch, playing the animations the design map lists, then the navigation, and commits every finished task as feat(<feature>): <task> when git.commit_per_task is true. The last run checks progress, the verify reports, analyze and the tests, then pushes and opens a pull request with gh, or writes its body to .widgettino/pr-body.md. A rerun resumes at the first open task and asks nothing. --screen <id> builds and verifies one screen without a progress file. Use when the user says "widgettino implement", "implement the habits feature" or "build the app from the design".
argument-hint: "[<feature>] [--screen <id>]"
metadata:
  kind: command
---

# Widgettino implement

Turn the design into the app, run by run: the data contract, the theme, the shared components, every screen built and verified against its frames, then the navigation, the checks and the pull request. The design file on disk, `.widgettino/design-map.yaml`, `.widgettino/tokens.json` and the brief are the spec; there is no plan. This command decides what to run, records progress in `.widgettino/progress/<feature>.md`, commits and reports. The primitives implement-screen and verify-screen write the screens and judge them, and the recipes under `skills/implement-screen/references/` write the data contract, the theme and the components. It never writes the design file. Run every command from the project root, and run Flutter and Dart only through the wrappers named below.

A run is a group of tasks that fits one context window and leaves the app compiling with its tests passing. The user confirms the runs once, with the data contract, on the first run; every later invocation executes the next run and asks nothing. The model cannot clear its own context, so each boundary between runs costs the user one action, and the overview shows how many there will be.

## 1. Read the config

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/check-project.sh"` first. On failure, follow the Flutteria refusal in `${CLAUDE_PLUGIN_ROOT}/references/config.md` and stop.

Follow `${CLAUDE_PLUGIN_ROOT}/references/config.md` with the command name `implement`. It needs `architecture`, `router`, `design.file`, `flutter.min_sdk`, `git.commit_per_task` and `git.open_pr`. The design file's absolute path is the project root joined with `design.file`; every later step uses it.

| Value | Do |
| --- | --- |
| `architecture` has no profile at `${CLAUDE_PLUGIN_ROOT}/profiles/<architecture>.md` | Print "implement supports the bloc architecture only; .widgettino/config.yaml has <architecture>." and stop with `Wrote: nothing`, `Skipped: implement (no profile for <architecture>)` and `Next: /widgettino:help` |
| `router` is not `go_router` | Print "implement supports go_router only; .widgettino/config.yaml has <router>." and stop the same way |
| `flutter.min_sdk` is set and below `3.41` | Print "Flutter <min_sdk> cannot set the weight of a variable font; upgrade to 3.41 or later, then set flutter.min_sdk." and stop the same way, before anything is built |
| `git.commit_per_task` or `git.open_pr` is `true`, and `git rev-parse --is-inside-work-tree` fails | Print "This project is not a git repository; run git init, or set git.commit_per_task and git.open_pr to false." and stop the same way |
| Otherwise | Open `${CLAUDE_PLUGIN_ROOT}/profiles/<architecture>.md` with Read and follow it in every step below |

## 2. Read the arguments

The arguments are `$ARGUMENTS`.

| Arguments | Runs |
| --- | --- |
| `<feature>`, a snake_case name | The next run of that feature, from step 7 |
| None | The same, with the `feature` line of `design-status.py` in step 4 as the feature |
| `--screen <id>`, with or without a feature before it | One screen, step 6; the feature names the commit |
| Anything else | Print "Usage: /widgettino:implement [<feature>] [--screen <id>]" and stop with `Wrote: nothing`, `Skipped: implement (unknown argument <argument>)` and `Next: /widgettino:implement <feature>` |

## 3. Read the brief

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-brief.sh" .widgettino/brief.md
```

| Result | Do |
| --- | --- |
| Exit 2: no `.widgettino/brief.md` | Print "No .widgettino/brief.md in this project. Run /widgettino:brief first." and stop with `Wrote: nothing`, `Skipped: implement (no .widgettino/brief.md)` and `Next: /widgettino:brief` |
| Exit 1: findings | Show them and stop with `Wrote: nothing`, `Skipped: implement (the brief failed its check)` and `Next: /widgettino:brief` |
| Exit 0, and `--screen <id>` names no screen in the output | Print "No screen <id> in .widgettino/brief.md. Its screens are <ids>." and stop with `Wrote: nothing`, `Skipped: implement (<id> is not in the brief)` and `Next: /widgettino:implement <feature>` |
| Exit 0 | `id<TAB>route<TAB>states<TAB>name`, one line per screen in inventory order. Keep it: the primitives run the same check |

Then read `.widgettino/brief.md`: the app name, the One-liner, the Core flows, every screen's Purpose, Key content and Entry points, and the Constraints.

## 4. Read the design

The design file on disk is the spec. It holds what the last save wrote, so a design changed in Pen.app since then is not in it: when the user says the design has unsaved changes, ask them to save in Pen.app first.

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/design-status.py"
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --validate
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --list
shasum -a 256 "<design file>"
```

| Result | Do |
| --- | --- |
| `design-status.py` exits 1 or 2 | Show its output and stop with `Wrote: nothing`, `Skipped: implement (<the message>)` and `Next: /widgettino:design` |
| A `system` or `screen` line is `todo` | Print "The design is not done: <detail>." and stop with `Wrote: nothing`, `Skipped: implement (the design is not done)` and `Next: /widgettino:design` |
| Its `feature` line | The feature when the arguments name none, and `<feature>` in every path below |
| The validator exits 1 with a finding about a screen frame or a node inside it | Show it and stop with `Wrote: nothing`, `Skipped: implement (the design failed its check)` and `Next: /widgettino:design --screen <id>` for the first such screen |
| The validator exits 1 with findings about other nodes | Report them under `Design findings` at the end and continue |
| `--list` | Keep the `screen` lines, with each screen's route, the `action` lines, with each element's action, target and event, and the `component` lines, with each component's id, Dart class and node |
| `shasum` | The design file's hash, compared in step 12: this command never changes the file |

Then read `.widgettino/design-map.yaml`: `screens`, each with `states` mapping each state to its frame's node id in order, `dart`, `test` and `last_synced`; `components`, with `pen_node` and `dart`; `animations`, when the animate command drew any, each with its `id`, `places`, `light` and `dark` file and `play`; and `decisions`. A design map without animations is built as before: no package, no widget and no section for them. When `.widgettino/tokens.json` does not exist, stop with `Wrote: nothing`, `Skipped: implement (no .widgettino/tokens.json)` and `Next: /widgettino:design --system`.

## 5. Open the primitives

Open each file with Read when it is first needed, and follow it for every run of it:

- Open `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen/SKILL.md` with Read and follow it once per screen, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen`.
- Open `${CLAUDE_PLUGIN_ROOT}/skills/verify-screen/SKILL.md` with Read and follow it once per screen, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/verify-screen`.
- The recipes the tasks of step 8 follow are `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen/references/data-contract.md`, `theme.md` and `components.md`. Where a recipe says what `SKILL.md` runs, it means implement-screen's `SKILL.md`, whose scripts are the plugin's `scripts/` at `${CLAUDE_PLUGIN_ROOT}/scripts/`.

Rules for every run of a primitive:

- This command is the implement command the primitives name: each returns its result to this command and prints no closing lines.
- Run them one after another, never as parallel subagents: they write the same files.
- Where a primitive repeats something this session already has, use it instead of doing it again: the config, the brief check, the design status, the validator's findings and the design map.
- Ask the user only what a primitive asks by design, such as to save in Pen.app. The data contract is asked in step 7, so implement-screen finds it written and asks nothing.

## 6. One screen

With `--screen <id>`: run the screen task of step 9 for that screen, then commit it as step 11 says when `git.commit_per_task` is true and the task changed a file, with the task name `screen <id>`. Write no progress file and open no pull request. Then go to step 12, which ends with `Next: /widgettino:implement <feature>` and no hand-off block.

## 7. The progress file

`.widgettino/progress/<feature>.md` records the run: one phase per confirmed run, one task per item, each with `Status: Open`, `Done` or `Blocked`, a `Blocker:` line while blocked and an `Assumptions:` line. It names screens and components by id and copies no route, state or content from the design.

### 7.1 The first run

When the file does not exist, propose the runs and the data contract and ask once:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/propose-runs.py" <feature>
```

One line per run, `<number><TAB><items><TAB><states>`: first the data contract, the theme and the components, then the screens grouped up to a budget of states, then `navigation, checks, pr`. Before the first task of the first run, add the packages as implement-screen's step 6 says, when `pubspec.yaml` lacks them.

Then the data contract:

| `lib/features/<feature>/domain/` | Do |
| --- | --- |
| Holds a `*_repository.dart` | The contract exists: read the entities, the interfaces and the fakes in `data/`, and summarize them in the shape below, marked "exists, kept" |
| Does not | Follow the Propose part of the data-contract recipe: the brief's Core flows and Key content, the `--text` of every screen's `filled` or `default` frame and the design map's decisions, for every screen of the feature |

Show the overview and end the turn with the question. Write nothing of the contract or the progress file until the next message answers it, also when nobody seems to be there: in a scripted session the answer arrives as the next message.

```text
Implement <feature>: <n> runs. Each run ends with one commit per task and a hand-off.

Spec: <design file> as saved on disk (unsaved changes in Pen.app are not in it), <m> screens, <k> components, .widgettino/tokens.json.
Branch: <current branch>, one commit per task<; the default branch, so the pull request needs a feature branch: create one first, or continue here and open it by hand>.

Runs:
1. data contract, theme, component button, component text_input, … (0 states)
2. screen habits_list (4 states)
3. screen habit_detail, screen habit_create (4 states)
4. navigation, checks, pr

Data contract for <feature>:
<the proposal in the shape of the data-contract recipe: Entities, Repositories with the screens that use each method, Sample content>

Reply "ok" to keep the runs and write the contract, or say what to change: "merge 2 and 3", "split 3", or a change to the contract.
```

| Reply | Do |
| --- | --- |
| "ok" | Keep the runs and the contract |
| "merge <n> and <m>" | One run with both runs' items, in order; renumber |
| "split <n>" | A screen run becomes one run per screen; a component run splits in two halves; the first run keeps the data contract and the theme together. Renumber |
| A change to the contract | Apply it and show the contract again, with the same question |
| "stop" | Stop with `Wrote: nothing`, `Skipped: implement (the runs and the data contract were not confirmed)` and `Next: /widgettino:implement <feature>` |

Then open `${CLAUDE_PLUGIN_ROOT}/templates/progress.md` with Read and write `.widgettino/progress/<feature>.md` in its layout with the file-writing tool: the title, the comment, one `## Run <n>: <items>` heading per confirmed run and one `### <task>` heading per item other than `checks` and `pr`, each with `Status: Open` and an empty `Assumptions:` line. The checks and the PR are steps of the last run, not tasks. Then execute run 1 (step 8).

### 7.2 A later run

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/progress-status.sh" <feature>
```

| Output | Do |
| --- | --- |
| `complete<TAB>…` | Every task is done: run the checks and the PR of step 10 |
| `next<TAB><task><TAB><status><TAB><run>` | Execute that run (step 8), starting at that task; a blocked task is run again, and its `Blocker:` line is replaced by the outcome |
| `missing<TAB><task><TAB><subject>` | A done task without its commit. Continue; the checks of step 10 stop on it, and the fix is a commit with that subject |
| Findings, `line <n>: …` or `<task>: …` | The file was changed by hand: show them and stop with `Wrote: nothing`, `Skipped: implement (the progress file failed its check)` and `Next: /widgettino:implement <feature>` |

Before executing, add a task for what the design gained since the file was written: a screen of the design map without a `screen <id>` task gets a run of its own before the last run, and a component of the `--list` lines without a `component <id>` task gets a run of its own before the first run that is not done. Renumber the runs. Never remove a `Done` task, and never ask about the runs or the contract again.

## 8. Execute the run

Execute the tasks of the run in file order, skipping those marked `Done`. Tell the user in one line what each task did when it finishes. For each task:

| Task | Do | Gate |
| --- | --- | --- |
| `data contract` | When the contract exists (step 7), keep it. Else follow the Write part of the data-contract recipe with the confirmed contract: the entities and interfaces in `domain/`, `lib/shared/data/fake_scenario.dart`, one `Fake<Name>Repository` per interface in `data/` with the sample content of the frames | `dart.sh format` on the files it wrote, `flutter.sh analyze` clean for them |
| `theme` | When `lib/theme/app_theme.dart` exists and both families of `fonts` in `.widgettino/tokens.json` are declared under `fonts:` in `pubspec.yaml`, keep it. Else follow the theme recipe, fetching the fonts as implement-screen's step 7 says: exit 1 blocks the task, exit 3 continues without the files and says so. Then record the `theme` entry in `.widgettino/design-map.yaml` as that step says, with the hash `pen-tokens.py --hash-file .widgettino/tokens.json` prints | format, analyze |
| `component <id>` | When `lib/shared/widgets/<dart class in snake_case>.dart` exists, keep it. Else follow the components recipe for the component's node, read with `pen-annotations.py --tree <node>`, the first one after fetching the icon font and writing the icon resolver as implement-screen's step 8 says, and register it in `.widgettino/design-map.yaml` as implement-screen's step 12 says. `component empty_state` also adds what the design map's animations need, when it lists any and a part is missing: the `lottie` package, the asset declarations, `AppAnimation` with its test and the `illustration` argument, as implement-screen's step 8 and the Animations part of the recipe say | format, analyze, and `flutter.sh test test/shared` when the task wrote the animation test |
| `screen <id>` | The screen task of step 9 | implement-screen `done`, verify-screen `done`, the report valid |
| `navigation` | The navigation task of step 10 | format, analyze, `flutter.sh test` |

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/dart.sh" format <files>
"${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" analyze
"${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" test
```

| The gate | Then |
| --- | --- |
| Passes | Set the task's `Status: Done`, write its `Assumptions:`, `none` or one `- <what>. Basis: <basis>` line per decision the task or its primitives returned, remove its `Blocker:` line if any, and commit (step 11) |
| A command fails | Read its output, change the code, and run it again: at most two fix attempts per failure, never rerunning a failed command without a change. After the second failed attempt the task is blocked |
| A primitive returns `blocked` | The task is blocked |

A blocked task gets `Status: Blocked` and one `Blocker:` line with the report: the command, both attempts, the hypothesis and what is needed. Its `Assumptions:` line stays. The run stops there: the later tasks of the run depend on it and stay `Open`. Commit the progress file as step 11 says, with the task name, so the branch records the state, then go to step 12 with `Next: /widgettino:implement <feature>` and no hand-off block. A rerun after the fix resumes at the blocked task.

A task that kept everything, because its files existed, is still marked `Done` and committed: the commit holds the progress file, so every task has its `feat(<feature>): <task>` commit for `progress-status.sh`.

**Context.** Between two tasks, when this conversation has grown long, for example because the client has compacted or summarized earlier turns, run no further task. The tasks done so far are committed, so a rerun resumes at the next open task. Go to step 12, naming the remaining tasks of this run as the next run.

## 9. The screen task

1. Run implement-screen for the screen. `blocked` blocks the task with its `Blocked:` report. Keep its `Assumptions:` lines.
2. Run verify-screen for the screen. `blocked` blocks the task the same way. Keep its verdicts and its `Findings`.
3. When `Findings` is not `none`, fix and re-verify, at most two rounds:
   - Run implement-screen again with the id and `Findings:` followed by the lines. It changes the View, the tests and, for a finding about a value every screen shares, the theme or a component, and runs the checks.
   - When its `Files:` list no `changed` file, stop the rounds: the round changed nothing.
   - Run verify-screen again with the id and `States:` followed by the states that were `mismatch`. It judges those states and any state whose composite changed, and keeps the other verdicts.
   - When the `mismatch` states and their differences are the same as before the round, stop the rounds.
4. The remaining differences stay in `.widgettino/verify/<id>/report.md`, which the pull request's Residual differences section lists. The task is done when implement-screen and verify-screen returned `done` and the report passed its check, whatever the verdicts.
5. The task's `Assumptions:` are implement-screen's lines from every round, each once.

Report the task in one line, such as "screen habits_list: built, 4 states verified: 2 match, 2 mismatch after 2 rounds, 12 tests pass."

## 10. The last run

### The navigation task

implement-screen registers each screen's route as it builds it, so this task completes the app and checks that the screens connect:

| Part | Must hold | Reference |
| --- | --- | --- |
| `lib/app/router.dart` | One `GoRoute` per screen of the design map, `path` from the `screen` lines, `name` the screen id, a literal segment before a parameter in the same position, and `initialLocation` the route of the screen whose Entry points say the app starts there, else the first screen of the brief | The route section of `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen/references/screen.md` |
| `lib/app/app.dart`, `lib/main.dart` | `App` provides one fake per repository interface of the contract with `RepositoryProvider`, once, above the router, each created with `scenario: FakeScenario.fromEnvironment`, so `--dart-define=FAKE_SCENARIO=empty` or `error` shows that state on a device; `main` registers the font licenses | The app shell section of the same reference |
| The actions | Every `navigate` and `submit` target of the `action` lines is a registered screen id or route; every `back` has a screen to return to | The Page section of the same reference |
| The flow test | `test/features/<feature>/application/<feature>_flow_test.dart`: for each repository method that writes, one test that calls it through the shared fake as the writing screen's Cubit does, then loads the reading screen's Cubit and expects the written entity in its loaded state, such as a habit created as `habit_create` creates it appearing in `HabitsListLoaded` | The profile's Repositories and fakes and Tests |

Add or change only what is missing or wrong, keep the rest, and record what the routes left open under `Assumptions:`. The gate is format, analyze and the project's tests.

### The checks

Run, in this order, from the project root:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/progress-status.sh" <feature>
"${CLAUDE_PLUGIN_ROOT}/scripts/check-verify-report.sh" <id>    # once per screen of the design map
"${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" analyze
"${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" test --exclude-tags golden
```

Stop on the first failure: show its output, and go to step 12 with `Next: /widgettino:implement <feature>` and no hand-off block. A missing commit is fixed with a commit of that subject; a report finding by `/widgettino:implement --screen <id>`; an analyzer or test failure by the user, or by a rerun that resumes at the task. Keep every command and its result line for the Evidence section.

### The pull request

```bash
git branch --show-current
command -v gh && gh auth status
gh repo view --json nameWithOwner,defaultBranchRef --jq '.nameWithOwner + " " + .defaultBranchRef.name'
```

| Situation | Do |
| --- | --- |
| `git.open_pr` is `false` | Write the body to `.widgettino/pr-body.md` and say "git.open_pr is false: the PR body is in .widgettino/pr-body.md" |
| `gh` is missing, or not authenticated | Write the body to `.widgettino/pr-body.md` and say "gh is not installed (or: not logged in; run gh auth login): push the branch and open the PR with the body in .widgettino/pr-body.md" |
| The current branch is the default branch | Write the body the same way and say a feature branch is needed for the PR |
| Otherwise | `git push -u origin <branch>`, never with `--force`. When `gh pr list --head <branch> --state open` lists a PR, write the body to a temporary file and `gh pr edit <number> --body-file <file>` when it differs from `gh pr view <number> --json body`; else `gh pr create --base <default branch> --head <branch> --title "feat(<feature>): <screen ids, comma-separated>" --body-file <file>`. Keep the URL |

Open `${CLAUDE_PLUGIN_ROOT}/templates/pr-body.md` with Read and write the body in its layout: Screens and states, from the design map and the reports; Routes, from the `screen` lines and the `navigate` and `submit` actions; Animations, one row per entry of `animations` in the design map with its places, or no such section when it lists none; Decisions & assumptions, with every item of `decisions` in the design map, the confirmed contract and every task's `Assumptions:` lines from the progress file; Verify verdicts, one section per screen from its `report.md`, each verdict labeled `self-reviewed` as there, the reason of each `unverified`, and one image per state with a `match` or `mismatch`, `https://github.com/<owner>/<repo>/blob/<branch>/.widgettino/verify/<id>/<state>.side-by-side.png?raw=true`; Evidence, the commands of the checks with their result lines, with the goldens noted as run locally; Residual differences, every difference of every `mismatch` left, or "none". The body file in `.widgettino/` is written only when its text differs from the one that exists.

## 11. Commit a task

When `git.commit_per_task` is true, after a task is marked `Done` or `Blocked`:

```bash
git add <the files the task created or changed> .widgettino/progress/<feature>.md .widgettino/design-map.yaml
git commit -m "feat(<feature>): <task>"
```

Commit on the current branch, whatever it is: this command creates, switches and deletes no branch. Stage the files the task's recipes and primitives report as created or changed, with `pubspec.yaml`, `pubspec.lock`, `assets/fonts/`, `.gitignore`, `dart_test.yaml`, `test/flutter_test_config.dart`, `test/goldens/<id>/` and `.widgettino/verify/<id>/` when the task wrote them, and the progress file and the design map. The task that declares the animation files in `pubspec.yaml` also stages those files under `assets/animations/` that git does not track yet, because the app does not build without them. Never `git add -A`: a file the task did not touch stays as it is. Check `git status --short` afterwards for a file the task wrote that is still unstaged, and add it to the commit with `git commit --amend --no-edit`. The subject is exactly `feat(<feature>): <task>`, such as `feat(habits): screen habits_list`, with no body and no attribution lines: the commit is the user's, under the git identity of the project. When `git.commit_per_task` is false, commit nothing and leave the files in the working tree.

## 12. Close

Print the summary of this run from the results the tasks returned:

- **Run**: `<n> of <m>: <items>`, or `--screen <id>`.
- **Tasks**: a table with one row per task of this run and the columns Task, Status, Did and Commit, such as "screen habits_list | Done | built 4 states, verified: 2 match, 2 mismatch after 2 rounds | feat(habits): screen habits_list".
- **Verify**: for each screen task, its verdicts, each labeled self-reviewed, and the report path; or "no screen in this run".
- **Design file**: "unchanged (<hash>)" when the hash equals step 4's, else "CHANGED: <before> → <after>", which means another process wrote it.
- **Design findings**: the validator's findings about other nodes, or "none".
- **Blocked**, only when a task is blocked: the task and its `Blocker:` line.
- **Pull request**, in the last run: the URL, or where the body was written and why.

Then end as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines:

```text
Wrote: <the files this run created or changed, comma-separated; above ten files, the folders with their counts, such as "lib/features/habits/ (9 files)", or "nothing">
Skipped: <each task kept because its files existed, such as "theme (exists)", each task not run and why, and each check not run, or "nothing">
Next: <from the table>
```

| The run ended | Before the closing lines | `Next` | Hand-off block |
| --- | --- | --- | --- |
| With every task of this run done and a later run open | The offer below | `/widgettino:implement <feature>` | Yes |
| Early, because the context grew long | The offer below, naming the remaining tasks as the next run | `/widgettino:implement <feature>` | Yes |
| With a task blocked, or a check failed | Nothing | `/widgettino:implement <feature>` | No |
| With the pull request opened or its body written | Nothing | `/widgettino:design` | No |
| After `--screen <id>` | Nothing | `/widgettino:implement <feature>` | No |

The offer, before the closing lines, names what the next run builds:

```text
Next run <n> of <m>: <items>. Reply "continue" to build it in this context, which merges it into this run in the progress file, or "stop" to leave it for later. Otherwise run /clear and the command below.
```

| Reply | Do |
| --- | --- |
| None: the user runs `/clear` and the command | The next invocation executes the next run |
| "continue" | Merge the next run into this one in the progress file: its tasks move under this run's heading, which gains its items, and the runs after it are renumbered. Then execute it (step 8) and close again |
| "stop" | Print "Stopped after run <n>. /widgettino:implement <feature> resumes with run <n+1>." |

The hand-off block for the next run, for example:

```text
To continue with a fresh context, run:

/clear

Then continue with:

/widgettino:implement habits
```
