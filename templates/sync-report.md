<!-- Written by /widgettino:sync from templates/sync-report.md, from the results of sync-screen, implement-screen and verify-screen in one run. It is the body of a new pull request, or a comment on the branch's open one. Images are the side-by-side composites committed under .widgettino/verify/. -->

Synced with Widgettino to `<design file>` as last saved: <n> screens<, the theme>.

## Screens

<!-- One section per screen this run synced or built, in the order it took them. -->

### <screen_id>: <redesigned | states changed (+<state>, -<state>) | new>

- Changed: <what the design changed and the files that follow it, in one line>
- Data contract: <adds <Entity>.<field>: <type>, <Name>Repository.<method>() | unchanged>
- Hand edits the design overrode: <`<file>:<line>`: <what the line held>; <what the design sets> | none | unknown: <reason>>
- Animations: <wired `<id>` | `<id>` no longer plays in <state> | none>
- Assumptions: <what was decided>. Basis: <basis> | none

| State | Verdict | Compared, differences or reason |
| --- | --- | --- |
| <state> | match (self-reviewed) | <what was compared> |
| <state> | mismatch (self-reviewed) | <difference>; <difference> |
| <state> | unverified (self-reviewed) | <reason> |

![<screen_id>/<state>](https://github.com/<owner>/<repo>/blob/<branch>/.widgettino/verify/<screen_id>/<state>.side-by-side.png?raw=true)

## Theme

<!-- Only when this run synced the theme. -->

- Tokens: <each token whose value changed, as `<group>.<name>` <before> → <after>>
- Files: <the files of lib/theme/ that changed, or "none: the theme matched the tokens already">
- Kept: <each token the design no longer has and the theme keeps, or "nothing">
- Verified again: <each built screen verified for the theme, with its verdicts, or "no screen: no file changed">

## No longer shown in the design

<!-- Fields and methods of the data contract that no frame shows any more. sync removes nothing. Or "Nothing." -->

- <Entity>.<field>
- <Name>Repository.<method>()

## Not touched

<!-- Implementations of an interface that gained a method, which are the developer's to complete, and animations whose still was removed from a frame: their files and their entry in the design map stay. Or "Nothing." -->

- `<path>`: implement `<method>()`
- `<animation id>`: no longer plays in `<screen_id>` <state>; `<light>`, `<dark>` and its entry in `.widgettino/design-map.yaml` are kept

## Skipped

<!-- Screens and frames this run did not sync, each with the command that fixes it, and blocked parts with their report. Or "Nothing." -->

- <screen_id>: the design has findings; run `/widgettino:design --screen <screen_id>`
- <screen_id>: the design map does not list the frame <frame name>; run `/widgettino:design --screen <screen_id>`
- <screen_id>: its frames are no longer in the design; its code is kept
- <screen_id>: blocked. <the report>
