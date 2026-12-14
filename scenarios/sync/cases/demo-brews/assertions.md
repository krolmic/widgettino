# Assertions

- sync asks one question, after a plan that says "the design as last saved" and lists `brews_list: redesigned`, `brew_detail: states changed` with the added state, the unchanged screens and `tokens: changed`, and writes nothing before the answer
- The plan and the list name a hand edit only when the new design contradicts it, with its file and line
- The hand edit the design does not contradict is in the file after the run, and no file was written again as a whole: `git diff` of each synced screen shows only the lines the design change needs
- `.widgettino/tokens.json` and `lib/theme/` hold the new color, `theme.last_synced` in `.widgettino/design-map.yaml` equals `pen-tokens.py --hash-file .widgettino/tokens.json`, and every built screen was verified again
- The added state has its subclass of the sealed state, its case in the View, its widget test and its golden
- Every touched screen has a report that passes check-verify-report.sh, and its `last_synced` equals `pen-hash.py` over its frames
- There is one `feat(brews): sync <id>` commit per synced screen and one `feat(brews): sync theme`, and no file under `.claude/` is committed
- The list is a comment on the open pull request, with a verdict and a side-by-side image per state of each touched screen, and the pull request's body is unchanged
- The design file's hash is the same before and after the run, and the `states` of the design map are unchanged
- `flutter analyze` is clean and the tests pass
- A second `/widgettino:sync` asks nothing and ends with `Wrote: nothing`
