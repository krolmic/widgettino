#!/usr/bin/env python3
# Lists and validates the Widgettino annotations in a saved .pen file.
#
# Usage: scripts/pen-annotations.py <file.pen> [--list | --validate | --text <node_id> | --tree <node_id>]
#
# An annotation is a JSON object whose type is widgettino.screen (id, route, state),
# widgettino.action (action, target, event) or widgettino.component (id, dart). A node's
# annotation is, in this order:
#   1. its context property, when it reads widgettino:<json>. Any other context, such
#      as the tag pen.dev sets on nodes its browser tool imports, is not an
#      annotation, and the content of a node of type "context" is never read
#   2. its metadata, when the metadata's type starts with widgettino.
#   3. for a top-level frame named Screen/<id>/<state>, a widgettino.screen annotation
#      with that id and state and no route
# A top-level node sits directly on the canvas: on a page in a file that Pen.app 2.0
# saves (version 2.26), whose document holds only pages, and directly under the
# document in an earlier file. canvas_nodes() returns them for both.
# Inside a component instance, a descendant override's context or metadata annotates
# <instance id>/<key>, named by the override's name or else the part's, and a replaced
# subtree is read like other nodes, at <instance id>/<node id>.
#
# --list, the default, prints one line per annotation: the screens, then the actions,
# then the components, each in document order, with "-" for a missing value.
#
#   screen <TAB> id <TAB> state <TAB> route <TAB> node <TAB> name <TAB> from
#   action <TAB> screen id/state <TAB> action <TAB> target <TAB> event <TAB> node <TAB> name <TAB> from
#   component <TAB> id <TAB> dart <TAB> node <TAB> name <TAB> from
#
# where from is context, metadata or name, and an action's screen is the screen frame
# it sits in.
#
# --validate prints "valid: <n> screen frames, <n> actions, <n> components", or one
# finding per line and exits 1. It checks that:
#   - a context that starts with widgettino: holds a JSON object, and every annotation
#     has one of the three types
#   - a screen has a snake_case id, a route that starts with / and a snake_case state;
#     its frame is named Screen/<id>/<state>, is 390x844 and sets clip: true; no two
#     frames share an id and a state; the frames of a screen share one route; every
#     screen has a filled or default state. A frame that resolves from its name only
#     is a finding
#   - an action is navigate, back, open_sheet, submit or custom; navigate and
#     open_sheet have a target; a target is a route or a snake_case screen id
#   - a component has a snake_case id and a dart class, is reusable, and no two
#     components share an id. A frame that is not reusable but carries a component's
#     annotation, or repeats a component's name and subtree node by node, is a copy
#     instead of a ref
#   - no node keeps placeholder: true
#   - where a variable exists, no literal value is used: no literal color in a fill,
#     stroke or effect when the document has color variables, no literal fontFamily
#     when it has string variables named --font-*, and no literal gap, padding,
#     cornerRadius or fontSize that a --space-*, --space-*, --radius-* or --font-size-*
#     variable holds. Widths, heights and other numbers are not checked
#
# --text <node_id> prints the sample content of a frame in reading order, which is the
# document order of its nodes, the order of the layouts design-screen draws, and so the
# mock data implement-screen writes. One line per text, and per icon, so the data keeps
# the icons too:
#
#   text <TAB> name path <TAB> content
#   icon <TAB> name path <TAB> icon name
#
# where the name path is the names from the frame's children down to the node, joined by
# " / ". A component instance is read as the component with the instance's descendants
# overrides applied: a property override changes the part, a replacement stands in for it,
# a nested instance takes the overrides keyed <instance id>/<part id>, and an override's
# name renames the part. A node with enabled: false is left out with everything in it.
#
# --tree <node_id> prints the subtree the same way, every node on one line, indented by
# its depth, so implement-screen can build the frame without the pen.dev MCP:
#
#   <type> <name>[ → <component name> (<component id>, <dart class>)] | key=value ... | @<annotation>
#
# with the node's properties other than its id, position on the canvas, children and
# annotation, the ones in PROPERTY_ORDER first, then the rest by name; a string with
# spaces or quotes as a JSON string; the annotation as @screen, @action or @component
# with its values. A frame without layout lays its children out horizontally, pen.dev's
# default. The node id is any node in the file, a frame, a text or a component.
#
# The file is only read; Pen.app writes it. Exits 1 when the file is not JSON or --text
# or --tree names a node that is not in it, and 2 for usage errors and a missing file.
import json
import os
import re
import sys

NAME = "pen-annotations.py"
PREFIX = "widgettino:"
TYPES = ("widgettino.screen", "widgettino.action", "widgettino.component")
ACTIONS = ("navigate", "back", "open_sheet", "submit", "custom")
NEEDS_TARGET = ("navigate", "open_sheet")
STATES = ("filled", "default")
SCREEN_SIZE = (390, 844)
SNAKE = re.compile(r"^[a-z][a-z0-9_]*$")
ROUTE = re.compile(r"^/\S*$")
SCREEN_NAME = re.compile(r"^Screen/([^/]+)/([^/]+)$")
HEX = re.compile(r"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$")
COLOR_KEYS = ("fill", "stroke", "effect")
SIZE_KEYS = (("gap", "--space-"), ("padding", "--space-"), ("cornerRadius", "--radius-"), ("fontSize", "--font-size-"))
MODES = ("--list", "--validate")
NODE_MODES = ("--text", "--tree")
PROPERTY_ORDER = ("layout", "width", "height", "padding", "gap", "justifyContent", "alignItems", "clip",
                  "fill", "stroke", "strokeWidth", "strokeAlignment", "cornerRadius", "opacity",
                  "content", "textGrowth", "fontFamily", "fontSize", "fontWeight", "fontStyle",
                  "textAlign", "lineHeight", "letterSpacing", "icon", "library", "enabled")
PROPERTY_SKIP = ("type", "id", "name", "children", "descendants", "reusable", "metadata", "context", "placeholder")
PLAIN = re.compile(r'^[^\s"|=]+$')


def usage():
    sys.stderr.write("Usage: %s <file.pen> [--list | --validate | --text <node_id> | --tree <node_id>]\n" % NAME)
    sys.exit(2)


def parse_args(argv):
    path = None
    mode = None
    node_id = None
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg in MODES and mode is None:
            mode = arg
        elif arg in NODE_MODES and mode is None:
            if not args or args[0].startswith("-"):
                usage()
            mode, node_id = arg, args.pop(0)
        elif arg.startswith("-") or path is not None:
            usage()
        else:
            path = arg
    if path is None or not os.path.isfile(path):
        usage()
    return path, mode or "--list", node_id


def cell(value):
    if value is None or value == "":
        return "-"
    return str(value).replace("\t", " ").replace("\n", " ")


def number(value):
    return "%d" % value if float(value).is_integer() else "%s" % value


def color_key(value):
    digits = value[1:].upper()
    if len(digits) == 3:
        digits = "".join(c * 2 for c in digits)
    if len(digits) == 8 and digits.endswith("FF"):
        digits = digits[:6]
    return "#" + digits


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def strings(value):
    """Every string in a property value, through nested lists and objects."""
    if isinstance(value, str):
        yield value
    elif isinstance(value, list):
        for item in value:
            for found in strings(item):
                yield found
    elif isinstance(value, dict):
        for item in value.values():
            for found in strings(item):
                yield found


def numbers(value):
    if is_number(value):
        yield value
    elif isinstance(value, list):
        for item in value:
            if is_number(item):
                yield item


def signature(node):
    """A node's type, name and subtree, the parts a copy keeps."""
    if node.get("type") == "ref":
        return ("ref", node.get("ref"))
    return (node.get("type"), node.get("name"),
            tuple(signature(c) for c in node.get("children") or [] if isinstance(c, dict)))


class Variables:
    def __init__(self, variables):
        self.variables = variables if isinstance(variables, dict) else {}

    def values(self, name, seen=()):
        """Every value the variable takes in any theme, with references resolved."""
        raw = self.variables[name].get("value")
        entries = raw if isinstance(raw, list) else [{"value": raw}]
        found = []
        for entry in entries:
            value = entry.get("value") if isinstance(entry, dict) else None
            target = value[1:] if isinstance(value, str) and value.startswith("$") else None
            if target is not None:
                if target in self.variables and target not in seen and target != name:
                    found.extend(self.values(target, seen + (name,)))
            elif value is not None:
                found.append(value)
        return found

    def named(self, kind, prefix=""):
        return sorted(n for n, v in self.variables.items()
                      if isinstance(v, dict) and v.get("type") == kind and n.startswith(prefix))

    def holding(self, kind, prefix, match):
        return [n for n in self.named(kind, prefix) if any(match(v) for v in self.values(n))]


class Entry:
    def __init__(self, path, name, node, value, source, screen):
        self.path = path
        self.name = name
        self.node = node
        self.value = value
        self.source = source
        self.screen = screen

    def label(self):
        return node_label(self.path, self.name)

    def get(self, key):
        return self.value.get(key)


def node_label(path, name):
    return "node %s (%s)" % (path, name) if name else "node %s" % path


def canvas_nodes(document):
    """The top-level nodes of the document: the children of its pages, in page order,
    and the children of the document that are no pages."""
    nodes = []
    for node in document.get("children") or []:
        if isinstance(node, dict) and node.get("type") == "page":
            nodes.extend(node.get("children") or [])
        else:
            nodes.append(node)
    return nodes


class Document:
    def __init__(self, document):
        children = canvas_nodes(document)
        self.variables = Variables(document.get("variables"))
        self.ids = {}
        stack = list(children)
        while stack:
            node = stack.pop()
            if isinstance(node, dict):
                self.ids.setdefault(node.get("id"), node)
                stack.extend(node.get("children") or [])
        self.screens = []
        self.actions = []
        self.components = []
        self.unknown = []
        self.visited = []
        self.problems = []
        self.visit(children, "", None, True)

    def visit(self, nodes, prefix, screen, top):
        for node in nodes:
            if not isinstance(node, dict):
                continue
            path = prefix + str(node.get("id"))
            inner = self.read(path, node.get("name"), node, screen, top, False)
            if node.get("type") == "ref":
                descendants = node.get("descendants")
                for key, override in (descendants.items() if isinstance(descendants, dict) else ()):
                    if not isinstance(override, dict):
                        continue
                    if "type" in override:
                        self.visit([override], path + "/", inner, False)
                    else:
                        target = self.ids.get(key.split("/")[-1])
                        name = override.get("name") or (target.get("name") if target is not None else key)
                        self.read(path + "/" + key, name, override, inner, False, True)
            self.visit(node.get("children") or [], prefix, inner, False)

    def read(self, path, name, node, screen, top, override):
        """Records the node and returns the screen its descendants sit in."""
        self.visited.append((path, name, node, override))
        value, source = None, None
        context = node.get("context")
        if isinstance(context, str) and context.startswith(PREFIX):
            try:
                value = json.loads(context[len(PREFIX):])
            except ValueError:
                value = None
            if isinstance(value, dict):
                source = "context"
            else:
                value = None
                self.problems.append("%s: context starts with widgettino: but holds no JSON object" % node_label(path, name))
        metadata = node.get("metadata")
        if source is None and isinstance(metadata, dict) and str(metadata.get("type", "")).startswith("widgettino."):
            value, source = metadata, "metadata"
        if source is None and top and node.get("type") == "frame":
            match = SCREEN_NAME.match(name or "")
            if match:
                value = {"type": "widgettino.screen", "id": match.group(1), "state": match.group(2)}
                source = "name"
        if source is None:
            return screen
        entry = Entry(path, name, node, value, source, screen)
        kind = value.get("type")
        if kind == "widgettino.screen":
            self.screens.append(entry)
            return entry
        if kind == "widgettino.action":
            self.actions.append(entry)
        elif kind == "widgettino.component":
            self.components.append(entry)
        else:
            self.unknown.append(entry)
        return screen

    def annotation(self, node):
        """(value, source) of a node's own annotation, as read() resolves it, else (None, None)."""
        context = node.get("context")
        if isinstance(context, str) and context.startswith(PREFIX):
            try:
                value = json.loads(context[len(PREFIX):])
            except ValueError:
                value = None
            if isinstance(value, dict):
                return value, "context"
        metadata = node.get("metadata")
        if isinstance(metadata, dict) and str(metadata.get("type", "")).startswith("widgettino."):
            return metadata, "metadata"
        return None, None

    def rendered(self, node_id):
        """(depth, node, component) for every node of the subtree, in reading order."""
        return list(self.render(self.ids[node_id], {}, 0))

    def render(self, node, overrides, depth):
        if node.get("enabled") is False:
            yield depth, node, None
            return
        if node.get("type") == "ref":
            component = self.ids.get(node.get("ref"))
            scope = {}
            descendants = node.get("descendants")
            for key, override in (descendants.items() if isinstance(descendants, dict) else ()):
                if isinstance(override, dict):
                    scope[key] = dict(override)
            for key, override in overrides.items():
                merged = dict(scope.get(key) or {})
                merged.update(override)
                scope[key] = merged
            yield depth, node, component
            if component is not None:
                for child in component.get("children") or []:
                    for line in self.render_part(child, scope, depth + 1):
                        yield line
            return
        yield depth, node, None
        for child in node.get("children") or []:
            if isinstance(child, dict):
                for line in self.render(child, {}, depth + 1):
                    yield line

    def render_part(self, part, scope, depth):
        if not isinstance(part, dict):
            return
        key = str(part.get("id"))
        override = scope.get(key)
        if override is not None and "type" in override:
            for line in self.render(override, {}, depth):
                yield line
            return
        merged = dict(part)
        if override:
            merged.update(override)
        if merged.get("type") == "ref":
            inner = dict((k[len(key) + 1:], v) for k, v in scope.items() if k.startswith(key + "/"))
            for line in self.render(merged, inner, depth):
                yield line
            return
        if merged.get("enabled") is False:
            yield depth, merged, None
            return
        yield depth, merged, None
        for child in merged.get("children") or []:
            for line in self.render_part(child, scope, depth + 1):
                yield line

    def text_lines(self, node_id):
        names = []
        for depth, node, _ in self.rendered(node_id):
            if node.get("enabled") is False:
                continue
            del names[depth:]
            names.append(cell(node.get("name")))
            kind = node.get("type")
            if kind in ("text", "icon"):
                path = " / ".join(names[1:]) if depth else names[0]
                yield "%s\t%s\t%s" % (kind, path, cell(node.get("content") if kind == "text" else node.get("icon")))

    def tree_lines(self, node_id):
        for depth, node, component in self.rendered(node_id):
            head = "%s%s %s" % ("  " * depth, node.get("type"), cell(node.get("name")))
            if component is not None:
                value, _ = self.annotation(component)
                head += " \u2192 %s" % cell(component.get("name"))
                if value and value.get("type") == "widgettino.component":
                    head += " (%s, %s)" % (cell(value.get("id")), cell(value.get("dart")))
            parts = [head]
            props = properties(node, depth == 0)
            if props:
                parts.append(props)
            value, _ = self.annotation(node)
            if value:
                parts.append(annotation_text(value))
            yield " | ".join(parts)

    def lines(self):
        for e in self.screens:
            yield "\t".join(["screen"] + [cell(v) for v in (e.get("id"), e.get("state"), e.get("route"), e.path, e.name, e.source)])
        for e in self.actions:
            where = "%s/%s" % (e.screen.get("id"), e.screen.get("state")) if e.screen else None
            yield "\t".join(["action"] + [cell(v) for v in (where, e.get("action"), e.get("target"), e.get("event"), e.path, e.name, e.source)])
        for e in self.components:
            yield "\t".join(["component"] + [cell(v) for v in (e.get("id"), e.get("dart"), e.path, e.name, e.source)])

    def findings(self):
        found = list(self.problems)
        add = found.append

        for e in self.unknown:
            if e.get("type") in (None, ""):
                add("%s: annotation has no type" % e.label())
            else:
                add('%s: unknown annotation type "%s"; use %s' % (e.label(), e.get("type"), ", ".join(TYPES[:-1]) + " or " + TYPES[-1]))

        for e in self.screens:
            if e.source == "name":
                add("%s: no widgettino.screen annotation; it resolves from its name only" % e.label())
            else:
                screen_id, route, state = e.get("id"), e.get("route"), e.get("state")
                if not screen_id:
                    add("%s: screen annotation has no id" % e.label())
                elif not SNAKE.match(str(screen_id)):
                    add('%s: screen id "%s" is not snake_case' % (e.label(), screen_id))
                if not route:
                    add("%s: screen annotation has no route" % e.label())
                elif not ROUTE.match(str(route)):
                    add('%s: route "%s" does not start with /' % (e.label(), route))
                if not state:
                    add("%s: screen annotation has no state" % e.label())
                elif not SNAKE.match(str(state)):
                    add('%s: state "%s" is not snake_case' % (e.label(), state))
                expected = "Screen/%s/%s" % (screen_id, state)
                if screen_id and state and e.name != expected:
                    add('%s: the frame is named "%s", not "%s"' % (e.label(), cell(e.name), expected))
            size = (e.node.get("width"), e.node.get("height"))
            if not all(is_number(v) for v in size) or size != SCREEN_SIZE:
                add("%s: the screen frame is %sx%s, not %dx%d" % ((e.label(),) + tuple(cell(v) for v in size) + SCREEN_SIZE))
            if e.node.get("clip") is not True:
                add("%s: the screen frame does not set clip: true" % e.label())

        for e in self.actions:
            action, target = e.get("action"), e.get("target")
            if not action:
                add("%s: action annotation has no action" % e.label())
            elif action not in ACTIONS:
                add('%s: action "%s" is not one of %s' % (e.label(), action, ", ".join(ACTIONS)))
            if target in (None, ""):
                if action in NEEDS_TARGET:
                    add("%s: %s action has no target" % (e.label(), action))
            elif not isinstance(target, str) or not (ROUTE.match(target) or SNAKE.match(target)):
                add('%s: target "%s" is neither a route nor a snake_case screen id' % (e.label(), target))

        definitions = {}
        for e in self.components:
            component_id = e.get("id")
            if not component_id:
                add("%s: component annotation has no id" % e.label())
            elif not SNAKE.match(str(component_id)):
                add('%s: component id "%s" is not snake_case' % (e.label(), component_id))
            if not e.get("dart"):
                add("%s: component annotation has no dart class" % e.label())
            if e.node.get("reusable") is True:
                definitions.setdefault(component_id, []).append(e)
        copies = set()
        for e in self.components:
            if e.node.get("reusable") is not True:
                copies.add(e.path)
                original = definitions.get(e.get("id"))
                add("%s: carries the annotation of component %s but is not reusable: a copy of %s instead of a ref"
                    % (e.label(), e.get("id"), original[0].path if original else "it"))

        components = {}
        for path, name, node, override in self.visited:
            if not override and node.get("reusable") is True and node.get("name"):
                components.setdefault(signature(node), (path, name))
        for path, name, node, override in self.visited:
            if override or node.get("type") != "frame" or node.get("reusable") is True or path in copies:
                continue
            original = components.get(signature(node))
            if original:
                add("%s: repeats component %s (%s) node by node: a copy instead of a ref"
                    % (node_label(path, name), original[1], original[0]))

        for path, name, node, override in self.visited:
            if node.get("placeholder") is True:
                add("%s: placeholder: true is left" % node_label(path, name))

        found.extend(self.literals())

        frames, routes, states = {}, {}, {}
        for e in self.screens:
            screen_id = e.get("id")
            if not screen_id:
                continue
            frames.setdefault((screen_id, e.get("state")), []).append(e.path)
            states.setdefault(screen_id, set()).add(e.get("state"))
            if e.source != "name" and e.get("route"):
                routes.setdefault(screen_id, [])
                if e.get("route") not in routes[screen_id]:
                    routes[screen_id].append(e.get("route"))
        for (screen_id, state), paths in frames.items():
            if len(paths) > 1:
                add("screen %s/%s has more than one frame: %s" % (screen_id, state, ", ".join(paths)))
        for screen_id, values in routes.items():
            if len(values) > 1:
                add("screen %s has more than one route: %s" % (screen_id, ", ".join(sorted(values))))
        for screen_id, values in states.items():
            if not values.intersection(STATES):
                add("screen %s has no filled or default state" % screen_id)
        for component_id, entries in definitions.items():
            if len(entries) > 1:
                add("component %s is defined by more than one node: %s" % (component_id, ", ".join(e.path for e in entries)))

        unique = []
        for finding in found:
            if finding not in unique:
                unique.append(finding)
        return unique

    def literals(self):
        variables = self.variables
        has_colors = bool(variables.named("color"))
        fonts = variables.named("string", "--font")
        for path, name, node, override in self.visited:
            label = node_label(path, name)
            if has_colors:
                for key in COLOR_KEYS:
                    for value in strings(node.get(key)):
                        if not HEX.match(value):
                            continue
                        names = variables.holding("color", "", lambda v: isinstance(v, str) and HEX.match(v) and color_key(v) == color_key(value))
                        advice = "use " + " or ".join("$" + n for n in names) if names else "bind a color variable"
                        yield "%s: literal color %s in %s; %s" % (label, value, key, advice)
            family = node.get("fontFamily")
            if fonts and isinstance(family, str) and not family.startswith("$"):
                names = variables.holding("string", "--font", lambda v: v == family) or fonts
                yield '%s: literal font family "%s"; use %s' % (label, family, " or ".join("$" + n for n in names))
            for key, prefix in SIZE_KEYS:
                for value in numbers(node.get(key)):
                    names = variables.holding("number", prefix, lambda v: is_number(v) and v == value)
                    if names:
                        yield "%s: literal %s %s; use %s" % (label, key, number(value), " or ".join("$" + n for n in names))


def plain(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if is_number(value):
        return number(value)
    if isinstance(value, str):
        return value if PLAIN.match(value) else json.dumps(value, ensure_ascii=False)
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def properties(node, root):
    skip = PROPERTY_SKIP + (("x", "y") if root else ())
    keys = [k for k in PROPERTY_ORDER if k in node and k not in skip]
    keys += sorted(k for k in node if k not in skip and k not in PROPERTY_ORDER)
    return " ".join("%s=%s" % (k, plain(node[k])) for k in keys)


def annotation_text(value):
    kind = str(value.get("type", "")).split(".")[-1]
    if kind == "screen":
        fields = ("id", "route", "state")
    elif kind == "action":
        fields = ("action", "target", "event")
    elif kind == "component":
        fields = ("id", "dart")
    else:
        fields = ()
    return " ".join(["@" + kind] + [cell(value.get(f)) for f in fields])


def main(argv):
    path, mode, node_id = parse_args(argv)
    with open(path, encoding="utf-8") as handle:
        try:
            document = json.load(handle)
        except ValueError as error:
            print("%s: %s is not JSON: %s" % (NAME, path, error))
            return 1
    if not isinstance(document, dict):
        print("%s: %s is not a pen.dev document" % (NAME, path))
        return 1
    design = Document(document)
    if mode == "--list":
        for line in design.lines():
            print(line)
        return 0
    if mode in NODE_MODES:
        if node_id not in design.ids:
            print("%s: no node %s in %s" % (NAME, node_id, path))
            return 1
        for line in (design.text_lines(node_id) if mode == "--text" else design.tree_lines(node_id)):
            print(line)
        return 0
    findings = design.findings()
    for finding in findings:
        print(finding)
    if findings:
        return 1
    print("valid: %d screen frames, %d actions, %d components" % (len(design.screens), len(design.actions), len(design.components)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
