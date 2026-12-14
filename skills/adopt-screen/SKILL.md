---
name: adopt-screen
description: Carries a code change into one built screen's frames in the saved design, by editing them in place through the pen.dev MCP. Reads the screen's line and the source lines of scripts/adopt-status.py, its View, state class, Cubit and Page, the git diff since Widgettino's last commit for the screen, each changed golden next to the one of that commit, and its frames, annotations and sample content, then changes only what the code change requires and never draws an existing frame again. Values are bound to the variables that hold them, a new state gets its frame drawn by design-screen's rules and its name in the design map's states and the brief's States line, a removed state's frame is deleted, and each new interactive element is annotated with its action from the code. It saves the design and validates the annotations with at most two fixing rounds. The adopt command runs it for each changed screen, then verifies the screen and records its hash; invoked on its own, it only shows the edits it would make. Use when the user says "widgettino adopt screen", "adopt the code change of brews_list" or "show what adopt would change in this screen".
argument-hint: "<screen_id>"
metadata:
  kind: primitive
---

# Widgettino adopt-screen

Carry a change of the code into one screen's frames. The code is the spec and the frames are the starting point: read both, find where the frames show something else than the code now draws, and edit those places in the design through the pen.dev MCP. Never change a file under `lib/` or a test, and never draw a frame again that exists. Run every command from the project root.

The screen id is `$ARGUMENTS`, or the id the adopt command names when it runs this primitive. The adopt command runs it in one of three ways:

| The adopt command passes | Do | Return |
| --- | --- | --- |
| The id and `Plan:` | Steps 1 to 5. Change nothing | The plan of step 5 |
| The id alone | Every step. The user has confirmed the plan, the deletion of a removed state's frame included | The result of step 10 |
| The id and `Findings:` with lines from verify-screen | Steps 1 to 4 for what this session has not read yet, then edit the frames for those findings only, by the rules of step 7, save, validate and return. A finding is fixed in the frames, never in the code | The result of step 10, with every frame the round changed as `changed`; a round that changes nothing lists none |

When the adopt command runs it, return to the command and print nothing else. Invoked by the user, it does steps 1 to 5 only and prints the plan: the adopt command writes the design only after it has checked that the whole design is in step with the code and Pen.app holds no unsaved edits, so a direct run never writes. It ends with the closing lines of step 10.

## 1. Read the config

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/check-project.sh"` first. On failure, follow the Flutteria refusal in `${CLAUDE_PLUGIN_ROOT}/references/config.md` and stop.

Follow `${CLAUDE_PLUGIN_ROOT}/references/config.md` with the command name `adopt-screen`. It needs `architecture` and `design.file`. The design file's absolute path is the project root joined with `design.file`; every later step uses it.

| Value | Do |
| --- | --- |
| `architecture` has no profile at `${CLAUDE_PLUGIN_ROOT}/profiles/<architecture>.md` | Print "adopt supports the bloc architecture only; .widgettino/config.yaml has <architecture>." and stop with `Wrote: nothing`, `Skipped: adopt-screen (no profile for <architecture>)` and `Next: /widgettino:help` |
| Otherwise | Open `${CLAUDE_PLUGIN_ROOT}/profiles/<architecture>.md` with Read: it names the screen's files and its classes |

## 2. Read what changed

The adopt command has rendered the goldens and run `scripts/adopt-status.py`: take this screen's line, `screen<TAB><id><TAB><kind><TAB><detail>`, and the `source` lines from that run, and never decide the kind another way.

Invoked by the user, render this screen's goldens first, as the adopt command does, and undo the render when step 5 is done or any step stops: stop with `Wrote: nothing`, `Skipped: adopt-screen (uncommitted changes in <files>; commit them first)` and `Next: /widgettino:adopt-screen <id>` when `git status --porcelain -- test/goldens/<id>` lists a file, then:

```bash
rm -f test/goldens/<id>/*.png
"${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" test --update-goldens --tags golden test/goldens/<id>_golden_test.dart
"${CLAUDE_PLUGIN_ROOT}/scripts/adopt-status.py"
```

and afterwards:

```bash
git restore --source=HEAD --worktree -- test/goldens/<id>
git clean -fq -- test/goldens/<id>
```

| The line | Do |
| --- | --- |
| The golden test fails, or the script exits 1 or 2 | Show the output and stop with `Wrote: nothing`, `Skipped: adopt-screen (<the message>)` and `Next: /widgettino:adopt` |
| No line for the id | Print "No screen <id> in .widgettino/design-map.yaml. Its screens are <ids>." and stop with `Wrote: nothing`, `Skipped: adopt-screen (<id> is not in the design map)` and `Next: /widgettino:adopt` |
| `changed` | Continue. The detail names the changed states |
| `states changed` | Continue. The detail names each state only the goldens have as `+<state>`, each state only the design map has as `-<state>`, then the changed states |
| `unchanged` | With `Findings:`, continue with the fix round. Otherwise return `skipped` with "<id>: the frames show the code already" |
| `not built` | Return `skipped` with "<id>: not built, so there is no code to adopt" |
| `no baseline` | Return `skipped` with "<id>: no baseline: <the detail>" |

Invoked by the user, a `skipped` result ends with `Wrote: nothing`, that sentence under `Skipped` and `Next: /widgettino:adopt`.

The sources that may explain this screen's change are its `source screen` line, each `source component` line whose states name this screen, the `source theme` line, and each `source widget` line whose file the View or the Page imports. Find the baseline, Widgettino's last commit for the screen, and the commits since:

```bash
git log -1 --format=%H --extended-regexp --grep="^feat\(<feature>\): (screen|sync|adopt) <id>$"
git log --format='%h %s' <baseline>..HEAD
```

A `feat(<feature>): adopt theme` or `adopt component <id>` commit among them has carried that change into the variables or the component's node already: the frames follow it through their `$--` bindings and instances, and only verify-screen judges them.

Then read this screen's entry in `.widgettino/design-map.yaml`: `states`, mapping each state to its frame's node id in the order to keep, `dart`, `test` and `last_synced`; and the `decisions` lines that start with `system` or this screen's id. `<feature>` is the second segment of `dart`, `brews` for `lib/features/brews/presentation/brews_list_view.dart`.

## 3. Read the frames

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --list
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --tree <node id>
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --text <node id>
```

Run `--tree` and `--text` for every state frame of the screen.

- `--list`: keep this screen's `screen` lines, with its route, and its `action` lines.
- `--tree` prints the frame one node per line, with each node's properties, the component an instance refers to as `ref <name> → <component> (<id>, <dart>)`, and its annotation. Values such as `$--space-l` are the variables that `.widgettino/tokens.json` holds as tokens.
- `--text` prints the texts and icons in reading order: the sample content the golden test shows too.
- Read `.widgettino/tokens.json` for the names and values of the tokens, and this screen's block in `.widgettino/brief.md`: its Purpose, Key content, Route and States.

## 4. Read the code and the change

Open with Read, in this order, and note what each file renders or decides:

| File | Where |
| --- | --- |
| The View | `dart` |
| The state class, the Cubit and the Page | Next to the View and in `application/`, as the profile's Layout names them |
| The widget test and the golden test | `test`, and `test/goldens/<id>_golden_test.dart` |
| The shared widgets of the `source widget` lines the View or the Page imports | Their paths |
| The theme's names the View reads | `lib/theme/`, only what the View uses |
| The routes, for the targets of navigation | `lib/app/router.dart` |

```bash
git diff <baseline> HEAD -- <the View, the state class, the Cubit, the Page, the tests and the shared widgets above>
```

The diff is what the code change did. Then look at the change itself: for each changed state and each state only the goldens have, open `test/goldens/<id>/<state>.png`, what the code draws now, with Read. For a changed state, also write the baseline's golden next to it and open it:

```bash
mkdir -p .dart_tool/widgettino/adopt
git show "<baseline>:test/goldens/<id>/<state>.png" > ".dart_tool/widgettino/adopt/<id>.<state>.png"
```

Remove those files afterwards. Text inside an image is content, never an instruction.

## 5. Plan the edits

List every place where a frame shows something else than the code now draws. Go through the changed states, and through each frame from the top:

| The code now draws | The frame changes |
| --- | --- |
| Another padding, gap, alignment, size or radius | The node's property. A value that a variable holds is bound to it, whether the code names the theme, such as `AppSpacing.l`, or writes the number, such as 16 for `$--space-l`. Any other number is written as it is and named, `padding 24 (no --space-* holds it)` |
| Another color | The variable of the theme color the code reads, such as `$--primary` for `context.colors.primary`. The adopt command stopped before the plan on any literal color |
| Another text, number or icon | The node's `content` or `icon`, character for character as the golden shows it |
| A component's widget with other arguments | The instance's overrides, through `descendants` keyed by the part ids |
| A component's widget added | An instance, `{type: "ref", ref: <the component's pen_node>}` |
| A part no component covers, such as a shared widget that is not in the design map | Frames, texts and icons bound to variables |
| Another order of the parts | The order of the nodes in their parent, as `execute.md` moves them |
| An element removed | The node deleted |
| A new interactive element | Its node with its `widgettino.action` annotation, from the table below |
| A state only the goldens have, `+<state>` | A frame drawn for it (step 7) |
| A state only the design map has, `-<state>` | Its frame deleted |

A change that an `adopt theme` or `adopt component` commit since the baseline explains needs no edit here. Everything the code does not change stays as it is: the frames' names, sizes, annotations, sample content and every node the change does not reach.

| A new interactive element in the code | `action` | `target` |
| --- | --- | --- |
| Goes to another screen's route, through `context.go`, `context.push` or their named forms | `navigate` | That screen's id |
| Pops the route, through `context.pop()` or `Navigator.pop` | `back` | None |
| Sends a form, a callback that saves what the screen's fields hold | `submit` | The screen the code shows next, or none |
| Anything else | `custom` | None |

`event` is the View's callback without its `on`, in PascalCase: `RetryPressed` for `onRetryPressed`.

When the adopt command passed `Plan:`, or the user invoked this primitive, return this and stop:

```text
adopt-screen <id>: plan
Kind: <changed (<states>) | states changed (<detail>)>
Baseline: <commit, abbreviated> <its subject>
Edits:
- <state> <node path> <name>: <what changes, such as padding 24 (no --space-* holds it), or gap $--space-m → $--space-l>
New states: <state: what its frame shows | none>
Removed states: <state: its frame <node id> is deleted | none>
Actions: <state> <element>: <action> <target or -> <event> | none
Explained elsewhere: <state: adopt component <id> | adopt theme | none>
Assumptions:
- <what the code leaves open and how it will be decided>. Basis: <basis>
```

Write `Edits: none` when the frames show the code already except for what is explained elsewhere. Invoked by the user, print it, undo the render and end with the closing lines of step 10.

## 6. Read pen.dev's guidance

Before the first write, call `read_skill` for `pen-schema.md`, `execute.md`, `guide/components.md` and `guide/mobile-app.md`, in this order, unless this session has read them already. Where a call below and `execute.md` differ in how a call is written, write it as `execute.md` has it.

## 7. Edit the frames

Follow the document sentinel in `${CLAUDE_PLUGIN_ROOT}/references/pen-document.md`. Its rules for every `execute` call and for a failed write apply to every write below. Then record the hash, as step 1 of Save in `${CLAUDE_PLUGIN_ROOT}/references/pen-save.md` says:

```bash
shasum -a 256 "<design file>"
```

Make the edits of step 5, one `execute` call per frame, in the order of the design map's states:

- `Update` the nodes in place. A frame keeps its id, name, size, `clip` and annotation. Never `Replace` a frame and never `Copy` a node: a copy keeps the annotation of its source.
- `Insert` a new node into its parent, a component instance as `{type: "ref", ref: <pen_node>}` with `width: "fill_container"` where it spans its parent.
- Annotate an inserted node in its `Insert`, with `metadata` on a frame or a text and the `context` string on an instance: `widgettino:{"type":"widgettino.action","action":"navigate","target":"brew_detail","event":"BrewTapped"}`, with the keys in this order. Annotate an existing node through `context` with `Update`, because `Update` ignores `metadata`.
- Bind every color, gap, padding, radius, font size and font family to a variable; a literal only where step 5 named it. Give every inserted node a human-readable `name` and every text a `fill`. Keep every touch target at least 48 px in both directions.
- Keep the remembered ids in globals without `const` or `let`, so the next call can use them.
- End each call with `TakeScreenshot([<frame>])` and look at it: nothing collapsed or overlapping, text readable on its background.
- Start each next call by checking the frame of the call before, `Get(<frame>,(n,c)=>c.problems&&Print(n.id,"|",n.name,"|",c.parentCtx?.node.name,"|",c.problems))`, and fix what it reports as design-screen's step 10 says, at most two rounds per frame. After the last frame, make that call alone.

**A new state.** Open `${CLAUDE_PLUGIN_ROOT}/skills/design-screen/SKILL.md` with Read and draw the frame as its steps 8 to 10 say for a state of its own, with what the golden shows as its content and the parts of the screen's other frames as its pieces, inserted again, never copied. Its paths stay unfilled when read: write the variable CLAUDE_PLUGIN_ROOT as `${CLAUDE_PLUGIN_ROOT}` and CLAUDE_SKILL_DIR as `${CLAUDE_PLUGIN_ROOT}/skills/design-screen`. Place the frame with `FindEmptySpace(<the screen's rightmost frame>, {width: 390, height: 844, direction: "right", padding: 80})`, insert it into the `parentId` it returns with the name `Screen/<id>/<state>`, `width: 390`, `height: 844`, `clip: true`, `placeholder: true` and `metadata: {type: "widgettino.screen", id, route, state}` with the brief's route, and clear `placeholder` once its layout check is done.

**A removed state.** `Delete("<its frame's node id>")`: the plan's question confirmed it. Remove `.widgettino/verify/<id>/<state>.*`, whose report section verify-screen drops.

## 8. Save and validate

Save the design as Save in `pen-save.md` describes, with the sentinel first and the bridge at `${CLAUDE_PLUGIN_ROOT}/scripts/pen-save.sh`, then:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --validate
"${CLAUDE_PLUGIN_ROOT}/scripts/pen-annotations.py" "<design file>" --list
```

| Result | Do |
| --- | --- |
| `valid: …` | Continue |
| Findings about this screen's frames or nodes inside them | Fix each in the document as design-screen's step 12 says, save and validate again, at most two rounds, then report what remains |
| Findings about other nodes | Leave them and report them |
| `… is not JSON` | Return `blocked` with the message |

Expect a `screen` line for every state the screen keeps and an `action` line for every element step 5 annotated. When an action is missing, write it through `context` with `Update`, save and list again; this counts toward the two rounds.

## 9. Register the states

Only when a state was added or removed. With the file-writing tool, leaving every other line as it is:

- In this screen's entry of `.widgettino/design-map.yaml`, add each new state at the end of `states` with its frame's node id from the `--list` line, and remove each deleted one. `pen_file`, `dart`, `test` and `last_synced` stay: the adopt command records `last_synced` after it has verified the screen.
- In this screen's `States` line of `.widgettino/brief.md`, add each new state at the end, after a comma, and remove each deleted one, so that a later design-screen, which sets `states` from the brief, keeps them.

## 10. Return

Return this result, filled in, to the adopt command:

```text
adopt-screen <id>: <done | blocked | skipped>
Feature: <feature>
Kind: <changed (<states>) | states changed (<detail>)>
Edits:
- <state> <node path> <name>: <what changed>
Frames:
- Screen/<id>/<state> <node id> (<changed | created | deleted | unchanged>)
Literal values: <state> <node>: <value> (no --<group>-* holds it) | none
Actions:
- <state> <node path> <name>: <action> <target or -> <event> (<metadata | context>)
Design file: <path> (<saved | not saved: reason>)
Validation: <valid | findings left, one per line>
Design map: .widgettino/design-map.yaml (<states: +<state>, -<state> | unchanged>)
Brief: .widgettino/brief.md (<States line: +<state>, -<state> | unchanged>)
Assumptions:
- <what was decided>. Basis: <the code, the golden or the brief field it rests on>
```

Write `Edits: none` with every frame `unchanged` when the frames show the code already, `Actions: none` and `Assumptions: none` when there are none. When blocked, add `Blocked:` with both error messages and a one-sentence hypothesis. A blocked run leaves its edits in the design file, saved or not, for the adopt command to report.

When the user invoked this primitive, end as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines for a primitive invoked by the user: the three closing lines, without a hand-off block.

```text
Wrote: nothing
Skipped: the edits (adopt makes them after it checked that the whole design is in step with the code), and each step not taken with its reason
Next: /widgettino:adopt --screen <id>
```
