# Font research

Question 8 of the brief runs this when the user replies "research". The font scout looks up the typefaces that the category's leading apps and the user's reference apps use. You combine its table with what you read in the user's screenshots in question 7, and turn both into two or three Google Fonts options. The research writes no file: the option the user picks goes into the brief's Font field.

The scout's instructions are the agent file that `SKILL.md` names. The research runs in the mode that `SKILL.md` decided before the offer, and takes the time that the offer stated.

## Inputs

Gather these from the interview so far:

| Input | From | Used by |
| --- | --- | --- |
| Category | Two to four words for the kind of app, from the one-liner, such as "habit tracker" or "recipe and meal planning" | The scout |
| Reference apps | The app names and links of question 7, including the suggested apps that were kept | The scout |
| Screenshots | Your question 7 notes on each saved copy, with its heading type and its body type read separately | The options |
| Tone | The three adjectives of question 7 | The options |
| Type needs | What the screens put in type, from question 6, such as streak counts, prices, long recipe steps or small labels | The options |
| Language | The app's first language when the user named one other than English, as the code the font check takes, such as `pl` | The options |

## Run the scout

The scout's task:

```text
Category: <category>
Reference apps: <names and links, or none>
```

| Mode | Do |
| --- | --- |
| Named agent | Start `widgettino:font-scout` with the task. Pass no name, because with agent teams enabled a named call starts a teammate |
| Generic subagent | Start one general-purpose subagent with a fresh context and no name. Its prompt is "Read <the agent file>, skip the frontmatter and follow the body. Your last message is its Result.", then the task |
| Inline | Read the agent file and follow its body yourself, within its budget and under its rules. Then say in one line that the research ran without an agent |

In the named-agent and generic-subagent modes, start the scout in the background where the client can, tell the user in one line that the research is running, then stop until the scout returns:

```text
The font research is running in the background and takes <the time from the offer>. Reply "skip" to keep the suggested font instead.
```

Until the scout returns, a reply does not answer question 8:

| Reply | Do |
| --- | --- |
| "skip" | Stop waiting, and ask question 8 again as first asked, without the research offer. Do not use the scout's result when it arrives later |
| Anything else | Say the research is still running and that "skip" keeps the suggested font |

## When the scout fails

A result without the table has failed, including Claude Code's notice that an agent stopped at its turn limit. A table that ends with `Status: budget reached` is a usable result.

- Where the client can message a stopped agent, ask it once for its Result.
- When that is not possible, or the answer has no table either, say that the research did not return. Ask question 8 again as first asked, with the quick pick and without the research offer.
- Never redo the research yourself after a failure, and never say the scout ran unless an agent tool returned its result.

## Compose the options

1. Read the stylesheets of every `web app:` and `website:` URL in the table, in one call, with the stylesheet reader that `SKILL.md` names. Its `face` lines are the families a page loads, the most-used first. A page without `face` lines, such as one that loads its fonts from a script, still names them in its `used` lines: take those, leaving out platform fonts such as Helvetica, Arial and Georgia. A web app's families are the app's typeface: put them in the row, with the web app as the source. A website's are `website: <family>; app: unconfirmed`. A page it cannot fetch leaves the row unconfirmed.
2. Check every family the table names, in its typeface column and in its Google Fonts column, with the font check in `SKILL.md`, passing the language when the inputs name one. Name the closest Google Fonts family to each typeface the stylesheets added. Replace a `missing` closest family with the closest family that is `found`. When the script exits 3, say the options are unchecked.
3. Compose two or three options. Each option is one Google Fonts family for everything, or a heading family with a body family, and every family meets the coverage rules in `SKILL.md`. The findings may name a closest family that falls short of them, but an option takes the closest family that meets them.
4. Make the options differ in character: one close to what the category's leading apps use, one close to the user's references, and, when it fits the tone, one that sets the app apart. The user's references are your reading of the screenshots together with the rows for the reference apps. Of two families that fit an option equally well, take the one that covers more.
5. The body family reads well at 12 to 14 points and has clear figures when the screens show numbers.
6. Check every family that the options add, the same way.

## Ask question 8 again

Ask question 8 again with the findings and the options, keeping the colors suggestion and leaving out the research offer. Keep every label of the message below as it is written, such as `Category:`. It is still question 8, and the user's reply is handled as in step 3 of `SKILL.md`; a number picks that option.

Keep the message short, so the reply line at its end stays in view: each line one short sentence, with no sources, designers, caveats or notes on the research budget. Write "unconfirmed" and nothing more for a typeface that no source confirmed. The user asks when they want details, and the scout's table holds them.

```text
Question 8/10: Colors and font
What the research found:
- <Leading app>: <typeface> (closest: <Google Fonts family>, or "on Google Fonts"), or "unconfirmed"
- ... one line per leading app
- Category: <the scout's Category line, in one sentence>
- Your references: <the type of your screenshots and your reference apps, in one sentence>

Font options:
1. <Heading family> + <body family>: <what it echoes, in a few words>; covers <what it covers, in a few words>
2. ...
3. ...

Suggested: <the colors>; font: option <n>, because <reason, in a few words>

Reply "ok" to accept, a number to pick another font option, give your own answer, "defaults" to accept this and every remaining suggestion, or "stop".
```
