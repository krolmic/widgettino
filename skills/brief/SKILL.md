---
name: brief
description: Writes the brief for a new Flutter app in at most ten questions, one topic each with a suggested default. Produces .widgettino/brief.md from templates/brief.md, with the one-liner, users, platforms, core flows, a screen inventory (snake_case ids, routes and the states worth designing), brand inputs with reference screenshots copied to design/references/ and a Google Fonts font, researched from the category's popular apps when the user asks, constraints and out of scope, which the design and implement commands read. Never overwrites an existing brief without confirmation. Use when the user says "widgettino brief", "write the app brief" or "describe the app for widgettino".
argument-hint: "[app idea]"
metadata:
  kind: command
---

# Widgettino brief

Interview the user and write `.widgettino/brief.md`, the brief every later command reads. Design takes the brand inputs and the screens with their states, routes and entry points from it, and implement takes the core flows and key content for the app's data. Greenfield only: the brief describes the whole app as new and does not read existing screens or code. Run every command from the project root.

The brief is written only through `scripts/write-brief.sh`. The script checks the brief, writes nothing when the file already says the same, and never replaces a different brief without `--overwrite`. Reference screenshots are copied only through `scripts/save-references.sh`, which names each copy after its content and so saves an image once. A rerun that accepts every suggestion therefore changes nothing.

## 1. Read the config

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/check-project.sh"` first. On failure, follow the Flutteria refusal in `${CLAUDE_PLUGIN_ROOT}/references/config.md` and stop.

Follow `${CLAUDE_PLUGIN_ROOT}/references/config.md` with the command name `brief`. Brief needs no key beyond `version`.

## 2. Check for an existing brief

When `.widgettino/brief.md` does not exist, go to step 3 with fresh suggestions. Otherwise check it:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-brief.sh" .widgettino/brief.md
```

On exit 0 it prints one `id<TAB>route<TAB>states<TAB>name` line per screen; on exit 1, one finding per line. Show the screens or the findings, then ask once:

| Choice | Do |
| --- | --- |
| Keep it (recommended when the check passes) | Write nothing and go to step 6 with `Skipped: .widgettino/brief.md (kept)` |
| Revise it (recommended when the check fails) | Step 3, with the brief's current text as every suggestion |
| Start over | Step 3, with fresh suggestions |

This choice is not one of the ten questions. Revising or starting over replaces the brief only after the confirmation in step 5.

## 3. Interview

Ask the questions below in order, one per message, and wait for each answer:

```text
Question <n>/10: <topic>
<the question>
Suggested: <the suggestion>

Reply "ok" to accept, give your own answer, "defaults" to accept this and every remaining suggestion, or "stop".
```

| Reply | Do |
| --- | --- |
| "ok", "yes" or nothing | Use the suggestion |
| Their own answer | Use it. Where it covers only part of the topic, keep the suggestion for the rest |
| "defaults" | Use this suggestion and every remaining one without asking |
| "research", to question 8 | Run the font research, as **Font** below describes |
| "stop" | Write nothing more. Close with `Wrote:` the references saved so far, or `nothing`, `Skipped: brief (stopped at question <n>)` and `Next: /widgettino:brief`, without the hand-off block |

- Never ask more than ten questions, and never two topics in one question. Skip a question whose topic the command's argument or an earlier answer already settles, and use that answer.
- Revising: the suggestion for each question is the brief's current text for what that question fills, copied character for character. When an answer changes something a later suggestion depends on, such as the flows that the screens come from, derive that later suggestion fresh and say so.

| # | Topic | Fills | Fresh suggestion |
| --- | --- | --- | --- |
| 1 | The app | Title and One-liner | A name and a one-sentence one-liner that says what the app does for its users, made from the command's argument when given, else from `description` in `pubspec.yaml` unless it is Flutter's placeholder "A new Flutter project.". Without a name in either, use `name` from `pubspec.yaml` in title case. With neither argument nor description, suggest only the name and ask what the app does; this is the one question that may lack a full suggestion |
| 2 | Users | Users | Who the one-liner serves and what they want from the app, one to three bullets |
| 3 | Platforms | Platforms | The platforms whose folders the project has (`android/`, `ios/`, `web/`, `macos/`, `windows/`, `linux/`), phones in portrait first, because design draws 390×844 frames |
| 4 | Core flows | Core flows | Two to four flows that deliver the one-liner |
| 5 | Screens and routes | Each screen's id, Name, Purpose, Entry points and Route | The screens the flows need, by the screen table below. Show them as a table: id, name, route, entry points |
| 6 | Content and states | Each screen's Key content and States | Per screen, what it shows and the states from the screen table. Show them as a table: id, key content, states |
| 7 | Tone and references | Tone and References | Three adjectives for the feel, from the one-liner and users; two or three well-known apps with a similar feel, or "None". Also invite screenshots and links, as **References** below describes |
| 8 | Colors and font | Colors and Font | A primary color that fits the tone and the reference screenshots, and one accent, each as `#RRGGBB` with a short name; a font chosen as **Font** below describes, followed by its research offer |
| 9 | Constraints | Constraints | Light and dark mode; touch targets of at least 48 dp; text contrast of WCAG AA; data stays on the device until a data layer is added |
| 10 | Out of scope | Out of scope | What users of such an app would expect but the flows leave out, such as accounts and sync, or notifications |

**Screen table.** Derive one screen per place the flows land on:

| The flows need | id | Route | States |
| --- | --- | --- | --- |
| A list of items | `<items>_list`, such as `habits_list` | `/<items>` | loading, empty, filled, error |
| One item | `<item>_detail` | `/<items>/:id` | default, loading |
| A form that creates an item | `<item>_create` | `/<items>/new` | default, invalid |
| A form that edits an item | `<item>_edit` | `/<items>/:id/edit` | default, invalid |
| Any other screen, such as settings | `<name>` | `/<name>` | default |

- Ids are snake_case and unique; design and implement know each screen by its id. Routes start with `/` and are unique.
- A sheet or dialog is not a screen. Name it in the Key content of the screen that opens it.
- Name is the title the user sees, such as "Habits". Purpose is one sentence.
- Entry points: "App start" for the first screen, and "Tap <element> in `<screen_id>`" for the others, with the screen id in backticks, so design can annotate the navigation.
- States are snake_case. Add `error` where loading can fail, `empty` where a list can be empty and `invalid` where a form validates. A list screen always keeps loading, empty, filled and error, because design draws them regardless; when the user drops one, keep it and say why. Every screen has `default` or `filled`.

**References.** Add this line to question 7: "Paste screenshots, drop image files in, say where they are (such as the project root), or give links and app names." Save every image the answer points to:

| The answer has | Pass to the script |
| --- | --- |
| An image file path, such as the one dropping a file into the prompt inserts | The path |
| A dropped path with backslash-escaped spaces, such as `recipe\ detail.webp` | The path without the backslashes, such as `recipe detail.webp` |
| A folder, such as "they are in the project root" | The folder, `.` for the project root. The script takes the images directly inside it. When the folder holds more than six, run the script with `--dry-run` first, list the images and ask which to use |
| A pasted image that comes with its file path, such as `[Image: source: <path>]` | The path |
| A pasted image without a file path | Nothing. Say that you can see it but cannot save it, and ask for its file or for it to be dropped into the project root |
| A link or an app name | Nothing; keep it as text |

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/save-references.sh" "<path or folder>" ...
```

| Output | Means |
| --- | --- |
| `wrote<TAB><copy><TAB><original>` | Copied to `<copy>` |
| `skipped<TAB><copy><TAB><original><TAB>exists`, or `in design/references` | Already saved as `<copy>` |
| `skipped<TAB>-<TAB><path><TAB><reason>` | Not saved; tell the user why |

- A reference lends traits to the design, never a screen. Look at every copy and note two things, from the image, the tone and the app's topic:
  - **What it lends**: the traits worth taking. A trait is a property of the look that can move to any screen: a color and how much area it fills; type (face, case, weight, size contrast); shapes (radius, outline, shadow); density; the treatment of one part, such as a pill with a hard shadow or a photo card with the name set on the photo; or an idea, such as every category having its own color and icon. Name each trait so that it can be drawn from the words alone: "whole areas filled with its lime green", not "the palette".
  - **What it does not lend**: whatever else is striking in the image but does not suit this app or its tone, such as "its blue" or "its map", and always, last, "its arrangement". An arrangement is which parts a screen has and where they sit. No reference lends it, also when the image shows an app like this one, and also when the user asks for a screen that looks like it: then note the traits that make it look that way.
- What the user says about a reference goes into its note: a trait they name is lent, and what they exclude is not.
- Where two references would lend the same kind of trait in different ways, such as two styles of headings, give each its own place, such as the screen title and the other headings, or lend it from one of them only.
- Screenshots and app names are separate references. An answer that brings screenshots but names no apps keeps the suggested apps as well, as the reply table says for a partial answer. Never assume a screenshot shows one of the named apps unless the user says so. At the top of the question 8 message, list what question 7 settled: the tone, the apps and each saved copy with what it lends and what it does not, so the user sees which suggested apps were kept and that no reference lends its arrangement.
- Copy and delete images only through the script, never with other commands.
- Keep the originals of the `wrote` and `exists` lines for step 6, except files in a client's temporary image cache, such as `~/.claude/image-cache/`, which are not the user's.
- Revising: the copies named in the current References are already saved; save only images the answer adds.

**Font.** Design draws in pen.dev, which renders every Google Fonts family, and implement bundles the same family's files into the app, so the brief names fonts exactly as Google Fonts spells them.

- Suggest one family, or a heading family with a body family, that matches what question 7 settled: the type in the screenshots, the reference apps and the tone. Many apps use proprietary type, so suggest the closest Google Fonts family and say in a few words whose type it echoes. Inter is the fallback only when nothing points elsewhere.
- Read the headings and the body text of each screenshot separately: serif or sans; geometric, humanist or rounded; how bold. A distinct display face in the headings, such as a soft serif over a sans body, suggests a heading family with a body family rather than one family.
- Check every family before suggesting it, and replace one that is `missing` with the closest family that is `found`. When the app's first language is not English, pass its code, such as `pl` or `ja`, with `--language`:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-google-fonts.sh" [--language <code>] "<family>" ...
```

- A `found` line ends with what the family covers: `latin` (Western European languages), `latin-ext` (Central and Eastern European, Baltic and Turkish), `vietnamese`, `cyrillic` and `greek`, then the `--language` code. Choose by this coverage, never by what you know of a font, so the app can be translated later without letters falling back to another font:

| Coverage | Rule |
| --- | --- |
| `latin` and `latin-ext` | Required of every family, unless the first language is written in another script |
| The `--language` code | Required of every family, when you passed one |
| `vietnamese`, `cyrillic`, `greek` | Preferred: of two families that fit equally well, suggest the one that covers more |
| Other scripts, such as Arabic, Hebrew, Devanagari, Thai or Chinese | Not chosen for, unless the first language uses one: the app shows them in the device's font |

- After the suggested font, say in a few words what it covers, such as "covers most European languages and Cyrillic".

- The research reads the fonts that the web apps and websites it finds load, from their stylesheets, with this stylesheet reader. It prints `<url><TAB>face<TAB><family><TAB><count>` for each family a page loads, and `<url><TAB>unfetched` for a page it cannot fetch:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/font-faces.sh" "<url>" ...
```

- Before the offer, decide once how the research would run. The font scout's instructions are `${CLAUDE_PLUGIN_ROOT}/agents/font-scout.md`.

| Mode | When | Cost |
| --- | --- | --- |
| Named agent | `widgettino:font-scout` is among the agents you can start | It starts one research agent: about 3 minutes, and about \$0.55 to \$0.80 at API list prices on top of the rest of the brief. |
| Generic subagent | You can start subagents, but not Widgettino's agents | It starts one research agent: about 3 minutes, and about \$0.75 at API list prices on top of the rest of the brief. |
| Inline | No subagent can start | I look them up myself: about 2 minutes, and about \$0.50 to \$0.70 at API list prices on top of the rest of the brief, because the later questions carry the research along. |

- Offer the research between `Suggested:` and the reply line, unless the user already named a font or the client cannot search the web. Name the category and the cost of the mode, because the user decides whether the better pick is worth it:

```text
Reply "research" to have the typefaces of the leading <category> apps and of your reference apps looked up, for two or three Google Fonts options. <cost> You may be asked to approve its web searches and page reads.
```

- On "research", follow `${CLAUDE_SKILL_DIR}/references/font-research.md` in the mode decided here. It ends by asking question 8 again with the options. Never start the research without that reply; "defaults" keeps the suggested font.

## 4. Compose the brief

Fill in `${CLAUDE_PLUGIN_ROOT}/templates/brief.md`:

- Keep the title line, the comment, every heading and every label exactly as the template has them, in its order, and replace each `{{placeholder}}`.
- Repeat the `### {{screen_id}}` block once per screen, in the order of question 5, with a blank line between blocks.
- Write each screen and brand field on one line.
- Revising: every section whose suggestion was accepted keeps its current text character for character.

| Placeholder | Format |
| --- | --- |
| `app_name` | The app's name |
| `one_liner` | One sentence |
| `users`, `platforms`, `constraints`, `out_of_scope` | `- ` bullets, one sentence each |
| `core_flows` | A numbered list: `1. <Flow>: <steps>.` |
| `screen_id` | The id |
| `route` | The path, inside the template's backticks |
| `states` | Comma-separated, such as `loading, empty, filled, error` |
| `colors` | Such as `primary #2F7D5B (calm green), accent #F2A541 (warm amber)` |
| `font` | The Google Fonts family, such as `Nunito`, or the heading and body families, such as `Fraunces (headings), Inter (body)` |
| `references` | App names and links as given, then each saved image as `` `design/references/<file>` (lends <traits>; not <what it does not lend>) ``, all separated by `; `. The second part ends with "its arrangement", such as `(lends its coral with black, and white pills with a black outline; not its dark screens, its arrangement)`. Write no `;` inside either part, and add no sentence about how design should use the references: design applies the rule itself |
| Every other field | One line of plain text |

## 5. Check and write

Pass the brief on stdin, exactly as composed, in a quoted heredoc:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/write-brief.sh" <<'WIDGETTINO_BRIEF'
<the brief>
WIDGETTINO_BRIEF
```

| Exit | Output | Do |
| --- | --- | --- |
| 0 | `wrote<TAB>.widgettino/brief.md` | Go to step 6 |
| 0 | `skipped<TAB>.widgettino/brief.md<TAB>unchanged` | The brief already says this. Go to step 6 with `Skipped: .widgettino/brief.md (unchanged)` |
| 1 | Findings, one per line, with line numbers in the brief you passed | Fix the brief yourself, without asking the user, and run the script again. After a second failure, show the findings and stop with `Wrote:` the references saved in step 3, or `nothing`, `Skipped: brief (the brief failed its check)` and `Next: /widgettino:brief`, without the hand-off block |
| 2 | Usage | Fix the call |
| 3 | `differs<TAB>.widgettino/brief.md` and a diff from the brief to yours | Ask for the overwrite confirmation below |
| 4 | No `.widgettino/config.yaml` | Print the refusal from `${CLAUDE_PLUGIN_ROOT}/references/config.md` and stop |

**Overwrite confirmation.** Summarize the diff by section in a few lines, then ask "Overwrite `.widgettino/brief.md` with these changes?":

1. Overwrite: run the same command with `--overwrite` and the same brief.
2. Keep the current brief: write nothing and go to step 6 with `Skipped: .widgettino/brief.md (kept, overwrite declined)`.

Never pass `--overwrite` without this answer.

## 6. Close

Unless the brief was kept after a failed check, print its screens from this output as a table with the columns **Screen** (the id), **Route** and **States**:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/check-brief.sh" .widgettino/brief.md
```

**Originals.** When step 3 kept originals, list them and ask "The screenshots are saved in `design/references/`. Delete the originals?". Suggest neither answer and assume none: ask again until the user picks one.

1. Delete them: run the script with `--remove-sources` and the originals. It deletes only an original whose identical copy is saved, and prints `removed<TAB><original>` or `kept<TAB><original><TAB><reason>`.
2. Keep them.

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/save-references.sh" --remove-sources "<original>" ...
```

End as `${CLAUDE_PLUGIN_ROOT}/references/command-ending.md` defines: the three closing lines, then the clear-context hand-off block, then stop.

```text
Wrote: <".widgettino/brief.md" when step 5 wrote it, every copy from a `wrote` line in step 3, and "deleted <original>" per `removed` line, comma-separated, or "nothing">
Skipped: <the brief with its reason from step 2 or 5, and "<original> (kept)" per original not deleted, or "nothing">
Next: /widgettino:design
```

```text
To continue with a fresh context, run:

/clear

Then continue with:

/widgettino:design
```
