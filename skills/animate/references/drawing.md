# Drawing an animation

How animate draws one animated illustration: the idea, the picture, the motion, the file and how to write and look at it. `SKILL.md` names the scripts that check, darken and render the file.

## The idea

- One drawing with one clear idea that fits the place, an illustration and not an icon: a small scene from the app's world, such as a kettle, a dripper and a cup for a coffee journal's empty list. Decide it in one sentence before drawing, with its basis: the brief's One-liner and Tone, the screen's Purpose and the text of the state's frame.
- An `empty` place invites the first use: the things the screen is about, ready and waiting. Its animation loops gently.
- The `error` animation is shared by every error state, so it shows the app's subject with something gone wrong, such as a tipped cup, never one screen's content. It stays restrained: one small gesture, then rest. No alarm signs, no shaking that reads as panic.
- No text, letters or numbers in the drawing. The frame's title and body say what happened.
- Three to seven objects. When the picture feels thin, make the main object better before adding another.

## The picture

The composition is 400×400 and the app shows it at 200×200 logical pixels, so every detail must read at half size.

| Rule | Value |
| --- | --- |
| Keep the drawing inside | x and y from 24 to 376, with room for what moves |
| Outline and line width | 6 to 8; nothing thinner than 4 |
| Smallest detail, such as a bean or a sparkle | 12 across |
| The main object | At least a third of the width |
| Ground | One soft ellipse under the objects ties them together |

Center the scene by eye, not by its bounding box: a tall or lopsided scene sits a little lower or to the side of the middle.

**Colors are tokens.** Every fill and stroke takes the light value of a color token from `.widgettino/tokens.json`, and the dark file gets the same token's dark value. Choose a token by its role, because the role is what survives in dark mode:

| Tokens | In both modes | Use for |
| --- | --- | --- |
| `primary`, `accent`, `foreground`, `muted-foreground`, `destructive` | Stand out from the background | The objects, their outlines, and everything that must stay visible, such as steam, sparkles and highlights |
| `card`, `muted`, `secondary`, `border`, `background` | Stay close to the background | Soft surfaces inside an outline, the ground, quiet shading |

- `primary` carries the main forms and `accent` one or two highlights. `foreground` is for the darkest small details only. `destructive` appears in the error animation at most as one small mark.
- A light surface such as paper or a cup's inside, drawn with `card`, turns dark in dark mode. That is right when an outline in a content token holds it; without one the shape disappears.
- A line drawn in `border` or `muted` at reduced opacity nearly vanishes in dark mode. Draw it in `muted-foreground` instead.
- Vary opacity freely. Use no gradients, shadows or blur.

## The motion

At 60 frames per second:

| Place | Plays | Length | Motion |
| --- | --- | --- | --- |
| `empty` | As a loop | 180 to 240 frames | One main movement, such as steam rising or a lid hopping, and one or two smaller ones that start at other times, so the parts do not move in step |
| `error` | Once | At most 120 frames | One gesture in the first 60 to 90 frames, such as a wobble that dies down, then rest |

**Frame 0 is the still.** The design shows frame 0, the app's golden test captures it, and a user who asked for reduced motion sees only it. So:

- Frame 0 is the complete picture at rest. Nothing fades or slides in from nothing at the start, and nothing is half-drawn.
- Every animated property ends on the value it starts with: a loop returns to frame 0 without a seam, and an animation that plays once settles back on it. A full turn may end at 360.
- Something that only shows for a moment, such as a sparkle, is at opacity 0 on frame 0 and returns to 0.
- Every layer lasts the whole composition. Hide a part with opacity, never with a later start.

Easing is the cubic-bezier of a segment between two keyframes:

| Movement | Easing |
| --- | --- |
| Out and back, breathing, bobbing, anything in a loop | `0.42, 0, 0.58, 1`: slow at both ends, so the turn-around and the seam are soft |
| Arriving or settling | `0.2, 0.8, 0.3, 1`: a fast start and a soft landing |
| Leaving or dropping | `0.6, 0, 0.9, 0.4`: a slow start that speeds up |
| A steady turn or drift | Linear |

Move little: 6 to 14 units of travel, 3 to 8 degrees of tilt, 3 to 6 percent of scale. Leave most of the picture still, so the movement shows.

## The file

`scripts/check-animation.py` allows exactly this, and reports anything else as a finding:

- Lottie JSON: `w` and `h` 400, `fr` 60, `ip` 0, `op` the number of frames, `assets` empty, no fonts, slots, expressions or 3D.
- Shape layers only (`"ty": 4`), each from frame 0 to `op`, without effects, masks, mattes or blend modes. A layer may have a `parent`, another layer's `ind`.
- Shapes: groups (`gr`), paths (`sh`), rectangles (`rc`), ellipses (`el`), fills (`fl`), strokes (`st`), trim paths (`tm`) and the group transform (`tr`). No gradients, polystars, repeaters, merge paths or rounded-corner modifiers; a rectangle has its own radius.
- No rectangle as large as the composition: the background stays transparent.

Order decides what covers what. The first layer in `layers` is on top. In a group, a shape listed earlier is drawn over a later one, a fill or stroke colors the shapes listed before it in its group, a stroke listed before the fill is drawn over it, and the transform comes last.

## Writing it

Write the file with a short generator script in Python 3 in `.dart_tool/widgettino/draw/`, a folder git ignores, and run it from the project root. Typing 20 KB of JSON by hand invites mistakes; a generator names its tokens and repeats its shapes. This skeleton is complete and writes a file that passes the check. Keep its helpers and replace the scene:

```python
import json
import os

TOKENS = json.load(open(".widgettino/tokens.json"))["colors"]["light"]
LAST = 240  # frames: 180 to 240 for a loop, at most 120 for an animation that plays once
EASE = (0.42, 0, 0.58, 1)
SETTLE = (0.2, 0.8, 0.3, 1)
LINEAR = (0.333, 0.333, 0.667, 0.667)
LAYERS = []


def color(token):
    value = TOKENS[token]
    return [round(int(value[i:i + 2], 16) / 255, 4) for i in (1, 3, 5)] + [1]


def static(value):
    return {"a": 0, "k": value}


def keys(*frames):
    """keys((0, [0]), (120, [8]), (240, [0], LINEAR)): (frame, value, easing of the move to it).
    A value is a list, also for one number. The last value equals the first. Frames rise from
    key to key: to hold a value, repeat it at a later frame."""
    result = []
    for index, frame in enumerate(frames):
        key = {"t": frame[0], "s": list(frame[1])}
        if index + 1 < len(frames):
            x1, y1, x2, y2 = (frames[index + 1] + (EASE,))[2]
            key["o"] = {"x": [x1], "y": [y1]}
            key["i"] = {"x": [x2], "y": [y2]}
        result.append(key)
    return {"a": 1, "k": result}


def path(d):
    """An SVG path with absolute M, L, C and Z: "M 120 300 C 120 260 160 240 200 240 L 280 240 Z"."""
    parts = d.replace(",", " ").split()
    v, i, o, closed, n = [], [], [], False, 0
    while n < len(parts):
        command = parts[n]
        if command in ("M", "L"):
            v.append([float(parts[n + 1]), float(parts[n + 2])])
            i.append([0, 0])
            o.append([0, 0])
            n += 3
        elif command == "C":
            x1, y1, x2, y2, x, y = (float(part) for part in parts[n + 1:n + 7])
            o[-1] = [round(x1 - v[-1][0], 3), round(y1 - v[-1][1], 3)]
            v.append([x, y])
            i.append([round(x2 - x, 3), round(y2 - y, 3)])
            o.append([0, 0])
            n += 7
        elif command == "Z":
            closed = True
            n += 1
        else:
            raise ValueError("path() takes M, L, C and Z, not " + command)
    if closed and len(v) > 1 and v[0] == v[-1]:
        i[0] = i[-1]
        del v[-1], i[-1], o[-1]
    return {"ty": "sh", "ks": static({"i": i, "o": o, "v": v, "c": closed})}


def rect(x, y, width, height, radius=0):
    return {"ty": "rc", "d": 1, "p": static([x + width / 2, y + height / 2]), "s": static([width, height]), "r": static(radius)}


def ellipse(cx, cy, width, height):
    return {"ty": "el", "d": 1, "p": static([cx, cy]), "s": static([width, height])}


def fill(token, opacity=100):
    return {"ty": "fl", "nm": token, "c": static(color(token)), "o": static(opacity), "r": 1}


def stroke(token, width=6, opacity=100):
    return {"ty": "st", "nm": token, "c": static(color(token)), "o": static(opacity), "w": static(width), "lc": 2, "lj": 2}


def trim(start=0, end=100):
    """Draws part of the paths before it in the group, from start to end percent. Pass keys() to animate."""
    return {"ty": "tm", "s": start if isinstance(start, dict) else static(start),
            "e": end if isinstance(end, dict) else static(end), "o": static(0), "m": 1}


def group(name, *items, **transform):
    """Shapes, then their trim, stroke and fill. transform: p, a, s, r, o as static() or keys()."""
    tr = {"ty": "tr", "p": static([0, 0]), "a": static([0, 0]), "s": static([100, 100]), "r": static(0), "o": static(100)}
    tr.update(transform)
    return {"ty": "gr", "nm": name, "it": list(items) + [tr]}


def layer(name, *groups, parent=None, **transform):
    """Adds a layer under the ones added before. transform: p, a, s (three numbers), r, o."""
    ks = {"o": static(100), "r": static(0), "p": static([0, 0, 0]), "a": static([0, 0, 0]), "s": static([100, 100, 100])}
    ks.update(transform)
    value = {"ddd": 0, "ind": len(LAYERS) + 1, "ty": 4, "nm": name, "sr": 1, "ks": ks, "ao": 0,
             "shapes": list(groups), "ip": 0, "op": LAST, "st": 0, "bm": 0}
    if parent is not None:
        value["parent"] = parent["ind"]
    LAYERS.append(value)
    return value


def write(file, name):
    document = {"v": "5.7.4", "fr": 60, "ip": 0, "op": LAST, "w": 400, "h": 400, "nm": name, "ddd": 0,
                "assets": [], "layers": LAYERS}
    os.makedirs(os.path.dirname(file), exist_ok=True)
    with open(file, "w") as handle:
        json.dump(document, handle, separators=(",", ":"))
        handle.write("\n")


# The scene, top layer first: steam that sways, a cup that breathes, the ground.
layer("Steam",
      group("Wisp", path("M 200 168 C 188 150 212 132 200 112"), stroke("muted-foreground", 6)),
      a=static([200, 168, 0]),
      p=keys((0, [200, 168, 0]), (120, [200, 160, 0]), (240, [200, 168, 0])),
      o=keys((0, [70]), (120, [100]), (240, [70])))
layer("Cup",
      group("Body", rect(140, 190, 120, 100, 24), stroke("foreground", 6), fill("primary")),
      a=static([200, 290, 0]), p=static([200, 290, 0]),
      s=keys((0, [100, 100, 100]), (120, [100, 104, 100]), (240, [100, 100, 100])))
layer("Ground", group("Shadow", ellipse(200, 296, 220, 24), fill("muted")))
write("assets/animations/brews_list_empty.json", "brews_list_empty")
```

- Coordinates are composition coordinates, x to the right and y down, as long as a layer keeps anchor and position at their defaults.
- To turn, scale or move a layer or a group around a point, set both its anchor `a` and its position `p` to that point, as the cup does with the middle of its base. The drawing stays where it is, and `r`, `s` and an animated `p` act around the point.
- A child layer moves, turns and scales with its `parent`; its own opacity does not follow.
- `fill()` and `stroke()` name the style after its token, which also tells the dark generation which token a color is when two tokens share a value.
- Draw a curved line as a path with a stroke and no fill, and draw it on with `trim(end=keys(...))`.

## Looking at it

The sheets that `SKILL.md` renders show frame 0, the midpoint and the last frame side by side at display size, on the mode's background. Look at each as the user will see it:

| Look at | It is right when |
| --- | --- |
| Each tile as a whole | The subject is recognizable at once, nothing is cut at the edge, and the scene sits in the middle |
| Details | Lines are not hair-thin, small parts are not specks, and neighboring shapes do not merge |
| Frame 0 | The picture is complete and at rest: it works as a still |
| The midpoint | It differs from frame 0 visibly but gently, and nothing has left its place |
| The last frame | It is frame 0 again, or one step from it |
| The dark sheet | Every part stands out from the dark background, no outline is lost, and nothing glows that should be quiet |

When a look fails, change the drawing, not the rules: another token for a shape, a thicker line, a larger detail, a smaller movement.

## Notice

The easing table and the review of frame 0, the midpoint and the last frame are adapted from the `text-to-lottie` skill of [diffusionstudio/lottie](https://github.com/diffusionstudio/lottie), Copyright (c) 2026 Diffusion Studio Inc., used under the MIT License. Its license text is in `text-to-lottie-LICENSE.txt` next to this file.
