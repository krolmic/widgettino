# verify-screen architecture

*These measurements describe Flutteria, the original version of Widgettino. The examples retain the command names and project paths used in those runs.*

How the `verify-screen` primitive is built, as of Nov 6, 2026. The skill text in `skills/verify-screen/SKILL.md` is the source of truth; this page explains how its parts fit together and what the first runs on the demo measured.

## Place in the workflow

```text
init ──► brief ──► design ──► implement
 done     done      done      implement-screen and verify-screen done; the command planned
```

`verify-screen <screen_id>` follows `implement-screen` for the same screen. It renders what the code draws, exports what the design draws, puts the two side by side, looks, and writes one verdict per state. [`implement`](../implement/architecture.md) passes a `mismatch`'s findings back to `implement-screen` for at most two rounds and embeds the composites in the pull request.

| Artifact | Written by the primitive | Read by |
| --- | --- | --- |
| `dart_test.yaml`, `test/flutter_test_config.dart` | Once, when absent | Every widget test and golden of the project |
| `test/goldens/<screen>_golden_test.dart`, `test/goldens/<screen>/<state>.png` | Per screen; the PNGs on every run, byte for byte the same for the same code | The composites, the user |
| `.flutteria/verify/<screen>/<state>.design.png`, `<state>.impl.png` | Per run, ignored by git | The composites |
| `.flutteria/verify/<screen>/<state>.side-by-side.png`, `report.md` | Per run, tracked | The verdicts, `implement`, the pull request |
| The verify lines of `.gitignore` | Once | git |

## Parts

| File | Role |
| --- | --- |
| `skills/verify-screen/SKILL.md` | The primitive: the config and the design map, the implementation, the golden infrastructure, the goldens, the export, the composites, the judgment, the report and the result |
| `skills/verify-screen/references/goldens.md` | The three files the primitive writes into the project: the `golden` tag, the test config that loads the fonts and fixes the surface, and the golden test that captures the View at the surface's pixel ratio |
| `scripts/verify-compose.py` | The composite: design left, golden right, labels with sizes, scaled to a common height when the sizes differ |
| `scripts/check-verify-report.sh` | The report check: one self-reviewed verdict per state of the design map, what a match compared, a mismatch's differences, an unverified's reason, and the composite of every match and mismatch |
| `templates/verify-report.md` | The layout of `report.md` |
| `references/pen-document.md` | The document sentinel the export follows, and the Export behavior verified on Pen.app 1.2.19 and 1.2.22 |
| `scripts/pen-hash.py` | The hash of the state frames that the report records, the same hash `implement-screen` records as `last_synced` |

## Two images of the same size

A 390×844 frame exports at 780×1688, scale 2 being pen.dev's default. Flutter's `matchesGoldenFile` on a finder captures the repaint boundary at 1x whatever the test view's pixel ratio (verified Nov 5, 2026), so a golden of a 390×844 surface would be half the export. The golden test therefore captures the image itself, `RenderRepaintBoundary.toImage(pixelRatio: 2)`, and passes the future to `matchesGoldenFile`, which gives a 780×1688 golden. The composer still scales to a common height, so a golden written by another test setup can be compared too.

The surface and the fonts come from `test/flutter_test_config.dart`, which `flutter test` runs before every test file: it loads every family of `FontManifest.json` with `FontLoader`, the brief's families, `Lucide` and `MaterialIcons`, and sets the view to 390×844 at pixel ratio 2 in a `setUp` that applies to every test. The project's own widget tests run on that surface too, as the Spec's testing strategy says.

## Verdicts

The agent that implemented the screen also judges it, so every verdict is `self-reviewed`, in the report and in the result. A `match` names the aspects it compared, a `mismatch` names each difference as `<element>: <design>; <implementation>` with a measurement in px of the 2x images where the composite gives one, and an `unverified` names its cause: the sentinel could not make the design file active, an export or the composer failed, Pillow is missing, or the brief's families are not bundled. A scored diff is out of scope; the composite is what the agent and the reader look at.

## Idempotence

The goldens are byte for byte the same for the same code, the exports for the same design, and the composites for the same inputs. The primitive records the hashes of the composites before composing, and when every composite is unchanged and the report passes its check, it keeps the report, takes the verdicts from it and looks at nothing again. The `.gitignore` lines and the three infrastructure files are added only when missing.

## Measured runs (Nov 6, 2026)

Headless `claude -p --plugin-dir` runs on the `bloc` branch of the Flutteria demo, after `implement-screen habits_list`, on Fable 5.1 with Claude Code 2.1.311, Flutter 3.47.6, Pen.app 1.2.22 with the demo's design active, no plugin other than Flutteria and no MCP server other than pen.dev's. Time is the wall clock, and cost is the list price from the session's `total_cost_usd`.

| Run | Result | Time | Cost |
| --- | --- | --- | --- |
| `verify-screen habits_list` on the implemented screen | Wrote `dart_test.yaml`, the test config and the golden test, four 780×1688 goldens and four 780×1688 exports, four composites, `report.md` with four `mismatch` verdicts and 29 differences, and the `.gitignore` lines; analyze clean, the check passes | 4.5 min | $1.75 |
| The same, fresh session | Wrote nothing: the goldens and the exports came out byte for byte the same, so the composites were unchanged and the report was kept without looking again; all 21 files identical | 98 s | $0.85 |
| The same in a copy of the demo, with the pen.dev tools denied | The session saw no `get_app_state` and no `execute`: every state `unverified` with that reason, the earlier composites and exports removed, the goldens unchanged, the check passes, the primitive returned | 107 s | $0.92 |

The case of a closed Pen.app, whose retry fails, was not run as such, because other designs were open in Pen.app on this machine; denying the tools took the same branch of the sentinel, which marks every state `unverified` instead of stopping.

## What the first verify found

The four mismatches of `habits_list` have three causes, which `implement` passes back to `implement-screen` as findings: the theme sets no line height, so Flutter draws the fonts' default line pitch, 46 px against the design's 38 px in the 2x images, which makes the progress card 14 px taller and every row 22 px lower; Inter and Fraunces come out 2 to 4 percent wider than in pen.dev, so two paragraphs wrap differently; and the app draws filled Material icons where the design has outlined ones, from the icon table in `skills/implement-screen/references/components.md`. The first cause is the theme recipe's to fix, the third the icon table's, and the second is a renderer difference the judgment tolerates when it does not move a line break.
