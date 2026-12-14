---
name: adopt
description: Carries a change made in the code Widgettino built back into the saved design, one direction only, from code to design. It refuses unless the whole design is in step with the code and Pen.app holds no unsaved edits, renders every built screen's goldens again, and scripts/adopt-status.py decides which states the code now draws differently and where each change was made, in a component, the theme, a screen's files or another widget. The command prints the plan with the runs it proposes, asks once, and then edits the design in Pen.app, the tokens first, then the components, then the screens: the variables in both modes for a theme change, with .widgettino/tokens.json and the brief's Colors line, a component's node once for a shared widget, and each screen's frames through adopt-screen, which draws a frame for a new state and deletes the frame of a removed one. verify-screen checks every touched screen against its goldens with at most two fix rounds, each part records its hash and a decision in .widgettino/design-map.yaml and is committed as feat(<feature>): adopt <part>, and the run ends with a pull request or a comment on the branch's open one. It never changes the code, and writes nothing when the design changed too or a widget holds a literal color. --screen <id> adopts one screen's own changes; --continue runs the next confirmed run. Use when the user says "widgettino adopt", "adopt the code change into the design" or "carry the code change back into the design".
argument-hint: "[--screen <id>] [--continue]"
metadata:
  kind: command
---

# Widgettino adopt

Carry a change made in the code Widgettino built back into the saved design. The goldens show what the code draws, `scripts/adopt-status.py` compares them with Widgettino's last commit for each screen and says where each change was made, and this command plans, asks once, and then edits the design through the pen.dev MCP: the variables, a component's node, and each screen's frames through the primitive adopt-screen. verify-screen checks every touched screen against the goldens. Adopt goes one way, from the code to the design: this command never edits a file under `lib/` or a test, and it runs only on a design that is in step with the code, so a run never merges the two sides. Run every command from the project root, and run Flutter and Dart only through the wrappers named below.

There is no progress file. Each adopted part is committed, and those commits are the next run's baselines: a rerun continues at the first part not yet adopted, and a rerun on an adopted project writes nothing.

## 1. Read the config

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/check-project.sh"` first. On failure, follow the Flutteria refusal in `${CLAUDE_PLUGIN_ROOT}/references/config.md` and stop.

Follow `${CLAUDE_PLUGIN_ROOT}/references/config.md` with the command name `adopt`. It needs `architecture`, `router`, `design.file`, `git.commit_per_task` and `git.open_pr`. The design file's absolute path is the project root joined with `design.file`; every later step uses it. Its value as the config writes it, such as `design/app.pen`, is `<design.file>` in what this command prints.

| Value | Do |
| --- | --- |
| `architecture` has no profile at `${CLAUDE_PLUGIN_ROOT}/profiles/<architecture>.md` | Print "adopt supports the bloc architecture only; .widgettino/config.yaml has <architecture>." and stop with `Wrote: nothing`, `Skipped: adopt (no profile for <architecture>)` and `Next: /widgettino:help` |
| `router` is not `go_router` | Print "adopt supports go_router only; .widgettino/config.yaml has <router>." and stop the same way |
| Otherwise | Continue. adopt-screen reads the profile; this command does not need it |

## 2. Read the arguments

The arguments are `$ARGUMENTS`.

| Arguments | Adopts |
| --- | --- |
| None | Every change, in the runs of step 7 |
| `--screen <id>` | That screen's own changes, in one run. The tokens and the components are left alone |
| `--continue` | The next run of a plan confirmed before, without asking (step 9) |
| Anything else | Print "Usage: /widgettino:adopt [--screen <id>] [--continue]" and stop with `Wrote: nothing`, `Skipped: adopt (unknown argument <argument>)` and `Next: /widgettino:adopt` |

## 3. Check the project

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/design-status.py"
```

Its `feature` line names the feature, `<feature>` in every path and commit below. When it exits 1 or 2, or prints no `feature` line, show its output and stop with `Wrote: nothing`, `Skipped: adopt (<the message>)` and `Next: /widgettino:design`. Then read `.widgettino/design-map.yaml`: `screens`, each with `states`, `dart`, `test` and `last_synced`; `components`, each with `pen_node` and `dart`; `theme`; and `decisions`.

Check in this order, and stop at the first that applies, with `Wrote: nothing` and no hand-off block:

| Finding | Print | `Skipped` | `Next` |
| --- | --- | --- | --- |
| No screen of the design map has `dart` set | "No screen is built yet. adopt carries a change of the built code into the design; implement builds the code." | `adopt (no screen is built)` | `/widgettino:implement <feature>` |
| `--screen <id>` names no screen of the design map | "No screen <id> in .widgettino/design-map.yaml. Its screens are <ids>." | `adopt (<id> is not in the design map)` | `/widgettino:adopt` |
| `--screen <id>` names a screen without `dart` | "<id> is not built yet, so there is no code to adopt." | `adopt (<id> is not built)` | `/widgettino:implement --screen <id>` |
| `git rev-parse --is-inside-work-tree` fails | "This project is not a git repository. adopt finds what changed in the code through Widgettino's commits and commits each adopted part: run git init and commit the project first." | `adopt (not a git repository)` | `/widgettino:adopt` |
| `git status --porcelain -- lib test pubspec.yaml "<design.file>" .widgettino/design-map.yaml .widgettino/tokens.json .widgettino/brief.md` lists a file | "These files have uncommitted changes: <files>. adopt adopts committed code only, into a design that git can show and undo: commit them first." | `adopt (uncommitted changes in <files>; commit them first)` | `/widgettino:adopt` |

## 4. Save what Pen.app holds

Follow the document sentinel in `${CLAUDE_PLUGIN_ROOT}/references/pen-document.md`. Where it says to stop, stop with `Wrote: nothing`, `Skipped: adopt (<its message>)` and `Next: /widgettino:adopt`. Then save the document, so that the design-side check of step 5 sees what Pen.app holds:

```bash
shasum -a 256 "<design file>"
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-save.sh" "<design file>"
shasum -a 256 "<design file>"
```

A save without unsaved edits leaves the file's hash unchanged (`${CLAUDE_PLUGIN_ROOT}/references/pen-save.md`), so the hash says whether Pen.app held edits:

| Result | Do |
| --- | --- |
| Exit 0, the hash unchanged | No unsaved edits: continue |
| Exit 0, the hash changed | Print "Pen.app held unsaved edits to <design.file>. They are saved in the file now. Commit them, or discard them: run git restore <design.file>, close the document's tab in Pen.app (File → Close Tab), then run /widgettino:adopt again, which opens it. Pen.app does not reload a file that git restores, and its next save would write the edits back." This way is verified (`${CLAUDE_PLUGIN_ROOT}/references/pen-save.md`); name no other. Then stop with `Wrote: nothing`, `Skipped: adopt (Pen.app held unsaved edits; they are saved in <design.file> now; commit or discard them first)` and `Next: /widgettino:adopt` |
| Exit 1, 3 or 4 | The bridge cannot save. Name its fix as `pen-save.md` says for exit 3 and 4, ask "Save <design file> in Pen.app (File → Save, or ⌘S), then tell me when it is saved." and wait. Then hash the file again: unchanged means no unsaved edits, changed means the stop above |
| Exit 2 | Fix the call: the design file comes from `design.file` |

## 5. Check that the design is in step

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/sync-status.py"
"${CLAUDE_PLUGIN_ROOT}/scripts/adopt-status.py"
```

Both only read. Take only the `component` and `source` lines of `adopt-status.py` here: they come from the saved design file and git. Its `screen` and `run` lines come from the goldens, which step 6 renders first. When either script exits 1 or 2, show its output and stop with `Wrote: nothing`, `Skipped: adopt (<the message>)` and `Next: /widgettino:adopt`.

The design changed since the last sync when a line says so:

| Line | Changed in the design |
| --- | --- |
| A `screen` line of `sync-status.py` whose kind is not `unchanged` | That screen: its kind and detail |
| An `unlisted` line | Its screen: "the frame <frame name> is not in the design map" |
| `tokens changed` | The tokens |
| `tokens unrecorded` | The tokens, unless `pen-tokens.py "<design file>" --hash` prints what `pen-tokens.py --hash-file .widgettino/tokens.json` prints, through `"${CLAUDE_PLUGIN_ROOT}/scripts/pen-tokens.py"`: then they are in step |
| `component <id> changed` of `adopt-status.py` | That component: its detail |
| `component <id> no baseline` | Nothing: the plan names it (step 9) |

When nothing changed in the design, continue with step 6. Otherwise write nothing, and print one list of every part that changed on both sides and every part that changed in the design only:

```text
changed on both sides:
  card: design radius 12; code radius 24 + shadow (lib/shared/widgets/app_card.dart:18)
  brews_list: design redesigned; code padding (brews_list_view.dart:41), card
changed in the design only:
  (none)
```

- A part changed on both sides when a `source` line names it: a screen by its `source screen` line or a `source component` line of a component its frames hold, a component by its `source component` line, the tokens by the `source theme` line.
- The code side names each file with the first line `git diff -U0 <the part's last Widgettino commit> HEAD -- <file>` changes and what it sets, in a few words. The design side of a screen is its kind; of a component, what differs between `pen-annotations.py --tree <pen_node>` of the saved file and of the file in its last commit, written to `.dart_tool/widgettino/adopt/` with `git show` and removed afterwards; of the tokens, the variables whose values differ from `.widgettino/tokens.json`.

Then say: "/widgettino:sync makes the design win: it carries the design into the code and names each code edit it overrides. To make the code win instead, undo the design change in Pen.app, save, commit, and run /widgettino:adopt." End with `Wrote: nothing`, `Skipped: adopt (the design changed since the last sync)` and `Next: /widgettino:sync`, and no hand-off block.

## 6. Render the goldens

Render what the code draws now. The built screens are those whose `dart` and `test` are set and exist. For each of them with a golden test, `test/goldens/<id>_golden_test.dart`, remove its PNGs, so that a state without a golden test any more shows as a removed file, then run every such golden test in one command:

```bash
rm -f test/goldens/<id>/*.png
"${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" test --update-goldens --tags golden <each golden test, space-separated>
"${CLAUDE_PLUGIN_ROOT}/scripts/adopt-status.py"
```

A built screen without a golden test keeps its PNGs, and the plan says `<id>: no golden test, so adopt cannot see what its code draws`.

**Restoring the goldens.** From here on, every stop and a declined plan restore the goldens, so the working tree is as it was before the run. Step 3 found no uncommitted or untracked file under `test/`, so this removes only what the render wrote:

```bash
git restore --source=HEAD --worktree -- test/goldens
git clean -fq -- test/goldens
```

| Result | Do |
| --- | --- |
| The golden tests fail | Restore the goldens. Print "The golden tests fail: <the first error>. adopt reads what the code draws from them, and it never changes the code: fix the tests and commit, then run /widgettino:adopt again." and stop with `Wrote: nothing`, `Skipped: adopt (the golden tests fail)` and `Next: /widgettino:adopt` |
| `adopt-status.py` exits 1 or 2 | Restore the goldens, show its output and stop with `Wrote: nothing`, `Skipped: adopt (<the message>)` and `Next: /widgettino:adopt` |
| It prints its lines | Continue |

The lines are `screen<TAB>id<TAB>kind<TAB>detail`, `source<TAB>kind<TAB>id<TAB>files<TAB>states` (the states only for a component), `component<TAB>id<TAB>kind<TAB>detail` and `run<TAB>number<TAB>items<TAB>units`. Take every kind, state and source from them and never decide one another way. A change that no golden shows, such as logic in a Cubit, is not adopted.

**Colors live in the theme.** When a `run` line is printed, check every file under `lib/` outside `lib/theme/` that a `source` line names:

```bash
grep -nE '(^|[^A-Za-z0-9_])(Color\(0x|Color\.from(ARGB|RGBO)\(|Colors\.[a-z])' <the files> | grep -v 'Colors\.transparent'
```

A line it prints stops the run before the plan: restore the goldens, print one line per color, `<file>:<line>: <the literal> is not a theme color; move it into lib/theme/ and commit`, and stop with `Wrote: nothing`, `Skipped: adopt (a literal color outside lib/theme/)` and `Next: /widgettino:adopt`.

## 7. Sort the lines

| Line | This run |
| --- | --- |
| `screen … unchanged` | Leaves the screen as it is |
| `screen … changed`, `screen … states changed` | A screen part: verified against its goldens, and its frames edited where its own code or a shared widget changed them |
| `screen … not built` | Leaves it: implement builds it |
| `screen … no baseline` | Skips it, and the plan names it with the reason |
| `source …` | Says where a change was made: the plan names it as the part's source |
| `component … no baseline` | The plan names it: its design side could not be compared |
| `run` | The runs: this invocation adopts the items of the first `run` line, `theme`, `component <id>` and `screen <id>` |

Without a `run` line nothing changed that a golden shows: restore the goldens, print the plan of step 9 without its question and go to step 12 with `Wrote: nothing`.

With `--screen <id>`, the run is that screen alone, and only when its own files explain its change. Restore the goldens and stop with `Wrote: nothing` and `Next: /widgettino:adopt` when:

| The lines | `Skipped` |
| --- | --- |
| Its `screen` line is `unchanged` | `adopt (<id> shows the code already)` |
| Its `screen` line is `no baseline` | `adopt (<id> has no baseline: <reason>)` |
| A `source component` line names one of its states, a `source theme` line is printed, a `source widget` line names a file that its View or Page imports (`grep -l "<file name>" <View> <Page>`), or no `source screen` line names it | `adopt (<id> changed through <component <id>, the theme or the file>, which other screens share; adopt it with every part it touches)` |

The screens only in the code are the route names in `lib/app/router.dart` that no screen of the design map has as its id: `grep -oE "name: *['\"][a-z][a-z0-9_]*['\"]" lib/app/router.dart`. adopt draws no new screen.

## 8. Read what the plan needs

Open the primitives when they are first needed, and follow each for every run of it:

- Open `${CLAUDE_PLUGIN_ROOT}/skills/adopt-screen/SKILL.md` with Read and follow it once per screen part, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/adopt-screen`.
- Open `${CLAUDE_PLUGIN_ROOT}/skills/verify-screen/SKILL.md` with Read and follow it once per screen part, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/verify-screen`.

Rules for every run of a primitive:

- This command is the adopt command that adopt-screen names, and it stands where verify-screen names the implement command: each primitive returns its result to this command and prints no closing lines.
- Run them one after another, never as parallel subagents: they write the same files.
- Where a primitive repeats something this session already has, use it instead of doing it again: the config, the lines of the scripts, the design map, the frames and the files already read.

A part's last Widgettino commit is the newest commit `git log -1 --format=%H --extended-regexp --grep=<pattern>` finds: for the theme `^feat\(<feature>\): (theme|sync theme|adopt theme)$`, for a component `^feat\(<feature>\): (component|adopt component) <id>$`, and for a screen, its baseline, `^feat\(<feature>\): (screen|sync|adopt) <id>$`. Then, for each part of this run, before anything is written:

| Part | Read | Keep for the plan |
| --- | --- | --- |
| `theme` | `git diff <its last commit> HEAD -- lib/theme/`, with each Dart name mapped to its variable as `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen/references/theme.md` maps tokens to the theme | Each variable whose value changes, in each mode, and each new one, named after the Dart name with its group's prefix, such as `AppColors.cardShadow` as `--card-shadow` and `AppSpacing.xxl` as `--space-xxl`. A font family counts only when the theme declares it, as `--font-primary` or `--font-secondary` |
| `component <id>` | `git diff <its last commit> HEAD -- <its dart>`, and `pen-annotations.py "<design file>" --tree <pen_node>` | Each change of the node and its parts. A value that a variable holds is bound to it, whether the code names the theme, such as `AppRadius.l`, or writes the number; any other number is written as it is and named, `radius 24 (no --radius-* holds it)`. A color is the variable of the theme color the code reads, new ones included |
| `screen <id>` with a `source screen` line, or a state only the goldens have | adopt-screen with the id and `Plan:` | Its `Edits`, `New states`, `Removed states` and `Actions` |
| Any other `screen <id>` | Nothing | Its frames follow the variables and the components; verify-screen judges them |

Then compare the Flutter version: `.fvmrc` at the baseline of each screen of this run, through `git show <baseline>:.fvmrc`, with the file now, or without `.fvmrc` the `flutter:` line under `sdks:` in `pubspec.lock`. When one differs, the plan warns that goldens rendered with another Flutter version may differ without a code change.

## 9. Show the plan and ask once

Print the plan and end the turn with the question. Write nothing until the next message answers it, also when nobody seems to be there: in a scripted session the answer arrives as the next message.

```text
Adopt <feature>: the code into the design as Pen.app saved it in <design.file>.

tokens: --primary #C67C4E → #B5683A (lib/theme/app_colors.dart)
card: radius 24 (no --radius-* holds it), shadow --card-shadow (lib/shared/widgets/app_card.dart) → brews_list.filled, brew_detail.default
brews_list: changed (brews_list_view.dart)
  padding 24 → $--space-xl
brew_detail: changed (card)
brew_edit: +saving (a state in the code)
brews_list: -error (no longer in the code; its frame will be deleted)

Unchanged: brew_create
Only in the code: settings (adopt draws no new screen)
Not adopted: brew_stats (no baseline: <reason>)
Warning: Flutter 3.50.0 at the baseline, 3.51.0 now (.fvmrc): a golden may differ without a code change.

Runs:
1. theme, component card
2. screen brews_list, screen brew_detail (7 units)
3. screen brew_edit (6 units)

Each part is edited in Pen.app, saved<, verified against the goldens> and committed as feat(<feature>): adopt <part>. The code is not changed.
About <minutes> minutes and $<cost> at list price: about 1.5 minutes and \$1 per run<, 1 minute and \$0.75 for the theme><, 1 minute and \$0.50 per component><, 1 minute and \$0.75 per screen that is only verified><, 2 minutes and \$1.50 per screen whose frames are edited><, 3 minutes and \$2.50 per screen that gains a state>.

Reply "ok" to adopt every run, or "stop" to change nothing.
```

- `tokens:` with each variable that changes, both modes when both change, at most five and then "and <n> more", and the files of the `source theme` line.
- One line per component part: its changes, the file, and after `→` the states its `source component` line names.
- One line per screen part, in the design map's order: `<id>: changed (<sources>)`, where the sources are the file names of its `source screen` line, the components whose line names its states, `theme`, and the files of `source widget` lines its View or Page imports. Under it, indented, adopt-screen's edits for this run, each number no variable holds marked as for a component. A state only the goldens have is its own line, `<id>: +<state> (a state in the code)`, and a state only the design map has, `<id>: -<state> (no longer in the code; its frame will be deleted)`.
- `Unchanged:`, `Only in the code:` and `Not adopted:` with the `no baseline` screens and components and their reasons, each only when it has an entry, then the warning about the Flutter version when step 8 found one.
- `Runs:` only when there are two or more `run` lines, numbered as the script numbers them, with the units of each screen run. The plan of a later run lists only what is left, which the script numbers from 1 again, so with `--continue` the heading is `Runs left:`, and the summary and the ending never give a run a number: they say "this run", "the next run" and how many runs are left, and a part of a later run is skipped as "<part> (a later run of this plan)".
- The words in angle brackets only when they apply: "verified against the goldens" when this run has a screen part, and the commit clause when `git.commit_per_task` is true.
- The line about time and cost, at list price as measured on Dec 12, 2026 (`docs/adopt/architecture.md`): adopting takes time and money, so the question says how much for every run of the plan. Count each `run` line, the theme when an item is `theme`, each `component <id>` item, and each screen part of every run, from the script's lines, since the plan shows adopt-screen's edits for this run's screens only: a state only the goldens have makes it a screen that gains a state; else a `source screen` line or a state only the design map has, a screen whose frames are edited; else a screen that is only verified. `<minutes>` adds 1.5 per run, 1 for the theme, 1 per component, and 1, 2 and 3 for the three kinds of screen; `<cost>` adds 1, 0.75, 0.50, 0.75, 1.50 and 2.50 for the same, written with two decimals. Round the minutes to a whole number, and name only the rates the plan has, the run's always.

| Reply | Do |
| --- | --- |
| "ok" or "yes" | Adopt, from step 10. The answer covers every run of the plan and the deletion of every frame it names |
| "stop" or "no" | Restore the goldens and stop with `Wrote: nothing`, `Skipped: adopt (declined)` and `Next: /widgettino:adopt` |
| A selection, such as "only the card" | Say "adopt takes every change, or one screen's own changes with /widgettino:adopt --screen <id>." and ask again |

With `--continue`, print the plan and adopt without asking, unless no `feat(<feature>): adopt …` commit exists yet, or a commit after the newest one changes `lib/` or `test/`: `git log --format=%h <that commit>..HEAD -- lib test` prints a line. The code changed since the plan was confirmed then, so ask again.

## 10. Adopt

The order is fixed: the theme, then the components, then the screens in the design map's order. Before the first write, call `read_skill` for `pen-schema.md`, `execute.md`, `guide/design-system.md` and `guide/components.md`, unless this session has read them, then follow the document sentinel again and record the design file's hash, as step 1 of Save in `${CLAUDE_PLUGIN_ROOT}/references/pen-save.md` says. Its rules for every `execute` call and for a failed write apply to every write below. Tell the user in one line what each part did when it finishes.

Rules for every write of this command, as design-system writes the variables and the components:

- Change what the plan names and nothing else. `Update` a node in place; never `Replace` or `Delete` a component's root, whose id is the design map's `pen_node` and every instance's `ref`, and never `Copy`.
- Bind every color, gap, padding, radius, font size and font family to a variable, as `"$--primary"`. A literal is written only where the plan named it.
- Give every inserted node a human-readable `name`, and every text a `fill`.
- End each call with `TakeScreenshot` of what it changed, and check its layout at the start of the next call, `Get(<id>,(n,c)=>c.problems&&Print(n.name,"|",c.parentCtx?.node.name,"|",c.problems))`, fixing what it reports with `Update`, at most two rounds.

After each part, save the design as Save in `pen-save.md` describes, with the bridge at `${CLAUDE_PLUGIN_ROOT}/scripts/pen-save.sh`, and validate it with `"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --validate`. Fix a finding about the part's nodes in the document, save and validate again, at most two rounds; report a finding about other nodes and leave it. A part whose findings remain after the second round is blocked.

### 10.1 The theme

1. One `execute` call with `SetVariables` holding only the variables the plan changes or adds, keyed by name. A color takes both modes, `{type: "color", value: [{value: "#RRGGBB", theme: {mode: "light"}}, {value: "#RRGGBB", theme: {mode: "dark"}}]}`, with the theme's value for each; a number or a font family takes a plain `value`. Never pass `replace: true`. `scripts/fetch-fonts.sh` does not run: the code has the font files already.
2. Save and validate as above.
3. Write the tokens and record them:

   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/pen-tokens.py" "<design file>" --write .widgettino/tokens.json
   "${CLAUDE_PLUGIN_ROOT}/scripts/pen-tokens.py" --hash-file .widgettino/tokens.json
   ```

   Exit 1 of the first blocks the theme. Set the top-level `theme` entry of `.widgettino/design-map.yaml` to the printed hash with the file-writing tool, as the sync command records it: `theme:` with `dart: lib/theme/app_theme.dart` and `last_synced: "<the hash>"`, keeping an existing `dart`.
4. When the light value of `--primary` or `--accent` changed, set the value that the `Colors` line of `.widgettino/brief.md` gives that color, `primary #…` or `accent #…`, to the new one, and keep the rest of the line, so that a later `design --system` keeps the adopted colors. The line may hold an older value than the variable did, because sync does not write the brief.
5. Add one line to `decisions`: `"system: <each variable and its new values>. Basis: adopted from <the files> (<the newest commit that changed them, abbreviated>)"`.
6. Commit as step 11 says, with the task `adopt theme`.

### 10.2 A component

1. One `execute` call for the component: `Update` its root and parts with the plan's values, `Insert` a part the code added, and `Delete` a part the code removed. A shadow is an effect whose color is bound to its variable, written as `pen-schema.md` writes effects.
2. Save and validate as above. The instances in every frame follow the node.
3. Add one line to `decisions`: `"<id>: <what changed>. Basis: adopted from <its dart> (<the newest commit that changed them, abbreviated>)"`.
4. Commit as step 11 says, with the task `adopt component <id>`. No screen is verified here: the screens whose states the component explains are screen parts of their own.

### 10.3 A screen

1. Run adopt-screen for the screen with the id alone: the plan is confirmed, the deletions of its frames included. `blocked` blocks the part with its `Blocked:` report.
2. Run verify-screen for the screen. `blocked` blocks the part the same way. Keep its verdicts and its `Findings`.
3. When `Findings` is not `none`, fix and verify again, at most two rounds:
   - Run adopt-screen again with the id and `Findings:` followed by the lines. It changes the frames, never the code.
   - When its `Frames:` list no `changed` or `created` frame, stop the rounds: the round changed nothing.
   - Run verify-screen again with the id and `States:` followed by the states that were `mismatch`.
   - When the `mismatch` states and their differences are the same as before the round, stop the rounds.
4. The screen is adopted when adopt-screen and verify-screen returned `done` and the report passed its check, whatever the verdicts: the differences that remain stay in `.widgettino/verify/<id>/report.md` and in the list of step 12. Then, and only then, hash its frames, with the states as adopt-screen left them in the design map, and set the screen's `last_synced` to the hash, as a double-quoted string, with the file-writing tool:

   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/pen-hash.py" "<design file>" <node id of each state, in the order of states>
   ```

5. Add one line to `decisions`: `"<id>: <what changed in the frames, or that they follow the components and the theme>. Basis: adopted from <the files> (<the newest commit that changed them, abbreviated>)"`.
6. Commit as step 11 says, with the task `adopt <id>`.

Report each screen in one line, such as "brews_list: adopted, 2 frames changed, 4 states verified: 4 match."

### A blocked part

The design file holds every part, so adopt no further part after one is blocked. Its edits stay uncommitted, for the user to look at. The ending prints, before the closing lines: "The edits of <part> are not committed. To discard them, run git restore <design.file> .widgettino/design-map.yaml .widgettino/brief.md .widgettino/tokens.json, close the document's tab in Pen.app (File → Close Tab) and open <design.file> again. Pen.app does not reload a file that git restores, and its next save would write the edits back." This way is verified (`${CLAUDE_PLUGIN_ROOT}/references/pen-save.md`); name no other.

### Context

Between two parts, when this conversation has grown long, for example because the client has compacted or summarized earlier turns, adopt no further part. Every part adopted so far is committed, so `/widgettino:adopt --continue` continues at the next one. Go to step 12.

## 11. Commit

When `git.commit_per_task` is true, after a part is adopted:

```bash
git add "<design.file>" .widgettino/design-map.yaml <the part's other files>
git commit -m "feat(<feature>): <task>"
```

The part's other files are `.widgettino/tokens.json` for the theme, `.widgettino/brief.md` when the part changed it, and for a screen `test/goldens/<id>/`, whose PNGs the render wrote, and `.widgettino/verify/<id>/`, with `.gitignore` when verify-screen added to it. Commit on the current branch, whatever it is: this command creates, switches and deletes no branch. Never `git add -A`: a file the part did not touch stays as it is. Check `git status --short` afterwards for a file the part wrote that is still unstaged, and add it with `git commit --amend --no-edit`. The subject is exactly `feat(<feature>): adopt theme`, `feat(<feature>): adopt component <id>` or `feat(<feature>): adopt <id>`, with no body and no attribution lines: the commit is the user's, under the git identity of the project. These commits are the baselines of the next run, of sync-screen and of `next-command.sh`.

A blocked part is not committed. When `git.commit_per_task` is false, commit nothing and leave the files in the working tree.

## 12. Publish and close

Restore the goldens of every screen this run did not adopt, as step 6 does, limited to `test/goldens/<id>` for each; when this run adopted nothing, restore all of them. Hash the design file again.

### The list

A run that adopted nothing publishes nothing. Otherwise open `${CLAUDE_PLUGIN_ROOT}/templates/adopt-report.md` with Read and write the list in its layout: one entry per part this run adopted, with the code change and its file and line, what changed in the design, and for a screen the verify verdicts, each labeled `self-reviewed`, and one side-by-side image per state; then the parts skipped or blocked.

```bash
git branch --show-current
command -v gh && gh auth status
gh repo view --json nameWithOwner,defaultBranchRef --jq '.nameWithOwner + " " + .defaultBranchRef.name'
gh pr list --head <branch> --state open --json number,url
```

| Situation | Do |
| --- | --- |
| `git.commit_per_task` is `false` | Write the list to `.widgettino/adopt-report.md` and say "git.commit_per_task is false: nothing was committed or pushed; the list is in .widgettino/adopt-report.md" |
| `git.open_pr` is `false` | Write the list to that file and say "git.open_pr is false: the list is in .widgettino/adopt-report.md" |
| `gh` is missing, or not authenticated | Write the list to that file and say "gh is not installed (or: not logged in; run gh auth login): push the branch, and post the list in .widgettino/adopt-report.md" |
| The branch has an open pull request | `git push`, never with `--force`. Write the list to a temporary file and add it as a comment, `gh pr comment <number> --body-file <file>`. Leave the pull request's body as it is. Keep the comment's URL |
| The branch has none, and is the default branch | Write the list to `.widgettino/adopt-report.md` and say a feature branch is needed for the pull request |
| The branch has none | `git push -u origin <branch>`, never with `--force`, then `gh pr create --base <default branch> --head <branch> --title "feat(<feature>): adopt <the parts, comma-separated>" --body-file <file>`. Keep the URL |

The images are `https://github.com/<owner>/<repo>/blob/<branch>/.widgettino/verify/<id>/<state>.side-by-side.png?raw=true`. `.widgettino/adopt-report.md` is written only when its text differs from the one that exists, and is never committed by this command.

### The summary

Print, from the results the parts returned:

- **Plan**: the lines of step 9, without the question, when this run did not print them yet.
- **Adopted**: a table with one row per part of this run and the columns Part, Result, Did and Commit, such as "card | adopted | radius 24, shadow --card-shadow | feat(brews): adopt component card".
- **Verify**: for each screen part, its verdicts, each labeled self-reviewed, and the report path.
- **Design file**: "<before> → <after>", or "unchanged (<hash>)" when this run adopted nothing.
- **Blocked**, only when a part is blocked: the part, its report, and the way to discard its edits.
- **Published**: the pull request's or the comment's URL, or where the list was written and why.

Then end as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines:

```text
Wrote: <the files this run created, changed or deleted, comma-separated; above ten files, the folders with their counts, such as "test/goldens/ (8 files)", or "nothing">
Skipped: <each part not adopted and why, each unchanged screen as "<id> (unchanged)", or "adopt (the design shows the code already)" when nothing changed>
Next: <from the table>
```

| The run ended | `Next` | Hand-off block |
| --- | --- | --- |
| With its run done and a later run in the plan | `/widgettino:adopt --continue` | Yes, naming `/widgettino:adopt --continue` |
| Between two parts, because the context grew long | `/widgettino:adopt --continue` | Yes, the same |
| With a part blocked | `/widgettino:adopt` | No |
| With every part adopted, or with nothing changed | `/widgettino:design` | No |
| After `--screen <id>` | `/widgettino:adopt` | No |

When `git.commit_per_task` is false and the run ends with the hand-off block, print first: "This run's edits are not committed. Commit each part as feat(<feature>): adopt <part>, as step 11 names them, before the next adopt or sync: they read those commits as the baselines, and they refuse to start on uncommitted changes in the design file."

The hand-off block, for example:

```text
To continue with a fresh context, run:

/clear

Then continue with:

/widgettino:adopt --continue
```
