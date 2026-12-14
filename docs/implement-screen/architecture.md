# implement-screen architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How the `implement-screen` primitive is built, as of Nov 6, 2026. The skill text in `skills/implement-screen/SKILL.md` is the source of truth; this page explains how its parts fit together and what the first run on the demo measured.

## Place in the workflow

```text
init ──► brief ──► design ──► implement
 done     done      done      implement-screen and verify-screen done; the command planned
```

`implement-screen <screen_id>` takes the spec from the design file on disk, `.flutteria/design-map.yaml`, `.flutteria/tokens.json` and the brief, and writes the app's code. There is no plan: the frames, their annotations and the design map hold everything the code follows, and the data contract, the one part the frames do not show, is proposed from every screen and confirmed by the user once.

| Artifact | Written by the primitive | Read by |
| --- | --- | --- |
| `lib/theme/`, `assets/fonts/`, the `fonts:` and `assets:` entries of `pubspec.yaml` | Once, when `lib/theme/` is missing, from `tokens.json` and Google Fonts | Every screen, the goldens |
| `lib/shared/widgets/<class>.dart` | Once per component a screen uses, from the component's node | Every screen |
| `lib/features/<feature>/domain/` and `data/`, `lib/shared/data/fake_scenario.dart` | Once per feature, from the brief and every screen's `filled` or `default` frame, after the user confirms | Every screen's Cubit and tests |
| `lib/features/<feature>/application/` and `presentation/`, the route in `lib/app/router.dart`, `test/features/<feature>/presentation/<screen>_view_test.dart` | Per screen | `verify-screen`, the app |
| `lib/app/app.dart`, `lib/main.dart` | Once, when missing | The app |
| `dart`, `test`, `last_synced` and `components` in `design-map.yaml` | Per screen | `implement`, `sync` later |

## Parts

| File | Role |
| --- | --- |
| `skills/implement-screen/SKILL.md` | The primitive: the config gate, the brief, the design and tokens, what exists, then packages, theme, components, data contract, the screen, the checks, the registration and the result |
| `skills/implement-screen/references/theme.md` | The theme recipe: the fonts through `fetch-fonts.sh`, their declaration and licenses, and the `ThemeData` and `ThemeExtension`s from the tokens, with `opsz` pinned |
| `skills/implement-screen/references/components.md` | The component recipe: how a component's tree becomes a widget's API, the six base components, and the icon resolver that draws the design's lucide glyphs |
| `skills/implement-screen/references/data-contract.md` | The data contract: how the entities, interfaces and sample content are proposed, the confirmation question, and the fake with its `scenario` switch |
| `skills/implement-screen/references/screen.md` | The per-file shapes: state, Cubit, View, Page, route, app shell and tests, with `habits_list` as the example |
| `profiles/bloc.md` | The Bloc profile: packages, layout, names, state classes, views and pages, repositories and fakes, tests |
| `scripts/pen-annotations.py --tree`, `--text` | The frame as the code sees it: every node with its properties, and the texts and icons in reading order, with instance overrides applied and nested instances resolved |
| `scripts/pen-hash.py` | The content hash over the state frames, in state order, that becomes `last_synced` |
| `scripts/pen-tokens.py --hash-file` | The hash of `.flutteria/tokens.json` that becomes `theme.last_synced` in the design map when the theme is generated. `scripts/sync-status.py` compares it with the hash of the design file's tokens |
| `scripts/design-status.py` | Whether the design is done and the feature name |
| `scripts/fetch-fonts.sh`, `scripts/fetch-icons.sh`, `scripts/flutter.sh`, `scripts/dart.sh` | The brief's fonts, the lucide icon font with the codepoint of every icon the design uses, and Flutter and Dart through fvm |

[`implement`](../implement/architecture.md) opens the primitive with Read and runs the theme, component and data-contract recipes as explicit phases first, so the primitive finds their output and skips them.

## Reading the design without the MCP

`design-screen` reads the live document through `execute`. `implement-screen` reads the saved file instead, so it runs without Pen.app and so the code follows what `verify-screen` exports: `--tree` prints a frame's subtree one node per line with the properties pen.dev saved, an instance resolved to its component with the instance's `descendants` overrides applied, a nested instance taking its `<instance id>/<part id>` overrides, and a hidden part stopping the walk; `--text` projects the same walk to the texts and icons. pen.dev omits `layout: "horizontal"`, its default, so a frame without `layout` in the tree lays out horizontally.

## Idempotence

Each part is detected before anything is written: the packages in `pubspec.yaml`, the theme by `lib/theme/app_theme.dart`, the fonts by their files and declarations, a component by its file, the contract by a `*_repository.dart` in `domain/`, and the screen by its `dart` and `test` files together with `last_synced` equal to the current hash. A rerun on the same design and code asks nothing, writes nothing, and only runs analyze and the feature's tests. A screen whose frames changed since `last_synced` is reported and kept, because classifying screens waits for `sync`.

## Measured runs (Nov 6, 2026)

Headless `claude -p --plugin-dir` runs on the `bloc` branch of the Flutteria demo, fast-forwarded to `main`, on Fable 5.1 with Claude Code 2.1.311, Flutter 3.47.6 and no plugin other than Flutteria. Time is the wall clock, and cost is the list price from the session's `total_cost_usd`. The data-contract question is answered with `--resume <session> "ok"` as a second turn.

| Run | Result | Time | Cost |
| --- | --- | --- | --- |
| `implement-screen habits_list` on the scaffold, first turn | Added `flutter_bloc`, `go_router` and `bloc_test`, fetched Fraunces and Inter, generated `lib/theme/` and five components, proposed the data contract and stopped at the question | 6.3 min | $4.31 |
| The same session, answered "ok" | Wrote the contract, the state, Cubit, View, Page, route, app shell and 12 tests; format, analyze and the tests pass; `design-map.yaml` has the paths, five components and `last_synced` | 10.3 min | $4.15 |
| `implement-screen habits_list` again, fresh session | Found the screen built from these frames: wrote nothing, asked nothing, ran analyze and the 12 tests; every file hash unchanged | 71 s | $1.48 |

An earlier run with the same text, before one sentence was added, judged the headless session non-interactive and wrote the contract without asking, in 11.9 min for $7.01 with 17 tests passing. The sentence in step 9 of `SKILL.md`, that the question is always asked and the turn ends with it, fixed that.
