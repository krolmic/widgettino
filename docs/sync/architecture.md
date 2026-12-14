# sync architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How the `sync` command is built, as of Dec 12, 2026. The skill texts in `skills/sync/SKILL.md` and `skills/sync-screen/SKILL.md` are the source of truth; this page explains how the parts fit together, what the first runs measured, and what the acceptance run measured, which is where the time and cost in the plan's question come from.

## Place in the workflow

```text
init ──► brief ──► design ──► implement ──► pull request
                     ▲                          │
                     └── a design change ◄──────┘
                              │
                              └──► sync ──► a comment on the pull request
```

`sync` runs after any change of the saved design: frames changed in Pen.app, a state added with `design --screen <id>`, a changed variable, a still placed by `animate`, or a new screen. It goes one way, from the design to the code.

## Parts

| Part | Role |
| --- | --- |
| `scripts/sync-status.py` | Decides what changed, from hashes and file lists: one `screen` line per screen of the design map, `unlisted` lines and the `tokens` line. A model never decides a kind |
| `skills/sync/SKILL.md` | The command: refusals, the plan and its one question, the order, the theme, the verify rounds, `last_synced`, the commits, the list and where it is published |
| `skills/sync-screen/SKILL.md` | The primitive that edits one built screen in place. With `Plan:` it only reads and returns what it would change; with `Findings:` it fixes what verify-screen found |
| `skills/implement-screen/SKILL.md` | Builds each new screen, unchanged |
| `skills/verify-screen/SKILL.md` | Verifies every touched screen, unchanged |
| `templates/sync-report.md` | The list: the body of a new pull request, or a comment on the open one |
| `scripts/next-command.sh` | Suggests `/flutteria:sync` in `help` once `implement` is done and `sync-status.py` reports a difference |
| `scripts/animation-places.py` | Prints a `built` line for a built screen with a place, so `animate` hands over to `sync` |

## The plan needs the code

The plan names the additions to the data contract and each hand edit the design overrides, so `sync` reads the frames and the code of every screen to sync before it asks. That reading is the first half of sync-screen, run with `Plan:`; the edit after the answer uses what the session has read already.

## Edits in place

sync-screen starts from the code and treats the new frames as the spec: it lists where the code renders something else than the frames show and edits those places. Two things from git narrow that down, both through Flutteria's last commit for the screen, `feat(<feature>): screen <id>` or `feat(<feature>): sync <id>`:

- `git diff <commit> HEAD` over the screen's files is the list of hand edits. An edit that changes one of those lines is a contradicted hand edit, named with its file and line. Without such a commit, for example with `git.commit_per_task: false`, the hand edits are reported as unknown.
- The design file and the design map of that commit are the frames the code was built from, when `pen-hash.py` over them equals the screen's `last_synced`. The difference between their `--tree` output and the new frames' is what the design changed.

No hash of the Dart files is recorded anywhere. The command refuses to start on uncommitted changes in the files it would edit, so git shows exactly what a run did and can undo it. Uncommitted changes of the design file, the design map and the tokens do not stop it: they are the change it syncs.

## Resume without a progress file

`sync` sets a screen's `last_synced` only after sync-screen and verify-screen returned `done`, and `theme.last_synced` only after the theme's checks passed. `sync-status.py` therefore reports a part as changed until it is synced, a rerun continues at the first part that still differs, and a rerun on a synced project writes nothing. A blocked screen keeps its `last_synced` and its edits stay uncommitted in the working tree.

## The data contract

The contract only grows. A new field is nullable or has a default, a new method goes into the interface and the fake, and nothing is removed or migrated. An implementation of an interface that is not the fake is listed as not touched with the method it has to implement; the analyzer's report of that missing member does not block the screen.

## What this version leaves out

- A change to a shared component's own node, which no hash records.
- Deleting the code of a removed screen and the files of a removed animation.
- Code to design, which [`adopt`](../adopt/architecture.md) handles.
- The animation files after a token change: they keep the colors they were drawn with, and the list names them under "Not touched".

## Measured runs (Dec 11 and 12, 2026)

Headless `claude -p --plugin-dir` runs on Opus 5.5 with Claude Code 2.1.332, Flutter 3.50.0 and Pen.app 2.0, no plugin other than Flutteria and no MCP server other than pen.dev's, on scratch copies of Brew Journal (a coffee journal with four screens, drawn on Dec 3, 2026). Time is the wall clock, and cost is the list price the session reports. `git.open_pr` was false and the copies have no remote, so no run pushed or published.

| Run | Result | Time | Cost |
| --- | --- | --- | --- |
| `/flutteria:sync` on a copy with no screen built | `Skipped: sync (no screen is built)`, `Next: /flutteria:implement brews`; nothing written | 19 s | $0.39 |
| `/flutteria:implement --screen brew_detail`, then "ok" to the data contract | The baseline: the packages, the theme, four components, the contract and the screen with three states, verified, one commit | 761 s | $5.83 |
| `/flutteria:sync`, first turn, after the changes below | The plan: `brew_detail: states changed (+offline; adds Brew.grindSize: String?; …)`, the overridden hand edit with its file and line, `tokens: changed` with both values, the frames the design map does not list; nothing written | 142 s | $1.37 |
| The same session, "ok" | `feat(brews): sync theme` (two lines of `app_colors.dart`, the tokens, `theme.last_synced`) and `feat(brews): sync brew_detail` (19 files, 140 lines added and 11 removed); four states verified as a match in the first round; analyze clean, 16 tests pass; the list written to `.flutteria/sync-report.md` | 246 s | $2.23 |
| `/flutteria:sync`, fresh session, on the result | No question, `Wrote: nothing` | 36 s | $0.42 |
| `/flutteria:sync --screen brew_detail` on a copy with an uncommitted line in the screen's View | `Skipped: sync (uncommitted changes in …; commit or stash them first)`; nothing written | 27 s | $0.44 |

The changes before the sync run, made in the saved design file and the code of the built copy:

1. `brew_detail/default` redesigned: a smaller gap between its sections, another label, and a line with the grind size, which no entity held.
2. A fourth state, `offline`, with its frame and its entry in the design map, as `design --screen` registers one.
3. `--primary` changed in both modes.
4. Three hand edits, committed: `maxLines` on the coffee name and an `isClosed` check in the Cubit, which the design does not contradict, and the sections' gap set to 40, which it does.

Both hand edits the design does not contradict are in the files after the run, and the third is named in the plan and in the list as `lib/features/brews/presentation/brew_detail_view.dart:92: spacing: 40; the design sets $--space-l (16)`.

Syncing the screen and the theme took 388 s and $3.60 with the plan, against 761 s and $5.83 for building the screen, which also wrote the theme, the components and the contract once. One screen on one project is not the comparison the Spec asks for: the acceptance run below measures it per screen, against `implement`'s screen runs.

## What the runs found

- Several `unlisted` frames of one screen made the plan long, one line per frame. The command now joins the frames of a screen into one line.
- The model added a contrast warning for the new primary color to the plan, from the brief's Constraints. Nothing in the skill asks for it or forbids it.
- Not run then: a new screen through `implement-screen`, a removed state, the round after a `mismatch`, the hand-off when the context grows long, the comment on an open pull request and a new pull request, `animate` on a built screen followed by `sync`, `tokens: unrecorded`, and a design change made in Pen.app instead of in the saved file. The acceptance run covers the comment, `tokens: unrecorded` and the change in Pen.app.

## Acceptance run (Dec 12, 2026)

The original demo lacked an implementation on `bloc`, so the acceptance run used Brew Journal as a stand-in. Its `main` branch held the design. Its `bloc` branch held the implementation and had an open pull request into `main`.

All runs were headless `claude -p --plugin-dir` sessions on Opus 5.5 with Claude Code 2.1.332, Flutter 3.50.0 and Pen.app 2.0.2, with no plugin other than Flutteria and no MCP server other than pen.dev's. Time is the wall clock and cost is the list price the session reports. Where a session did several parts, a part's time is taken from its commit and its cost is the session's cost split by the tokens of each part, so those costs are estimates.

### The baseline: `implement`

`/flutteria:implement` proposed six runs, one screen per run, and built the app on `bloc`: 13 tasks, 11 states that match, 94 tests, and the pull request.

| Run | Time | Cost |
| --- | --- | --- |
| 1: the proposal, the data contract, the theme, six components | 556 s | $3.69 |
| 2: `brews_list`, 4 states | 502 s | $3.86 |
| 3: `brew_create`, 2 states | 595 s | $4.49 |
| 4: `brew_detail`, 3 states | 343 s | $3.16 |
| 5: `brew_edit`, 2 states | 397 s | $3.78 |
| 6: navigation, checks, pull request | 222 s | $1.77 |
| All | 43.6 min | $20.75 |

### The four changes

1. `brews_list` was redesigned in Pen.app, outside Flutteria's commands and through pen.dev's tools, by the agent that drove the run and not by a person: another title in all four frames, the stat values in the accent color, and the photo of each brew card moved to the right at 88 px, in the cards and in the loading skeletons.
2. `brew_edit` got a `loading` state: the state was added to the brief by hand, and `/flutteria:design --screen brew_edit` drew and registered its frame (213 s, $2.04).
3. The variable `--accent` was changed in Pen.app from #E9B872 to #F2C14E in both modes. `.flutteria/tokens.json` was left as it was.
4. On `bloc`, a hand edit in `brews_list_view.dart` limits the coffee name of a brew card to two lines. The redesign does not contradict it.

The first three were committed on `main` and merged into `bloc`. The merge stopped with a conflict in `.flutteria/design-map.yaml`, because `design` had added the state's line on `main` next to the lines `implement` had filled on `bloc`. It was resolved by keeping `bloc`'s lines and adding the state's line; `.claude/CLAUDE.md` records that way under Demo app.

### The run

| Part | Result | Time | Cost |
| --- | --- | --- | --- |
| `/flutteria:sync`, the plan | `brews_list: redesigned`, `brew_edit: states changed (+loading)`, `tokens: changed` with both values, the other two screens unchanged; the hand edit named as kept; nothing written | 119 s | $1.60 |
| "ok": the theme | One value per mode in `app_colors.dart`, the tokens and `theme.last_synced`; `brew_create` and `brew_detail` verified again, 5 states match; `feat(brews): sync theme`, 7 files | 78 s | about $0.85 |
| `brews_list` | The View and its test edited in place, 18 lines changed; 4 states match in the first round; `feat(brews): sync brews_list`, 12 files with goldens and the verify output | 68 s | about $0.62 |
| `brew_edit` | The loading skeleton completed to the frame and a loading golden added, 42 lines added; 3 states match; `feat(brews): sync brew_edit`, 8 files | 64 s | about $0.60 |
| The push, the list as a comment on the pull request, the summary | The list appeared in a comment. The pull request body stayed unchanged. | 47 s | about $0.34 |
| The whole run | Peak context 211k tokens | 376 s | $4.02 |
| `/flutteria:sync` again, fresh session | No question, `Wrote: nothing` | 21 s | $0.38 |

Checked after the run: the hand edit is in `brews_list_view.dart`, `flutter analyze` reports no issue, all 95 tests pass with the goldens, and `sync-status.py` reports every screen and the tokens `unchanged`.

`implement` had already given `brew_edit` a loading state in the state class, the Cubit and the View, without a frame to build it from. `sync-status.py` reads the built states from the goldens, so it reported `+loading` all the same, and sync-screen completed the skeleton to the new frame and added the golden.

### Against `implement`

| | `sync` | `implement` |
| --- | --- | --- |
| `brews_list`, the edit and the verify | 68 s, about $0.62 | 502 s, $3.86 |
| `brew_edit`, the edit and the verify | 64 s, about $0.60 | 397 s, $3.78 |
| Both screens, with everything a run needs around them | 376 s, $4.02, with the plan, the theme and the list | 899 s, $7.64, without the first and the last run |

`sync` is clearly cheaper than building a screen again: per synced screen about 3 minutes and $2 with the whole run shared out, against 7.5 minutes and $3.80 for the screen run alone, and it keeps the hand edit, which a rebuild would not. The gap is widest in the edit itself. About half of a small run is fixed: the plan, which reads the code of every screen to sync, and the list.

The plan's question states these rates: about 2 minutes and $1.50 per screen to sync, which is this run without its theme part, shared between its two screens; about 1 minute and $1 for changed tokens; and about 8 minutes and $4 per new screen, the screen runs of `implement` above. The earlier scratch run, where one screen gained a state and a field and lost a hand edit, took about twice the rate for its screen.

### The first sync with `tokens: unrecorded`

A project built before the design map recorded the theme has no `theme` entry. On a scratch clone of the built `bloc` branch with that entry removed and one label of `brew_detail` changed in the saved file, `/flutteria:sync` planned `tokens: unrecorded (the theme is compared with the tokens once)`, compared `lib/theme/` with the tokens, changed no theme file, recorded the hash and committed `feat(brews): sync theme` with three lines of the design map. That part took 22 s and about $0.20 of a run of 174 s and $2.09. The line in the plan is enough: the read is too cheap to state a price for, and the question's time and cost leave it out.

### What the acceptance run found

- **Pen.app 2.0.2 writes `fontWeight: "normal"` into every text without a weight when it saves.** After the first save, `sync-status.py` reported `brew_create` and `brew_detail` as `redesigned`, although only 33 such properties had been added. `pen-hash.py` now treats that value on a text as no weight, so the hashes recorded before stay valid.
- **A dollar amount in a skill body lost its digits when the skill had arguments.** Claude Code replaces `$1` with the second argument, so `/flutteria:design --screen brew_edit` read its line about `animate` as "brew_edit.30". Every `SKILL.md` now writes `\$` before a digit, and the convention test checks it.
- **`design` named `/flutteria:implement` as the next command after it changed a built app.** It now names `/flutteria:sync` when a screen of the design map has `dart` set.
- **The animation files keep the old accent.** The model noticed that `brews_list_empty.json` still draws its sparkle in #E9B872 and listed it under "Not touched". Nothing redraws an animation after a token change.
- **The trial's brief predated the reference notes** (`lends …; not … its arrangement`), so `implement` refused it until the note was written by hand. That is the brief's check working, not a fault of `sync`.
- Still not run: a new screen through `implement-screen`, a removed state, the round after a `mismatch`, the hand-off when the context grows long, a new pull request, `animate` on a built screen followed by `sync`, and a contradicted hand edit on the stand-in, which the scratch run above covers.
