# Reading the config

After the project check, every Widgettino command except `init` and `help` requires `.widgettino/config.yaml` in the project root. `init` writes the file once from `templates/config.yaml`. No command rewrites it afterwards, and the user edits it by hand.

## Flutteria refusal

The project check must succeed before any command or directly invoked primitive continues. If it finds `.flutteria/`, even alongside `.widgettino/`, print its message and stop. Never run init, change files, open or save a design, convert annotations or replace hashes. End without a hand-off block.

```text
Wrote: nothing
Skipped: <command> (Flutteria project)
Next: /flutteria:help
```

## The gate

After the project check, read `.widgettino/config.yaml` with the file-reading tool before questions, MCP calls, other scripts or writes. A shell command that also lists folders fails on a folder that does not exist yet and shows the user an error.

| Finding | Do |
| --- | --- |
| The file is missing | Print the refusal below and stop |
| `version` is not `1` | Print `.widgettino/config.yaml has version <v>; this Widgettino reads version 1.` and stop, with `Next: /widgettino:help` |
| A key the command needs is missing or empty | Name the key, ask the user to add it to `.widgettino/config.yaml`, and stop |
| Otherwise | Continue with the values below |

The refusal for a missing config, with the command's name filled in:

```text
No .widgettino/config.yaml in this project. Run /widgettino:init first.

Wrote: nothing
Skipped: <command> (no .widgettino/config.yaml)
Next: /widgettino:init
```

A refused command writes nothing and prints no hand-off block.

## Keys

| Key | Values | Read by |
| --- | --- | --- |
| `version` | `1` | Every command, in the gate |
| `architecture` | `bloc`; other snake_case values such as `mvvm_provider` are accepted but not implemented | `implement`, `implement-screen`, `sync`, `sync-screen`, `adopt` and `adopt-screen`, which load the plugin's `profiles/<architecture>.md` by the full path they name, and stop when that profile does not exist |
| `router` | `go_router`; `auto_route` and `navigator` are accepted but not implemented | `implement`, `implement-screen`, `sync` and `adopt`, which stop for any other value |
| `design.file` | Path of the single design file, relative to the project root | `design`, `animate`, `implement`, `sync`, `adopt` and `help` |
| `design.pen_schema_version` | The `version` the design file reported when `init` created or found it, such as `"2.22"` | Commands that read the design file. When the file's `version` differs, warn once and continue |
| `flutter.min_sdk` | Flutter version such as `"3.47.6"`, or `""` when unknown | `implement` and `implement-screen`, when choosing APIs |
| `git.commit_per_task` | `true` or `false` | `implement`: one conventional commit per finished task when `true`. `sync`: one per synced screen and one for the theme. `adopt`: one per adopted part |
| `git.open_pr` | `true` or `false` | `implement`: push and open a pull request at the end when `true` and `gh` is authenticated. `sync` and `adopt`: push, then open a pull request or comment on the branch's open one |

`architecture`, `router` and `design.file` are the values `init` detects or asks for. The others come from the template or from the design file. Ignore keys not listed here.
