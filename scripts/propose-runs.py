#!/usr/bin/env python3
# Proposes the runs of /widgettino:implement <feature>: the groups of tasks that each fit
# one context window, which the command shows with the data contract on its first run
# and writes as the phases of .widgettino/progress/<feature>.md once the user confirms
# them. One line per run, in order:
#
#   <number> <TAB> <items, comma-separated> <TAB> <states>
#
# Usage: scripts/propose-runs.py <feature> [--states <n>] [--components <n>] [project-dir]
#        (default: the current directory, 4 states, 6 components)
#
# The items are the tasks of the run, named as the progress file names them:
#   - first "data contract", "theme" and "component <id>" for the components of the
#     design file, which is design.file in .widgettino/config.yaml, in document order,
#     except that a component whose subtree holds an instance of another comes after
#     it. The components are split into runs of at most --components, and the first of
#     them joins the data contract and the theme
#   - then "screen <id>" for the screens of .widgettino/design-map.yaml, in its order,
#     each run taking screens while their states stay within --states; a screen with
#     more states than that runs alone. A screen's states are never split
#   - then "navigation", "checks" and "pr", the last run. The checks and the PR are
#     steps of that run, not tasks, because the progress check they start with
#     requires every task to be done
#
# The states column counts the states of the run's screens. The defaults of 4 states
# and 6 components stand until a measured run sets them.
#
# The files are only read. Exits 1 when .widgettino/progress/<feature>.md exists, because
# the runs were confirmed then and are not asked again, or when the design file is not
# JSON, and 2 for usage errors, a feature that is not snake_case, a missing project
# directory, config, design.file, design file or design map.
import importlib.util
import json
import os
import re
import sys

NAME = "propose-runs.py"
HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = ".widgettino/config.yaml"
DESIGN_MAP = ".widgettino/design-map.yaml"
PROGRESS = ".widgettino/progress/%s.md"
DEFAULT_STATES = 4
DEFAULT_COMPONENTS = 6
SNAKE = re.compile(r"^[a-z][a-z0-9_]*$")


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def usage():
    sys.stderr.write("Usage: %s <feature> [--states <n>] [--components <n>] [project-dir]\n" % NAME)
    sys.exit(2)


def stop(code, message):
    print("%s: %s" % (NAME, message), file=sys.stderr if code == 2 else sys.stdout)
    sys.exit(code)


def parse_args(argv):
    feature = None
    project = None
    budgets = {"--states": DEFAULT_STATES, "--components": DEFAULT_COMPONENTS}
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg in budgets:
            if not args or not re.match(r"^[1-9][0-9]*$", args[0]):
                usage()
            budgets[arg] = int(args.pop(0))
        elif arg.startswith("-"):
            usage()
        elif feature is None:
            feature = arg
        elif project is None:
            project = arg
        else:
            usage()
    if feature is None:
        usage()
    return feature, project or ".", budgets["--states"], budgets["--components"]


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


def instances(node):
    """The components the node's subtree holds instances of, through children,
    replaced parts and the overrides of nested instances."""
    found = []
    stack = [node]
    while stack:
        value = stack.pop()
        if isinstance(value, dict):
            if value.get("type") == "ref" and value is not node:
                found.append(value.get("ref"))
            stack.extend(value.get("children") or [])
            descendants = value.get("descendants")
            if isinstance(descendants, dict):
                stack.extend(descendants.values())
        elif isinstance(value, list):
            stack.extend(value)
    return found


def ordered_components(design):
    """(id, node id) per component, in document order, each after the components its
    subtree holds instances of."""
    entries = [e for e in design.components if e.node.get("reusable") is True and e.get("id")]
    by_node = dict((e.path, e) for e in entries)
    ordered = []
    done = set()
    visiting = set()

    def visit(entry):
        if entry.path in done or entry.path in visiting:
            return
        visiting.add(entry.path)
        for ref in instances(entry.node):
            if ref in by_node:
                visit(by_node[ref])
        visiting.discard(entry.path)
        done.add(entry.path)
        ordered.append((entry.get("id"), entry.path))

    for entry in entries:
        visit(entry)
    return ordered


def main(argv):
    feature, project, states_budget, components_budget = parse_args(argv)
    if not SNAKE.match(feature):
        stop(2, "the feature %s is not snake_case" % feature)
    if not os.path.isdir(project):
        stop(2, "no project directory %s" % project)
    os.chdir(project)
    progress = PROGRESS % feature
    if os.path.isfile(progress):
        stop(1, "the runs are confirmed in %s; a rerun resumes there" % progress)

    status = load("design-status")
    pen_file = design_file(status.unquote)
    if not os.path.isfile(pen_file):
        stop(2, "the design file %s does not exist; run /widgettino:init" % pen_file)
    registered = status.design_map(DESIGN_MAP)
    if registered is None:
        stop(2, "no %s; run /widgettino:design first" % DESIGN_MAP)
    with open(pen_file, encoding="utf-8") as handle:
        try:
            document = json.load(handle)
        except ValueError as error:
            stop(1, "%s is not JSON: %s" % (pen_file, error))
    if not isinstance(document, dict):
        stop(1, "%s is not a pen.dev document" % pen_file)
    design = load("pen-annotations").Document(document)

    components = ["component " + cid for cid, _ in ordered_components(design)]
    runs = []
    chunks = [components[i:i + components_budget] for i in range(0, len(components), components_budget)] or [[]]
    runs.append((["data contract", "theme"] + chunks[0], 0))
    for chunk in chunks[1:]:
        runs.append((chunk, 0))

    current, total = [], 0
    for screen_id, (_, states) in registered.items():
        count = len(states)
        if current and total + count > states_budget:
            runs.append((current, total))
            current, total = [], 0
        current.append("screen " + screen_id)
        total += count
    if current:
        runs.append((current, total))

    runs.append((["navigation", "checks", "pr"], 0))
    for number, (items, states) in enumerate(runs, 1):
        print("%d\t%s\t%d" % (number, ", ".join(items), states))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
