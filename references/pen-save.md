# Saving the design

Up to Pen.app 2.0.0, Pen.app holds the edits it receives through the pen.dev MCP until the document is saved, and until then they live only in the app and in `~/.pencil/backup`; 2.0.2 writes them to the file by itself, though not an edit made by hand (Verified behavior). Scripts that read the design file on disk, and git, see only the saved file. Every command that writes through the MCP therefore saves explicitly, at the end of every screen and at the end of the command.

## Save

1. Before the first MCP write of a sequence, record the file's hash: `shasum -a 256 "<design file>"`.
2. After the writes, run the document sentinel from `references/pen-document.md`, then the save bridge, the plugin's `scripts/pen-save.sh`, by the full path that the command opening this file names. For a design file that is not open in Pen.app, the bridge saves the active document instead and still reports success, so it runs only after the sentinel confirmed that the design file is active.

   ```bash
   "<path of pen-save.sh>" "<design file>"
   ```

3. Act on its exit code:

| Exit | Meaning | Do |
| --- | --- | --- |
| 0 | `pen interactive` ran `save()` and `exit()` | Compare the hash with step 1. If it is unchanged although this run wrote through the MCP, use the manual save. Unchanged after a run that wrote nothing means the file was already saved |
| 1 | `pen interactive` failed | Manual save |
| 2 | Usage error or the file does not exist | Fix the call; the design file comes from `design.file` in the config |
| 3 | The pen CLI is not installed | Manual save, and name the fix: `npm install -g @pen.dev/cli`, then `pen login` |
| 4 | The pen CLI is not logged in | Manual save, and name the fix: `pen login` |
| 5 | The project check failed | Stop and show the message. Do not save manually. |

`scripts/pen-save.sh --dry-run "<design file>"` prints the commands without running them.

## Manual save

The fallback always works. Skip it when this run wrote nothing through the MCP, because there is nothing new to save.

1. Ask: "Save `<design file>` in Pen.app (File → Save, or ⌘S), then tell me when it is saved."
2. When the user answers, hash the file again and compare it with the hash from step 1 of Save.
3. If the hash changed, continue. If it did not, say the file on disk has not changed yet and ask again. After a second unchanged check, ask whether to stop or continue with an unsaved design. Never continue silently.

## Verified behavior

Re-check when Pen.app or the pen CLI changes version.

### Dec 12, 2026: Pen.app 2.0.2, pen CLI 0.3.10

**Writes through the MCP reach the file without a save.** An `Update` of a component's `cornerRadius` through `execute` changed the design file on disk within two seconds, before any save; a second `Update` did the same, and setting the first value again gave the first hash again. The commands still save explicitly, which costs nothing when the file holds everything already. `adopt` saves before its design-side check so that edits Pen.app still holds count; an MCP write that Pen.app wrote by itself shows as an uncommitted change of the design file instead, which stops `adopt` one check earlier.

**An edit made by hand stays unsaved.** In the acceptance run of `adopt`, the stand-in's design file was committed and clean, while Pen.app held a text typed on its canvas by hand: an unnamed text node at the top level of the page, in Inter 12 and black. `scripts/pen-save.sh` wrote it, the hash changed, and `adopt` stopped with the unsaved-edits message, as it should.

**Pen.app does not reload a file that git restores.** With that edit saved, `git restore` of the design file put the committed file back on disk, but Pen.app still held the edit, also after `open -a Pen` brought the document to the front, and the next `scripts/pen-save.sh` wrote it back. Closing the document's tab (File → Close Tab) asked nothing, because the edit was saved, and wrote nothing; `open -a Pen` then loaded the restored file, and a save left it at the committed hash. To discard edits Pen.app holds, restore the file with git, close the tab and open the file again.

### Dec 2, 2026: Pen.app 2.0.0, pen CLI 0.3.10

**Saved files are at version 2.26, with the canvas in pages.** A 2.22 document without pages, opened in Pen.app 2.0.0 and saved by `scripts/pen-save.sh` with exit 0, reported `"version": "2.26"` and held one page, `{"type": "page", "id": "page", "name": "Page 1"}`, with the top-level nodes as its `children`. `templates/empty.pen` therefore uses 2.26 with that page. The first save of the empty document still drops the empty top-level keys, and an empty `children` of the page, and adds `fileToken`; a second save left the hash unchanged.

**The save bridge still works**, with pen CLI 0.3.10, which offers an update to 0.3.21: it saved the variables, six components and two screen frames of a headless `design` run with exit 0.

### Nov 10, 2026: Pen.app 1.2.22, pen CLI 0.3.10

**Saved files are at version 2.22.** A copy of the 2.21 `templates/empty.pen`, opened in Pen.app and saved by `scripts/pen-save.sh` with exit 0, reported `"version": "2.22"`, as the design file of the plugin icon saved on Nov 9 did, and the MCP's `pen-schema.md` declares 2.22. `templates/empty.pen` therefore uses 2.22. The save still drops the empty top-level keys and adds `fileToken`.

### Oct 30, 2026: Pen.app 1.2.21, pen CLI 0.3.10

**The save bridge still works.** In the design-system runs on the Flutteria demo, `scripts/pen-save.sh` saved 32 variables and six components with exit 0, and the saved file reported `"version": "2.21"`. A save after a run that wrote nothing left the hash unchanged.

**One save without writes changed the file.** The first save in Pen.app after it had updated to 1.2.21 and been relaunched changed the hash of a file that had been saved before, although the run wrote nothing. The variables and components, and the tokens `scripts/pen-tokens.py` extracts, were the same afterwards. A later relaunch and save left the hash unchanged. The earlier file was not kept, so the difference is unknown.

### Oct 26, 2026: Pen.app 1.2.19, pen CLI 0.3.10 and 0.3.13

**Saved files are plain JSON at version 2.21.** A design saved by Pen.app 1.2.19 passes `jq empty` and is JSON indented by two spaces, with `"version": "2.21"`. Pen.app opens a 2.20 file and saves it as 2.21. The headless CLI (`pen interactive --out`) writes 2.20 with 0.3.10 and 2.21 with 0.3.13, whose `pen-schema.md` declares 2.21. `templates/empty.pen` therefore uses 2.21, so the version `init` pins matches the file after its first save. A save still drops empty top-level keys (`themes`, `imports`, `variables`) and adds `fileToken`. The first save of the empty document changes it on disk for that reason. Later saves without changes do not.

**The save bridge works with both CLI versions.** `scripts/pen-save.sh` saved MCP writes in about two seconds, with exit 0, through pen CLI 0.3.10 and through 0.3.13, which uses the same `pen login` session. It saved the active document and a document that was open but not active. A save without changes left the hash unchanged.

The pen.dev MCP behavior checked on the same day, including that `execute` and the bridge act on the active document when the design file is not open, is in `references/pen-document.md`.

Not re-checked on Pen.app 1.2.19: the CLI without a login, because it needs the CLI logged out.

### Oct 8, 2026: Pen.app 1.2.3, pen CLI 0.3.10

**The save bridge works.** With the CLI logged in, `scripts/pen-save.sh` persisted MCP writes in under two seconds, with exit 0:

- An `Insert` of a frame with `metadata` through `execute` left the file on disk unchanged. After the save, the file held the frame, its child and its `metadata`.
- The bridge also saves a document that is open but not the active editor. An `Update` of `context` made through `execute` with `filePath` was persisted, and the active document's file stayed unchanged.
- Saving a document with no unsaved changes leaves its hash unchanged.

**Saved files reported schema 2.20.** Pen.app 1.2.3 and the headless CLI 0.3.10 both wrote `"version": "2.20"`, and that CLI's `pen-schema.md` declares `version: "2.20"`.

**Without the CLI login**, `pen status` exits 1 and prints "Not authenticated". `pen interactive --app desktop` prints `[ERROR] Authentication required. Run "pen login" or set PEN_CLI_KEY environment variable.` and exits 1 before it reads any input. `pen-save.sh` exits 4 before that point.
