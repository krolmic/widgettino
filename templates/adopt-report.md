<!-- Written by /widgettino:adopt from templates/adopt-report.md, from the parts of one run and the results of adopt-screen and verify-screen. It is the body of a new pull request, or a comment on the branch's open one. Images are the side-by-side composites committed under .widgettino/verify/. -->

Adopted with Widgettino into `<design file>`: <the parts, comma-separated>. The code is unchanged; the design now shows it.

## Theme

<!-- Only when this run adopted the theme. -->

- Code: `<file>:<line>`: <what the line sets now>
- Design: <each variable as `--<name>` <before> → <after>, naming the mode when only one changed>
- Tokens: `.widgettino/tokens.json` rewritten; the brief's Colors line <changed | unchanged>

## Components

<!-- One section per component this run adopted, in the design map's order. -->

### <component id>

- Code: `<file>:<line>`: <what changed>
- Design: <what changed in the component's node>
- Literal values: <value (no --<group>-* holds it) | none>
- Shown in: <the states it explains, as <screen_id>.<state>>

## Screens

<!-- One section per screen this run adopted, in the design map's order. -->

### <screen_id>: <changed | states changed (+<state>, -<state>)>

- Code: `<file>:<line>`: <what changed>, or <the component or the theme that explains it>
- Design: <what changed in the frames | none: the frames follow <component id | the theme>>
- New and removed states: <+<state>: drawn and added to the design map and the brief | -<state>: its frame deleted | none>
- Actions: <element: action target event | none>
- Assumptions: <what was decided>. Basis: <basis> | none

| State | Verdict | Compared, differences or reason |
| --- | --- | --- |
| <state> | match (self-reviewed) | <what was compared> |
| <state> | mismatch (self-reviewed) | <difference>; <difference> |
| <state> | unverified (self-reviewed) | <reason> |

![<screen_id>/<state>](https://github.com/<owner>/<repo>/blob/<branch>/.widgettino/verify/<screen_id>/<state>.side-by-side.png?raw=true)

## Skipped

<!-- Parts this run did not adopt, each with its reason, and a blocked part with its report. Or "Nothing." -->

- <screen_id>: no baseline: <reason>
- <screen_id>: only in the code; adopt draws no new screen
- <part>: blocked. <the report>
