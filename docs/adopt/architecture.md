# adopt architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How the `adopt` command is built, as of Dec 12, 2026. The skill texts in `skills/adopt/SKILL.md` and `skills/adopt-screen/SKILL.md` are the source of truth; this page explains how the parts fit together, what the first runs measured, and what the acceptance run measured, which is where the run budget and the time and cost in the plan's question come from.

## Place in the workflow

```text
init ──► brief ──► design ──► implement ──► pull request
                     ▲            │
                     │            ▼
                     │      a code change ──► adopt ──► a comment on the pull request
                     │                          │
                     └──────── the design ◄─────┘
```

`sync` carries a design change into the code; `adopt` carries a code change into the design. Each goes one way, and `adopt` runs only on a design that is in step with the code, so the two never merge inside one run (`GLOSSARY.md`).

## Parts

| Part | Does |
| --- | --- |
| `skills/adopt/SKILL.md` | The checks, the render, the plan and its one question, the theme and the component nodes, the order, the commits, the list and the hand-off between runs |
| `skills/adopt-screen/SKILL.md` | One screen's frames: reads its code, the diff since its baseline and each changed golden next to the baseline's, and edits the frames in place; draws a frame for a new state and deletes the frame of a removed one. On its own it only shows the plan |
| `skills/verify-screen/SKILL.md` | Unchanged: compares the export of the frames with the golden the code renders |
| `scripts/adopt-status.py` | What changed and where: the screen lines from the goldens, the `source` lines from git, the design side of each component, the runs |
| `scripts/sync-status.py` | The design side of the screens and the tokens |
| `templates/adopt-report.md` | The list, one entry per part, for the pull request or its comment |

## The goldens detect, git attributes

A golden is the picture of the code that verify-screen judged against its frame. `adopt` renders every built screen's goldens again and `adopt-status.py` compares each one byte for byte with the golden of Flutteria's last commit for the screen, or of a newer Flutteria commit that rendered it again, such as `sync theme`. A state whose picture differs is one the code draws differently, wherever the change was made; git and the design map then say whether a component, the theme, the screen's files or another widget made it. A change no golden shows, such as Cubit logic, is never adopted. On this machine a render of the stand-in's four screens took 16 s and gave the committed goldens byte for byte.

## Runs without a progress file

`adopt-status.py` proposes the runs: the theme and the components first, with no screen verified, then the screens in runs of at most 8 state units, a budget the acceptance run measured (below). Each part is committed as `feat(<feature>): adopt <part>`, and those commits are the next run's baselines, so `/flutteria:adopt --continue` recomputes what is left and adopts its first run without asking, unless a commit since the latest `adopt` commit changed `lib/` or `test/`.

## What this version leaves out

- Drawing a screen that exists only in the code.
- Merging the two sides, or a choice per conflict: a design changed since the last sync stops the run, with one list of both sides and `Next: /flutteria:sync`.
- Removing variables or components the code no longer uses.
- Animations.

## First runs (Dec 12, 2026)

Headless `claude -p --plugin-dir` runs on Opus 5.5 with Claude Code 2.1.332, Flutter 3.50.0, Pen.app 2.0.2 and pen CLI 0.3.10, no plugin other than Flutteria and no MCP server other than pen.dev's. Each ran on a scratch clone of Brew Journal’s `bloc` branch, without a remote and with `git.open_pr: false`, so nothing was pushed and each list went to `.flutteria/adopt-report.md`. Time is the wall clock, cost the list price the session reports, and context the largest prompt of the turn.

The main run, after four committed code changes: `AppCard` with a radius of 24 and a shadow in a new `AppColors.cardShadow`, a deeper accent, a larger padding inside the brew cards of `brews_list`, and a `saving` state in `brew_edit`'s state class, Cubit, Page, View, widget test and golden test, with the goldens updated and committed by the developer.

| Turn | Result | Time | Cost | Context |
| --- | --- | --- | --- | --- |
| `/flutteria:adopt` | The plan: `tokens:` with `--accent` and the new `--card-shadow`, `card: radius 24 (no --radius-* holds it), shadow …` with `brew_detail.default`, the four screens with their sources, `brew_edit: +saving`, and four runs; nothing written | 106 s | $1.11 | 85k |
| "ok": run 1 | `adopt theme` (the variables in both modes, `.flutteria/tokens.json`, `theme.last_synced`, the brief's accent) and `adopt component card` | 112 s | $1.01 | 131k |
| `--continue`: run 2 | `adopt brews_list` (one frame changed for the padding) and `adopt brew_create` (no edit), six states verified as a match, no question | 242 s | $2.96 | 177k |
| `--continue`: run 3 | `adopt brew_detail`: no edit, the card and the theme explain it; three states match | 174 s | $1.83 | 119k |
| `--continue`: run 4 | `adopt brew_edit`: the `saving` frame drawn and registered in the design map and the brief; four states match | 289 s | $3.65 | 207k |
| `/flutteria:adopt` again | `Wrote: nothing` | 53 s | $0.61 | 67k |
| `/flutteria:sync` | `Wrote: nothing` | 21 s | $0.38 | 54k |
| `/flutteria:design --screen brew_edit` | Kept all four frames, the `saving` frame included; `Wrote: nothing` | 53 s | $0.77 | 80k |

Adopting the four changes took 15.4 minutes and $10.56 over four sessions. A screen that is only verified cost about $1 to $1.80, and a screen with a new frame $3.65 at a peak context of 207k, the highest of any run; run 2, at 7 units, peaked at 177k.

The other runs:

| Copy | Turn | Result | Time | Cost |
| --- | --- | --- | --- | --- |
| Without `.flutteria/config.yaml` | `/flutteria:adopt` | `Skipped: adopt (no .flutteria/config.yaml)`, `Next: /flutteria:init` | 6 s | $0.26 |
| No screen built | `/flutteria:adopt` | `Skipped: adopt (no screen is built)`, `Next: /flutteria:implement brews` | 10 s | $0.32 |
| Not a git repository | `/flutteria:adopt` | `Skipped: adopt (not a git repository)` | 15 s | $0.37 |
| An uncommitted line in a View | `/flutteria:adopt` | `Skipped: adopt (uncommitted changes in …; commit them first)` | 15 s | $0.38 |
| No pen.dev MCP server in the session | `/flutteria:adopt` | `Skipped: adopt (The pen.dev MCP server is not connected. …)` | 20 s | $0.52 |
| `brew_detail`'s `loading` golden test removed | `/flutteria:adopt`, then "stop" | The plan names `brew_detail: -loading` and its frame; after "stop", `git status` and the design file's hash are as before | 89 s | $0.83 |
| The same | `/flutteria:adopt`, then "ok" | The frame deleted, `loading` removed from the design map and the brief, `adopt brew_detail` | 200 s | $2.07 |
| `AppCard` radius 24 in the code, the card's radius 12 in the design, both committed | `/flutteria:adopt` | `changed on both sides: card: design radius 12 (was $--radius-l); code radius 24 (lib/shared/widgets/app_card.dart:27)`, `Next: /flutteria:sync` | 42 s | $0.63 |
| `Color(0xFF241E1A)` in `AppCard` | `/flutteria:adopt` | `lib/shared/widgets/app_card.dart:26: Color(0xFF241E1A) is not a theme color; …`, the goldens restored | 56 s | $0.70 |

## What the runs found

- **A `sync theme` commit renders goldens again.** It verifies every built screen after a token change and commits their new goldens, but a screen's baseline is its own commit, so `adopt-status.py` reported those screens as changed by the code. It now compares a golden with Flutteria's newest commit that wrote it when that one is newer.
- **The brief can hold an older color than the variable.** `sync` does not write the brief, so the stand-in's brief named the accent of the first design; `adopt` sets the value the Colors line gives that color rather than replacing the variable's old value.
- **Pen.app 2.0.2 writes MCP edits to the file by itself** (`references/pen-save.md`). An edit made through the MCP for the unsaved-edits check was on disk within two seconds, and the run stopped one check earlier, on the uncommitted design file. Whether an edit made by hand in Pen.app stays unsaved was not tested then; the acceptance run found one that did, and the save check stopped on it (Open Question 3, below).
- **A state whose golden test was removed counts as removed** (Requirement 2), although its code is still there. The run named that in its plan and advised "stop".
- **The layout check of a new frame reads stale** in the call after it was drawn, as `references/pen-document.md` describes for Pen.app 2.0; run 4 left the frame as its screenshot, export and golden showed it.

## Acceptance run (Dec 12, 2026)

The acceptance run used the same Brew Journal stand-in as the [sync run](../sync/architecture.md#acceptance-run-dec-12-2026). On its `bloc` branch, as `sync` left it, the four code changes of the first runs were committed again as four commits: `AppCard` with a radius of 24 and a shadow in a new `AppColors.cardShadow`; a deeper accent, #E0A83A, in both modes; 16 instead of 12 px of padding inside the brew cards of `brews_list`; and a `saving` state in `brew_edit`'s state class, Cubit, Page, View, widget test and golden test, with the goldens the developer updated.

The setup was that of the first runs, with `git.open_pr: true` and the remote, so each run pushed `bloc` and commented on the pull request. A part's time runs from the previous commit to its own; its cost is the session's cost split by the token weight of each model call, so it is an estimate; its context is the largest prompt up to its commit.

### The run

| Turn | Part | Result | Time | Cost | Context |
| --- | --- | --- | --- | --- | --- |
| `/flutteria:adopt` | | Stopped: Pen.app held an unsaved edit (Open Question 3, below); `Wrote: nothing` | 50 s | $0.65 | 68k |
| `/flutteria:adopt` | The plan | `tokens:` with `--accent` #F2C14E → #E0A83A and the new `--card-shadow`; `card: radius 24 (no --radius-* holds it), shadow --card-shadow … (lib/shared/widgets/app_card.dart) → brew_detail.default`; `brews_list: changed (brews_list_view.dart, theme)` with the cards' padding `$--space-m → $--space-l`; `brew_create` and `brew_detail` changed through the theme and the card; `brew_edit: +saving (a state in the code)`; four runs. Nothing written | 134 s | $1.25 | 117k |
| "ok": run 1 | Theme | `--accent` in both modes, the new `--card-shadow`, `.flutteria/tokens.json`, `theme.last_synced` and the brief's accent; `adopt theme` | 41 s | about $0.78 | 165k |
| | Component `card` | One `Update` of the card's node, radius 24 and the shadow; `adopt component card` | 34 s | about $0.37 | 171k |
| | The list | Pushed, and a comment on the pull request | 33 s | about $0.27 | 175k |
| `--continue`: run 2 | `brews_list` | The run's start, then one frame edited for the padding; 4 states match; `adopt brews_list` | 175 s | about $2.20 | 163k |
| | `brew_create` | No edit, the theme explains it; 2 states match | 43 s | about $0.51 | 177k |
| | The list | | 35 s | about $0.31 | 181k |
| `--continue`: run 3 | `brew_detail` | The run's start; no edit, the card and the theme explain it; 3 states match | 127 s | about $1.41 | 115k |
| | The list | | 29 s | about $0.23 | 119k |
| `--continue`: run 4 | `brew_edit` | The run's start; the `saving` frame drawn and added to the design map's states and the brief's States line; 4 states match | 235 s | about $3.08 | 210k |
| | The list | | 36 s | about $0.44 | 215k |
| `/flutteria:sync` | | `Wrote: nothing`: every screen and the tokens unchanged | 22 s | $0.40 | 54k |
| `/flutteria:adopt` | | `Wrote: nothing`: every screen and component unchanged, the goldens restored | 46 s | $0.66 | 70k |

Adopting the four changes took 15.6 minutes and $10.85 over four sessions, against 15.4 minutes and $10.56 in the first runs. Every screen matched in the first round, so no fix round ran. The card's node was changed by one call, in run 1, and no later call named it.

Each run pushed its changes and added a pull request comment. The four comments covered the theme and card, `brews_list` and `brew_create` together, `brew_detail`, then `brew_edit`. They linked to 13 side-by-side images on the branch. The pull request body stayed unchanged.

### The scratch clones

These checks used two clones of the stand-in’s `bloc` branch with all four code changes, no remote and `git.open_pr: false`.

| Clone | Committed on top | Result | Time | Cost |
| --- | --- | --- | --- | --- |
| `e` | A change of the design in Pen.app, through pen.dev's tools: the card's radius 12, the `brews_list` title "My brews" and `brew_create`'s "Add a photo" | `changed on both sides:` `card: design radius $--radius-l → 12; code radius 24 + shadow colors.cardShadow, blur 16, offset 0,4 (lib/shared/widgets/app_card.dart:27)` and `brews_list: design redesigned; code brew card padding spacing.m → spacing.l (brews_list_view.dart:418)`; `changed in the design only: brew_create: redesigned`; the two ways out; `Wrote: nothing`, `Next: /flutteria:sync` | 61 s | $0.74 |
| `f` | `Color(0x14000000)` in place of `colors.cardShadow` in `AppCard` | `lib/shared/widgets/app_card.dart:30: Color(0x14000000) is not a theme color; move it into lib/theme/ and commit`; the goldens restored; `Wrote: nothing` | 56 s | $0.72 |

### Per part, and the plan's question

A `--continue` run checks, renders and plans before its first part. The second `adopt`, which does only that, took 46 s and $0.66, and 53 s and $0.61 in the first runs. Taking that out of the first screen of runs 2 to 4, a part costs:

| Part | Acceptance run | First runs | The question states |
| --- | --- | --- | --- |
| A run: its start, or the plan in the first session, and its list | 75 to 167 s, $0.89 to $1.52 | | 1.5 minutes and $1 |
| The theme | 41 s, $0.78 | 48 s, $0.61 | 1 minute and $0.75 |
| A component | 34 s, $0.37 | 35 s, $0.22 | 1 minute and $0.50 |
| A screen only verified | `brew_create`, 2 states: 43 s, $0.51; `brew_detail`, 3 states: 81 s, $0.75 | `brew_detail`: 86 s, $0.86 | 1 minute and $0.75 |
| A screen whose frames are edited | `brews_list`, one frame: 129 s, $1.54 | 120 s, $1.54 | 2 minutes and $1.50 |
| A screen that gains a state | `brew_edit`, the `saving` frame: 189 s, $2.42 | 197 s, $2.69 | 3 minutes and $2.50 |

For this plan the question's rates give 15 minutes and $10.75, against the 15.6 minutes and $10.85 measured; a plan-only run on a scratch clone printed exactly that line, and "stop" left the clone as it was (115 s and 7 s, $1.11). The plan counts each screen of every run from the script's lines: a state only the goldens have makes it one that gains a state, else a `source screen` line or a removed state one whose frames are edited, else verified only. It cannot count from adopt-screen's edits, because the first plan shows them for run 1's screens only, and in that run the session counted `brews_list` from its diff without a rule.

### The run budget

The runs' peaks follow their units. A `--continue` run starts at about 70k tokens, the second `adopt`'s peak, and grows by about 16k per unit of verified or edited states: run 3, 3 units, peaked at 119k and run 2, 7 units, at 181k, as in the first runs (119k and 177k). Drawing a new frame costs more, about 24k per unit: run 4, 6 units with the `saving` frame, peaked at 215k (207k in the first runs). Eight units of verified and edited states therefore come to about 200k, and a run that draws frames to more. The sessions had a context window of 1M tokens, but no measured run of a Flutteria command went beyond 235k (`design --screen`); `implement`'s runs peaked at up to 225k and `sync`'s at 211k. The budget stays at 8 units: a larger one makes runs larger than any measured, and a smaller one splits runs like run 2, each split adding a run's start of 1.5 minutes and $1. Run 1, the theme and the components, has no budget; it ran in the session of the plan and peaked at 175k.

### What the acceptance run found

- **A later run renumbered the runs.** `--continue` recomputes the runs from what is left, and the script numbers them from 1, so run 2 of the confirmed plan called itself "Run 1 of 3" and run 3 "run 2 of the plan". The skill now gives a run no number after the plan: it says "this run", "the next run" and how many are left, and a later plan heads its runs `Runs left:`. Run 4 ran with that text and ended with "The last run of the plan is done".
- **One comment per run.** Each run publishes the parts it adopted, so a plan of four runs leaves four comments, each with its parts, its images and the runs still to come. That follows from runs without a progress file: a single comment at the end would have to gather the earlier runs' results from the commits and the reports, in the run with the least room left. Kept as it is.
- **The discard of edits Pen.app holds** needed its reason in the skill (below).
- **The layout check of a new frame read stale** again in run 4, 50 px off, and the session went by the screenshot and the export, as in the first runs.

## Discarding edits Pen.app holds (Open Question 3)

The original design left open whether Pen.app reloads the design file when a blocked part's edits are discarded with `git restore` while Pen.app holds the document. The acceptance run answered it on the stand-in itself, on Dec 12, 2026 with Pen.app 2.0.2, without blocking a part: its first turn found a real unsaved edit, which is the same position. The design file was committed and clean, but Pen.app held a text typed on its canvas by hand, an unnamed text node at the top level of the page. `adopt`'s save wrote it, the hash changed, and the run stopped with the unsaved-edits message and `Wrote: nothing` (50 s, $0.65). A blocked part leaves the same state behind: edits that Pen.app holds and that are saved in the file but not committed.

| Step | Pen.app | The file on disk |
| --- | --- | --- |
| `git restore <design.file>` | Still holds the node | The committed file |
| `open -a Pen <design.file>`, which brings the tab to the front | Still holds the node | Unchanged |
| `scripts/pen-save.sh` | Holds the node | The node written back |
| `git restore` again, then File → Close Tab | Closed the tab without asking, because the edit was saved | The committed file; closing wrote nothing |
| `open -a Pen <design.file>` | Loaded the restored file, without the node | Unchanged; a save left the committed hash |

Pen.app does not reload a file that git restores, and its next save writes the held edits back. Restoring the file, closing the tab and opening the file again discards them. The ending of a blocked run and the unsaved-edits stop now say exactly that, with the reason, because the first turn's session, told only to close the document without saving, doubted that and proposed deleting the node by hand instead. `references/pen-save.md` records the behavior with Pen.app's version.

The same turn confirmed another behavior. An edit made by hand in Pen.app 2.0.2 is not written to the file by itself, unlike an edit made through the MCP, so the save of step 4 is what finds it.
