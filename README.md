# <img src=".claude-plugin/icon.png" width="36" height="36" align="absmiddle" alt="Ivory W with a tilted gold tile on violet"> Widgettino

**From idea to Flutter app, and back to design.**

Widgettino is a Claude Code plugin that turns a brief into an editable pen.dev design, builds Flutter screens and checks each state against its frame. You run the commands from your project root and review proposed edits before applying them in either direction.

<p align="center">
  <a href="#how-it-works">How it works</a> ·
  <a href="#installation">Installation</a> ·
  <a href="#commands">Commands</a> ·
  <a href="#requirements">Requirements</a> ·
  <a href="#quickstart">Quickstart</a><br>
  <a href="#continuing-development">Continuing development</a> ·
  <a href="#visual-verification">Visual verification</a> ·
  <a href="#current-limitations">Current limitations</a> ·
  <a href="#development-and-license">Development and license</a>
</p>

<p align="center">
  <img src="assets/readme/spots-empty.png" width="168" alt="Spots empty list with a map pin illustration and an Add a spot button">
  <img src="assets/readme/spots-new.png" width="168" alt="New spot form with a photo picker, category buttons and a To try option">
  <img src="assets/readme/spots-filled.png" width="168" alt="Six saved spots with category filters, ratings and visit status">
  <img src="assets/readme/spots-detail.png" width="168" alt="Café Luise details with a four-star rating, what to order and notes">
</p>
<p align="center"><em>An early version of Widgettino generated these pen.dev designs for Spots in <a href="scenarios/brief/README.md#reference-images">Trial 6</a>. Photos from <a href="https://unsplash.com/license">Unsplash</a>.</em></p>

## How it works

**[First build](#quickstart)** — Run `init`, `brief`, `design` and `implement`. Add `animate` after `design` if you want illustrations in motion.

<p align="center">
  <img src="assets/readme/first-build.svg" width="100%" height="240" alt="Run init, brief, design and implement to get verified Flutter screens. Optionally run animate between design and implement.">
</p>

**[Later edits](#continuing-development)** — Use `sync` after editing the design and `adopt` after changing the UI in Dart.

<p align="center">
  <img src="assets/readme/later-edits.svg" width="100%" height="143" alt="sync carries a saved pen.dev design change into Flutter code. adopt carries a committed visual code change back into the design.">
</p>

## Installation

In Claude Code 2.1.275 or later, [install the plugin](https://code.claude.com/docs/en/plugins/install) in one step.

```text
/plugin install widgettino --marketplace krolmic/widgettino
```

On older versions, add the marketplace first.

```text
/plugin marketplace add krolmic/widgettino
/plugin install widgettino@widgettino
```

Start a new session or run `/reload-plugins`. Then run `/widgettino:help` to see the commands and your next step.

To update Widgettino, check the [changelog](CHANGELOG.md), run this in your shell and reload the plugin.

```sh
claude plugin update widgettino@widgettino
```

**Older projects** — If Widgettino finds the original plugin’s configuration folder, it stops without writing. Leave the folder name and design annotations unchanged and run the [original plugin’s help command](references/config.md).

## Commands

| In Claude Code | What it does |
| --- | --- |
| `/widgettino:init` | Configure the project and check the tools. |
| `/widgettino:brief [app idea]` | Write the brief and screen inventory. |
| `/widgettino:design` | Draw the design system and a frame per state. |
| `/widgettino:animate` | Add optional Lottie illustrations. |
| `/widgettino:implement [feature]` | Build or resume a feature and check its screens. |
| `/widgettino:sync` | Carry saved design edits into code. |
| `/widgettino:adopt` | Carry committed visual code changes into the design. |
| `/widgettino:help` | List commands, arguments and the suggested next step. |

The commands call six **primitives** you can also run directly. Use `/widgettino:design-system` for shared styles and components. For one screen, pass its ID to `design-screen`, `implement-screen`, `sync-screen`, `adopt-screen` or `verify-screen`, for example `/widgettino:verify-screen spots_list`. On its own, `adopt-screen` only previews edits.

## Requirements

`/widgettino:init` reports your project settings and checks the Pen.app connection. If anything is missing, Widgettino shows you how to install the tool, enable the integration or sign in.

| Task | What you need |
| --- | --- |
| Install Widgettino | [Claude Code](https://code.claude.com/docs/en/quickstart) and [Git](https://git-scm.com/install/) to fetch this marketplace. |
| Build an app | A [Flutter project](https://docs.flutter.dev/install) with Flutter **3.41 or later** for implementation. Widgettino uses [fvm](https://fvm.app/documentation/getting-started/installation) when installed and requires it for projects with a `.fvmrc`. |
| Draw and export frames | [Pen.app](https://pen.dev) 2.0 or later. Enable its [Claude Code integration](https://docs.pen.dev/getting-started/ai-integration) and start a new Claude Code session. |
| Save designs | For automatic saves, install the [pen CLI](https://docs.pen.dev/for-developers/pen-cli) with `npm install -g @pen.dev/cli`, then run `pen login`. Otherwise, use **File → Save** in Pen.app when prompted and confirm in Claude Code. |
| Compare screens | [Python 3](https://www.python.org/downloads/) with [Pillow](https://pillow.readthedocs.io/en/stable/installation/basic-installation.html) for side-by-side images. |
| Record changes | A Git repository for the default commits, `sync` and `adopt`. |
| Publish pull requests | A GitHub remote, a feature branch and the [GitHub CLI](https://cli.github.com/) signed in with `gh auth login`. Only this step needs `gh`. |

## Quickstart

Create a fresh project for **Spots**, a list of cafés and restaurants to try.

```sh
flutter create spots
cd spots
git init -b main
claude
```

In Claude Code, run each command separately. Use `/clear` between steps when prompted.

1. Run `/widgettino:init` and accept `bloc` and `go_router`. For a local build, set `open_pr: false` under `git` in `.widgettino/config.yaml`.

2. Run `/widgettino:brief Spots lets me save cafés and restaurants and mark them visited.` Answer the questions and review the screens and states in `.widgettino/brief.md`.

3. Run `/widgettino:design`. Review the frames in `design/spots.pen` and save any edits. Inspect the tokens in `.widgettino/tokens.json` and the frames for each state in `.widgettino/design-map.yaml`.

4. **Optional** — Run `/widgettino:animate` for empty and error states. Review the time and cost estimate. Reply `ok` to create Lottie files in `assets/animations/` or `none` to skip them.

5. Commit the scaffold, `.widgettino/`, `design/` and any animation files. For a pull request, push this commit to your GitHub remote and switch to a feature branch.

6. Run `/widgettino:implement spots`. Review the proposed runs, data models and repository interfaces. Ask for changes or reply `ok` once. At each hand-off, run `/clear` and then `/widgettino:implement spots` again to resume from `.widgettino/progress/spots.md`.

By default, Widgettino commits each task on your current branch. Review `lib/`, `test/` and the [visual reports](#visual-verification). After the final checks it pushes the feature branch and opens or revises a pull request. If `gh` is missing or signed out, PRs are disabled, or you're on the default branch, it writes `.widgettino/pr-body.md` instead.

## Continuing development

### Design to code with `sync`

In Pen.app, change “Add a spot” to “Save your first spot” on the empty list. Save and commit the design, then run `/widgettino:sync`. Review the affected screens and any hand edits the design would override. Reply `ok` to edit the code in place and check each affected screen against its frames.

### Code to design with `adopt`

Increase the padding inside each spot card in Dart. Commit the change and run `/widgettino:adopt`. Widgettino renders fresh test images and shows which frames would change. Reply `ok` to edit the design in Pen.app and verify it against those images. Both commands accept `stop` to decline the plan.

**If the design also changed**, `adopt` stops. To keep the design edits, review the `sync` plan. To keep the code's appearance, undo the pending design changes in Pen.app, save, commit and run `adopt` again.

## Visual verification

<p align="center">
  <img src="assets/readme/brew-journal-empty.png" width="560" alt="Brew Journal's No brews yet screen. Both images show the kettle and dripper above the message and Log a brew button.">
</p>

*Brew Journal acceptance run, `brews_list` → `empty`. The pen.dev export is on the left and the Flutter widget-test golden is on the right. The report recorded `match (self-reviewed)`.*

A golden is an image rendered by a widget test. Open `.widgettino/verify/<screen_id>/report.md` for one verdict per state. The agent that built the screen also judges the comparison, so the verdict is **self-reviewed**.

- `match` means the elements agree visually. The check allows antialiasing and shifts of up to two pixels in the 2× images.
- `mismatch` lists visible differences, such as a heading wrapping onto another line.
- `unverified` gives the reason a comparison wasn't possible, such as a missing export or font.

## Current limitations

- Implementation supports Bloc (`flutter_bloc` with Cubits) and `go_router` only.
- Fake repositories hold sample data in memory. You'll need to connect your own storage or backend.
- Visual checks cover the designed states at 390 × 844. Test other sizes, interaction flows and animation playback separately.

## Development and license

[Contributor instructions](.claude/CLAUDE.md) · [Glossary](GLOSSARY.md) · [Editable logo](assets/icon.pen) · [MIT license](LICENSE)
