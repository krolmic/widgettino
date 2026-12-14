---
name: design
description: Draws the app from .widgettino/brief.md in the project's pen.dev design file. Builds the design system first when the file has none, then every screen of the brief's inventory in order, one annotated 390×844 frame per state, and saves the design after each screen. Records the design decisions in .widgettino/design-map.yaml for implement, and when rerun keeps finished screens and resumes at the first screen without valid frames. --screen <id> draws only that screen and --system only the design system. Use when the user says "widgettino design", "design the app in pen.dev" or "draw the screens from the brief".
argument-hint: "[--screen <id>] [--system]"
metadata:
  kind: command
---

# Widgettino design

Turn the brief into the design: the design system, then one frame per state for every screen in the brief, live in Pen.app and saved to the design file on disk by the time the command ends. This command decides what to run, records the decisions and reports. The primitives design-system and design-screen make every write to the design, save it and check it. Run every command from the project root.

Progress lives in the saved design file and `.widgettino/design-map.yaml`, which `scripts/design-status.py` reads. A rerun therefore keeps finished work and resumes at the first screen without valid frames, and a rerun on a complete design writes nothing.

## 1. Read the config

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/check-project.sh"` first. On failure, follow the Flutteria refusal in `${CLAUDE_PLUGIN_ROOT}/references/config.md` and stop.

Follow `${CLAUDE_PLUGIN_ROOT}/references/config.md` with the command name `design`. It needs `design.file`. The design file's absolute path is the project root joined with that value; every later step uses it.

## 2. Read the arguments

The arguments are `$ARGUMENTS`.

| Arguments | Runs |
| --- | --- |
| None | The routing in step 5: the system when it is not done, then every screen that is not done |
| `--system` | design-system only |
| `--screen <id>` | design-screen for that screen only |
| `--system` and `--screen <id>`, in either order | design-system, then design-screen for that screen |
| Anything else | Print "Usage: /widgettino:design [--screen <id>] [--system]" and stop with `Wrote: nothing`, `Skipped: design (unknown argument <argument>)` and `Next: /widgettino:design` |

`--system` and `--screen` bypass the routing: they run their primitive whether or not its part is done, and the primitive keeps what is valid, so a rerun changes nothing.

## 3. Read the brief

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-brief.sh" .widgettino/brief.md
```

| Result | Do |
| --- | --- |
| Exit 2: `.widgettino/brief.md` does not exist | Print "No .widgettino/brief.md in this project. Run /widgettino:brief first." and stop with `Wrote: nothing`, `Skipped: design (no .widgettino/brief.md)` and `Next: /widgettino:brief` |
| Exit 1: findings, one per line | Show them and stop with `Wrote: nothing`, `Skipped: design (the brief failed its check)` and `Next: /widgettino:brief` |
| Exit 0, and `--screen <id>` names no screen in the output | Print "No screen <id> in .widgettino/brief.md. Its screens are <ids>." and stop with `Wrote: nothing`, `Skipped: design (<id> is not in the brief)` and `Next: /widgettino:design` |
| Exit 0 | `id<TAB>route<TAB>states<TAB>name`, one line per screen in inventory order. Keep the output: design-screen's step 2 runs the same check |

## 4. Find what is done

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/design-status.py"
```

It reads the saved design file, the brief and `.widgettino/design-map.yaml`, and prints:

```text
system<TAB>done|todo<TAB>detail
screen<TAB>id<TAB>done|todo<TAB>states<TAB>detail
feature<TAB>name
```

- The system is done when the design file has variables and all six components, and `.widgettino/tokens.json` exists.
- A screen is done when each of its states has exactly one valid frame and `.widgettino/design-map.yaml` registers those frames. The screen lines follow the brief's inventory order, each with its states in the order design-screen draws them. A `todo` detail names what is missing or invalid.
- `feature` names the feature that implement builds after the design.

On exit 1 or 2, show the output and stop with `Wrote: nothing`, `Skipped: design (<the message>)` and `Next: /widgettino:design`.

Record what the files are now, to name what this run changed at the end. A file that does not exist yet has no line:

```bash
shasum -a 256 "<design file>" .widgettino/tokens.json .widgettino/design-map.yaml 2>/dev/null || true
```

## 5. Route

| Arguments | `system` line | Run, in this order |
| --- | --- | --- |
| None | `todo` | design-system, then design-screen for every `screen` line marked `todo` |
| None | `done` | design-screen for every `screen` line marked `todo`. When none is, run nothing and go to step 8 |
| `--system` | Either | design-system |
| `--screen <id>` | `todo` | Nothing. Print "The design system is not done: <detail>." and stop with `Wrote: nothing`, `Skipped: design-screen <id> (no design system)` and `Next: /widgettino:design --system` |
| `--screen <id>` | `done` | design-screen for that screen |
| `--system` and `--screen <id>` | Either | design-system, then design-screen for that screen |

Before the first primitive, tell the user in one line what will run and what is kept, such as "System: done. habits_list: done (4 frames), kept. Drawing habit_detail, then habit_create."

## 6. Run the primitives

Open each primitive with Read when it is first needed, and follow it for every run of it:

- Open `${CLAUDE_PLUGIN_ROOT}/skills/design-system/SKILL.md` with Read and follow it. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/design-system`.
- Open `${CLAUDE_PLUGIN_ROOT}/skills/design-screen/SKILL.md` with Read and follow it once per screen, naming the screen's id. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/design-screen`.

Rules for every run:

- This command is the design command the primitives name: each returns its result to this command and prints no closing lines.
- Run the primitives one after another in the order of step 5, never as parallel subagents. Every write goes to the one document open in Pen.app.
- Where a primitive repeats something this session already has, use it instead of doing it again: the config, the output of `check-brief.sh` from step 3, pen.dev's guides read with `read_skill`, and the reference images already opened with Read.
- Ask the user only what a primitive asks by design, such as whether to redraw a frame an earlier run left unfinished, or to save in Pen.app when the pen CLI cannot.

When a primitive returns, tell the user in one line what it did, such as "habits_list: 4 frames created, 15 actions, saved.", and act on its result:

| Result | Do |
| --- | --- |
| `done` | Record its decisions (step 7) and run the next primitive |
| `blocked` | Record the decisions it returned, if any. Run no other primitive, and go to step 8 |

**Context.** Between two screens, when this conversation has grown long, for example because the client has compacted or summarized earlier turns, draw no further screen. Each screen was saved when it finished, so a rerun resumes at the next screen without valid frames. Go to step 8.

## 7. Record the decisions

`decisions:` in `.widgettino/design-map.yaml` holds one item per line of the primitives' `Decisions:`: the part it decides, `system` for design-system or the screen id for design-screen, then `: ` and the line without its leading `- `. Write each item as a YAML double-quoted string, with a `"` inside it written as `\"`:

```yaml
decisions:
  - "system: Style archetype: none. Basis: the brief's Tone (calm, fresh, friendly)"
  - "system: design/references/ref-46b52a246483.webp: took its olive green on filled buttons: --primary and Button, white cards on an off-white canvas: --card and --background; left to the screens: its progress ring"
  - "habits_list: Layout: an app bar, a progress summary, then the habit list. Basis: the brief's Key content"
  - "habits_list: design/references/ref-46b52a246483.webp: took its progress ring: the progress summary; not used: nothing"
  - "habits_list: Arrangement: own; closest: design/references/ref-46b52a246483.webp, differs in the summary above the list and the add button at the bottom. Self-reviewed"
```

| The primitive | Do |
| --- | --- |
| Created or drew something | Replace the part's items with the lines it returned, in their order. A part without items gets them in its place: `system` first, then the screens in the brief's order |
| Created nothing, and returned lines whose basis is the design file | Keep the part's items. When the part has none, add the returned lines |
| Returned `Decisions: kept from the design file` | Change nothing |

| `.widgettino/design-map.yaml` | Do |
| --- | --- |
| Does not exist, because design-system ran first | Read `${CLAUDE_PLUGIN_ROOT}/templates/design-map.yaml` and write its text to `.widgettino/design-map.yaml` with the file-writing tool, replacing `decisions: []` with `decisions:` and the items. Do not copy the template with a shell command, which a client may refuse as a change to a plugin file |
| Has `decisions: []`, or no `decisions:` key | Replace `decisions: []` with `decisions:` and the items, or append those lines at the end of the file |
| Has items | Change only the items of this part |

Leave every other line of the file as it is.

## 8. Save and check

Each primitive saves the design at its end, so the last primitive's save is the save at the end of this command. Save again only when a primitive returned `blocked`, or its `Design file:` line says `not saved`: save as Save in `${CLAUDE_PLUGIN_ROOT}/references/pen-save.md` describes, with the sentinel from `${CLAUDE_PLUGIN_ROOT}/references/pen-document.md` first and the bridge at `${CLAUDE_PLUGIN_ROOT}/scripts/pen-save.sh`.

Then check the saved file, running `design-status.py` again only when this run ran a primitive:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/design-status.py"
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --validate
```

| Check | Means |
| --- | --- |
| Every `design-status.py` line `done` | The design is complete |
| A line `todo` | That part is not finished on disk: name it with its detail under `Skipped` |
| The validator exits 0 | `Validation: <its valid: … line>` |
| The validator exits 1 | `Validation:` and the findings, one per line. A finding about a screen's frame or a node inside it belongs to that screen |

## 9. Close

Print the summary from the results the primitives returned and the checks in step 8:

- **Design file**: the path, and whether it was saved, already saved, or not saved with the reason.
- **System**: the variables and components design-system created or kept, and whether it wrote `.widgettino/tokens.json`; or "done, not run".
- **Screens**: a table with one row per screen in the brief's order and the columns Screen, Route, States, Frames and Actions written. Frames counts the frames created, kept and fixed. Actions written groups the actions this run wrote by event, as `<Event> ×<n> (<action> <target>)`, or says "none (kept)".
- **Decisions**: every item step 7 wrote or replaced, or "unchanged" with the number of items in `.widgettino/design-map.yaml`.
- **Lent but not used**, only when the brief has saved reference images and every part is done: from the items of `decisions:` in `.widgettino/design-map.yaml`, each lent trait that the system left to the screens and no screen took, as `<reference file>: <trait>`, one per line, or "none". Report it only: never redraw a screen to place such a trait.
- **Validation**: the line from step 8.
- **Layout problems left**: the primitives' lines, or "none".
- **Blocked**, only when a primitive returned `blocked`: the primitive, its error messages and its hypothesis.

When the run ended with every part done and no validator finding about a screen, and a screen has an `empty` or an `error` state, print this line before the closing lines. Animations are optional, so `Next` and the hand-off block still name implement:

```text
Optional: /widgettino:animate draws an animated illustration for each empty state and one for the error states, shows it in their frames and lets implement build the app to play it, for about 5 minutes and \$1.30 each at list price. Run it before /widgettino:implement, or skip it.
```

End as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines. Hash the three files again as in step 4 for `Wrote`:

```text
Wrote: <each of the design file, .widgettino/tokens.json and .widgettino/design-map.yaml whose hash differs from step 4, comma-separated, or "nothing">
Skipped: <each part done before this run, such as "system (done)" or "habits_list (4 frames, done)", each part not run and why, and each part step 8 found not finished, or "nothing">
Next: <from the table>
```

| The run ended | `Next` | Hand-off block |
| --- | --- | --- |
| With every part done, no validator finding about a screen, and no screen of `.widgettino/design-map.yaml` with `dart` set | `/widgettino:implement <feature>`, with the `feature` from step 4 | Yes, naming `/widgettino:implement <feature>` |
| The same, with a screen of `.widgettino/design-map.yaml` that has `dart` set: the app is built, and `sync` carries this run's change into its code | `/widgettino:sync` | Yes, naming `/widgettino:sync` |
| Before a screen, because the context grew long | `/widgettino:design` | Yes, naming `/widgettino:design` |
| With a primitive `blocked`, a part not finished on disk, or, after `--system` or `--screen`, a screen still `todo` | `/widgettino:design` | No |
| With every part done and a validator finding about a screen | `/widgettino:design --screen <id>` for the first such screen in the brief's order, whose design-screen fixes the findings | No |

The hand-off block for a complete design, for example:

```text
To continue with a fresh context, run:

/clear

Then continue with:

/widgettino:implement habits
```
