#!/usr/bin/env python3
# Reports how far the design of a Widgettino project has come, from the saved design
# file, the brief and the design map, so the design command knows what to run:
#
#   system <TAB> done|todo <TAB> detail
#   screen <TAB> id <TAB> done|todo <TAB> states <TAB> detail
#   feature <TAB> name
#
# Usage: scripts/design-status.py [project-dir]   (default: the current directory)
#
# The design file is design.file in .widgettino/config.yaml. The screens come from
# scripts/check-brief.sh, in inventory order, each with the states design-screen draws
# for it, comma-separated: loading, empty, filled and error, then the brief's other
# states, when the brief's states name filled or empty; else default, then the
# brief's other states.
#
# The system is done when the design file has variables, a reusable component
# annotated widgettino.component for each of button, text_input, card, app_bar,
# list_tile and empty_state, and .widgettino/tokens.json exists. Its detail counts
# them, or names what is missing.
#
# A screen is done when each of its states has exactly one top-level frame, on a page
# or directly under the document as scripts/pen-annotations.py reads them, annotated
# widgettino.screen with the screen's id and that state, which design-screen keeps
# as it is: named Screen/<id>/<state>, 390x844, clip: true, no placeholder: true,
# annotated through context or metadata, not by its name only, with the brief's
# route; and when .widgettino/design-map.yaml has an entry for the screen with the
# config's design.file as pen_file and states mapping each state to its frame, in
# the order above. Annotations resolve as scripts/pen-annotations.py resolves them.
# The detail counts the frames, or names each frame or entry that is missing or
# differs, separated by "; ".
#
# The feature is the first route segment that every screen's route shares, such as
# habits for /habits, /habits/:id and /habits/new, else the brief's app name, both
# in snake_case. It is the argument of /widgettino:implement <feature>.
#
# The files are only read. The design file is what the last save wrote, which can
# lag what Pen.app holds. Exits 1 with the brief's findings when the brief fails its
# check, or with a message when the design file is not JSON, and 2 for usage errors,
# a missing project directory, config, design.file, brief or design file.
import importlib.util
import json
import os
import re
import subprocess
import sys

NAME = "design-status.py"
HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = ".widgettino/config.yaml"
BRIEF = ".widgettino/brief.md"
TOKENS = ".widgettino/tokens.json"
DESIGN_MAP = ".widgettino/design-map.yaml"
COMPONENTS = ("button", "text_input", "card", "app_bar", "list_tile", "empty_state")
LIST_STATES = ("loading", "empty", "filled", "error")
SCREEN_SIZE = (390, 844)


def load_annotations():
    spec = importlib.util.spec_from_file_location("pen_annotations", os.path.join(HERE, "pen-annotations.py"))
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
    return re.sub(r"\s+#.*$", "", value)


def design_file():
    """design.file from the config, read like scripts/next-command.sh reads it."""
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


def brief_screens():
    """(id, route, states) per screen, from scripts/check-brief.sh."""
    if not os.path.isfile(BRIEF):
        stop(2, "no %s; run /widgettino:brief first" % BRIEF)
    result = subprocess.run([os.path.join(HERE, "check-brief.sh"), BRIEF], capture_output=True, text=True)
    if result.returncode != 0:
        sys.stdout.write(result.stdout)
        sys.stderr.write(result.stderr)
        sys.exit(1 if result.returncode == 1 else 2)
    screens = []
    for line in result.stdout.splitlines():
        fields = line.split("\t")
        if len(fields) >= 3:
            screens.append((fields[0], fields[1], [s for s in fields[2].split(",") if s]))
    return screens


def app_name():
    with open(BRIEF, encoding="utf-8") as handle:
        for line in handle:
            if line.startswith("# "):
                return line[2:].strip()
    return ""


def snake(text):
    return re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")


def drawn_states(states):
    """The states design-screen draws, in its order (its step 2)."""
    if "filled" in states or "empty" in states:
        first = list(LIST_STATES)
    else:
        first = ["default"]
    return first + [s for s in states if s not in first]


def design_map(path):
    """{screen id: (pen_file, [(state, node)])} from the screens of a design map."""
    entries = {}
    if not os.path.isfile(path):
        return None
    section = None
    entry = None
    states_indent = None
    with open(path, encoding="utf-8") as handle:
        for raw in handle:
            line = raw.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            indent = len(line) - len(line.lstrip())
            text = line.strip()
            if indent == 0:
                section = text.split(":", 1)[0]
                entry = None
                states_indent = None
                continue
            if section != "screens":
                continue
            if states_indent is not None and indent > states_indent:
                key, _, value = text.partition(":")
                if entry is not None and value.strip():
                    entry[1].append((key.strip(), unquote(value)))
                continue
            states_indent = None
            match = re.match(r"^-\s+id:(.*)$", text)
            if match:
                entry = [None, []]
                entries.setdefault(unquote(match.group(1)), entry)
                continue
            if text.startswith("- "):
                entry = None
                continue
            key, _, value = text.partition(":")
            if entry is None:
                continue
            if key == "pen_file":
                entry[0] = unquote(value)
            elif key == "states" and not value.strip():
                states_indent = indent
    return {key: (value[0], value[1]) for key, value in entries.items()}


def label(entry):
    return "%s (%s)" % (entry.name or "-", entry.path)


def check_frame(entry, screen_id, route, state):
    found = []
    expected = "Screen/%s/%s" % (screen_id, state)
    if entry.source == "name":
        found.append("%s has no widgettino.screen annotation" % label(entry))
    elif entry.get("route") != route:
        found.append("%s has route %s, not %s" % (label(entry), entry.get("route") or "-", route))
    if entry.name != expected:
        found.append("%s is not named %s" % (label(entry), expected))
    node = entry.node
    if (node.get("width"), node.get("height")) != SCREEN_SIZE:
        found.append("%s is %sx%s, not 390x844" % (label(entry), node.get("width"), node.get("height")))
    if node.get("clip") is not True:
        found.append("%s does not set clip: true" % label(entry))
    if node.get("placeholder") is True:
        found.append("%s keeps placeholder: true" % label(entry))
    return found


def main(argv):
    if len(argv) > 1 or (argv and argv[0].startswith("-")):
        sys.stderr.write("Usage: %s [project-dir]\n" % NAME)
        return 2
    project = argv[0] if argv else "."
    if not os.path.isdir(project):
        stop(2, "no project directory %s" % project)
    os.chdir(project)

    pen_file = design_file()
    screens = brief_screens()
    if not os.path.isfile(pen_file):
        stop(2, "the design file %s does not exist; run /widgettino:init" % pen_file)
    with open(pen_file, encoding="utf-8") as handle:
        try:
            document = json.load(handle)
        except ValueError as error:
            stop(1, "%s is not JSON: %s" % (pen_file, error))
    if not isinstance(document, dict):
        stop(1, "%s is not a pen.dev document" % pen_file)
    annotations = load_annotations()
    design = annotations.Document(document)

    variables = document.get("variables") if isinstance(document.get("variables"), dict) else {}
    components = set(e.get("id") for e in design.components if e.node.get("reusable") is True)
    missing = []
    if not variables:
        missing.append("no variables")
    absent = [c for c in COMPONENTS if c not in components]
    if absent:
        missing.append("no component " + ", ".join(absent))
    if not os.path.isfile(TOKENS):
        missing.append("no " + TOKENS)
    if missing:
        print("system\ttodo\t" + "; ".join(missing))
    else:
        print("system\tdone\t%d variables, %d components, %s" % (len(variables), len(COMPONENTS), TOKENS))

    top = set(id(n) for n in annotations.canvas_nodes(document) if isinstance(n, dict))
    registered = design_map(DESIGN_MAP)
    for screen_id, route, brief_states in screens:
        states = drawn_states(brief_states)
        frames = {}
        for entry in design.screens:
            if id(entry.node) in top and entry.node.get("type") == "frame" and entry.get("id") == screen_id:
                frames.setdefault(entry.get("state"), []).append(entry)
        found = []
        absent = [s for s in states if s not in frames]
        if absent:
            found.append("no frame for " + ", ".join(absent))
        for state in states:
            entries = frames.get(state, [])
            if len(entries) > 1:
                found.append("%d frames for %s: %s" % (len(entries), state, ", ".join(e.path for e in entries)))
            elif entries:
                found.extend(check_frame(entries[0], screen_id, route, state))
        if not found:
            expected = (pen_file, [(s, frames[s][0].path) for s in states])
            if registered is None:
                found.append("no " + DESIGN_MAP)
            elif screen_id not in registered:
                found.append("not in " + DESIGN_MAP)
            elif registered[screen_id] != expected:
                found.append("differs in " + DESIGN_MAP)
        if found:
            print("screen\t%s\ttodo\t%s\t%s" % (screen_id, ",".join(states), "; ".join(found)))
        else:
            print("screen\t%s\tdone\t%s\t%d frames, registered" % (screen_id, ",".join(states), len(states)))

    segments = set(route.strip("/").split("/")[0] for _, route, _ in screens)
    segment = segments.pop() if len(segments) == 1 else ""
    feature = snake(segment) if segment and not segment.startswith(":") else ""
    print("feature\t%s" % (feature or snake(app_name()) or "app"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
