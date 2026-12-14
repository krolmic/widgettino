# Command ending

Every Widgettino command ends with three closing lines. A command with a forward transition then prints the clear-context hand-off block and stops. A primitive invoked by a command prints neither and returns its result to the caller.

## Closing lines

Print these three lines last, filled in:

```text
Wrote: <files created or changed, comma-separated, or "nothing">
Skipped: <what already existed or was not done, with the reason, or "nothing">
Next: /widgettino:<command> <argument>
```

- `Wrote` names every file this run created or changed. A rerun with the same inputs writes nothing.
- `Skipped` names artifacts left as they were and steps not taken, each with its reason.
- `Next` is one command with its real argument: a path, screen id or feature name. Write a placeholder such as `<feature>` only when the argument cannot be known yet.
- If the project check finds `.flutteria/`, use `Next: /flutteria:help` with the original plugin and omit the hand-off block.

## Clear-context hand-off block

After the closing lines, a command with a forward transition prints this block with the next command and its argument substituted, then stops:

```text
To continue with a fresh context, run:

/clear

Then continue with:

/widgettino:<next> <argument>
```

The forward transitions are `init` → `brief` → `design` → `implement`, `design` from one screen to the next when the context has grown long, `animate`, the optional command after `design`, → `implement`, `animate` from one animation to the next when the context has grown long, `design` and `animate` → `sync` when they changed the design of a screen that is built already, `implement` from one run to the next, `sync` from one screen to the next when the context has grown long, and `adopt` from one run to the next and from one part to the next when the context has grown long.

## Who prints what

| Skill | Closing lines | Hand-off block |
| --- | --- | --- |
| Command with a forward transition | Yes | Yes, then stop |
| Command without one (`help`, `update`) | Yes | No |
| Primitive invoked by a command | No | No; return to the caller |
| Primitive invoked directly by the user | Yes | No |
