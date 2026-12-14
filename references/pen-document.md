# Writing to the design document

Every Widgettino skill that writes to the design through the pen.dev MCP follows these rules. The design file is `design.file` from `.widgettino/config.yaml`. When resolving its absolute path, use the physical directory (`pwd -P`) as the save script does. On macOS, Pen.app can treat `/tmp/` and `/private/tmp/` as different tabs for the same file.

## The document sentinel

The pen.dev MCP writes to the document that is active in Pen.app. For a design file that is not open there, `execute` with that file's `filePath` and the save bridge both act on the active document instead, and still report success (verified Oct 26, 2026 on Pen.app 1.2.19). Passing `filePath` alone therefore does not protect the file. The sentinel does.

Before the first `execute` call of every sequence of writes, and again right before every save, call `get_app_state`, which takes no parameters, and act on its result:

| `get_app_state` | Do |
| --- | --- |
| Names the design file's absolute path as the active canvas editor, as a `file://` URI on Pen.app 1.2.22 | Continue |
| Names another document as the active canvas editor | Open the design file and call `get_app_state` once more |
| Fails because a file needs to be open in the editor | Open the design file and call `get_app_state` once more |
| Fails with `transport not connected to app`, because Pen.app is not running | Open the design file, which launches Pen.app, and call `get_app_state` once more |
| No pen.dev MCP tools in this session | Stop: "The pen.dev MCP server is not connected. In Pen.app, enable the Claude Code integration, then start a new session." |

Open the design file on macOS with:

```bash
open -a Pen "<design file>"
```

Opening a file does not change it on disk. On other systems, ask the user to open the design file in Pen.app and wait for their answer before calling `get_app_state` again.

Open the file once only. Pen.app may not answer while it starts or opens a document, so when the call after the open fails, whatever the error, call `get_app_state` one more time. When the design file is still not the active canvas editor after that, stop without writing:

| Last `get_app_state` | Stop with |
| --- | --- |
| Fails, with `transport not connected to app` or any other error | "Pen.app is not connected. Launch Pen.app, open `<design file>`, then run this again." |
| Names another document, or no document is open | "Pen.app did not open `<design file>`. Open it in Pen.app, then run this again." |

## Every `execute` call

- Pass the design file, the one the sentinel checked, as the document parameter the tool declares: `uri`, `file://` followed by the absolute path, from Pen.app 1.2.22 on, and `filePath`, the absolute path, on earlier versions.
- A document holds only pages, and Widgettino draws on its first page, `Pages()[0].id`. Insert a top-level frame into the `parentId` that `FindEmptySpace(<page id or top-level node id>, {width, height, direction, padding})` returns, never into `document`. A `Get` with a visitor meets the pages at depth 0 and the top-level nodes at depth 1.
- The skills write their calls as Pen.app 2.0 takes them. pen.dev's `execute.md`, which every skill reads before its first write, describes the installed version: where a skill's call and `execute.md` differ in how a call is written, write it as `execute.md` has it from the start. What the call draws stays the skill's decision.
- Set a human-readable `name` on every node you insert.
- Keep each call to one logical step, such as one variable set or one component, and end the call that finishes a visible step with `TakeScreenshot` of what it built. A failed call reverts everything it did.
- `ctx.bounds` and `ctx.problems` describe the settled layout only in a call after the one that inserted the nodes, so check the layout of a step at the start of the next call.

## When a write fails

When an `execute` call fails, fix it once with `edits` and the `editId` from the failure message, as pen.dev's `execute.md` asks; never resend the snippet. The patch counts as the second attempt at the same operation. When it fails too:

1. Stop writing. Do not try a third variant of the operation.
2. Save what exists, through the save that `references/pen-save.md` describes.
3. Return `blocked` to the caller, or print it when the user invoked the skill directly, with both error messages and a hypothesis of the cause in one sentence.

## The design file is not JSON to edit

Widgettino changes `.pen` files only through the pen.dev MCP and saves them through the pen CLI or Pen.app. The one exception is `init`, which creates the empty document from `templates/empty.pen`. Scripts may parse the saved file read-only, as JSON, for hashing, validation and token extraction. Never write it with any other tool, even to fix a typo.

## Verified behavior

Re-check when Pen.app or the pen CLI changes version. The saving side is in `references/pen-save.md`.

### Dec 2, 2026: Pen.app 2.0.0

Checked by probes on scratch documents and by headless runs of `design` on a new Flutter 3.50.0 project, after Pen.app had updated itself from 1.2.23 on Nov 30, with pen CLI 0.3.10.

**Documents hold pages.** `get_app_state` lists the pages and marks the active one, and a new document has one page with the id `page`. `Insert(document, {type: "frame", …})` fails with "Only pages can be children of the document. Put it inside one of its pages.", and `Insert("page", …)` works. `Pages()` returns the pages in order.

**`FindEmptySpace` takes its anchor first.** `FindEmptySpace({width, height, direction, padding})` and the same with `nodeId` fail with "First argument of FindEmptySpace must be the id of a page to search, or of a node to place next to". `FindEmptySpace("page", {…})` and `FindEmptySpace(<top-level node id>, {…})` return `{x, y, parentId}`, with the page's id as `parentId`.

**`SetVariables` takes the variables directly.** `SetVariables({variables: {…}})` fails with "Variable 'variables' is missing its 'type' property". `SetVariables({"--background": {type: "color", value: [{value, theme: {mode: "light"}}, {value, theme: {mode: "dark"}}]}})` registers the `mode` axis as before.

**A visit starts at the pages.** `Get(visit)` meets the pages at depth 0 and the top-level nodes at depth 1. A visitor that calls `ctx.skipChildren()` on every node therefore prints only the pages; the visitor of design-screen's step 5 skips the children of the nodes at depth 1 and printed the six components and both screen frames of a design.

**One failed call can hide the next error.** A snippet with the old `FindEmptySpace` and `Insert(document, …)` reported only the first, and the second after the patch. With the rule above, at most one patch per call, the skills therefore write the calls in the current form from the start.

**Still as on 1.2.23.** `Insert` stores `metadata`, an instance keeps its `context`, `Update(<id>, {placeholder: false})`, a frame with `theme: {mode: "dark"}` and a `$--background` fill is drawn dark, `TakeScreenshot`, and an image fill with a url relative to the `.pen` file, in `contain` and in `cover` mode. `Replace("<instance id>/<part id>", {type: "frame", …, fill: {type: "image", url, mode: "contain"}})` replaced a part of an instance, returned the new node's id, and the instance kept its `context` and holds the new node in `descendants` under the part's id. `Export([<two frame ids>], "png", "<absolute folder>", {scale: 2})`, sent through `pen interactive --app desktop --in <file>`, wrote one PNG per frame and listed each as `Exported <folder>/<id>.png`.

**The saved file keeps the canvas in pages.** It reports version 2.26, and its `children` are the pages, each with the top-level nodes as its `children`. `pen-annotations.py`, `design-status.py`, `animation-places.py` and `propose-runs.py` read the frames on a page as top-level frames, as they read the frames under the document of an earlier file. `pen-tokens.py`, `pen-hash.py` and `fetch-icons.sh` walk the whole tree and needed no change. A 2.22 file without pages, as `init` created it before, opens in Pen.app 2.0.0 and is saved as 2.26 with one page.

**The layout check of a new component can stay stale.** In the headless runs of `design-system`, `ctx.problems` on each component, read in the call after the one that created it, reported its parts as clipped, with `ctx.bounds.y` 50 px larger than where the screenshot shows them, and the last call of the run reported the same. Read in a later session, the same components had the right bounds and no problems, and the four screen frames that `design-screen` drew checked without a false report. In a probe with Pen.app as the frontmost app, new frames, reusable or not, next to the other nodes or far from them, read 50 px too low only in the call that created them and right in the next call, also when that call inserted further nodes. Not tested: whether the runs differ because Pen.app was not the frontmost app. Until this is settled, a run of `design-system` may spend a fixing round on such a report and list it under its layout problems; the component's screenshot shows whether it is laid out correctly.

New and not used by Flutteria: `Generate("stock", <node id>, <query>)` for stock photos, which needs the pen.dev sign-in, and a `comments` tool in the MCP.

### Nov 16, 2026: Pen.app 1.2.23

Checked by the image-fill probe for the animate command, on a copy of the demo's design with pen CLI 0.3.10.

**An image fill in a component instance.** `Replace("<instance id>/<part id>", {type: "frame", name: "Illustration", width: 200, height: 200, fill: {type: "image", url: "animations/<file>.png", mode: "contain"}})` replaced the `Illustration` part of an `Empty state` instance and returned the new node's id. The instance kept its other overrides, and its `descendants` map holds the new node, with that id, under the part's id. The image, an 800×800 PNG with a transparent background in a folder next to the `.pen` file, was drawn at 200×200 with the frame's background showing through it, in `TakeScreenshot` and in `Export` at scale 2. A url written as `./animations/<file>.png` is stored without the `./`.

**A replaced part has a new path.** After the replacement, `<instance id>/<part id>` names no node: a second `Replace` on it failed with "No such node to replace with path". The replacement is `<instance id>/<new node id>`, and `Update` on that path changed its fill.

**The scripts read a design with image fills as before.** After the save, `pen-annotations.py --validate` and `--list`, `design-status.py`, `propose-runs.py`, `next-command.sh` and `pen-tokens.py` printed what they printed before the replacement. `--tree` prints the new node as `frame Illustration | width=200 height=200 fill={"type":"image",…}`, and `--text` no longer lists the icon the part held.

**Still as on 1.2.22.** `execute` takes `uri`, `get_app_state` names the active canvas editor as a `file://` URI, `Export` of two frames in one call wrote two 780×1688 PNGs, and the save bridge saved the document at version 2.22.

### Nov 6, 2026: Pen.app 1.2.22

Checked by the verify-screen spike on the Flutteria demo.

**`execute` takes `uri`.** The tool's parameter for the document is `uri`, a `file://` URI of the absolute path, and `filePath` is gone from its schema. `get_app_state` names the active canvas editor as a `file://` URI too. The other tools and the `execute` API are as on 1.2.21.

**A `save` tool.** The MCP has a sixth tool, `save`, which takes `uri` and saves the document to disk. Not exercised: `references/pen-save.md` keeps the pen CLI bridge until a check replaces it.

**Export of several frames in one call.** `Export([<four frame ids>], "png", "<absolute folder>", {scale: 2})` wrote the four 390×844 frames as 780×1688 PNGs into the folder and listed each as `Exported <folder>/<id>.png` in the response. The `.pen` file's hash was unchanged afterwards, so no save follows an export.

### Nov 2, 2026: Pen.app 1.2.21

Checked by the design-screen runs for `habits_list` on the Flutteria demo, through `claude -p --plugin-dir` with Claude Code 2.1.309.

**Annotations inside instances.** An `Insert` of an instance with `descendants: {"<part id>": {name, context}}` stored the `name` and the `context` in the instance's `descendants` map, also for a part that is itself an instance, such as the button inside the empty state component. A part replaced through `descendants` with a complete node, one with `type`, kept that node's `metadata`, and the node kept the id it was given in the file.

**Placement.** `FindEmptySpace({width: 390, height: 844, direction: "bottom", padding: 120, nodeId: <leftmost component>})` placed the first screen frame 120 px below that component, and `direction: "right"` with `padding: 80` and the previous frame as `nodeId` placed each next state 80 px to its right.

### Oct 30, 2026: Pen.app 1.2.21

Checked by the design-system runs on the Flutteria demo, through `claude -p --plugin-dir` with Claude Code 2.1.308.

**Still as on 1.2.19.** `SetVariables` with `{value, theme: {mode}}` entries registered the `mode` axis. `Insert` of a reusable frame stored its `metadata`, which `Get` returned and the saved file held. Text bound to `--font-primary` and `--font-secondary` rendered Fraunces and Inter.

**Reading the document.** `Get` without a visitor on `document` fails with "Reading the whole document without a visitor would return everything!". Read top-level nodes with a visitor that calls `ctx.skipChildren()`.

**MCP connectivity.**

- Pen.app closed: `get_app_state` failed with `failed to connect to running Pencil app: desktop after 3 retries: transport not connected to app: desktop`, as on 1.2.3.
- The first call after `open -a Pen <file>` launched the app failed with `IPC request "get-app-state" failed. Error: IPCError: No handler found for method 'get-app-state'`. The next call named the file as the active canvas editor.
- With another document active, `open -a Pen <file>` for a file that was not open yet made the next call from a newly started session fail with `IPC request "get-app-state" failed. Error: IPCError: Request 'get-app-state' will not be answered, the connection is gone`, twice: once while Pen.app was also installing an update, when a call minutes later named the file, and once without, when the very next call named it and the run went on to write.
- With another document active, `open -a Pen <file>` for a file that was already open made it active, and the next call from a session that had been connected for a while named it.

**Globals outlive the session.** A global that one session's `execute` set, such as `darkPreviewId=Insert(...)`, was still listed in the response of another session's `execute` minutes later. Do not rely on a global that this run did not set.

### Oct 26, 2026: Pen.app 1.2.19

**A file that is not open falls back to the active document.** `execute` with the `filePath` of a file that was not open in Pen.app returned OK and wrote into the active document. `pen interactive --app desktop --in <that file>` then printed `Saved <that file>` and exited 0, but saved the active document and left the named file unchanged. The hash comparison in `references/pen-save.md` notices that the design file did not change. It does not notice that another document was saved.

**MCP tools.** The pen.dev MCP has exactly `execute`, `get_app_state`, `get_style`, `read_skill` and `browser`. `get_app_state` takes no parameters. `read_skill` returns `guide/design-system.md`, `guide/mobile-app.md`, `pen-schema.md` and `execute.md`. `get_style` with a style name asks for seven parameters (`colorPalette`, `roundness`, `elevation`, `headings`, `body`, `captions`, `data`), offers fonts from a fixed list of about 75 families, and returns reference values only: the document had no variables afterwards.

**Annotations.** The saved file holds exactly what `Get` reported:

| Operation | `metadata` | `context` |
| --- | --- | --- |
| `Insert` of a frame or a text | Stored | Stored |
| `Insert` of a component instance (`type: "ref"`) | Dropped | Stored |
| `Update` | Ignored on every node type | Replaces the whole string; a later `Update` of `name` keeps it |
| `Replace` | Stored on a text, dropped on an instance; the node gets a new id | Not checked |
| `Copy` | Ignored: the copy and its descendants keep the source's `metadata` | Stored |

`Get` with `resolveInstances` returns the component's `metadata` for an instance, which is not an annotation of the instance. Nodes that the `browser` tool's `import-to-canvas` creates carry the source element's tag as `context` (`section`, `h2`, `p`, `button`; the tool's description adds a detected code component name, as in `Card - div`), and an `Update` of `context` replaces that tag.

**Variables.** `SetVariables` with `{value, theme: {mode}}` entries registers the `mode` axis, and `GetVariables` and the saved file return the variables with `themes: {mode: [light, dark]}`. A frame with `theme: {mode: "dark"}` resolves themed variables to their dark values. A `fontFamily` bound to a string variable renders the Google Fonts family the variable holds: Nunito and Source Serif 4, neither of them in `get_style`'s list.

**Screenshots and export.** `TakeScreenshot` attaches images at 1x to the response, 390 px wide for a 390 px frame, and writes no file. `Export` without `format` fails with "Second argument of Export operation must be one of png, jpeg, webp, pdf, html-tailwind, html-css". An image export writes `<nodeId>.png` at scale 2 by default, 780×1688 for a 390×844 frame, and 390×844 with `{scale: 1}`. It creates missing folders, overwrites an earlier export of the node and leaves the `.pen` file unchanged. A relative `outputPath` resolves against the `.pen` file's folder.

**Layout checks.** In the `execute` call that inserted the nodes, `ctx.bounds` and `ctx.problems` described a layout that had not settled: a wrapper at y 50 instead of 0, and a tile reported as clipped that was not. The next call reported the settled layout. `ctx.problems` compares a node with its direct parent only, so in a 390×844 frame with `clip: true` a list taller than the frame flags only its wrapper as `partially clipped`.

**Frames.** A fixed 390×844 frame exports at 780×1688, the size of a 390×844 golden at device pixel ratio 2. A frame that follows pen.dev's mobile guide, with `fit_content(844)` height and a 62 px status bar, grew to 390×1090 for a list of twelve 72 px tiles and exported at 780×2180.

Not re-checked on Pen.app 1.2.19: the MCP connectivity below, because it needs Pen.app closed. Re-checked on Pen.app 1.2.21, above.

### Oct 8, 2026: Pen.app 1.2.3

**MCP connectivity:**

- Pen.app closed: `get_app_state` fails with `failed to connect to running Pencil app: desktop after 3 retries: transport not connected to app: desktop`. After `open -a Pen <file>` launches the app, the next call succeeds.
- Pen.app open with no document: `get_app_state` fails with "A file needs to be open in the editor to perform this action."
- After `open -a Pen <file>`, `get_app_state` names the file as the active canvas editor. Opening a file does not change it on disk.
