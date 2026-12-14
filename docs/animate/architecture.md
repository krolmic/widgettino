# animate architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How the `animate` command is built, as of Nov 16, 2026. The skill text in `skills/animate/SKILL.md` is the source of truth; this page explains how its parts fit together and what its runs measured. The cost line the command and `design` state comes from the dated measurements at the end.

## Place in the workflow

```text
init ──► brief ──► design ──► implement
                      └─► animate ─┘
                          optional
```

`animate` runs after a complete design and before `implement` builds a screen. Running it is the developer's yes to animations. No other command requires it: `scripts/next-command.sh` and `help` never suggest it, `design` names it in one line before its closing lines, and a project that skips it gets the app `implement` builds without animations, with no new dependency.

| Artifact | Contents | Written by | Read by |
| --- | --- | --- | --- |
| `assets/animations/<id>.json` | The animation in light mode: Lottie JSON, 400×400 at 60 fps, colored by the light values of the color tokens | The agent, through a generator script it does not keep | `scripts/dark-animation.py`, the app |
| `assets/animations/<id>_dark.json` | The same drawing with each token's dark value | `scripts/dark-animation.py` | The app |
| `design/animations/<id>.png` | The still: frame 0 of the light file at 800×800 on a transparent background | `scripts/render-animation.py` | The design file, as an image fill |
| The design file | Each place's frame shows the still instead of the icon in its circle | The command, through the pen.dev MCP | `implement`, `verify-screen` |
| `.flutteria/design-map.yaml` | `animations:` with one entry per animation, and one decision per animation | The command | `implement`, `scripts/animation-places.py` |

## Parts

| File | Role |
| --- | --- |
| `skills/animate/SKILL.md` | The command: the gate, the brief and the design checks, the places, the one question, the renderer, the drawing loop, the stills in the design, the design map and the close |
| `skills/animate/references/drawing.md` | The drawing guidance: the idea, the picture, tokens by role, the motion, what the file may hold, a generator skeleton in Python and what to look at. `scripts/tests/plugin-conventions.test.sh` runs the skeleton and checks its output |
| `scripts/animation-places.py` | Which states are places, which animation each one gets, and what is done, to draw or built already, from the saved design file, the design map and the animation files |
| `scripts/check-animation.py` | The rules of an animation file, one finding per line |
| `scripts/dark-animation.py` | The dark file, from the light file and `.flutteria/tokens.json` |
| `scripts/render-animation.py` | The frames the agent looks at and the still, rendered by the project's Flutter and the `lottie` package |
| `references/pen-document.md`, `references/pen-save.md` | The document sentinel and the save, which every write and save follows |
| `skills/implement-screen/references/components.md`, `screen.md` | What `implement` builds for the animations: the package, the assets, `AppAnimation`, its tests, and the places that play one |

## Places and animations

A place is a state that shows an animation: an `empty` or an `error` state whose frame holds an instance of the `Empty state` component. `design-screen` draws both states with that component, so every list screen has two places. Each `empty` state gets its own animation, `<screen_id>_empty`, which loops for 3 to 4 seconds, because an empty state is about its screen's content. All `error` states share one animation, `error`, which plays once for at most 2 seconds, because an error is generic. The number of animations is therefore the number of list screens plus one. A place whose screen `implement` has built is offered like the others since `sync` exists (Dec 11, 2026): `animation-places.py` prints a `built` line for the screen, and the command ends with `Next: /flutteria:sync`, which carries the still into the code.

The command asks once, with the animations, the time and the cost per animation and the total, and takes "ok" or "none". It starts no drawing before the reply.

## The drawing

The main agent draws the animations one after another, each finished and recorded before the next starts:

1. It decides the idea in one sentence, from the brief's one-liner and tone, the screen's purpose and the text of the state's frame.
2. It writes the light file with a generator script in `.dart_tool/flutteria/draw/`, starting from the skeleton in the drawing reference, whose helpers name every fill and stroke after its token.
3. `check-animation.py` checks the file: the size, the frame rate, the length for a loop or a single play, shape layers with paths, rectangles, ellipses, fills, strokes and trim paths only, every color a token, and every animated property ending on the value it starts with, which makes frame 0 the still. Two fixes are allowed; after that the animation is blocked and its files are removed.
4. `dark-animation.py` generates the dark file. It is never drawn a second time.
5. `render-animation.py` renders frame 0, the midpoint and the last frame of both files at display size on each mode's background token, and the agent looks at both sheets. What reads poorly is fixed by changing the drawing, such as another token for a shape, in at most two rounds.

**The agent's eyes are Flutter.** The renderer is a small Flutter package under `.dart_tool/flutteria/animation/`, which git ignores and the analyzer skips: a widget test loads each file with `LottieComposition.fromBytes`, draws `Lottie` widgets with a stopped controller in a row, and writes the `RepaintBoundary` as a PNG. It takes the project's `.fvmrc`, so the frames come from the Flutter version and the renderer the app ships, and the project's `pubspec.yaml`, `lib/` and `test/` stay as they are. One call renders both sheets or the still in about 5 seconds.

**Tokens by role.** A token keeps its role in dark mode, not its lightness: `card` is a light surface in light mode and a dark one in dark mode. The reference therefore sorts the tokens into those that stand out from the background in both modes, for objects, outlines and anything that must stay visible, and those that stay close to it, for soft surfaces. Two tokens that share a light value and differ in dark mode cannot be told apart by color, so a fill or stroke may name its token, and the skeleton's helpers always do.

## The still and the design

The frame must show what the app shows, because `verify-screen` compares the two and the developer approves the design. For each place, one `execute` call replaces the `Illustration` part of the frame's `Empty state` instance with a 200×200 frame whose image fill is the still, and the design is saved. The still is frame 0 as Flutter draws it, so the frame holds the app's own pixels. It carries no annotation: the design map records where an animation plays, and `pen-annotations.py --validate`, `design-status.py`, `propose-runs.py` and `next-command.sh` print for a design with stills what they print without them.

The image fill does not follow the theme, which is acceptable because frames are drawn in light mode.

## The app

`implement` reads `animations:` from the design map. When it lists any, the `component empty_state` task, or `implement-screen` on its own, adds the `lottie` package, declares both files of each animation as assets, writes `lib/shared/widgets/app_animation.dart` with its test and gives `AppEmptyState` an `illustration` argument. Each screen passes `AppAnimation('<id>')` in the states that are its places. The widget takes the dark file when the theme is dark, repeats or plays once as the entry says, and holds the first frame when `MediaQuery.disableAnimations` is true.

The golden test and `verify-screen` keep their flow: the test clock stands still after the one `pump()`, so the golden shows frame 0, which is what the frame's still shows. The app shell reads the fake scenario from `--dart-define=FAKE_SCENARIO=<name>`, so the empty and the error state can be shown on a device without editing code.

## Idempotence

`animation-places.py` decides what a rerun does. An animation that has its entry in the design map and whose light and dark file pass the check is kept, and a place it lists is done. A rerun draws only the animations without one, places the still of a kept animation in a place that does not list it yet, and writes nothing when every place is done or built.

## What this version leaves out

Deferred in the first version of the animation command: a selection of places by the developer, drawing as parallel subagents, the still as vector paths bound to the color variables with its own annotation, per-mode overrides for the dark file, putting back a still that a frame lost, replacing an existing animation, and a scenario eval that runs the command. `scenarios/animate/cases/demo-brews` holds the persona and the assertions of the demo run only, as `scenarios/implement/` does for `implement`.

## Measured runs (Nov 16, 2026)

Headless `claude -p --plugin-dir` runs on Opus 5.5 with Claude Code 2.1.311, Flutter 3.47.6, `lottie` 3.8.2 and Pen.app 1.2.23 with the copy's design open, no plugin other than Flutteria and no MCP server other than pen.dev's. Time is the wall clock, and cost is the list price from the session's `total_cost_usd`, which adds up over a session, so the cost of an "ok" row includes its question. The first six runs are on scratch copies of the `main` branch left by the Nov 13 rehearsal, a coffee journal with three screens whose `brews_list` has an `empty` and an `error` state. The last two are the `animate` step of the rehearsal of the whole loop from the scaffold (see below).

| Run | Result | Time | Cost |
| --- | --- | --- | --- |
| `/flutteria:animate`, first turn | The question with both animations, nothing written | 17 s | $0.23 |
| The same session, "ok" | `brews_list_empty` (a kettle, a dripper on a cup and beans, with steam; a loop of 4 s) and `error` (a tipped cup that rocks once; 2 s): each checked, its dark file generated, both sheets looked at, its still placed and the design saved; two entries and two decisions in the design map; validation and `design-status.py` pass; the closing lines and the hand-off | 521 s | $2.61 |
| `/flutteria:animate`, fresh session, on the result | Both animations kept, no question, nothing written, every file's hash unchanged | 21 s | $0.25 |
| `/flutteria:animate` on a fresh copy, "none" | The question, then `Skipped: animate (declined)` and `Next: /flutteria:implement brews`; nothing written | 23 s | $0.26 |
| `/flutteria:animate` on a copy whose design map gives `brews_list` a `dart` path | No question: both places not offered, because the `sync` command did not exist yet; nothing written. Since Dec 11, 2026 such places are offered | 17 s | $0.25 |
| `/flutteria:implement brews` on a copy without animations, "ok" to the runs | Run 1 as before this command existed: the contract, the theme and six components in eight commits, with no `lottie` package, no `AppAnimation`, no `illustration` argument and no animation assets | 491 s | $2.94 |
| `/flutteria:animate` in the rehearsal, first turn | The question with both animations, nothing written | 14 s | $0.21 |
| The same session, "ok" | Both animations drawn and placed as above, with one round of changes after looking at each: the dripper's parts moved to the `card` token because they merged in dark mode, and the error's cup redrawn because it read as a bag | 492 s | $2.56 |

Two animations took 8.4 and 9.0 minutes and cost $2.56 and $2.61, the question included, so one animation costs about 4.5 minutes and $1.30. The command and `design` state it as about 5 minutes and $1.30. The peak context was 130k tokens. The spike of the same day took 13.0 minutes and $2.56 for one animation on Fable 5.2 at `xhigh`, with a third-party skill and player. The command is cheaper because the drawing reference ships a tested generator skeleton and because each look at the frames is one script call of about 5 seconds.

### The whole loop

The full Flutteria rehearsal on a scratch copy of the demo's scaffold with a local bare origin, with the persona of `scenarios/*/cases/demo-*` answering and no manual step other than the commit on `main` and the fast-forward of `bloc`:

| Command | Result | Time | Cost |
| --- | --- | --- | --- |
| `/flutteria:init` | The config with `architecture: bloc` | 0.4 min | $0.23 |
| `/flutteria:brief` | Ten questions, the font research, the brief | 6.4 min | $1.07 |
| `/flutteria:design` | 32 variables, 6 components, 3 screens with 8 frames, `brews_list`'s `error` drawn with the `Empty state` component; the line that offers `animate` | 10.7 min | $3.73 |
| `/flutteria:animate` | Two animations, as above | 8.4 min | $2.56 |
| `/flutteria:implement brews`, run 1 | The contract, the theme and six components; the `component empty_state` task added `lottie`, declared the four files and wrote `AppAnimation` with five tests | 7.7 min | $2.78 |
| Run 2 | `brews_list`: `loading`, `empty`, `filled` and `error` all `match`, without a fix round | 7.9 min | $3.35 |
| Run 3 | `brew_create` and `brew_detail`: four states `match`, `brew_create` after one fix round | 14.0 min | $5.55 |
| Run 4 | The navigation and the checks: analyze clean, 57 tests pass; the pull request's body with its Animations section | 4.8 min | $1.75 |

The loop took 60.3 minutes and $21.03, against 43.4 minutes and $16.06 for the rehearsal of Nov 13 without `animate`. `animate` itself accounts for 8.4 minutes and $2.56 of the difference. The other commands took 8.5 minutes and about $2.40 more, nearly all of it in the four runs of `implement`. One rehearsal of each kind cannot tell how much of that the animations cause and how much is the variation between two runs.

## What the runs found

- **Pen.app draws the still.** The Spec's open question was whether Pen.app draws and exports an image fill that is inserted through the MCP. Pen.app 1.2.23 does, so the still is an image and the vector form stays a follow-up. A part that was replaced gets a new node id, which `animation-places.py` reports as the place's illustration path. `references/pen-document.md` records both.
- **The golden needs no change.** The side-by-side images of `brews_list`'s `empty` and `error` show the still in the frame and frame 0 in the app, pixel for pixel the same drawing, and both verdicts were `match` without a fix round.
- **What looking changed.** In the first run both animations read well at the first look. In the rehearsal each needed one round. In dark mode the dripper's rim, cone and ring merged into one shape until they moved to the `card` token, a change of token as the reference's table of tokens by role intends. The error's cup read as a bag and was redrawn.
- **Frames count from 0.** In the first run the agent asked the renderer for frame 240 of 240 and once wrote keyframes that did not rise. The skill and the reference now say that the last frame of 240 is 239 and that a value is held by repeating it at a later frame.
- **The design file in the question.** One run printed the design file's absolute path in the question, which is long and says nothing more. The question now takes the config's `design.file` as written there.
- **The price is a list price.** The spike's run printed `unrecognized_model` for `claude-fable-5-2`, so its cost may have come from a fallback rate. The runs here are on `claude-opus-5-5`, whose usage the CLI priced without that warning.
