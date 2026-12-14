#!/usr/bin/env python3
# Lists the places of /widgettino:animate, the states of the design that show an animated
# illustration, and the animations they need, so the command knows what to offer, what
# to draw and what to keep:
#
#   place <TAB> screen.state <TAB> animation <TAB> todo|done <TAB> frame <TAB> illustration <TAB> detail
#   animation <TAB> id <TAB> loop|once <TAB> draw|keep <TAB> detail
#   built <TAB> screen id
#   skip <TAB> screen.state <TAB> reason
#
# Usage: scripts/animation-places.py [project-dir]   (default: the current directory)
#
# A place is an empty or an error state of a screen in .widgettino/design-map.yaml whose
# frame, in the saved design file, holds an instance of the component annotated
# widgettino.component with the id empty_state. Each empty state has its own animation,
# <screen_id>_empty, which loops, and every error state shares the animation error,
# which plays once. An empty or error state without such an instance, or whose component
# has no part named Illustration, is a skip line.
#
# A place line names the node id of the state's frame and the path of the node the still
# replaces: <instance id>/<part id> for the Illustration part of the component, or
# <instance id>/<node id> for a node that already replaced it. Its status is
#   done   its animation is kept and lists the place
#   todo   otherwise
#
# An animation line follows for each animation with a place:
#   keep   animations: in the design map has an entry with the id, and its light and
#          dark files exist and pass scripts/check-animation.py for their mode
#   draw   otherwise; the detail names what is missing or the first finding
#
# A built line follows for each screen with a place whose dart is set in the design
# map, in the map's order: implement has built it, so a still put into one of its frames
# reaches the code through /widgettino:sync.
#
# The files are only read. Exits 1 when the design file is not JSON, and 2 for usage
# errors and a missing project directory, config, design.file, design file, design map
# or .widgettino/tokens.json.
import importlib.util
import json
import os
import re
import sys

NAME = "animation-places.py"
HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = ".widgettino/config.yaml"
DESIGN_MAP = ".widgettino/design-map.yaml"
TOKENS = ".widgettino/tokens.json"
COMPONENT = "empty_state"
PART = "Illustration"
STATES = (("empty", "loop"), ("error", "once"))
SHARED = "error"


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def stop(code, message):
    print("%s: %s" % (NAME, message), file=sys.stderr if code == 2 else sys.stdout)
    sys.exit(code)


def design_file(unquote):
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


def design_map(path, unquote):
    """(screens, animations) of a design map: each screen with its id, states as
    (state, node) pairs and dart, each animation with its id, places, light, dark,
    still and play."""
    screens, animations = [], []
    section = entry = inner = None
    inner_indent = 0
    with open(path, encoding="utf-8") as handle:
        for raw in handle:
            line = raw.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            indent = len(line) - len(line.lstrip())
            text = line.strip()
            if indent == 0:
                section, entry, inner = text.split(":", 1)[0], None, None
                continue
            if section not in ("screens", "animations"):
                continue
            if inner is not None and indent > inner_indent:
                if inner == "states":
                    key, _, value = text.partition(":")
                    if value.strip():
                        entry["states"].append((key.strip(), unquote(value)))
                elif text.startswith("- "):
                    entry["places"].append(unquote(text[2:]))
                continue
            inner = None
            match = re.match(r"^-\s+id:(.*)$", text)
            if match:
                entry = {"id": unquote(match.group(1)), "states": [], "places": []}
                (screens if section == "screens" else animations).append(entry)
                continue
            if text.startswith("- "):
                entry = None
                continue
            if entry is None:
                continue
            key, _, value = text.partition(":")
            key = key.strip()
            if key in ("states", "places") and not value.strip():
                inner, inner_indent = key, indent
            elif key == "places":
                entry["places"] = [unquote(item) for item in value.strip().strip("[]").split(",") if item.strip()]
            else:
                entry[key] = unquote(value)
    return screens, animations


def find(node, test):
    """The first node of the subtree, in document order, that passes the test."""
    stack = [node]
    while stack:
        current = stack.pop(0)
        if not isinstance(current, dict):
            continue
        if current is not node and test(current):
            return current
        stack[0:0] = current.get("children") or []
    return None


def illustration(frame, component):
    """(path of the node the still replaces, None) for a frame that holds an instance of
    the component, else (None, the reason it is no place)."""
    instance = find(frame, lambda n: n.get("type") == "ref" and n.get("ref") == component.get("id"))
    if instance is None:
        return None, "no Empty state instance in its frame"
    part = find(component, lambda n: n.get("name") == PART)
    if part is None:
        return None, "the Empty state component has no part named %s" % PART
    descendants = instance.get("descendants") if isinstance(instance.get("descendants"), dict) else {}
    override = descendants.get(part.get("id"))
    if isinstance(override, dict) and "type" in override and override.get("id"):
        return "%s/%s" % (instance.get("id"), override["id"]), None
    return "%s/%s" % (instance.get("id"), part.get("id")), None


def kept(animation, play, check):
    """(True, detail) when the animation's files pass the check, else (False, why)."""
    tokens = None
    for mode, key in (("light", "light"), ("dark", "dark")):
        path = animation.get(key)
        if not path:
            return False, "its entry in %s names no %s file" % (DESIGN_MAP, key)
        if not os.path.isfile(path):
            return False, "%s does not exist" % path
        try:
            tokens = tokens or check.Tokens(TOKENS)
            findings = check.Check(check.load(path), play, tokens, mode).run()
        except check.Finding as finding:
            findings = [str(finding)]
        if findings:
            return False, "%s fails its check: %s" % (path, findings[0])
    return True, "%s and %s pass the check" % (animation["light"], animation["dark"])


def main(argv):
    if len(argv) > 1 or (argv and argv[0].startswith("-")):
        sys.stderr.write("Usage: %s [project-dir]\n" % NAME)
        return 2
    project = argv[0] if argv else "."
    if not os.path.isdir(project):
        stop(2, "no project directory %s" % project)
    os.chdir(project)

    status = load("design-status")
    pen_file = design_file(status.unquote)
    if not os.path.isfile(pen_file):
        stop(2, "the design file %s does not exist; run /widgettino:init" % pen_file)
    if not os.path.isfile(DESIGN_MAP):
        stop(2, "no %s; run /widgettino:design first" % DESIGN_MAP)
    if not os.path.isfile(TOKENS):
        stop(2, "no %s; run /widgettino:design first" % TOKENS)
    with open(pen_file, encoding="utf-8") as handle:
        try:
            document = json.load(handle)
        except ValueError as error:
            stop(1, "%s is not JSON: %s" % (pen_file, error))
    if not isinstance(document, dict):
        stop(1, "%s is not a pen.dev document" % pen_file)
    design = load("pen-annotations").Document(document)
    check = load("check-animation")
    screens, animations = design_map(DESIGN_MAP, status.unquote)
    entries = dict((animation["id"], animation) for animation in animations)
    components = [e.node for e in design.components if e.get("id") == COMPONENT and e.node.get("reusable") is True]

    places, skips, needed, built = [], [], [], []
    for screen in screens:
        states = dict(screen["states"])
        for state, play in STATES:
            if state not in states:
                continue
            place = "%s.%s" % (screen["id"], state)
            frame = design.ids.get(states[state])
            if frame is None:
                skips.append((place, "its frame %s is not in %s" % (states[state], pen_file)))
                continue
            if not components:
                skips.append((place, "the design has no Empty state component"))
                continue
            path, reason = illustration(frame, components[0])
            if path is None:
                skips.append((place, reason))
                continue
            animation = SHARED if state == SHARED else "%s_%s" % (screen["id"], state)
            places.append((place, animation, states[state], path))
            if (animation, play) not in needed:
                needed.append((animation, play))
            if screen.get("dart") and screen["id"] not in built:
                built.append(screen["id"])

    actions = {}
    for animation, play in needed:
        if animation not in entries:
            actions[animation] = (False, "no entry in %s" % DESIGN_MAP)
        else:
            actions[animation] = kept(entries[animation], play, check)

    for place, animation, frame, path in places:
        if actions[animation][0] and place in entries[animation]["places"]:
            line = ("done", "a place of %s" % animation)
        elif actions[animation][0]:
            line = ("todo", "%s exists; its still is not in this frame yet" % animation)
        else:
            line = ("todo", "no animation yet")
        print("\t".join(["place", place, animation, line[0], frame, path, line[1]]))
    for animation, play in needed:
        keep, detail = actions[animation]
        print("\t".join(["animation", animation, play, "keep" if keep else "draw", detail]))
    for screen_id in built:
        print("\t".join(["built", screen_id]))
    for place, reason in skips:
        print("\t".join(["skip", place, reason]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
