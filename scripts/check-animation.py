#!/usr/bin/env python3
# Checks an animation that /widgettino:animate wrote: a Lottie JSON file that the Flutter
# lottie package plays, whose colors are color tokens and whose frame 0 is its still.
#
# Usage: scripts/check-animation.py <animation.json> --play loop|once
#                                   [--tokens <tokens.json>] [--mode light|dark]
#        (default: .widgettino/tokens.json, light)
#
# Prints "valid: <n> layers, <n> frames at 60 fps (<n> s, loop|once), colors: <tokens>",
# or one finding per line and exits 1. It checks that:
#   - the composition is 400x400 at 60 fps, starts at frame 0 and is not 3D. With
#     --play loop it lasts 3 to 4 seconds, with --play once at most 2
#   - the file has no assets, so no images and no precompositions, and no fonts, slots,
#     slot references (sid) or expressions
#   - every layer is a shape layer that plays the whole composition, without effects,
#     masks, mattes, time remapping, a time stretch, a start time or a blend mode, and
#     a parent is a layer of the file
#   - every shape is a group, a path, a rectangle, an ellipse, a fill, a stroke, a trim
#     path or a group transform, and no rectangle is as large as the composition, so the
#     background stays transparent
#   - every fill and stroke color is the value of a color token in the mode, written as
#     floats from 0 to 1; opacity may vary. A color that several tokens share, whose
#     values differ in another mode, needs the fill or stroke named after its token
#     ("nm": "card"), so that scripts/dark-animation.py knows which one it is
#   - frame 0 is the still: every animated property has its keyframes in ascending
#     order between frame 0 and the last frame, and ends on the value it starts with.
#     A rotation and a trim path's offset may end a whole number of turns away
#
# The file is only read. Exits 2 for usage errors and a missing file.
import json
import os
import re
import sys

NAME = "check-animation.py"
TOKENS = ".widgettino/tokens.json"
SIZE = (400, 400)
FRAME_RATE = 60
LOOP_SECONDS = (3, 4)
ONCE_SECONDS = 2
PLAYS = ("loop", "once")
HEX = re.compile(r"^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$")
LAYER_TYPES = {0: "a precomposition", 1: "a solid", 2: "an image", 3: "a null layer", 5: "a text layer",
               6: "an audio layer", 13: "a camera"}
SHAPE_LAYER = 4
SHAPES = {"gr": "group", "sh": "path", "rc": "rectangle", "el": "ellipse", "fl": "fill", "st": "stroke",
          "tm": "trim path", "tr": "transform"}
OTHER_SHAPES = {"gf": "a gradient fill", "gs": "a gradient stroke", "sr": "a polystar", "rd": "rounded corners",
                "mm": "merge paths", "rp": "a repeater", "pb": "pucker and bloat", "tw": "a twist",
                "op": "an offset path", "zz": "a zig zag", "no": "no style"}
LAYER_BANS = (("ef", "effects"), ("masksProperties", "masks"), ("tt", "a track matte"), ("td", "a track matte"),
              ("tm", "time remapping"))
TOLERANCE = 0.001


class Finding(Exception):
    pass


def usage():
    sys.stderr.write("Usage: %s <animation.json> --play loop|once [--tokens <tokens.json>] [--mode light|dark]\n" % NAME)
    sys.exit(2)


def parse_args(argv):
    path = None
    options = {"--play": None, "--tokens": TOKENS, "--mode": "light"}
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg in options:
            if not args:
                usage()
            options[arg] = args.pop(0)
        elif arg.startswith("-") or path is not None:
            usage()
        else:
            path = arg
    if path is None or options["--play"] not in PLAYS:
        usage()
    for required in (path, options["--tokens"]):
        if not os.path.isfile(required):
            sys.stderr.write("%s: no such file: %s\n" % (NAME, required))
            sys.exit(2)
    return path, options["--play"], options["--tokens"], options["--mode"]


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def number(value):
    return "%d" % value if float(value).is_integer() else "%s" % round(value, 3)


def load(path):
    with open(path, encoding="utf-8") as handle:
        try:
            return json.load(handle)
        except ValueError as error:
            raise Finding("%s is not JSON: %s" % (path, error))


class Tokens:
    """The color tokens of tokens.json, as scripts/pen-tokens.py writes them."""

    def __init__(self, path):
        document = load(path)
        colors = document.get("colors") if isinstance(document, dict) else None
        if not isinstance(colors, dict) or not colors:
            raise Finding("%s has no colors" % path)
        self.path = path
        self.modes = {}
        for mode, values in colors.items():
            self.modes[mode] = {}
            for name, value in (values or {}).items():
                if isinstance(value, str) and HEX.match(value):
                    self.modes[mode][name] = tuple(int(value[i:i + 2], 16) for i in (1, 3, 5))

    def mode(self, mode):
        if mode not in self.modes:
            raise Finding("%s has no %s colors" % (self.path, mode))
        return self.modes[mode]

    def token(self, mode, rgb, name=None):
        """The token a color of the mode stands for: the one the fill or stroke is named
        after, else the only one with that value. Raises the finding otherwise."""
        colors = self.mode(mode)
        names = sorted(n for n, value in colors.items() if value == rgb)
        if not names:
            raise Finding("color %s is no %s color token" % (hex_color(rgb), mode))
        if name in names:
            return name
        others = [m for m in self.modes if m != mode]
        differing = [m for m in others if len(set(self.modes[m].get(n) for n in names)) > 1]
        if len(names) > 1 and differing:
            raise Finding('color %s is the %s value of %s, which differ in %s mode; name it after its token ("nm": "%s")'
                          % (hex_color(rgb), mode, " and ".join(names), differing[0], names[0]))
        return names[0]


def hex_color(rgb):
    return "#%02X%02X%02X" % tuple(rgb)


def channels(value):
    """The 8-bit RGB of a Lottie color, [r, g, b] or [r, g, b, a] as floats from 0 to 1."""
    if not isinstance(value, list) or len(value) not in (3, 4) or not all(is_number(v) for v in value):
        raise Finding("color %s is not [r, g, b] or [r, g, b, a]" % json.dumps(value))
    if any(v < 0 or v > 1 for v in value):
        raise Finding("color %s is not written as floats from 0 to 1" % json.dumps(value))
    return tuple(int(round(v * 255)) for v in value[:3])


def keyframes(prop):
    """The keyframes of an animated property, else None."""
    if not isinstance(prop, dict):
        return None
    k = prop.get("k")
    if isinstance(k, list) and k and all(isinstance(frame, dict) and "t" in frame for frame in k):
        return k
    return None


def color_values(prop):
    """Every value a color property takes: its static value, or each keyframe's."""
    frames = keyframes(prop)
    if frames is None:
        return [prop.get("k")] if isinstance(prop, dict) else [None]
    values = []
    for frame in frames:
        for key in ("s", "e"):
            if key in frame:
                values.append(frame[key])
    return values


def label(trail, item, index):
    kind = SHAPES.get(item.get("ty"), "shape") if isinstance(item, dict) else "shape"
    name = item.get("nm") if isinstance(item, dict) else None
    return trail + ['%s "%s"' % (kind, name) if name else "%s %d" % (kind, index + 1)]


def styles(document):
    """(trail, item) for every fill and stroke of the file, in file order."""
    for layer_index, layer in enumerate(document.get("layers") or []):
        if not isinstance(layer, dict):
            continue
        trail = ['layer "%s"' % layer.get("nm") if layer.get("nm") else "layer %d" % (layer_index + 1)]
        stack = [(trail, layer.get("shapes") or [])]
        while stack:
            trail, items = stack.pop(0)
            for index, item in enumerate(items if isinstance(items, list) else []):
                if not isinstance(item, dict):
                    continue
                here = label(trail, item, index)
                if item.get("ty") == "gr":
                    stack.append((here, item.get("it") or []))
                elif item.get("ty") in ("fl", "st"):
                    yield here, item


def close(a, b, turns=False):
    """Whether two keyframe values are the same, through nested lists and objects."""
    if is_number(a) and is_number(b):
        difference = abs(a - b)
        if turns:
            difference = abs(difference - 360 * round(difference / 360))
        return difference <= TOLERANCE
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(close(x, y, turns) for x, y in zip(a, b))
    if isinstance(a, dict) and isinstance(b, dict):
        return set(a) == set(b) and all(close(a[key], b[key], turns) for key in a)
    return a == b


class Check:
    def __init__(self, document, play, tokens, mode):
        self.document = document
        self.play = play
        self.tokens = tokens
        self.mode = mode
        self.found = []
        self.used = set()
        self.last = 0

    def add(self, trail, text):
        finding = "%s: %s" % (" / ".join(trail), text) if trail else text
        if finding not in self.found:
            self.found.append(finding)

    def run(self):
        document = self.document
        if not isinstance(document, dict) or not isinstance(document.get("layers"), list) or not document["layers"]:
            self.add([], "the file is not a Lottie animation with layers")
            return self.found
        self.composition()
        indexes = set(layer.get("ind") for layer in document["layers"] if isinstance(layer, dict))
        for index, layer in enumerate(document["layers"]):
            if isinstance(layer, dict):
                self.layer(index, layer, indexes)
        for trail, item in styles(document):
            self.color(trail, item)
        return self.found

    def composition(self):
        document = self.document
        size = (document.get("w"), document.get("h"))
        if size != SIZE:
            self.add([], "the composition is %sx%s, not %dx%d" % (size + SIZE))
        if document.get("fr") != FRAME_RATE:
            self.add([], "the frame rate is %s, not %d" % (document.get("fr"), FRAME_RATE))
        start, end = document.get("ip"), document.get("op")
        if start != 0:
            self.add([], "the composition starts at frame %s, not 0" % start)
        if not is_number(end) or end <= 0:
            self.add([], "the composition has no last frame (op)")
        else:
            self.last = end
            seconds = end / float(FRAME_RATE)
            if self.play == "loop" and not LOOP_SECONDS[0] <= seconds <= LOOP_SECONDS[1]:
                self.add([], "a loop lasts %d to %d seconds; this one lasts %s (%s frames)"
                         % (LOOP_SECONDS + (number(seconds), number(end))))
            if self.play == "once" and seconds > ONCE_SECONDS:
                self.add([], "an animation that plays once lasts at most %d seconds; this one lasts %s (%s frames)"
                         % (ONCE_SECONDS, number(seconds), number(end)))
        if document.get("ddd"):
            self.add([], "the composition is 3D")
        if document.get("assets"):
            self.add([], "%d assets; images and precompositions are not allowed" % len(document["assets"]))
        if document.get("fonts") or document.get("chars"):
            self.add([], "fonts are not allowed; the animation holds no text")
        if document.get("slots"):
            self.add([], "slots are not allowed; write literal values")

    def layer(self, index, layer, indexes):
        trail = ['layer "%s"' % layer.get("nm") if layer.get("nm") else "layer %d" % (index + 1)]
        kind = layer.get("ty")
        if kind != SHAPE_LAYER:
            self.add(trail, "%s; only shape layers are allowed" % LAYER_TYPES.get(kind, "layer type %s" % kind))
        for key, what in LAYER_BANS:
            if layer.get(key):
                self.add(trail, "%s; not allowed" % what)
        if layer.get("hasMask"):
            self.add(trail, "masks; not allowed")
        if layer.get("ddd"):
            self.add(trail, "a 3D layer; not allowed")
        if layer.get("bm"):
            self.add(trail, "a blend mode; not allowed")
        if layer.get("sr", 1) != 1:
            self.add(trail, "a time stretch of %s; not allowed" % layer.get("sr"))
        if layer.get("st", 0) != 0:
            self.add(trail, "a start time of %s; not allowed" % layer.get("st"))
        start, end = layer.get("ip", 0), layer.get("op", self.last)
        if self.last and (not is_number(start) or not is_number(end) or start > 0 or end < self.last):
            self.add(trail, "plays frames %s to %s, not the whole composition (0 to %s); hide it with opacity instead"
                     % (start, end, number(self.last)))
        if "parent" in layer and (layer["parent"] not in indexes or layer["parent"] == layer.get("ind")):
            self.add(trail, "its parent %s is no other layer of the file" % layer["parent"])
        if isinstance(layer.get("ks"), dict):
            self.properties(trail + ["transform"], "ks", layer["ks"])
        self.shapes(trail, layer.get("shapes") or [])

    def shapes(self, trail, items):
        for index, item in enumerate(items if isinstance(items, list) else []):
            if not isinstance(item, dict):
                continue
            here = label(trail, item, index)
            kind = item.get("ty")
            if kind not in SHAPES:
                self.add(here, "%s; use paths, rectangles, ellipses, fills, strokes and trim paths"
                         % OTHER_SHAPES.get(kind, "shape type %s" % kind))
                continue
            if kind == "gr":
                self.shapes(here, item.get("it") or [])
                continue
            if kind == "rc":
                size = item.get("s", {}).get("k") if isinstance(item.get("s"), dict) else None
                if (isinstance(size, list) and len(size) >= 2 and all(is_number(v) for v in size[:2])
                        and size[0] >= SIZE[0] and size[1] >= SIZE[1]):
                    self.add(here, "a rectangle as large as the composition; the background stays transparent")
            self.properties(here, kind, item)

    def properties(self, trail, owner, container):
        """Checks every property of a layer transform (ks) or of a shape, but for the
        color of a fill or stroke, which color() checks."""
        for key, value in container.items():
            if key == "c" and owner in ("fl", "st"):
                continue
            turns = (key == "r" and owner in ("ks", "tr")) or (key == "o" and owner == "tm")
            self.property(trail + [key], value, turns)

    def property(self, trail, value, turns):
        """Walks a property and what it holds, such as the x and y of a split position:
        expressions, slot references and the keyframes of an animated property."""
        if isinstance(value, list):
            for item in value:
                self.property(trail, item, turns)
            return
        if not isinstance(value, dict):
            return
        if isinstance(value.get("x"), str):
            self.add(trail, "an expression; not allowed")
        if "sid" in value:
            self.add(trail, "a slot reference (sid); write the literal value")
        frames = keyframes(value)
        if frames is not None:
            self.still(trail, frames, turns)
        elif "k" not in value:
            for key, inner in value.items():
                self.property(trail + [key] if isinstance(inner, dict) else trail, inner, turns)

    def still(self, trail, frames, turns):
        times = [frame.get("t") for frame in frames]
        if not all(is_number(t) for t in times):
            self.add(trail, "a keyframe without a time")
            return
        if any(later <= earlier for earlier, later in zip(times, times[1:])):
            self.add(trail, "keyframes are not in ascending order")
        if times[0] < 0 or (self.last and times[-1] > self.last):
            self.add(trail, "keyframes from frame %s to %s, outside the composition (0 to %s)"
                     % (number(times[0]), number(times[-1]), number(self.last)))
        first = frames[0].get("s")
        last = frames[-1].get("s")
        if last is None and len(frames) > 1:
            last = frames[-2].get("e")
        if first is None or last is None:
            self.add(trail, "a keyframe without a value")
        elif not close(first, last, turns):
            self.add(trail, "ends on %s at frame %s but starts with %s; frame 0 is the still, so it ends where it starts"
                     % (json.dumps(last), number(times[-1]), json.dumps(first)))

    def color(self, trail, item):
        prop = item.get("c")
        if isinstance(prop, dict) and "sid" in prop:
            self.add(trail, "a slot reference (sid); write the literal value")
        if isinstance(prop, dict) and isinstance(prop.get("x"), str):
            self.add(trail, "an expression; not allowed")
        frames = keyframes(prop)
        if frames is not None:
            self.still(trail + ["color"], frames, False)
        for value in color_values(prop):
            try:
                self.used.add(self.tokens.token(self.mode, channels(value), item.get("nm")))
            except Finding as finding:
                self.add(trail, str(finding))


def main(argv):
    path, play, tokens_path, mode = parse_args(argv)
    try:
        document = load(path)
        tokens = Tokens(tokens_path)
        tokens.mode(mode)
    except Finding as finding:
        print("%s: %s" % (NAME, finding))
        return 1
    check = Check(document, play, tokens, mode)
    findings = check.run()
    for finding in findings:
        print(finding)
    if findings:
        return 1
    frames = document["op"]
    print("valid: %d layers, %s frames at %d fps (%s s, %s), colors: %s"
          % (len(document["layers"]), number(frames), FRAME_RATE, number(frames / float(FRAME_RATE)), play,
             ", ".join(sorted(check.used)) or "none"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
