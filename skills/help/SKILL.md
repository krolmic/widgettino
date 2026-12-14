---
name: help
description: Lists Widgettino's commands and primitives, shows the project's Widgettino config and suggests the next command from the artifacts that exist. Use when the user says "widgettino help", "what can widgettino do" or "what is the next widgettino step".
argument-hint: ""
metadata:
  kind: command
---

# Widgettino help

Show what Widgettino offers and where this project stands. Help only reads: it writes nothing, runs without `.widgettino/config.yaml` and never invokes another skill. Run every command from the project root.

First run `"${CLAUDE_PLUGIN_ROOT}/scripts/check-project.sh"`. On failure, print its message and stop with `Wrote: nothing`, `Skipped: help (Flutteria project)` and `Next: /flutteria:help`.

## 1. List commands and primitives

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/list-skills.sh" "${CLAUDE_PLUGIN_ROOT}/skills"
```

Each output line is `name<TAB>kind<TAB>argument-hint<TAB>description`. Build the tables from this output only, in its order:

| Table | Lines | When empty |
| --- | --- | --- |
| **Commands** | kind `command` | Print "None installed." |
| **Primitives** | kind `primitive` | Omit the table |
| **Other skills** | any other or empty kind | Omit the table |

Columns: **Invoke** as `/widgettino:<name> <argument-hint>` (without the hint when it is empty) and **What it does** as the description up to its first "Use when".

## 2. Show the config

When `.widgettino/config.yaml` exists, print it under **Config** in a `yaml` code block. Otherwise print "No `.widgettino/config.yaml` yet."

## 3. Suggest the next command

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/next-command.sh"
```

The output is `command<TAB>reason`, decided from the project's artifacts by the rules in the script's header. Print the reason as **Status:** and keep the command for the closing lines. Do not override the script's choice.

If either script exits non-zero, show its error output, skip that step and name it under `Skipped`.

## 4. Close

End as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines. Help has no forward transition, so print the three closing lines and no hand-off block:

```text
Wrote: nothing
Skipped: <"config (no .widgettino/config.yaml)" when it is missing, else "nothing">
Next: <command from step 3>
```
