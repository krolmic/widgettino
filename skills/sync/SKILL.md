---
name: sync
description: Carries a change of the saved design into the code Widgettino built from an earlier version of it, one direction only, from design to code. scripts/sync-status.py decides what changed. The command prints the plan, one line per screen with its kind, the additions to the data contract, each hand edit the design overrides and the screens it skips with the command that fixes each, and asks once. Then it writes .widgettino/tokens.json and edits lib/theme/ in place for changed tokens, edits each redesigned screen and each screen whose states changed in place through sync-screen, builds each new screen through implement-screen, verifies every touched screen with verify-screen with at most two fix rounds, and records each screen's hash in .widgettino/design-map.yaml. It commits each screen as feat(<feature>): sync <id> when git.commit_per_task is true, then opens a pull request or comments on the branch's open one. It never writes the design file and keeps no progress file: a rerun resumes at the first screen that still differs. --screen <id> syncs one screen and leaves the tokens alone. Use when the user says "widgettino sync", "sync the code with the design" or "carry the design change into the code".
argument-hint: "[--screen <id>]"
metadata:
  kind: command
---

# Widgettino sync

Carry a change of the saved design into code that Widgettino built from an earlier version of that design. `scripts/sync-status.py` decides what changed, this command plans, asks once, and then edits the code in place: the theme for changed tokens, each redesigned screen through the primitive sync-screen, each new screen through implement-screen. Every touched screen is verified against its frames by verify-screen. Sync goes one way, from the design to the code: this command never writes the design file or the `states` of `.widgettino/design-map.yaml`, and it deletes no screen. Run every command from the project root, and run Flutter and Dart only through the wrappers named below.

There is no progress file. A screen is in sync when its `last_synced` in the design map equals the hash of its frames, and this command writes that value only after the screen's checks passed. A rerun therefore continues at the first screen that still differs, and a rerun on a synced project writes nothing.

## 1. Read the config

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/check-project.sh"` first. On failure, follow the Flutteria refusal in `${CLAUDE_PLUGIN_ROOT}/references/config.md` and stop.

Follow `${CLAUDE_PLUGIN_ROOT}/references/config.md` with the command name `sync`. It needs `architecture`, `router`, `design.file`, `git.commit_per_task` and `git.open_pr`. The design file's absolute path is the project root joined with `design.file`; every later step uses it. Its value as the config writes it, such as `design/app.pen`, is `<design.file>` in what this command prints.

| Value | Do |
| --- | --- |
| `architecture` has no profile at `${CLAUDE_PLUGIN_ROOT}/profiles/<architecture>.md` | Print "sync supports the bloc architecture only; .widgettino/config.yaml has <architecture>." and stop with `Wrote: nothing`, `Skipped: sync (no profile for <architecture>)` and `Next: /widgettino:help` |
| `router` is not `go_router` | Print "sync supports go_router only; .widgettino/config.yaml has <router>." and stop the same way |
| `git rev-parse --is-inside-work-tree` fails | Print "This project is not a git repository. sync edits built code in place, and git is what shows and undoes its edits: run git init and commit the project first." and stop with `Wrote: nothing`, `Skipped: sync (not a git repository)` and `Next: /widgettino:sync` |
| Otherwise | Open `${CLAUDE_PLUGIN_ROOT}/profiles/<architecture>.md` with Read and follow it in every step below |

## 2. Read the arguments

The arguments are `$ARGUMENTS`.

| Arguments | Syncs |
| --- | --- |
| None | Every screen that changed, and the theme when the tokens changed |
| `--screen <id>` | That screen only. The tokens and the theme are left alone |
| Anything else | Print "Usage: /widgettino:sync [--screen <id>]" and stop with `Wrote: nothing`, `Skipped: sync (unknown argument <argument>)` and `Next: /widgettino:sync` |

There is no feature argument: the feature is the one `design-status.py` names in step 3.

## 3. Read what changed

The design file on disk is what this command syncs to. It holds what the last save wrote, so a design changed in Pen.app since then is not in it: when the user says the design has unsaved changes, ask them to save in Pen.app first.

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/design-status.py"
"${CLAUDE_PLUGIN_ROOT}/scripts/sync-status.py"
shasum -a 256 "<design file>"
```

`sync-status.py` only reads, and prints:

```text
screen<TAB>id<TAB>kind<TAB>detail
unlisted<TAB>screen id<TAB>state<TAB>frame name
tokens<TAB>kind
```

Take every kind from these lines and never decide one another way.

| Result | Do |
| --- | --- |
| `design-status.py` exits 1 or 2, or prints no `feature` line | Show its output and stop with `Wrote: nothing`, `Skipped: sync (<the message>)` and `Next: /widgettino:design` |
| Its `feature` line | The feature, `<feature>` in every path and commit below. Its `system` and `screen` lines are not needed here |
| `sync-status.py` exits 1 or 2 | Show its output and stop with `Wrote: nothing`, `Skipped: sync (<the message>)` and `Next: /widgettino:design` |
| `--screen <id>` names no `screen` line | Print "No screen <id> in .widgettino/design-map.yaml. Its screens are <ids>." and stop with `Wrote: nothing`, `Skipped: sync (<id> is not in the design map)` and `Next: /widgettino:sync` |
| `shasum` | The design file's hash, compared in step 10: this command never changes the file |

Then read `.widgettino/design-map.yaml`: `screens`, each with `states`, `dart`, `test` and `last_synced`; `components`; `theme`, when it has one; `animations`; and `decisions`.

## 4. Refuse what cannot be synced

Check in this order, and stop at the first that applies, with `Wrote: nothing` and no hand-off block:

| Finding | Print | `Skipped` | `Next` |
| --- | --- | --- | --- |
| No screen of the design map has `dart` set | "No screen is built yet. sync carries a design change into built code; implement builds it." | `sync (no screen is built)` | `/widgettino:implement <feature>` |
| A progress file has an open task: for a file in `.widgettino/progress/`, `"${CLAUDE_PLUGIN_ROOT}/scripts/progress-status.sh" <its name without .md>` prints a `next` line or a finding | "implement has not finished <its feature>: <the line>. Finish it first, so the two commands never build the same screen." | `sync (.widgettino/progress/<name>.md has an open task)` | `/widgettino:implement <name>` |

A `missing` line of `progress-status.sh`, a done task without its commit, does not stop this command.

## 5. Sort the lines

With `--screen <id>`, keep only that screen's `screen` line and the `unlisted` lines with its id, and treat the `tokens` line as `unchanged`.

| Line | This run |
| --- | --- |
| `screen … unchanged` | Leaves the screen as it is |
| `screen … redesigned`, `screen … states changed` | Syncs it through sync-screen (step 8.2) |
| `screen … new` | Builds it through implement-screen (step 8.3) |
| `screen … findings` | Skips it and reports `<id>: the design has findings; run /widgettino:design --screen <id>`, with the detail |
| `screen … removed` | Skips it and reports `<id>: its frames are no longer in the design; its code is kept` |
| `unlisted` | Skips the frame and reports `<id>: the design map does not list the frame <frame name>; run /widgettino:design --screen <id>`, one line per screen, with the frames of a screen that has several joined as "the frames <name>, <name>". That command registers them, and the next sync finds the screen `states changed` or `new`. The screen's own line is handled as this table says |
| `tokens changed` | Syncs the theme (step 8.1) |
| `tokens unrecorded` | The theme was written before its tokens were recorded. When this run syncs a screen, it compares the theme with the tokens once (step 8.1). When nothing else is to sync, it leaves the theme alone |
| `tokens unchanged` | Leaves the theme as it is |

When no screen is to sync or to build and the tokens are not `changed`, nothing changed: print the lines as the plan of step 7 shows them, without its question, and go to step 10 with `Wrote: nothing`.

## 6. Read what the plan needs

Open the primitives when they are first needed, and follow each for every run of it:

- Open `${CLAUDE_PLUGIN_ROOT}/skills/sync-screen/SKILL.md` with Read and follow it once per screen to sync, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/sync-screen`.
- Open `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen/SKILL.md` with Read and follow it once per new screen, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen`.
- Open `${CLAUDE_PLUGIN_ROOT}/skills/verify-screen/SKILL.md` with Read and follow it once per touched screen, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/verify-screen`.

Rules for every run of a primitive:

- This command is the sync command that sync-screen names, and it stands where implement-screen and verify-screen name the implement command: each primitive returns its result to this command and prints no closing lines.
- Run them one after another, never as parallel subagents: they write the same files.
- Where a primitive repeats something this session already has, use it instead of doing it again: the config, the lines of `sync-status.py`, the design map, the frames and the files already read.
- Ask the user only what a primitive asks by design, such as to save in Pen.app.

Then, before anything is written:

| For | Read | Keep for the plan |
| --- | --- | --- |
| Each screen to sync | Run sync-screen with the id and `Plan:` | Its `Data contract`, `Hand edits contradicted`, `Animations` and `Assumptions` lines. It reads the frames and the code, which step 8.2 uses again |
| Each new screen | `pen-annotations.py "<design file>" --text <node id>` for its `filled` or `default` frame, and the entities and interfaces in `lib/features/<feature>/domain/` | The fields and methods the frame's content needs and the contract lacks |
| `tokens changed` | `"${CLAUDE_PLUGIN_ROOT}/scripts/pen-tokens.py" "<design file>"` printed next to `.widgettino/tokens.json` | The tokens whose value differs, added or gone. When the two are equal, the design command already refreshed the file and the theme lags it: the plan says `tokens: changed (the theme is older than .widgettino/tokens.json)` |

Then check the working tree. The files this run would touch are, for each screen to sync, its `dart`, its `test`, the state class, the Cubit and the Page beside them and `test/goldens/<id>/`; `lib/theme/` when the theme is synced; `lib/features/<feature>/domain/` and `data/` when the plan adds to the data contract; `lib/shared/widgets/` and `pubspec.yaml` when the plan wires an animation; and `lib/app/router.dart` when it builds a new screen.

```bash
git status --porcelain -- <those paths>
```

When it lists a file, print "These files have uncommitted changes: <files>. sync edits them in place, so commit or stash them first: then git shows exactly what sync did." and stop with `Wrote: nothing`, `Skipped: sync (uncommitted changes in <files>; commit or stash them first)` and `Next: /widgettino:sync`. Uncommitted changes of the design file, `.widgettino/design-map.yaml` and `.widgettino/tokens.json` do not stop this command: they are the design change it syncs.

## 7. Show the plan and ask once

Print the plan and end the turn with the question. Write nothing until the next message answers it, also when nobody seems to be there: in a scripted session the answer arrives as the next message.

Syncing takes time and money, so the question says how much, at list price as measured on Dec 12, 2026 (`docs/sync/architecture.md`): about 2 minutes and \$1.50 for each screen to sync, about 8 minutes and \$4 for each new screen, which is built as `implement` builds one, and about 1 minute and \$1 for changed tokens.

```text
Sync <feature>: the code against the design as last saved in <design.file>. Unsaved changes in Pen.app are not in it.

brews_list: redesigned (adds Brew.rating: int)
  overrides a hand edit: lib/features/brews/presentation/brews_list_view.dart:42: padding 24; the design sets $--space-m (16)
brew_detail: unchanged
brew_create: states changed (+offline, -error)
brew_stats: new (default, loading)
tokens: changed (colors.light.primary #3D6B35 → #2F5D8A)

Skipped:
- brew_edit: the design has findings; run /widgettino:design --screen brew_edit

Each screen is edited in place, verified against its frames<, and committed as feat(<feature>): sync <id>>. Nothing is removed from the data contract, and no screen is deleted.

About <minutes> minutes and $<cost> at list price: about 2 minutes and \$1.50 per screen to sync<, 8 minutes and \$4 per new screen><, 1 minute and \$1 for the theme>.

Reply "ok" to sync, or "stop" to change nothing.
```

- One line per `screen` line, in the design map's order, as `<id>: <kind>`. The parentheses hold, separated by "; ": the states of `states changed` and `new` as the detail gives them, each `animation <id> added` of the detail, and `adds <Entity>.<field>: <type>` or `adds <Name>Repository.<method>()` for each addition to the data contract.
- Under a screen, indented, one `overrides a hand edit:` line per contradicted hand edit of its plan, or one line "hand edits cannot be told from built code here: <the reason>" when sync-screen returned `unknown`.
- `tokens: changed` with the tokens that differ, at most five and then "and <n> more". For `unrecorded` in a run that syncs a screen: `tokens: unrecorded (the theme is compared with the tokens once)`. No `tokens` line when they are `unchanged`, or with `--screen <id>`.
- `Skipped:` with one line per skipped screen and frame, as step 5 words them, or no such part.
- The clause about commits only when `git.commit_per_task` is true.
- The line about time and cost: `<minutes>` is 2 for each screen to sync, 8 for each new screen and 1 for `tokens: changed`, and `<cost>` is 1.50, 4 and 1 for the same parts, written with two decimals. Name the rate of a new screen only when the plan has one, and the theme's only for `tokens: changed`. When the plan has a single screen to sync and nothing else, the total is the rate, so the line ends after "at list price." The theme of `tokens: unrecorded` is compared once in well under a minute and adds nothing to the line.

| Reply | Do |
| --- | --- |
| "ok" or "yes" | Sync, from step 8 |
| "stop" or "no" | Stop with `Wrote: nothing`, `Skipped: sync (declined)` and `Next: /widgettino:sync` |
| A selection, such as "only brews_list" | Say "sync takes everything that changed, or one screen with /widgettino:sync --screen <id>." and ask again |

## 8. Sync

The order is fixed: the theme, then the screens to sync in the design map's order, then the new screens in that order. Tell the user in one line what each part did when it finishes.

### 8.1 The theme

Only for `tokens changed`, or for `tokens unrecorded` in a run that syncs or builds a screen.

1. Refresh the tokens, so that a variable changed by hand in Pen.app needs no design run:

   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/pen-tokens.py" "<design file>" --write .widgettino/tokens.json
   ```

   Exit 1 prints findings about the design's variables: show them and leave the theme and its entry as they are. The theme is blocked: the screens are built on it, so sync nothing further and go to step 10, which names `/widgettino:design --system` as the next command.
2. Compare `lib/theme/` with `.widgettino/tokens.json`, token by token, as `${CLAUDE_PLUGIN_ROOT}/skills/implement-screen/references/theme.md` maps them: every color of both modes in `app_colors.dart`, the numbers in `app_spacing.dart` and `app_radius.dart`, the sizes and the families in `app_typography.dart` and `app_theme.dart`. Edit each value that differs in place, add a token the theme lacks as the files around it are written, and keep a token the tokens no longer have, because the user's code may read it; the list of step 10 names it. Never write a theme file again from the tokens, and keep what the user added to the theme.
3. When a font family or a weight changed, fetch the files and declare them as implement-screen's step 7 and the Fonts part of the theme reference say:

   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/fetch-fonts.sh" --dest assets/fonts "<heading family>:<weights>" "<body family>:<weights>"
   ```

   Exit 1 blocks the theme. Exit 3 continues without the files and says so.
4. When a file changed, check, with at most two fix attempts per failure and never a rerun without a change:

   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/dart.sh" format <the files this step changed>
   "${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" analyze
   "${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" test --exclude-tags golden
   ```

   After the second failed attempt the theme is blocked the same way: sync nothing further and go to step 10.
5. When a file changed, verify again every built screen that this run does not sync in step 8.2: run verify-screen for it, and on findings the rounds of step 8.2, which pass the findings to sync-screen. The screens of step 8.2 are verified after their own edits. A token change never changes a screen's `last_synced`, because the frames refer to the variables by name.
6. Record the tokens the theme now matches. Print their hash and set the top-level `theme` entry of `.widgettino/design-map.yaml` with the file-writing tool, after the `components` list when the map has none yet, leaving every other line as it is:

   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/pen-tokens.py" --hash-file .widgettino/tokens.json
   ```

   ```yaml
   theme:
     dart: lib/theme/app_theme.dart
     last_synced: "<the hash>"
   ```

   An entry that exists keeps its `dart` and gets the new `last_synced`. Take the hash from the script, never from another source. A theme that needed no edit is recorded the same way, and no screen is verified for it.
7. Commit as step 9 says, with the task `sync theme`.

### 8.2 A screen to sync

1. Run sync-screen for the screen, with the id alone: the plan is confirmed. `blocked` blocks the screen with its `Blocked:` report. Keep its result.
2. Run verify-screen for the screen. `blocked` blocks the screen the same way. Keep its verdicts and its `Findings`.
3. When `Findings` is not `none`, fix and verify again, at most two rounds:
   - Run sync-screen again with the id and `Findings:` followed by the lines.
   - When its `Files:` list no `changed` file, stop the rounds: the round changed nothing.
   - Run verify-screen again with the id and `States:` followed by the states that were `mismatch`.
   - When the `mismatch` states and their differences are the same as before the round, stop the rounds.
4. The screen is synced when sync-screen and verify-screen returned `done` and the report passed its check, whatever the verdicts: the differences that remain stay in `.widgettino/verify/<id>/report.md` and in the list of step 10. Then, and only then, hash its frames and set the screen's `last_synced` in `.widgettino/design-map.yaml` to the hash, as a double-quoted string, with the file-writing tool, leaving every other line as it is:

   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/pen-hash.py" "<design file>" <node id of each state, in the order of states>
   ```

5. Commit as step 9 says, with the task `sync <id>`.

A blocked screen keeps its `last_synced`, so the next run finds it again. Its edits stay in the working tree for the user to look at, uncommitted. Continue with the next screen, unless that screen's plan adds the same field or method to the data contract: such a screen is not started, and is reported as waiting for the blocked one.

Report the screen in one line, such as "brews_list: synced, 3 files changed, 4 states verified: 4 match, 14 tests pass."

### 8.3 A new screen

The screen task of the implement command, unchanged, so a screen is built the same way whichever command starts it:

1. Run implement-screen for the screen. It adds what the screen needs to the data contract, registers its route and sets its `dart`, `test` and `last_synced`. `blocked` blocks the screen.
2. Run verify-screen for the screen, then at most two rounds as in step 8.2, which here pass the `Findings:` to implement-screen.
3. Commit as step 9 says, with the task `sync <id>`.

### Context

Between two screens, when this conversation has grown long, for example because the client has compacted or summarized earlier turns, sync no further screen. Every screen synced so far is recorded, so a rerun continues at the first one that still differs, with a plan of what is left. Go to step 10.

## 9. Commit

When `git.commit_per_task` is true, after the theme or a screen is synced:

```bash
git add <the files the part created, changed or deleted> .widgettino/design-map.yaml .widgettino/tokens.json
git commit -m "feat(<feature>): <task>"
```

Commit on the current branch, whatever it is: this command creates, switches and deletes no branch. Stage the files the primitives report as created, changed or deleted, with `pubspec.yaml`, `pubspec.lock`, `assets/fonts/`, `test/goldens/<id>/` and `.widgettino/verify/<id>/` of every screen the part verified, when it wrote them, and the files under `assets/animations/` that git does not track yet when the part declared them. Never `git add -A`: a file the part did not touch stays as it is. Check `git status --short` afterwards for a file the part wrote that is still unstaged, and add it with `git commit --amend --no-edit`. The subject is exactly `feat(<feature>): sync <id>` or `feat(<feature>): sync theme`, with no body and no attribution lines: the commit is the user's, under the git identity of the project.

A blocked part is not committed. When `git.commit_per_task` is false, commit nothing and leave the files in the working tree.

## 10. Publish and close

Hash the design file again as in step 3.

### The list

A run that synced or built nothing publishes nothing. Otherwise open `${CLAUDE_PLUGIN_ROOT}/templates/sync-report.md` with Read and write the list in its layout: one section per screen this run touched, with its kind of change, the additions to the data contract, the hand edits the design overrode, the assumptions, the verify verdicts, each labeled `self-reviewed`, and one side-by-side image per state; the theme, when it was synced; what is no longer shown in the design; the implementations not touched; the animations that no longer play; and the screens and frames skipped, each with its command.

```bash
git branch --show-current
command -v gh && gh auth status
gh repo view --json nameWithOwner,defaultBranchRef --jq '.nameWithOwner + " " + .defaultBranchRef.name'
gh pr list --head <branch> --state open --json number,url
```

| Situation | Do |
| --- | --- |
| `git.commit_per_task` is `false` | Write the list to `.widgettino/sync-report.md` and say "git.commit_per_task is false: nothing was committed or pushed; the list is in .widgettino/sync-report.md" |
| `git.open_pr` is `false` | Write the list to that file and say "git.open_pr is false: the list is in .widgettino/sync-report.md" |
| `gh` is missing, or not authenticated | Write the list to that file and say "gh is not installed (or: not logged in; run gh auth login): push the branch, and post the list in .widgettino/sync-report.md" |
| The branch has an open pull request | `git push`, never with `--force`. Write the list to a temporary file and add it as a comment, `gh pr comment <number> --body-file <file>`. Leave the pull request's body as it is: it records what was built from the first design. Keep the comment's URL |
| The branch has none, and is the default branch | Write the list to `.widgettino/sync-report.md` and say a feature branch is needed for the pull request |
| The branch has none | `git push -u origin <branch>`, never with `--force`, then `gh pr create --base <default branch> --head <branch> --title "feat(<feature>): sync <ids, comma-separated, with theme when it was synced>" --body-file <file>`. Keep the URL |

The images are `https://github.com/<owner>/<repo>/blob/<branch>/.widgettino/verify/<id>/<state>.side-by-side.png?raw=true`. `.widgettino/sync-report.md` is written only when its text differs from the one that exists, and is never committed by this command.

### The summary

Print, from the results the parts returned:

- **Plan**: the lines of step 7, without the question, when this run did not print them yet.
- **Synced**: a table with one row per part of this run and the columns Part, Result, Did and Commit, such as "brews_list | synced | 3 files changed, 4 states: 4 match | feat(brews): sync brews_list".
- **Verify**: for each touched screen, its verdicts, each labeled self-reviewed, and the report path.
- **Overrode**: each contradicted hand edit, with its file and line, or "no hand edit".
- **Data contract**: what was added, what is no longer shown in the design, and the implementations not touched, or "unchanged".
- **Design file**: "unchanged (<hash>)" when the hash equals step 3's, else "CHANGED: <before> → <after>", which means another process wrote it.
- **Blocked**, only when a part is blocked: the part and its report.
- **Published**: the pull request's or the comment's URL, or where the list was written and why.

Then end as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines:

```text
Wrote: <the files this run created, changed or deleted, comma-separated; above ten files, the folders with their counts, such as "lib/features/brews/ (6 files)", or "nothing">
Skipped: <each screen and frame skipped with its reason, each unchanged screen as "<id> (unchanged)", each part not run and why, or "sync (the code matches the design as last saved)" when nothing changed>
Next: <from the table>
```

| The run ended | `Next` | Hand-off block |
| --- | --- | --- |
| Before a screen, because the context grew long | `/widgettino:sync` | Yes, naming `/widgettino:sync`. When `git.commit_per_task` is false, print first: "This run's edits are not committed. Commit them before the next run, which refuses to start on uncommitted changes in the files it edits." |
| With the tokens of the design failing their check | `/widgettino:design --system` | No |
| With a part blocked | `/widgettino:sync` | No |
| With a screen skipped for findings or an unlisted frame | `/widgettino:design --screen <id>`, for the first such screen | No |
| With everything synced, or with nothing changed | `/widgettino:design` | No |
| After `--screen <id>` | `/widgettino:sync` | No |

The hand-off block, for example:

```text
To continue with a fresh context, run:

/clear

Then continue with:

/widgettino:sync
```
