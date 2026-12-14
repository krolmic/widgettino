#!/usr/bin/env python3
# Reports what changed between the saved design and the code built from it, from the
# design file, the design map and the files of the project, so the sync command knows
# what to sync and a model never decides it:
#
#   screen <TAB> id <TAB> kind <TAB> detail
#   unlisted <TAB> screen id <TAB> state <TAB> frame name
#   tokens <TAB> kind
#
# Usage: scripts/sync-status.py [project-dir]   (default: the current directory)
#
# The design file is design.file in .widgettino/config.yaml. One screen line per screen
# of .widgettino/design-map.yaml, in the map's order. Its kind is the first of these
# that applies:
#
#   removed         none of the frames the map lists for the screen is in the design
#                   file, or the map lists none
#   findings        a frame the map lists is not in the design file. The detail names
#                   the frame
#   unchanged       the screen is built, and the hash over its state frames, as
#                   scripts/pen-hash.py computes it, equals last_synced
#   findings        scripts/pen-annotations.py --validate reports a finding about one
#                   of the screen's frames, a node inside one, or the screen's id. The
#                   detail is the first such finding
#   new             the screen is not built. The detail is the map's states,
#                   comma-separated
#   states changed  the screen is built, and the map's states are not the ones of its
#                   goldens. The detail is each state the map adds as +<state>, in the
#                   map's order, then each state only the goldens have as -<state>, by
#                   name, comma-separated
#   redesigned      the screen is built, and its states are the ones of its goldens or
#                   it has no goldens. The detail is `animation <id> added` for each
#                   animation of the map whose places name the screen and which the
#                   screen's dart file does not reference yet, separated by "; ", or
#                   empty
#
# A screen is built when its dart and test are set in the map and both files exist.
# A screen whose dart is empty is new, as is one whose files are gone: implement-screen
# builds both. An unchanged screen stays unchanged whatever the validator finds,
# because nothing of it is to sync. The states a screen was built with are the names
# of the .png files in test/goldens/<id>/, which verify-screen writes one per state.
# A dart file references an animation when it holds the path of its light file, or
# that file's name without .json in quotes, as in AppAnimation('brews_list_empty').
#
# One unlisted line follows per top-level frame the design file annotates as a screen
# and state the map does not list, in document order. Frames and annotations are read
# as scripts/pen-annotations.py reads them, on a page or directly under the document.
#
# The tokens line is last:
#   unrecorded  the map has no theme entry with a last_synced
#   unchanged   the hash of the tokens scripts/pen-tokens.py extracts from the design
#               file, as its --hash prints it, equals theme.last_synced
#   changed     otherwise
# .widgettino/tokens.json is not read: the theme entry records the tokens the theme was
# written from, so a tokens.json that lags the design changes nothing here.
#
# The files are only read, and the same files give the same lines. Exits 1 with a
# message and no line when the design file is not JSON, the design map does not
# parse, or the map records a theme and the design file's tokens cannot be extracted,
# and 2 for usage errors and a missing project directory, config, design.file, design
# file or design map.
import importlib.util
import json
import os
import re
import sys

NAME = "sync-status.py"
HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = ".widgettino/config.yaml"
DESIGN_MAP = ".widgettino/design-map.yaml"
GOLDENS = "test/goldens"
KEY = re.compile(r"^([A-Za-z_][A-Za-z0-9_.-]*):(?:\s+(.*))?$")
NODE_FINDING = re.compile(r"^node ([^\s/]+)")
SCREEN_FINDING = re.compile(r"^screen ([^\s/]+)[ /]")


class MapError(Exception):
    pass


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def stop(code, message):
    print("%s: %s" % (NAME, message), file=sys.stderr if code == 2 else sys.stdout)
    sys.exit(code)


def unquote(value):
    """A YAML scalar without its quotes or its trailing comment."""
    value = value.strip()
    if value[:1] in ("\"", "'"):
        end = value.find(value[0], 1)
        if end > 0:
            return value[1:end]
    return re.sub(r"(^|\s+)#.*$", "", value)


def design_file():
    """design.file from the config, read like scripts/design-status.py reads it."""
    if not os.path.isfile(CONFIG):
        stop(2, "no %s; run /widgettino:init first" % CONFIG)
    in_design = False
    with open(CONFIG, encoding="utf-8") as handle:
        for line in handle:
            line = line.rstrip("\n")
            if re.match(r"^[^ \t#]", line):
                in_design = re.match(r"^design:\s*$", line) is not None
            elif in_design:
                match = re.match(r"^[ \t]+file:(.*)$", line)
                if match and unquote(match.group(1)):
                    return unquote(match.group(1))
    stop(2, "no design.file in %s" % CONFIG)


def scalar(text):
    """The value of a scalar: a list for a flow list, a dict for {}, else a string."""
    text = text.strip()
    if text[:1] in ("\"", "'"):
        return unquote(text)
    text = unquote(text)
    if text == "{}":
        return {}
    if text.startswith("[") and text.endswith("]"):
        return [unquote(item) for item in text[1:-1].split(",") if item.strip()]
    return text


class MapParser:
    """Reads the YAML the design map is written in: block maps and lists by
    indentation, scalars on one line, comments. Anything else is a MapError."""

    def __init__(self, text):
        self.lines = []
        for number, raw in enumerate(text.splitlines(), 1):
            if not raw.strip() or raw.lstrip().startswith("#"):
                continue
            body = raw.lstrip(" ")
            if body.startswith("\t"):
                raise MapError("line %d is indented with a tab" % number)
            self.lines.append((number, len(raw) - len(body), body.rstrip()))
        self.at = 0

    def parse(self):
        if not self.lines:
            return {}
        if self.lines[0][1] != 0 or self.lines[0][2].startswith("- "):
            raise MapError("line %d is not a top-level key" % self.lines[0][0])
        value = self.block(0)
        if self.at < len(self.lines):
            raise MapError("line %d is indented less than the lines above it allow" % self.lines[self.at][0])
        return value

    def peek(self):
        return self.lines[self.at] if self.at < len(self.lines) else None

    def skip_deeper(self, indent):
        """Passes the lines that continue a scalar."""
        while self.peek() and self.peek()[1] > indent:
            self.at += 1

    def block(self, indent):
        return self.items(indent) if self.peek()[2].startswith("- ") else self.mapping(indent)

    def mapping(self, indent, first=None):
        """The map whose keys sit at the indent. `first` is the text after the dash
        when the map is a list item."""
        result = {}
        while True:
            if first is not None:
                number, text, first = self.lines[self.at - 1][0], first, None
            else:
                line = self.peek()
                if line is None or line[1] < indent:
                    return result
                number, line_indent, text = line
                if line_indent > indent:
                    raise MapError("line %d is indented deeper than the key above it" % number)
                if text.startswith("- "):
                    raise MapError("line %d is a list item among keys" % number)
                self.at += 1
            match = KEY.match(text)
            if not match:
                raise MapError("line %d is not a key with a value" % number)
            key, value = match.group(1), (match.group(2) or "").strip()
            if value and not value.startswith("#"):
                result[key] = scalar(value)
                self.skip_deeper(indent)
                continue
            following = self.peek()
            if following and following[1] > indent:
                result[key] = self.block(following[1])
            elif following and following[1] == indent and following[2].startswith("- "):
                result[key] = self.items(indent)
            else:
                result[key] = ""

    def items(self, indent):
        result = []
        while True:
            line = self.peek()
            if line is None or line[1] < indent:
                return result
            number, line_indent, text = line
            if line_indent > indent:
                raise MapError("line %d is indented deeper than the list item above it" % number)
            if not text.startswith("- "):
                return result
            self.at += 1
            rest = text[2:].lstrip()
            if KEY.match(rest):
                result.append(self.mapping(indent + len(text) - len(rest), rest))
            else:
                result.append(scalar(rest))
                self.skip_deeper(indent)


def design_map(path):
    """(screens, animations, theme) of the design map, each screen and animation a
    dict, the theme a dict or None."""
    with open(path, encoding="utf-8") as handle:
        data = MapParser(handle.read()).parse()

    def entries(section):
        value = data.get(section, [])
        if value == "":
            return []
        if not isinstance(value, list) or not all(isinstance(e, dict) and isinstance(e.get("id"), str) and e["id"]
                                                  for e in value):
            raise MapError("%s is not a list of entries with an id" % section)
        return value

    screens = entries("screens")
    for screen in screens:
        states = screen.get("states", {})
        if states == "":
            states = {}
        if not isinstance(states, dict) or not all(isinstance(node, str) for node in states.values()):
            raise MapError("the states of %s do not map each state to a node id" % screen["id"])
        screen["states"] = states
        for key in ("dart", "test", "last_synced"):
            if not isinstance(screen.get(key, ""), str):
                raise MapError("%s of %s is not a value" % (key, screen["id"]))
    animations = entries("animations")
    for animation in animations:
        places = animation.get("places", [])
        if places == "":
            places = []
        if not isinstance(places, list) or not all(isinstance(place, str) for place in places):
            raise MapError("the places of %s are not a list" % animation["id"])
        animation["places"] = places
    theme = data.get("theme")
    if theme in ("", {}):
        theme = None
    if theme is not None and (not isinstance(theme, dict) or not isinstance(theme.get("last_synced", ""), str)):
        raise MapError("theme is not an entry with dart and last_synced")
    return screens, animations, theme


def subtree_ids(node):
    ids = set()
    stack = [node]
    while stack:
        current = stack.pop()
        if isinstance(current, dict):
            ids.add(current.get("id"))
            stack.extend(current.get("children") or [])
    return ids


def first_finding(findings, screen_id, frames):
    """The first of the validator's findings about the screen: about one of its
    frames, a node inside one, or its id."""
    ids = set()
    for frame in frames:
        ids |= subtree_ids(frame)
    for finding in findings:
        node = NODE_FINDING.match(finding)
        screen = SCREEN_FINDING.match(finding)
        if (node and node.group(1) in ids) or (screen and screen.group(1) == screen_id):
            return finding
    return None


def golden_states(screen_id):
    """The states of the screen's goldens, by name, or None without any."""
    folder = os.path.join(GOLDENS, screen_id)
    if not os.path.isdir(folder):
        return None
    states = sorted(name[:-4] for name in os.listdir(folder) if name.endswith(".png"))
    return states or None


def added_animations(screen, animations):
    """The ids of the animations placed on the screen that its dart file does not
    reference yet."""
    with open(screen["dart"], encoding="utf-8", errors="replace") as handle:
        code = handle.read()
    added = []
    for animation in animations:
        if not any(place.split(".")[0] == screen["id"] for place in animation["places"]):
            continue
        light = animation.get("light") if isinstance(animation.get("light"), str) else ""
        name = os.path.basename(light)[:-5] if light.endswith(".json") else animation["id"]
        if (light and light in code) or "'%s'" % name in code or '"%s"' % name in code:
            continue
        added.append(animation["id"])
    return added


def classify(screen, document, design, findings, animations, hasher):
    """(kind, detail) of a screen of the design map."""
    states = screen["states"]
    present = [state for state in states if states[state] in design.ids]
    if not present:
        return "removed", ""
    absent = [state for state in states if state not in present]
    if absent:
        return "findings", "the frame %s of the state %s is not in the design file" % (states[absent[0]], absent[0])
    dart, test = screen.get("dart", ""), screen.get("test", "")
    built = bool(dart and test) and os.path.isfile(dart) and os.path.isfile(test)
    value, _ = hasher.digest(document.get("children") or [], list(states.values()))
    if built and value == screen.get("last_synced", ""):
        return "unchanged", ""
    finding = first_finding(findings, screen["id"], [design.ids[node] for node in states.values()])
    if finding:
        return "findings", finding.replace("\t", " ")
    if not built:
        return "new", ",".join(states)
    goldens = golden_states(screen["id"])
    if goldens is not None and set(goldens) != set(states):
        changes = ["+" + state for state in states if state not in goldens]
        changes += ["-" + state for state in goldens if state not in states]
        return "states changed", ",".join(changes)
    return "redesigned", "; ".join("animation %s added" % a for a in added_animations(screen, animations))


def tokens_kind(theme, document):
    if theme is None or not theme.get("last_synced"):
        return "unrecorded"
    tokens = load("pen-tokens")
    try:
        value = tokens.tokens_hash(tokens.tokens(document))
    except tokens.Finding as finding:
        stop(1, "the tokens of the design file cannot be extracted: %s" % finding)
    return "unchanged" if value == theme["last_synced"] else "changed"


def cell(value):
    if value is None or value == "":
        return "-"
    return str(value).replace("\t", " ").replace("\n", " ")


def main(argv):
    if len(argv) > 1 or (argv and argv[0].startswith("-")):
        sys.stderr.write("Usage: %s [project-dir]\n" % NAME)
        return 2
    project = argv[0] if argv else "."
    if not os.path.isdir(project):
        stop(2, "no project directory %s" % project)
    os.chdir(project)

    pen_file = design_file()
    if not os.path.isfile(pen_file):
        stop(2, "the design file %s does not exist; run /widgettino:init" % pen_file)
    if not os.path.isfile(DESIGN_MAP):
        stop(2, "no %s; run /widgettino:design first" % DESIGN_MAP)
    with open(pen_file, encoding="utf-8") as handle:
        try:
            document = json.load(handle)
        except ValueError as error:
            stop(1, "%s is not JSON: %s" % (pen_file, error))
    if not isinstance(document, dict) or not isinstance(document.get("children"), list):
        stop(1, "%s is not a pen.dev document" % pen_file)
    try:
        screens, animations, theme = design_map(DESIGN_MAP)
    except MapError as error:
        stop(1, "%s does not parse: %s" % (DESIGN_MAP, error))

    annotations = load("pen-annotations")
    design = annotations.Document(document)
    findings = design.findings()
    hasher = load("pen-hash")
    lines = []
    for screen in screens:
        kind, detail = classify(screen, document, design, findings, animations, hasher)
        lines.append("screen\t%s\t%s\t%s" % (screen["id"], kind, detail))

    listed = set((screen["id"], state) for screen in screens for state in screen["states"])
    top = set(id(node) for node in annotations.canvas_nodes(document) if isinstance(node, dict))
    for entry in design.screens:
        if id(entry.node) not in top or entry.node.get("type") != "frame":
            continue
        if (entry.get("id"), entry.get("state")) not in listed:
            lines.append("unlisted\t%s\t%s\t%s" % (cell(entry.get("id")), cell(entry.get("state")), cell(entry.name)))

    lines.append("tokens\t%s" % tokens_kind(theme, document))
    for line in lines:
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
