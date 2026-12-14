# Design command architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How `/flutteria:design` is built, as of Nov 2, 2026. The skill text in `skills/design/SKILL.md` is the source of truth; this page explains how its parts fit together.

## Place in the workflow

```text
init ──► brief ──► design ──► implement
 done     done      done      planned
```

`design` writes three artifacts:

| Artifact | Contents | Written by | Read by |
| --- | --- | --- | --- |
| The design file, `design.file` in the config | Variables in light and dark modes, six base components, one 390×844 frame per screen state, with `flutteria.*` annotations | design-system and design-screen, through the pen.dev MCP, saved through the pen CLI or Pen.app | `implement` |
| `.flutteria/tokens.json` | Colors per mode, spacing, radius, font sizes and fonts, extracted from the saved file | design-system, through `scripts/pen-tokens.py` | `implement` |
| `.flutteria/design-map.yaml` | Each screen's frame per state, and the design decisions with their basis | design-screen (screens) and the command (decisions) | `implement`, `scripts/design-status.py` |

## Parts

| File | Role |
| --- | --- |
| `skills/design/SKILL.md` | The command: reads the config, the arguments and the brief, asks `design-status.py` what is done, runs the primitives in order, records their decisions, saves and checks the result, and closes |
| `skills/design-system/SKILL.md` | The primitive that builds the variables, the six components and `tokens.json` |
| `skills/design-screen/SKILL.md` | The primitive that draws, annotates, checks, saves, validates and registers one screen |
| `scripts/design-status.py` | Reads the saved design file, the brief and the design map, and prints whether the system and each screen are done, with the states design-screen draws and the feature name for the hand-off to implement |
| `scripts/pen-annotations.py` | Lists and validates the annotations; `design-status.py` imports its annotation resolution |
| `references/pen-document.md`, `references/pen-save.md` | The document sentinel and the save, which every write and save follows |
| `templates/design-map.yaml` | The layout of the design map, including `decisions:` |

The command opens each primitive's `SKILL.md` with Read, so the line that opens it says what `CLAUDE_PLUGIN_ROOT` and `CLAUDE_SKILL_DIR` stand for, as `CLAUDE.md` describes under Path substitution.

## Routing

`design-status.py` prints one `system` line and one `screen` line per screen of the brief, in inventory order, each `done` or `todo` with a detail, then the `feature`.

| Arguments | Runs |
| --- | --- |
| None | design-system when the system is `todo`, then design-screen for every `todo` screen |
| `--system` | design-system, whatever its state |
| `--screen <id>` | design-screen for that screen, once the system is done |

- **System done**: the file has variables, a reusable component annotated `flutteria.component` for each of the six ids, and `tokens.json` exists. Requirement 25 routes on the variables alone. The components and the tokens join them because design-system writes the variables in one call but each component in its own call and the tokens last, so an interrupted design-system leaves variables without the rest, and design-screen stops without them.
- **Screen done**: each state has exactly one top-level frame that design-screen would keep as it is, and the design map registers those frames in order. A screen with frames on disk but no entry, as after an interruption between saving and registering, is `todo`, and its rerun draws nothing and registers it.

The script reads the file on disk, which holds what the last save wrote. The primitives read the live document and keep what is valid there, so a stale read costs at most a primitive run that draws nothing. Frames an interrupted run left with `placeholder: true` exist only in Pen.app until a save, and design-screen asks before redrawing them.

## Progress and resume

Every screen saves when it finishes, so the saved file and the design map are the progress record. A rerun after an interruption runs only what is `todo`, starting with the first screen without valid frames. A rerun of a complete design runs no primitive and writes nothing. Between screens, when the conversation has grown long, the command may stop and hand off to `/flutteria:design`, which resumes at the next screen.

A run stopped after design-screen registered a screen but before the command wrote that screen's decisions leaves the screen `done` without decision lines, and a rerun does not add them, because a screen design-screen keeps returns no decisions. The status does not require decisions, because a design built before `decisions:` existed would then never be done.

## Decisions

Each primitive returns its decisions with their basis: the style archetype, colors, type, shapes and spacing from design-system, and layout, components, content, states and actions from design-screen, plus one line per reference image. A reference lends the traits its note in the brief names and never its arrangement, so design-system's line says which lent traits it took and which it left to the screens, and design-screen's line says which this screen took and which it did not use, with the reason. design-screen also holds the `filled` or `default` frame against every reference image and writes an `Arrangement:` line that names the closest reference, labeled self-reviewed because the agent that drew the frame judges it. At its end the command lists the lent traits that no part took. The command writes them under `decisions:` in the design map, one YAML string per line, prefixed with `system` or the screen id. A primitive that created something replaces its part's lines. One that kept everything leaves them, so a rerun changes nothing. `implement` carries them into the pull request.

## Feature name

The command's hand-off names `/flutteria:implement <feature>`. `design-status.py` derives the feature from the first route segment that all screens share, `habits` for `/habits`, `/habits/:id` and `/habits/new`, else from the brief's app name, in snake_case.

## The offer of animate

Since Nov 16, 2026, a run that ends with a complete design whose screens have an `empty` or an `error` state prints one line before its closing lines: `/flutteria:animate` is optional, draws an animated illustration for each empty state and one for the error states, and costs the time and money the line names. `Next` and the hand-off block still name `/flutteria:implement <feature>`, because animations are the developer's choice. So that every error state can show the shared error animation, design-screen draws the `error` state with an `Empty state` instance, as it draws `empty`. `docs/animate/architecture.md` describes the command.

## Measured runs (Nov 2, 2026)

Headless `claude -p --plugin-dir` runs on the Flutteria demo on Opus 5.5, with no plugin other than Flutteria and no MCP server other than pen.dev's, Pen.app 1.2.21, pen CLI 0.3.10, Claude Code 2.1.309. Time is the wall clock, and cost is the list price from the session's `total_cost_usd`.

| Run | Result | Time | Cost |
| --- | --- | --- | --- |
| `/flutteria:design` on the brief alone | design-system, then the three screens: 32 variables, 6 components, 8 frames, 70 actions, 28 decisions; `--validate` exits 0; no question asked | 9.7 min | $3.73 |
| `/flutteria:design --screen habit_detail` | Kept both frames; the design file, `tokens.json` and `design-map.yaml` unchanged | 52 s | $0.60 |
| `/flutteria:design --system` | Kept the system; all three files unchanged | 65 s | $0.63 |
| `/flutteria:design` on the complete design | Ran no primitive; all three files unchanged | 23 s | $0.27 |
| `/flutteria:design` on the brief alone, stopped once `habit_detail`'s decisions were written | System, `habits_list` and `habit_detail` done | 8.9 min | not reported, the process was stopped |
| `/flutteria:design`, resumed | Kept the six frames with their node ids, drew only `habit_create`, 14 top-level nodes, `tokens.json` unchanged | 3.8 min | $1.64 |

The interrupted and resumed runs ran in a copy of the demo at another path, so the design the first run drew stayed in the demo.

## Measured runs on Pen.app 2.0 (Dec 2, 2026)

Headless `claude -p --plugin-dir` runs on a new Flutter 3.50.0 project on Opus 5.5, with no plugin other than Flutteria and no MCP server other than pen.dev's, Pen.app 2.0.0, pen CLI 0.3.10, Claude Code 2.1.331. The brief has four screens with eleven states, one dark reference image, sample photos in `design/photos/` and a dark theme only. Each run had a session of its own.

| Run | Result | Time | Cost |
| --- | --- | --- | --- |
| `/flutteria:design --system` | 32 variables and six components, `tokens.json` written, six decisions; no failed `execute` call | 4.0 min | $1.86 |
| `/flutteria:design --screen brews_list` | Kept the system; four frames with 15 actions, the brews' photos as image fills; `--validate` exits 0; `design-status.py` reports the system and `brews_list` done; no failed `execute` call | 7.3 min | $2.42 |

After the second run `animation-places.py` lists the two places of `brews_list` with their illustration paths. The run of the system listed the parts of every component under its layout problems, although its screenshots show them in place: `references/pen-document.md` describes the stale layout check under Dec 2, 2026. No run of the whole command, of a kept screen or of a resumed design was repeated on Pen.app 2.0.
