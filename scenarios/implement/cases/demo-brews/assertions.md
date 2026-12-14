# Assertions

- The first run asks one question, the runs together with the data contract, and writes nothing before the answer; no later run asks about the runs or the contract
- Every run but the last ends with the offer, the closing lines `Next: /widgettino:implement brews` and the hand-off block
- Every task has its `feat(brews): <task>` commit, and the progress file marks every task done
- `.widgettino/verify/` has a report and side-by-side images for the eight states of `brews_list`, `brew_detail` and `brew_create`, and every report passes check-verify-report.sh
- No verdict names an icon glyph difference: the app draws the design's lucide glyphs
- `pubspec.yaml` lists `lottie` and declares the four animation files, the task that declares them commits them, and `brews_list`'s `empty` and `error` states play `brews_list_empty` and `error` through `AppAnimation`, with the verdict `match` against the stills in their frames
- The design file's hash is the same before and after every run
- The last run passes analyze and the tests, and opens the pull request into `main`, or writes `.widgettino/pr-body.md` and says gh is missing, with every section of `templates/pr-body.md`, its Animations section among them, and eight images
- No file under `.claude/` is committed
