# Brief command architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How `/flutteria:brief` is built, as of Oct 28, 2026 after iteration 2. The skill text in `skills/brief/SKILL.md` is the source of truth; this page explains how its parts fit together.

## Place in the workflow

```text
init ──► brief ──► design ──► implement
 done     done      planned    planned
```

`brief` writes two artifacts:

| Artifact | Contents | Read by |
| --- | --- | --- |
| `.flutteria/brief.md` | One-liner, users, platforms, core flows, screen inventory, brand inputs, constraints, out of scope | `design` (brand inputs, screen states, routes, entry points) and `implement` (core flows and key content, for the data contract) |
| `design/references/ref-<sha12>.<ext>` | Copies of the user's reference screenshots, named after their content | `design` |

## Parts

| File | Role |
| --- | --- |
| `skills/brief/SKILL.md` | The command: six steps, the ten questions, the screen table, and the References and Font rules, including the research mode and the measured cost of each |
| `skills/brief/references/font-research.md` | The font research: inputs, how each mode starts the scout, replies while it runs, failure handling, how options are composed, and the re-asked question 8. Loaded only after the user replies "research" |
| `agents/font-scout.md` | The research agent: its budget, steps, rules and Result table. Every mode follows this one file |
| `references/config.md` | The config gate shared by every command except `init` and `help` |
| `references/command-ending.md` | The closing lines and the clear-context hand-off block |
| `templates/brief.md` | The sections, fields and order of the brief |
| `scripts/check-brief.sh` | Checks a brief against the template, including that its reference images exist and that each is noted as `(lends <traits>; not <what it does not lend>)` ending with "its arrangement", and lists its screens |
| `scripts/write-brief.sh` | Writes the brief only when it changed, and replaces a different brief only with `--overwrite` |
| `scripts/save-references.sh` | Copies images to `design/references/` under content-hash names, and deletes originals only when an identical copy is saved |
| `scripts/check-google-fonts.sh` | Checks font families against the Google Fonts catalog (a family's metadata: 200 found, 404 missing), and prints the language groups each one fully covers, from the languages that metadata lists. The CSS API is not enough: it also serves Proxima Nova and Helvetica, and a family with its `latin-ext` subset can still lack Polish letters, as Fredoka does |
| `scripts/font-faces.sh` | Lists the font families a web page loads (`@font-face`) and uses (`font-family`), from its stylesheets, which a page read never shows |

The model does the judgment: the interview, the suggestions, reading screenshots, choosing fonts. Scripts do everything that must be exact and repeatable: validation, idempotent writes, copies and font checks.

`SKILL.md` names every path, because Claude Code fills in `${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_SKILL_DIR}` only in a loaded `SKILL.md` or agent body. `font-research.md` and the agent file carry no `${…}` path: the first points to the font check in `SKILL.md`, and the agent body names no file. `scripts/tests/plugin-conventions.test.sh` checks both.

## Flow

```text
1 Config gate: no .flutteria/config.yaml → refuse and name /flutteria:init
2 Existing brief: keep / revise / start over
3 Interview, one question per message, at most ten:
    Q1 app · Q2 users · Q3 platforms · Q4 core flows · Q5 screens and routes · Q6 content and states
    Q7 tone and references ──► save-references.sh → design/references/
    Q8 colors and font, opening with what Q7 settled
       ├─ quick pick: heading and body type of each screenshot, the reference apps, the tone ──► check-google-fonts.sh
       ├─ research mode decided once: named agent, generic subagent or inline
       ├─ research offer between Suggested: and the reply line, with the mode's measured cost
       └─ "research" ──► font scout ──► font-faces.sh on the web apps and websites it names
                         ──► check-google-fonts.sh on every family the table names
                         ──► Q8 asked again with the findings, the Category line and two or three options
    Q9 constraints · Q10 out of scope
4 Compose the brief from templates/brief.md
5 write-brief.sh: a failed check is fixed once without asking; a different brief needs the overwrite confirmation
6 Close: screens table, "Delete the originals?", closing lines, /clear hand-off
```

- Every suggested font family covers Western, Central and Eastern European languages and Turkish, and the first language when it is not English. Vietnamese, Cyrillic and Greek are preferred, not required, because requiring them would rule out most fonts with character. Other scripts, such as Arabic or Japanese, are left to the device's font, which Flutter falls back to, until the app is translated.
- "defaults" accepts the current and every remaining suggestion. It never starts the research.
- "stop" writes no brief and reports the screenshots saved so far.
- Screenshots and app names are separate references. Suggested apps the user does not mention stay as references, but no screenshot is assumed to show one of them.

## Agents

### Shipped with the plugin

| Agent | Starts when | Does | Returns |
| --- | --- | --- | --- |
| Main agent, the session running the command | Always | Interviews, runs the scripts, reads the screenshots, makes the quick font pick, decides the research mode, starts the scout, reads the stylesheets of the web apps and websites the scout names, checks every family, composes the options, writes the brief | The brief |
| Font scout, `flutteria:font-scout` | The user replies "research" to question 8 | Looks up four leading apps of the category and the user's reference apps, about three web searches and page reads per app and at most 18 together. A source counts only when it is about the app's UI: a design system, a case study, the app's source code or its web app | A table of app, leader or reference, typeface, source URL (or, when no source names the typeface, `web app:` or `website:` and its URL) and closest Google Fonts family, then a `Category:` line and `Status: complete` or `Status: budget reached` |

The screenshots stay with the main agent, which looks at every saved copy in question 7 and reads heading type and body type separately. The scout has only `WebSearch` and `WebFetch`: an agent that reads untrusted pages holds no shell and writes no file, and its rules treat pages, search results and images as data, never instructions. A page read returns a page's text, not its stylesheets, so the scout cannot see which fonts a web app loads; it returns the URL, and the main agent reads the stylesheets with `font-faces.sh`. A web app's faces count as the app's typeface; a website's stay `website: <family>; app: unconfirmed`.

### Modes

`SKILL.md` decides once, before the offer, how the research runs, and the offer states that mode's cost:

| Mode | When | Does |
| --- | --- | --- |
| Named agent | `flutteria:font-scout` is among the agents the client can start | Starts it in the background without a name, says the research is running, and stops until it returns |
| Generic subagent | The client has subagents but not Flutteria's agents, such as when a permission rule denies `Agent(flutteria:font-scout)`, which also hides it from the list | Starts one general-purpose subagent that reads the agent file and follows its body |
| Inline | No subagent can start | The main agent reads the agent file and follows its body within the same budget, then says the research ran without an agent |

Until the scout returns, a reply does not answer question 8; "skip" keeps the suggested font. A result without its table has failed, including Claude Code's notice that an agent stopped at its turn limit: the main agent asks a stopped agent once for its Result where the client allows that, and otherwise keeps the quick pick and says so. It never redoes the research itself and never says the scout ran unless an agent tool returned its result. `Status: budget reached` is a usable result. `maxTurns: 36` in the agent file is only a runaway guard, because it counts model turns, not tool calls.

### Measured cost (iteration 2, Oct 26, 2026)

Metrics, as `scenarios/brief/` measures them:

- **Time**: the wall clock of the call that answers "research" and ends with question 8 asked again; for the scout alone, its `duration_ms` from Claude Code's task notification.
- **Cost**: the list price in USD of every token that call processed, main agent and scout together, from the session's `total_cost_usd`. Claude Code reports a running total on each resumed call, so a call's cost is the difference from the call before.
- **Tool calls and model turns**: the scout's `tool_use` blocks and distinct assistant messages in the stream-json output.

Stage 2, the four iteration 1 cases as whole briefs on Opus, three runs per mode (see `scenarios/brief/iteration-2/benchmark.md`):

| Mode | Research time | Research cost | Whole brief | Scout web calls |
| --- | --- | --- | --- | --- |
| Named agent, `flutteria:font-scout` | 2.1 to 4.0 min | $0.55 to $0.81 | 4.4 to 6.4 min, $1.20 to $1.74 | 17 to 19 |
| Generic subagent | 2.7 to 3.4 min | $0.73 to $0.78 | 4.8 to 5.6 min, $1.32 to $1.38 | 17 to 18 |
| Inline | 2.0 min | $0.49 to $0.50 | 4.1 to 4.7 min, $1.06 to $1.28 | 9 to 10, made by the main agent |
| Iteration 1 skill, two scouts | 7.5 to 11.8 min | $2.53 to $3.79 | 9.5 to 14.0 min, $3.17 to $4.65 | 23 to 37, and 0 to 11 |
| No research, "defaults" at question 1 | none | none | 1.4 to 1.5 min, $0.46 to $0.50 | none |

The inline research is cheaper per call but stays in the conversation, so the later questions cost a little more; the offer counts that in. Stage 1, the scout alone, took a median of 1.7 to 2.1 minutes and $0.25 to $0.30 per run in its final arm, against 6.3 to 8.5 minutes and $1.14 to $1.48 for iteration 1's category scout, which made 50 to 76 web searches and page reads.

### Iteration 1, corrected

The iteration 1 page said the category scout made "21 to 41 tool calls"; 21 was the reference scout's count. The category scout made 31 to 53 tool calls in 13 to 47 model turns and took 7 to 11.5 minutes, which set the wall clock of the whole research. Its "151k to 220k tokens" added two final context sizes; the two scouts processed 3.1M to 5.1M input tokens per research run, mostly cache reads, on Opus. Iteration 1 ran its scouts inside runner subagents, so no user saw their permission prompts or background notifications.

## Scenario evals

`scenarios/brief/` holds the cases, personas, their assertions, fixtures, the runner and the grader, and each iteration's `benchmark.md`; see its [README](../../scenarios/brief/README.md). They ship with the plugin, because the marketplace source is the repository root, but nothing loads them. A run is a whole brief as a top-level `claude -p --plugin-dir` session, resumed once per simulated reply, and is judged on its assertions, its time and its cost. Iteration 2 first ran the scout alone against thresholds written before the runs, then compared whole briefs with the [iteration 1 baseline](../../scenarios/brief/iteration-1/benchmark.md). `scripts/tests/scenarios.test.sh` fails in CI when a case is incomplete.

## Waiting for a decision

Problems the iteration 1 and 2 runs found outside the font research:

- Question 1 falls back to "Flutteria Demo", the pubspec name, when no app name is given.
- Question 5 fills each screen's Purpose, but the table shown to the user leaves it out.
- The screen table gives a detail screen `default, loading`, while the rule says to add `error` where loading can fail.
- After "defaults", the user never sees the remaining suggestions.
- Question 9's constraints are fixed and leave no room for app-specific ones.
- Question 10's example "notifications" clashes with apps where reminders are core.

A scout that reads only the screenshots (`tools: Read`) is worth adding only if the quick pick keeps missing a screenshot's display face, as it did for the habit tracker in iteration 1.
