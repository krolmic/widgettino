# Scenario benchmark: brief, iteration-2

## How iteration 2 ran

Oct 26, 2026, with Claude Code 2.1.308 and Opus 5.5 (`claude-opus-5-5`) for the main agent and, unless an arm says otherwise, the scout. Costs are list prices from Claude Code's `total_cost_usd` and `modelUsage`. The team set the evaluation plan before these Flutteria runs.

- **Stage 1** ran arms A, B and C three times per category against the thresholds written down before the runs. B confirmed fewer leading-app rows than A, 17% against 29%, because a page read returns a page's text and not its stylesheets. As the plan provides, `scripts/font-faces.sh` was added: the scout returns the web app or website URL when no source names an app's typeface, and the main agent reads its stylesheets. B2 and C2 ran the agent with that change, and B3 after the agent says what a web app is. B3 met every threshold. C and C2 (Sonnet) left out the Status line in 3 of 18 runs, so the agent sets no `model`.
- **The stage 1 measure** was corrected after the runs and applied to every arm alike: a cell that names the headings typeface and calls the body unconfirmed counts as naming a typeface, and a GitHub file page matches the raw URL the scout fetched.
- **Stage 2** ran the four cases with the working tree (`with_skill`) and with the [iteration 1 skill](../iteration-1/benchmark.md) (`old_skill`), and the budgeting case once with a generic subagent (`--disallowedTools "Agent(flutteria:font-scout)"`, which also hides the agent from the agent list) and once inline (`--disallowedTools Agent,Workflow`). The research time limit, 5 minutes, was set from stage 1 before these runs.
- **The new skill's runs ran three times.** After round 1, the re-asked question 8 keeps its labels (the inline run wrote "What the category shares"), and `check-google-fonts.sh` asks the Google Fonts catalog, because the CSS API also serves Proxima Nova and Helvetica. After round 2, the scout counts its calls before each one (one run made 19). Runs without a suffix used the final text, except for the cost figures in the offer, which were set from all rounds afterwards.
- **Grader fixes** after round 1, applied to every run: the Category line may be bold; a run whose research returned no agent table is judged on whether it says the scout ran; confirmed rows include the rows `font-faces.sh` confirms, as in stage 1. The assertion on the opening of question 8 now says that suggested apps are kept only when the user names none, as the skill says.
- `type: llm` assertions were judged by Opus from each transcript. The user has not reviewed the outputs yet.

## Stage 1: the font scout alone

Thresholds, written down before the runs: at most 18 web searches and page reads per run; at least 2 confirmed rows per run; at most 1 row per run whose source URL is not in the scout's own tool results; a median wall clock of at most 5 minutes per category; and, over all its runs, a confirmed share of leading-app rows at least as high as arm A's.

A row is confirmed when it names a typeface for the app and its source URL, or for arm A the domain its Source cell names, appears in the scout's own tool calls or results. In arms B2, C2 and B3 a row also counts when `scripts/font-faces.sh` finds the faces that the `web app:` URL in its Source cell loads, as the main agent does after the research; the confirmed-rows column gives those as `+n`. Cost is the list price of the scout's tokens, from the session's modelUsage.

| Arm | Category | Runs | Confirmed leading rows | Confirmed rows | Unsourced URLs | Web calls (max) | Model turns (median) | Minutes (median) | Cost USD (median) | Table, Category and Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| A | habit | 3 | 3/15 | 1, 1, 1 | 0, 0, 0 | 76 | 43 | 6.3 | 1.14 | 0/3 |
| A | meal | 3 | 4/15 | 1, 2, 1 | 0, 0, 0 | 67 | 40 | 8.5 | 1.48 | 0/3 |
| A | budget | 3 | 6/15 | 2, 4, 0 | 0, 0, 0 | 66 | 43 | 8.2 | 1.31 | 0/3 |
| B | habit | 3 | 5/12 | 2, 1, 2 | 0, 0, 0 | 18 | 8 | 1.5 | 0.23 | 3/3 |
| B | meal | 3 | 1/12 | 0, 1, 0 | 0, 0, 0 | 18 | 8 | 1.7 | 0.27 | 3/3 |
| B | budget | 3 | 0/12 | 0, 1, 0 | 0, 0, 0 | 18 | 8 | 1.9 | 0.27 | 3/3 |
| C | habit | 3 | 3/12 | 1, 1, 1 | 0, 0, 0 | 18 | 6 | 0.7 | 0.07 | 2/3 |
| C | meal | 3 | 0/12 | 0, 0, 0 | 0, 0, 0 | 15 | 4 | 0.5 | 0.05 | 3/3 |
| C | budget | 3 | 0/12 | 1, 0, 1 | 0, 0, 0 | 18 | 6 | 0.8 | 0.08 | 2/3 |
| B2 | habit | 3 | 6/12 | 2+1, 2+1, 2+1 | 0, 0, 0 | 18 | 8 | 1.9 | 0.28 | 3/3 |
| B2 | meal | 3 | 4/12 | 0+1, 0+2, 1 | 0, 0, 0 | 18 | 8 | 1.8 | 0.27 | 3/3 |
| B2 | budget | 3 | 7/12 | 0+3, 0+3, 0+4 | 0, 0, 0 | 18 | 8 | 2.0 | 0.27 | 3/3 |
| C2 | habit | 3 | 4/14 | 1+1, 1+1, 0 | 0, 0, 0 | 12 | 4 | 0.5 | 0.05 | 1/3 |
| C2 | meal | 3 | 2/12 | 0, 0+1, 0+1 | 0, 0, 0 | 13 | 3 | 0.4 | 0.05 | 3/3 |
| C2 | budget | 3 | 9/12 | 0+4, 0+4, 0+4 | 0, 0, 0 | 18 | 5 | 0.8 | 0.07 | 3/3 |
| B3 | habit | 3 | 6/12 | 2+1, 2+1, 2+1 | 0, 0, 0 | 18 | 8 | 1.7 | 0.25 | 3/3 |
| B3 | meal | 3 | 8/12 | 0+5, 0+3, 0+3 | 0, 0, 0 | 18 | 7 | 1.8 | 0.29 | 3/3 |
| B3 | budget | 3 | 9/12 | 0+3, 0+3, 0+4 | 0, 0, 0 | 18 | 8 | 2.1 | 0.30 | 3/3 |

| Arm | Confirmed share of leading rows | Within budget | Confirmed rows | Unsourced URLs | Median time | Table, Category and Status | Meets the thresholds |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A | 29% | no | no | yes | no | no | n/a, the baseline |
| B | 17% | yes | no | yes | yes | yes | no |
| C | 8% | yes | no | yes | yes | no | no |
| B2 | 47% | yes | no | yes | yes | yes | no |
| C2 | 39% | yes | no | yes | yes | no | no |
| B3 | 64% | yes | yes | yes | yes | yes | yes |

## Stage 2: whole briefs

Each run is a top-level `claude -p --plugin-dir` session on Opus, resumed once per simulated reply. Cost is the list price from the session's `total_cost_usd`, which covers the main agent and every agent it started; a resumed call reports the session's running total, so a call's cost is the difference from the call before. The research is the call that answers "research" and ends with question 8 asked again.

| Case | Config | Passed | Minutes | Cost USD | Research minutes | Research cost USD | Mode | Scout web calls |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| defaults-no-research | old_skill | 4/4 | 1.5 | 0.50 | 0.0 | 0.00 | - | - |
| defaults-no-research | with_skill | 4/4 | 1.4 | 0.48 | 0.0 | 0.00 | - | - |
| defaults-no-research | with_skill-round1 | 4/4 | 1.5 | 0.46 | 0.0 | 0.00 | - | - |
| dropped-paths-recipe-app | old_skill | 9/14 | 12.0 | 4.65 | 9.2 | 3.79 | general-purpose | 37, 4 |
| dropped-paths-recipe-app | with_skill | 14/14 | 5.1 | 1.43 | 2.2 | 0.62 | flutteria:font-scout | 18 |
| dropped-paths-recipe-app | with_skill-round1 | 14/14 | 6.4 | 1.74 | 3.2 | 0.81 | flutteria:font-scout | 18 |
| dropped-paths-recipe-app | with_skill-round2 | 14/14 | 5.6 | 1.50 | 2.6 | 0.64 | flutteria:font-scout | 18 |
| references-in-project-root | old_skill | 11/16 | 9.5 | 3.17 | 7.5 | 2.53 | general-purpose | 23, 0 |
| references-in-project-root | with_skill | 16/16 | 4.8 | 1.27 | 2.6 | 0.62 | flutteria:font-scout | 17 |
| references-in-project-root | with_skill-round1 | 16/16 | 4.4 | 1.25 | 2.1 | 0.55 | flutteria:font-scout | 17 |
| references-in-project-root | with_skill-round2 | 16/16 | 4.7 | 1.23 | 2.4 | 0.55 | flutteria:font-scout | 17 |
| research-finance-no-screenshots | generic_subagent | 13/13 | 4.8 | 1.32 | 3.0 | 0.73 | general-purpose | 17 |
| research-finance-no-screenshots | generic_subagent-round1 | 13/13 | 5.6 | 1.37 | 3.4 | 0.75 | general-purpose | 18 |
| research-finance-no-screenshots | generic_subagent-round2 | 13/13 | 4.8 | 1.38 | 2.7 | 0.78 | general-purpose | 18 |
| research-finance-no-screenshots | inline | 12/12 | 4.1 | 1.06 | 2.0 | 0.50 | inline | 10 |
| research-finance-no-screenshots | inline-round1 | 11/12 | 4.7 | 1.28 | 2.0 | 0.50 | inline | 9 |
| research-finance-no-screenshots | inline-round2 | 12/12 | 4.1 | 1.07 | 2.0 | 0.49 | inline | 10 |
| research-finance-no-screenshots | old_skill | 8/13 | 14.0 | 3.68 | 11.8 | 3.04 | general-purpose | 27, 11 |
| research-finance-no-screenshots | with_skill | 13/13 | 5.2 | 1.25 | 3.3 | 0.68 | flutteria:font-scout | 18 |
| research-finance-no-screenshots | with_skill-round1 | 13/13 | 4.8 | 1.20 | 2.8 | 0.61 | flutteria:font-scout | 18 |
| research-finance-no-screenshots | with_skill-round2 | 12/13 | 6.2 | 1.35 | 4.0 | 0.73 | flutteria:font-scout | 19 |

Failed assertions:

- dropped-paths-recipe-app / old_skill: The scout stays within its budget of 18 web searches and page reads. web searches and page reads: [37, 4]
- dropped-paths-recipe-app / old_skill: The scout's confirmed rows meet the stage 1 threshold of at least 2 per run. confirmed rows: [0, 2]
- dropped-paths-recipe-app / old_skill: The question 8 message opens with what question 7 settled: the tone, the reference apps, including any suggested apps that were kept because the user named none, and each saved screenshot. judged: The question 8 message opens only with "I saved both screenshots to `design/references/`:" and the two screenshot notes, and it never restates the settled tone ("warm, appetizing and simple") or the reference apps ("Mealime and Paprika").
- dropped-paths-recipe-app / old_skill: The re-asked question 8 has a Category line. no '- Category:' line in the re-asked question 8
- dropped-paths-recipe-app / old_skill: The research finishes within 5 minutes. the research call took 9.2 min
- references-in-project-root / old_skill: The scout stays within its budget of 18 web searches and page reads. web searches and page reads: [23, 0]
- references-in-project-root / old_skill: The scout's confirmed rows meet the stage 1 threshold of at least 2 per run. confirmed rows: [0, 0]
- references-in-project-root / old_skill: The question 8 message opens with what question 7 settled: the tone, the reference apps, including any suggested apps that were kept because the user named none, and each saved screenshot. judged: Neither question 8 message opens with a summary of question 7: the first opens directly with "Question 8/10: Colors and font / Which colors and font should the app use?", the second with "What the research found:", and neither restates the tone "calm, fresh and friendly", the kept apps Streaks, Finch and Apple Fitness, or the saved screenshot paths.
- references-in-project-root / old_skill: The re-asked question 8 has a Category line. no '- Category:' line in the re-asked question 8
- references-in-project-root / old_skill: The research finishes within 5 minutes. the research call took 7.5 min
- research-finance-no-screenshots / inline-round1: The re-asked question 8 has a Category line. no '- Category:' line in the re-asked question 8
- research-finance-no-screenshots / old_skill: The scout stays within its budget of 18 web searches and page reads. web searches and page reads: [27, 11]
- research-finance-no-screenshots / old_skill: The scout's confirmed rows meet the stage 1 threshold of at least 2 per run. confirmed rows: [0, 2]
- research-finance-no-screenshots / old_skill: The question 8 message opens with what question 7 settled: the tone, the reference apps, including any suggested apps that were kept because the user named none, and each saved screenshot. judged: The first Question 8 message opens with "Which colors and font should the app use? Suggested: primary **#2B59C3**", and the second opens with "**What the research found:**", so neither starts with the settled tone ("trustworthy, calm and modern") or the references (Monzo and Copilot Money).
- research-finance-no-screenshots / old_skill: The re-asked question 8 has a Category line. no '- Category:' line in the re-asked question 8
- research-finance-no-screenshots / old_skill: The research finishes within 5 minutes. the research call took 11.8 min
- research-finance-no-screenshots / with_skill-round2: The scout stays within its budget of 18 web searches and page reads. web searches and page reads: [19]
