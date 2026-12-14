#!/usr/bin/env python3
# Extracts the design tokens from a saved .pen file into tokens.json:
#
#   version     1
#   modes       the values of the "mode" theme axis, such as light and dark
#   colors      per mode, every color variable
#   spacing     every number variable named --space-<name>
#   radius      every number variable named --radius-<name>
#   font_sizes  every number variable named --font-size-<name>
#   fonts       heading (--font-primary) and body (--font-secondary): the family and
#               the weights its text nodes use
#
# Usage: scripts/pen-tokens.py <file.pen> [--write <tokens.json> | --hash]
#        scripts/pen-tokens.py --hash-file <tokens.json>
#
# Prints the tokens as JSON indented by two spaces, or with --write writes them to
# the file only when it holds something else, and prints `wrote <TAB> path` or
# `skipped <TAB> path <TAB> unchanged`. Reruns on the same file give the same bytes:
# colors are sorted by name, the number groups by value and then name, weights
# ascending.
#
# --hash prints the hash of the design file's tokens instead of the tokens, and
# --hash-file the hash of a tokens.json: the SHA-256 hex digest, 64 characters, of
# the tokens as canonical JSON, with sorted keys, no whitespace and a whole number
# written without a fraction. A design file and the tokens.json written from it
# give the same hash, whatever the file's formatting. implement-screen records the
# hash of the tokens.json it writes the theme from as theme.last_synced in
# .widgettino/design-map.yaml, and scripts/sync-status.py compares it with the
# design file's.
#
# Rules:
#   - token names drop the leading -- and the group prefix: --primary-foreground is
#     colors.<mode>.primary-foreground, --space-xs is spacing.xs
#   - a color takes the value whose theme names the mode, else its value without a
#     theme; it is written as uppercase #RRGGBB, or #RRGGBBAA when not opaque
#   - a number or a string takes the value for the first mode
#   - a value "$<name>" refers to another variable and resolves to its value
#   - a font's weights come from every text node, component descendant override and
#     replaced descendant whose family resolves to the font's family, bound to the
#     variable or not; a node without fontWeight uses 400, and CSS names such as
#     normal and bold count as their numbers. When one family fills both variables,
#     both fonts list the weights of both
#   - other variables are left out
#
# The file is only read; Pen.app writes it. Exits 1 with one finding per line when
# the file is not JSON, has no "mode" theme axis, lacks the string variable
# --font-primary or --font-secondary, or holds an alias, color or weight it cannot
# resolve, or when --hash-file names a file that is not a JSON object, and 2 for
# usage errors and a missing file.
import hashlib
import json
import os
import re
import subprocess
import sys

NAME = "pen-tokens.py"
HERE = os.path.dirname(os.path.abspath(__file__))
NUMBER_GROUPS = (("spacing", "--space-"), ("radius", "--radius-"), ("font_sizes", "--font-size-"))
FONTS = (("heading", "--font-primary"), ("body", "--font-secondary"))
WEIGHT_NAMES = {
    "thin": 100, "hairline": 100, "extralight": 200, "ultralight": 200, "light": 300,
    "normal": 400, "regular": 400, "medium": 500, "semibold": 600, "demibold": 600,
    "bold": 700, "extrabold": 800, "ultrabold": 800, "black": 900, "heavy": 900,
}
HEX = re.compile(r"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$")


class Finding(Exception):
    pass


def usage():
    sys.stderr.write("Usage: %s <file.pen> [--write <tokens.json> | --hash]\n       %s --hash-file <tokens.json>\n"
                     % (NAME, NAME))
    sys.exit(2)


def parse_args(argv):
    """(path, mode, the file to write): mode is print, write, hash or hash-file."""
    path = None
    mode = None
    write = None
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg in ("--write", "--hash-file") and mode is None:
            if not args:
                usage()
            mode = arg[2:]
            if mode == "write":
                write = args.pop(0)
            else:
                if path is not None:
                    usage()
                path = args.pop(0)
        elif arg == "--hash" and mode is None:
            mode = "hash"
        elif arg.startswith("-") or path is not None:
            usage()
        else:
            path = arg
    if path is None or not os.path.isfile(path):
        usage()
    return path, mode or "print", write


def canonical(value):
    """The value with every whole number as an int, so 16 and 16.0 hash alike."""
    if isinstance(value, dict):
        return dict((key, canonical(item)) for key, item in value.items())
    if isinstance(value, list):
        return [canonical(item) for item in value]
    if isinstance(value, float) and value.is_integer():
        return int(value)
    return value


def tokens_hash(tokens):
    """The SHA-256 of the tokens as canonical JSON."""
    text = json.dumps(canonical(tokens), sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def token_name(name, prefix="--"):
    return name[len(prefix):] if name.startswith(prefix) else name


class Variables:
    def __init__(self, variables, modes):
        self.variables = variables
        self.modes = modes

    def raw(self, name, mode):
        value = self.variables[name].get("value")
        if not isinstance(value, list):
            return value
        unthemed = None
        for entry in value:
            theme = entry.get("theme") or {}
            if theme.get("mode") == mode:
                return entry.get("value")
            if not theme and unthemed is None:
                unthemed = entry
        if unthemed is None and value:
            unthemed = value[0]
        return unthemed.get("value") if unthemed else None

    def resolve(self, name, mode, seen=()):
        value = self.raw(name, mode)
        if isinstance(value, str) and value.startswith("$"):
            target = value[1:]
            if target == name or target in seen:
                raise Finding("variable %s refers to itself through %s" % (target, name))
            if target not in self.variables:
                raise Finding("variable %s refers to %s, which does not exist" % (name, target))
            return self.resolve(target, mode, seen + (name,))
        return value

    def first(self, name):
        return self.resolve(name, self.modes[0])

    def bound(self, value):
        """The value of a property that may be bound to a variable."""
        if isinstance(value, str) and value.startswith("$") and value[1:] in self.variables:
            return self.first(value[1:])
        return value


def color(name, mode, value):
    if not isinstance(value, str) or not HEX.match(value):
        raise Finding("variable %s has %s in mode %s, which is not a #RGB, #RRGGBB or #RRGGBBAA color"
                      % (name, json.dumps(value), mode))
    digits = value[1:].upper()
    if len(digits) == 3:
        digits = "".join(c * 2 for c in digits)
    if len(digits) == 8 and digits.endswith("FF"):
        digits = digits[:6]
    return "#" + digits


def weight(node_id, value):
    if value is None:
        return 400
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return int(value)
    text = str(value).strip().lower().replace("-", "").replace(" ", "")
    if text.isdigit():
        return int(text)
    if text in WEIGHT_NAMES:
        return WEIGHT_NAMES[text]
    raise Finding("node %s has the font weight %s" % (node_id, json.dumps(value)))


def index_nodes(children):
    nodes = {}
    stack = list(children)
    while stack:
        node = stack.pop()
        if not isinstance(node, dict):
            continue
        if "id" in node:
            nodes[node["id"]] = node
        stack.extend(node.get("children") or [])
    return nodes


def find_by_name(node, name):
    stack = [node]
    while stack:
        current = stack.pop()
        if current.get("name") == name:
            return current
        stack.extend(c for c in current.get("children") or [] if isinstance(c, dict))
    return None


def text_styles(children, nodes):
    """Yields (node id, fontFamily, fontWeight) for every text the document draws."""
    stack = list(children)
    while stack:
        node = stack.pop()
        if not isinstance(node, dict):
            continue
        if node.get("type") == "text":
            yield node.get("id"), node.get("fontFamily"), node.get("fontWeight")
        if node.get("type") == "ref":
            component = nodes.get(node.get("ref"))
            overrides = [(component, node)] if component else []
            for key, override in sorted((node.get("descendants") or {}).items()):
                if not isinstance(override, dict):
                    continue
                if "type" in override:
                    stack.append(override)
                    continue
                target = nodes.get(key.split("/")[-1])
                if target is None and component is not None:
                    target = find_by_name(component, key)
                overrides.append((target, override))
            for target, override in overrides:
                if "fontFamily" not in override and "fontWeight" not in override:
                    continue
                if target is not None and target.get("type") != "text":
                    continue
                base = target or {}
                yield (node.get("id"),
                       override.get("fontFamily", base.get("fontFamily")),
                       override.get("fontWeight", base.get("fontWeight")))
        stack.extend(node.get("children") or [])


def tokens(document):
    themes = document.get("themes") or {}
    modes = themes.get("mode")
    if not modes:
        raise Finding('no "mode" theme axis')
    raw = document.get("variables") or {}
    variables = Variables(raw, list(modes))

    colors = {}
    for mode in modes:
        colors[mode] = {}
        for name in sorted(raw):
            if raw[name].get("type") == "color":
                colors[mode][token_name(name)] = color(name, mode, variables.resolve(name, mode))

    result = {"version": 1, "modes": list(modes), "colors": colors}
    for group, prefix in NUMBER_GROUPS:
        values = [(variables.first(name), token_name(name, prefix))
                  for name in raw
                  if raw[name].get("type") == "number" and name.startswith(prefix)]
        result[group] = dict((key, value) for value, key in sorted(values, key=lambda v: (v[0], v[1])))

    families = {}
    for role, name in FONTS:
        if raw.get(name, {}).get("type") != "string":
            raise Finding("no string variable %s" % name)
        families[role] = variables.first(name)

    weights = {}
    for node_id, family, value in text_styles(document.get("children") or [], index_nodes(document.get("children") or [])):
        family = variables.bound(family)
        if family in families.values():
            weights.setdefault(family, set()).add(weight(node_id, variables.bound(value)))

    result["fonts"] = dict((role, {"family": families[role], "weights": sorted(weights.get(families[role], ()))})
                           for role, _ in FONTS)
    return result


def main(argv):
    path, mode, write = parse_args(argv)
    if write is not None and subprocess.call([os.path.join(HERE, "check-project.sh")]):
        return 1
    try:
        with open(path, encoding="utf-8") as handle:
            try:
                document = json.load(handle)
            except ValueError as error:
                raise Finding("%s is not JSON: %s" % (path, error))
        if mode == "hash-file":
            if not isinstance(document, dict):
                raise Finding("%s holds no JSON object" % path)
            print(tokens_hash(document))
            return 0
        result = tokens(document)
    except Finding as finding:
        print("%s: %s" % (NAME, finding))
        return 1
    if mode == "hash":
        print(tokens_hash(result))
        return 0
    output = json.dumps(result, indent=2, ensure_ascii=False) + "\n"

    if write is None:
        sys.stdout.write(output)
        return 0
    try:
        with open(write, encoding="utf-8") as handle:
            current = handle.read()
    except (IOError, OSError):
        current = None
    if current == output:
        print("skipped\t%s\tunchanged" % write)
        return 0
    with open(write, "w", encoding="utf-8") as handle:
        handle.write(output)
    print("wrote\t%s" % write)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
