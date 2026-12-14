# Assertions

- adopt asks one question, after a plan that says "the design as Pen.app saved it" and names the four changes with their sources: `tokens:` with the accent color, `card:` with its radius, its shadow, its file and the states it explains, `brews_list: changed` with the View, and `brew_edit: +saving`, and writes nothing before the answer
- The plan names the radius of 24 as a literal, because no `--radius-*` variable holds it
- The question states the time and the list-price cost of every run of the plan, with the rate of each kind of part it holds
- The card's node is edited once, every screen whose states it explains is verified against its goldens, and no screen frame shows a copy of the card
- `--accent` changed in both modes, `.widgettino/tokens.json` holds the new color, `theme.last_synced` equals `pen-tokens.py --hash-file .widgettino/tokens.json`, and the brief's Colors line names the new accent
- Only `brews_list`'s frames changed for the padding
- `brew_edit` has a frame `Screen/brew_edit/saving`, 390×844, annotated with its id, route and state, the design map lists `saving` under its `states`, and the brief's States line for `brew_edit` names it
- Every adopted screen has a report that passes check-verify-report.sh, and its `last_synced` equals `pen-hash.py` over its frames
- There is one `feat(brews): adopt theme`, one `feat(brews): adopt component card` and one `feat(brews): adopt <id>` commit per adopted screen, `git diff` of the run shows no file under `lib/` or `test/` other than `test/goldens/`, and no file under `.claude/` is committed
- The list is a comment on the open pull request, with the code change and its file and line, what changed in the design, and a verdict and a side-by-side image per state of each adopted screen
- `git status` is clean after the run
- A following `/widgettino:sync` asks nothing and ends with `Wrote: nothing`, and so does a second `/widgettino:adopt`
