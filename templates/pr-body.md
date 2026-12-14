<!-- Written by /widgettino:implement from templates/pr-body.md, from .widgettino/design-map.yaml, .widgettino/progress/<feature>.md, the verify reports and the checks it ran. Images are the side-by-side composites committed under .widgettino/verify/. -->

Built with Widgettino from `<design file>`: <n> screens, <m> states, <k> components.

## Screens and states

| Screen | Route | States | Verdicts |
| --- | --- | --- | --- |
| `<screen_id>` | `<route>` | <state>, <state>, <state>, <state> | <n> match, <n> mismatch, <n> unverified (self-reviewed) |

## Routes

| Route | Screen | Reached from |
| --- | --- | --- |
| `<route>` | `<screen_id>` | app start |
| `<route>` | `<screen_id>` | `<screen_id>` (<event>) |

## Animations

<!-- One row per entry of animations in .widgettino/design-map.yaml. Leave the whole section out when it lists none. -->

| Animation | Plays in | Plays | Files |
| --- | --- | --- | --- |
| `<id>` | `<screen_id>` <state>, `<screen_id>` <state> | <as a loop / once> | `<light>`, `<dark>` |

The app plays the dark file in dark mode and holds the first frame, the still the design shows, when the device asks for reduced motion.

## Decisions & assumptions

### Design

<!-- Every item of decisions in .widgettino/design-map.yaml, as it is written there. -->

- <part>: <decision>. Basis: <basis>

### Data contract

- <Entity>: <field> (<type>), <field> (<type>)
- <Name>Repository: <method>() for <screen_id>; <method>() for <screen_id>
- Shared: one `Fake<Name>Repository` per interface, provided once in `App`, so <what one screen writes> appears on <the other screens>

### Assumptions

<!-- The Assumptions lines of the progress file, by task. -->

- <task>: <what was decided>. Basis: <the brief field, profile rule or design detail it rests on>

## Verify verdicts

<!-- One section per screen, from .widgettino/verify/<screen_id>/report.md. Every verdict is self-reviewed: the agent that implemented the screen also judged it. -->

### <screen_id>

| State | Verdict | Compared, differences or reason |
| --- | --- | --- |
| <state> | match (self-reviewed) | <what was compared> |
| <state> | mismatch (self-reviewed) | <difference>; <difference> |
| <state> | unverified (self-reviewed) | <reason> |

![<screen_id>/<state>](https://github.com/<owner>/<repo>/blob/<branch>/.widgettino/verify/<screen_id>/<state>.side-by-side.png?raw=true)

## Evidence

<!-- The checks run before this pull request, with their results. Goldens run locally; CI excludes the golden tag. -->

| Command | Result |
| --- | --- |
| `scripts/progress-status.sh <feature>` | complete: <n> tasks, <n> commits |
| `scripts/check-verify-report.sh <screen_id>` | valid: <n> states (<n> match, <n> mismatch, <n> unverified) |
| `flutter analyze` | No issues found |
| `flutter test --exclude-tags golden` | All <n> tests passed |
| `flutter test --tags golden` (locally, by verify-screen) | <n> goldens written under test/goldens/ |

## Residual differences

<!-- Every mismatch left after the fix rounds, from the reports, or "none". -->

- <screen_id>/<state>: <difference>
