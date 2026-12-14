---
name: init
description: Sets up Widgettino in a Flutter project. Detects the architecture, router and Flutter version, writes .widgettino/config.yaml, creates the empty pen.dev design file and opens it in Pen.app, then reports whether the pen.dev MCP server, the pen CLI, gh and Pillow are ready, with the exact fix for each. Use when the user says "widgettino init", "set up widgettino" or "connect this project to pen.dev".
argument-hint: ""
metadata:
  kind: command
---

# Widgettino init

Prepare a Flutter project for the Widgettino loop and report what is connected. Init runs without `.widgettino/config.yaml`, since it creates the file. It never overwrites a file, so rerunning it in the same project writes nothing. It never installs tools or logs in; it names the fix instead. Run every command from the project root.

## 1. Detect the project

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/detect-project.sh"
```

Each output line is `key<TAB>value<TAB>source` for `app`, `architecture`, `router`, `min_sdk`, `design_file` and `config`, which names `.widgettino/config.yaml` when it exists. An empty value means nothing was detected. The script's header lists the detection rules.

If the script reports a Flutteria project, print its message and stop with `Wrote: nothing`, `Skipped: init (Flutteria project)` and `Next: /flutteria:help`. Never create a second directory, convert a design or replace a baseline.

When the script exits 1 because there is no `pubspec.yaml`, print its message and stop with `Wrote: nothing`, `Skipped: init (no pubspec.yaml)` and `Next: /widgettino:init`.

## 2. Settle the values

| Situation | Do |
| --- | --- |
| `.widgettino/config.yaml` exists | Keep it as it is and ask nothing. Read `architecture`, `router`, `design.file`, `design.pen_schema_version` and `flutter.min_sdk` from it for the status table. Where a detected value is not empty and differs from the config, show both, with the fix "edit `.widgettino/config.yaml`". |
| No config, and both `architecture` and `router` detected | Use the detected values without asking. |
| No config, and `architecture` or `router` empty | Ask the greenfield question below. |

**Greenfield question.** Ask once, naming only the values that are empty, and offer only what `implement` supports:

1. `bloc` and `go_router` (recommended): the architecture and router Widgettino implements. When only one value is empty, offer only that one.
2. Stop: write nothing.

If the user types another snake_case value instead, use it. On "Stop", end with `Wrote: nothing`, `Skipped: init (stopped at the architecture and router question)` and `Next: /widgettino:init`.

A value that `implement` does not support (anything but `bloc` and `go_router`, whether detected or typed) is still written. Its status row carries the fix "implement supports only `bloc` and `go_router`".

**Flutter version.** When there is no config and `min_sdk` is empty, run the following and use the `frameworkVersion` from its JSON output:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/flutter.sh" --version --machine
```

If it fails, leave `min_sdk` empty and show the wrapper's message as the fix in the Flutter row.

## 3. Write the files

Without a config:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/init-project.sh" --architecture "<architecture>" --router "<router>" --design-file "<design_file>" --min-sdk "<min_sdk>"
```

Leave out `--min-sdk` when it is empty. With a config, run the script without options, so it creates only the folders and the design file that are missing.

The script creates `design/`, the design file as an empty pen.dev document, and `.widgettino/config.yaml`, and skips each one that exists. The config pins `design.pen_schema_version` to the version the design file reports. Copying the empty document is the one time Widgettino writes `.pen` JSON directly. Never create or edit these files any other way, because the script is what keeps init idempotent.

Each output line is `wrote<TAB>path` or `skipped<TAB>path<TAB>reason`. Keep them for the closing lines. When the script exits 1, print its message and stop with the closing lines.

## 4. Open the design file

On macOS (`uname -s` prints `Darwin`), open the design file in Pen.app on every run. Opening does not change the file.

```bash
open -a Pen "<design file>"
```

When `open` fails, Pen.app is not installed: the pen.dev MCP fix is "install Pen.app from https://pen.dev". On other systems, skip this step and ask the user to open the design file in Pen.app.

## 5. Check the pen.dev MCP server

Call `get_app_state` on the pen.dev MCP server that Pen.app registers (in Claude Code it is usually named `pencil`). Keep the output small: when the tool takes `include_*` flags, set every one to `false`. Init only checks the connection and never writes through the MCP.

| Result | pen.dev MCP row | Fix |
| --- | --- | --- |
| No pen.dev MCP tools in this session | not connected | enable the Claude Code integration in Pen.app, then start a new session |
| Returns, and the active canvas editor is the design file | connected | — |
| Returns with another document active | connected, names the active document | — |
| Fails because a file needs to be open | Call once more, since Pen.app may still be loading the file. If it fails the same way: connected, no document open | open the design file in Pen.app |
| Fails with `transport not connected to app` | Call once more, since step 4 may still be launching Pen.app. If it fails again: not connected | launch Pen.app |
| Fails in any other way, or times out | not connected | launch Pen.app |

## 6. Check the command-line tools

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-tools.sh"
```

Each output line is `tool<TAB>ok|fix<TAB>detail` for `fvm`, `gh`, `pen` and `pillow`. On `ok` the detail is what was found; on `fix` it is the exact fix.

## 7. Print the status table

Print one table with these rows in this order. Write "—" in **Fix** when nothing is needed.

| Check | Result | Fix |
| --- | --- | --- |
| App | `app` | — |
| Architecture | value and where it came from: detected (with the source), your answer, or the config | unsupported value or config mismatch, see step 2 |
| Router | the same as Architecture | the same as Architecture |
| Flutter | `min_sdk` and its source | from step 2 |
| Design file | path and `pen_schema_version`, created or existing | — |
| fvm | detail from step 6 | fix from step 6 |
| pen.dev MCP | from step 5 | from step 5 |
| pen CLI | detail from step 6 | fix from step 6 |
| gh | detail from step 6 | fix from step 6 |
| Pillow | detail from step 6 | fix from step 6 |

When the pen CLI needs a fix, add one line under the table: without it, design commands ask you to save the design in Pen.app.

## 8. Close

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/next-command.sh"
```

Use the command it prints, which is `/widgettino:brief` in a new project. End as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines: the three closing lines, then the clear-context hand-off block for that command, then stop.

```text
Wrote: <every path from a wrote line, comma-separated, or "nothing">
Skipped: <every path from a skipped line with its reason in parentheses, comma-separated, or "nothing">
Next: <command from next-command.sh>
```
