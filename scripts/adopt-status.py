#!/usr/bin/env python3
# Reports what changed in the code since Widgettino last wrote it, where each change was
# made, whether the design side of each component is in step, and how the work splits
# into runs, so the adopt command knows what to adopt and a model never decides it:
#
#   screen <TAB> id <TAB> kind <TAB> detail
#   source <TAB> component <TAB> id <TAB> file <TAB> states
#   source <TAB> theme <TAB> - <TAB> files
#   source <TAB> screen <TAB> id <TAB> files
#   source <TAB> widget <TAB> - <TAB> file
#   component <TAB> id <TAB> kind <TAB> detail
#   run <TAB> number <TAB> items <TAB> units
#
# Usage: scripts/adopt-status.py [--budget <n>] [project-dir]
#        (default: the current directory and a budget of 8 units)
#
# It reads .widgettino/config.yaml, .widgettino/design-map.yaml, the goldens in the working
# tree, the saved design file, which is design.file in the config, and git. The adopt
# command renders the goldens before it runs this script; the script never renders.
#
# Widgettino's commits are the commits of HEAD's history whose subject is exactly
# feat(<feature>): <task>, for any snake_case feature, where the task is data contract,
# theme, navigation, sync theme, adopt theme, screen <id>, sync <id> or adopt <id> for a
# screen of the design map, or component <id> or adopt component <id> for a component of
# it. Newer means earlier in git log --date-order. The baseline of a screen is its newest
# screen, sync or adopt commit.
#
# One screen line per screen of the design map, in the map's order. Its kind is the first
# of these that applies:
#
#   not built       dart or test is empty in the map, or either file is missing
#   no baseline     the screen has no baseline commit, or that commit holds no .png in
#                   test/goldens/<id>/. The detail is the reason
#   states changed  a .png in test/goldens/<id>/ names a state the map does not list, or
#                   a state the map lists has no .png. The detail is +<state> for each
#                   state only the goldens have, by name, then -<state> for each state
#                   only the map has, in the map's order, then the changed states,
#                   comma-separated, all separated by spaces: +saving -error filled,empty
#   changed         a state's .png differs from the one of the same name in the baseline
#                   commit, or that commit has none. The detail is the changed states, in
#                   the map's order, comma-separated
#   unchanged       otherwise
#
# Each golden in the working tree is compared byte for byte with the file in the baseline
# commit, or in Widgettino's newest commit that wrote it when that one is newer, such as the
# sync theme commit that verified the screen again after a token change. Never with the one
# in HEAD, so a golden the developer updated and committed after the baseline still counts
# as changed.
#
# One source line per place the committed code changed. A file changed when it differs
# between HEAD and its base: the commit the line's kind names below, or Widgettino's newest
# commit that wrote the file when that one is newer, so what Widgettino itself wrote later,
# such as the Pages and the router of the navigation task, is no source:
#
#   component  one per component of the map whose dart file changed since its newest
#              component <id> or adopt component <id> commit. The states are the changed
#              states, as <screen>.<state> in the map's order, whose frame in the saved
#              design file holds an instance of the component's pen_node, directly or
#              inside another component's instance, comma-separated, or - for none
#   theme      one line when files in lib/theme/ changed since the newest theme, sync
#              theme or adopt theme commit. The files are comma-separated, by path
#   screen     one per screen with a baseline whose files changed since that baseline.
#              The files are the ones the Bloc profile names for the screen, in this
#              order: the View, which is dart, the Page next to it, the Cubit and the
#              state in application/, and the widget test, which is test; comma-separated
#   widget     one per other file under lib/ that changed since the oldest screen
#              baseline, by path, such as a shared widget that is not a component of the
#              map. A file of any screen whose dart is set is not a widget
#
# A component or the theme without a commit of its own is compared since the oldest screen
# baseline, as a widget is. The oldest screen baseline is the oldest baseline of the screens
# whose line is unchanged, changed or states changed; without one, only the components and
# the theme with a commit of their own can have a line.
#
# One component line per component of the map, in the map's order, for the design side:
#
#   unchanged    the hash of its pen_node in the saved design file, as scripts/pen-hash.py
#                computes it, equals the same hash over the design file in its baseline
#   changed      the hashes differ, or the node is not in the saved design file. The
#                detail is "since <baseline, abbreviated>", or the reason
#   no baseline  there is no baseline commit, or the design file or the node is not in it.
#                The detail is the reason
#
# The design-side baseline of a component is the newer of its newest component <id> or
# adopt component <id> commit and the newest sync commit, because sync carries the design
# into the code as well. The screens and the tokens of the design side are what
# scripts/sync-status.py reports.
#
# The run lines come last: the runs the adopt command proposes. The parts are the theme
# when a theme line is printed, each component whose source line names states, and each
# screen whose kind is changed or states changed, in the map's order. A screen counts units
# for each state it keeps or gains, because verify-screen verifies every state: 2 for a
# state whose frame is edited, which is a state only the goldens have, or a changed state
# of a screen with a source line, and 1 for a state that is only verified. A state only the
# map has counts 0: its frame is deleted. When the screens' units fit the budget, run 1
# holds every part. Otherwise run 1 holds the theme and the components, with 0 units, when
# there are any, and the screens follow in runs of at most the budget, in the map's order;
# a screen above the budget runs alone, and a screen's states are never split. Without a
# changed screen there is no run line: nothing changed that a golden shows. The budget of
# 8 units is measured (docs/adopt/architecture.md, Dec 12, 2026): a run starts at about 70k
# tokens of context and grows by about 16k per unit, and a run of 6 units with a new frame
# peaked at 215k, so 8 units keep a run near the peaks of implement and sync.
#
# The files are only read, and the same inputs give the same lines. Exits 1 with a message
# and no line when the design map does not parse, the design file is not JSON, or a golden
# of a built screen is not a PNG, and 2 for usage errors and a missing project directory,
# config, design.file, design file, design map, git or git repository.
import importlib.util
import json
import os
import posixpath
import re
import subprocess
import sys

NAME = "adopt-status.py"
HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = ".widgettino/config.yaml"
DESIGN_MAP = ".widgettino/design-map.yaml"
GOLDENS = "test/goldens"
THEME = "lib/theme/"
DEFAULT_BUDGET = 8
PNG = b"\x89PNG\r\n\x1a\n"
SUBJECT = re.compile(r"^feat\([a-z][a-z0-9_]*\): (.+)$")


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


status = load("sync-status")
hasher = load("pen-hash")
instances = load("propose-runs").instances


def usage():
    sys.stderr.write("Usage: %s [--budget <n>] [project-dir]\n" % NAME)
    sys.exit(2)


def stop(code, message):
    print("%s: %s" % (NAME, message), file=sys.stderr if code == 2 else sys.stdout)
    sys.exit(code)


def parse_args(argv):
    budget = DEFAULT_BUDGET
    project = None
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg == "--budget":
            if not args or not re.match(r"^[1-9][0-9]*$", args[0]):
                usage()
            budget = int(args.pop(0))
        elif arg.startswith("-") or project is not None:
            usage()
        else:
            project = arg
    return budget, project or "."


def design_file():
    """design.file from the config, read like scripts/sync-status.py reads it."""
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
                if match and status.unquote(match.group(1)):
                    return posixpath.normpath(status.unquote(match.group(1)))
    stop(2, "no design.file in %s" % CONFIG)


def design_map(path):
    """(screens, components) of the design map, each a list of dicts with their paths
    normalized."""
    with open(path, encoding="utf-8") as handle:
        data = status.MapParser(handle.read()).parse()

    def entries(section, keys):
        value = data.get(section, [])
        if value == "":
            return []
        if not isinstance(value, list) or not all(isinstance(e, dict) and isinstance(e.get("id"), str) and e["id"]
                                                  for e in value):
            raise status.MapError("%s is not a list of entries with an id" % section)
        for entry in value:
            for key in keys:
                text = entry.get(key, "")
                if not isinstance(text, str):
                    raise status.MapError("%s of %s is not a value" % (key, entry["id"]))
                entry[key] = posixpath.normpath(text) if text and key != "pen_node" else text
        return value

    screens = entries("screens", ("dart", "test"))
    for screen in screens:
        states = screen.get("states", {})
        if states == "":
            states = {}
        if not isinstance(states, dict) or not all(isinstance(node, str) for node in states.values()):
            raise status.MapError("the states of %s do not map each state to a node id" % screen["id"])
        screen["states"] = states
    components = entries("components", ("pen_node", "dart"))
    return screens, components


class Git:
    """Reads the repository: the commits of HEAD's history, newest first, and the files of
    a commit, by path relative to the project directory."""

    def __init__(self):
        inside = self.run(["rev-parse", "--is-inside-work-tree"])
        if inside is None or inside.strip() != b"true":
            stop(2, "%s is not a git repository" % os.getcwd())
        self.commits = []
        self.trees = {}
        if self.run(["rev-parse", "--verify", "-q", "HEAD"]) is None:
            return
        out = self.run(["log", "--date-order", "--relative", "--no-renames", "--name-only", "-z",
                        "--format=%x01%H%x09%h%x09%s"])
        for chunk in (out or b"").split(b"\x01")[1:]:
            header, _, names = chunk.partition(b"\0")
            full, short, subject = header.decode("utf-8", "replace").split("\t", 2)
            files = set(os.fsdecode(name) for name in names.lstrip(b"\n").split(b"\0") if name)
            self.commits.append((full, short, subject, files))

    @staticmethod
    def run(args, stdin=None):
        """git's output, or None when it fails."""
        try:
            result = subprocess.run(["git"] + args, input=stdin, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        except OSError:
            stop(2, "git is not installed")
        return result.stdout if result.returncode == 0 else None

    def newest(self, tasks):
        """The index of the newest commit whose task is one of the tasks, or None."""
        for index, (_, _, subject, _) in enumerate(self.commits):
            match = SUBJECT.match(subject)
            if match and match.group(1) in tasks:
                return index
        return None

    def short(self, index):
        return self.commits[index][1]

    def tree(self, index, paths):
        """{path: blob id} of the files under the paths in the commit."""
        key = (index, tuple(paths))
        if key not in self.trees:
            out = self.run(["ls-tree", "-r", "-z", self.commits[index][0], "--"] + list(paths)) or b""
            files = {}
            for item in out.split(b"\0"):
                meta, _, path = item.partition(b"\t")
                if meta.split(b" ")[1:2] == [b"blob"]:
                    files[os.fsdecode(path)] = meta.split(b" ")[2].decode()
            self.trees[key] = files
        return self.trees[key]

    def blob(self, blob_id):
        return self.run(["cat-file", "blob", blob_id])

    def hashes(self, paths):
        """{path: blob id} of files in the working tree, byte for byte."""
        if not paths:
            return {}
        out = self.run(["hash-object", "--no-filters", "--stdin-paths"],
                       ("\n".join(os.path.abspath(p) for p in paths) + "\n").encode())
        if out is None:
            stop(2, "git cannot read the goldens")
        return dict(zip(paths, out.decode().split()))


def built(screen):
    dart, test = screen["dart"], screen["test"]
    return bool(dart and test) and os.path.isfile(dart) and os.path.isfile(test)


def goldens(screen_id):
    """{state: path} of the .png files in test/goldens/<id>/."""
    folder = posixpath.join(GOLDENS, screen_id)
    if not os.path.isdir(folder):
        return {}
    return dict((name[:-4], posixpath.join(folder, name)) for name in sorted(os.listdir(folder))
                if name.endswith(".png") and os.path.isfile(posixpath.join(folder, name)))


def screen_files(screen):
    """The files the Bloc profile names for the screen: View, Page, Cubit, state, test."""
    presentation = posixpath.dirname(screen["dart"])
    application = posixpath.join(posixpath.dirname(presentation), "application")
    return [screen["dart"], posixpath.join(presentation, screen["id"] + "_page.dart"),
            posixpath.join(application, screen["id"] + "_cubit.dart"),
            posixpath.join(application, screen["id"] + "_state.dart"), screen["test"]]


class Screen:
    def __init__(self, entry):
        self.id = entry["id"]
        self.states = list(entry["states"])
        self.nodes = entry["states"]
        self.entry = entry
        self.baseline = None
        self.kind = None
        self.detail = ""
        self.added, self.removed, self.changed = [], [], []


def compare(screen, git, pngs, written):
    """Sets the screen's kind and detail from its goldens and its baseline's. written maps
    a path to the index of Widgettino's newest commit that wrote it."""
    tasks = set(task % screen.id for task in ("screen %s", "sync %s", "adopt %s"))
    screen.baseline = git.newest(tasks)
    if screen.baseline is None:
        screen.kind = "no baseline"
        screen.detail = "no feat(<feature>): (screen|sync|adopt) %s commit" % screen.id
        return
    folder = posixpath.join(GOLDENS, screen.id) + "/"
    before = dict((path[len(folder):-4], blob) for path, blob in git.tree(screen.baseline, ("lib", "test")).items()
                  if path.startswith(folder) and path.endswith(".png") and "/" not in path[len(folder):])
    if not before:
        screen.kind = "no baseline"
        screen.detail = "the commit %s holds no goldens in %s" % (git.short(screen.baseline), folder)
        screen.baseline = None
        return
    now = goldens(screen.id)

    def base(state):
        index = written.get(now[state])
        if index is not None and index < screen.baseline:
            return git.tree(index, ("lib", "test")).get(now[state])
        return before.get(state)

    screen.added = sorted(state for state in now if state not in screen.nodes)
    screen.removed = [state for state in screen.states if state not in now]
    screen.changed = [state for state in screen.states if state in now and base(state) != pngs[now[state]]]
    if screen.added or screen.removed:
        screen.kind = "states changed"
        parts = ["+" + s for s in screen.added] + ["-" + s for s in screen.removed]
        screen.detail = " ".join(parts + ([",".join(screen.changed)] if screen.changed else []))
    elif screen.changed:
        screen.kind = "changed"
        screen.detail = ",".join(screen.changed)
    else:
        screen.kind = "unchanged"


class Sources:
    """Which files of the committed code changed since a base."""

    def __init__(self, git, tasks):
        self.git = git
        self.head = git.tree(0, ("lib", "test")) if git.commits else {}
        self.written = {}
        for index, (_, _, subject, files) in enumerate(git.commits):
            match = SUBJECT.match(subject)
            if match and match.group(1) in tasks:
                for path in files:
                    self.written.setdefault(path, index)

    def changed(self, path, base):
        """Whether the file differs between HEAD and the base, or Widgettino's newest
        commit that wrote it when that one is newer."""
        written = self.written.get(path)
        if written is not None and written < base:
            base = written
        return self.git.tree(base, ("lib", "test")).get(path) != self.head.get(path)

    def candidates(self, base, prefix):
        """The files under the prefix in HEAD, in the base, or written by Widgettino."""
        paths = set(self.head) | set(self.git.tree(base, ("lib", "test"))) | set(self.written)
        return sorted(path for path in paths if path.startswith(prefix))


def node_index(document):
    index = {}
    stack = list(document.get("children") or [])
    while stack:
        node = stack.pop()
        if isinstance(node, dict):
            if isinstance(node.get("id"), str):
                index.setdefault(node["id"], node)
            stack.extend(node.get("children") or [])
    return index


def reach(node, index, memo):
    """The node ids of the components whose instances the node's subtree holds, directly or
    inside another component's instance."""
    found = set()
    stack = list(instances(node))
    while stack:
        ref = stack.pop()
        if ref in found or not isinstance(ref, str):
            continue
        found.add(ref)
        if ref not in memo:
            memo[ref] = instances(index[ref]) if ref in index else []
        stack.extend(memo[ref])
    return found


def design_side(component, git, pen_file, document, sync_index, parsed):
    """(kind, detail) of the component's node in the saved design file against its
    design-side baseline."""
    own = git.newest(set(["component " + component["id"], "adopt component " + component["id"]]))
    bases = [index for index in (own, sync_index) if index is not None]
    if not bases:
        return "no baseline", "no feat(<feature>): (component|adopt component) %s or sync commit" % component["id"]
    base = min(bases)
    node = component["pen_node"]
    now, _ = hasher.digest(document.get("children") or [], [node])
    if now is None:
        return "changed", "the node %s is not in %s" % (node, pen_file)
    blob = git.tree(base, (pen_file,)).get(pen_file)
    if blob is None:
        return "no baseline", "%s is not in %s" % (pen_file, git.short(base))
    if blob not in parsed:
        try:
            parsed[blob] = json.loads((git.blob(blob) or b"").decode("utf-8"))
        except ValueError:
            parsed[blob] = None
    before = parsed[blob]
    if not isinstance(before, dict) or not isinstance(before.get("children"), list):
        return "no baseline", "%s in %s is not a pen.dev document" % (pen_file, git.short(base))
    then, _ = hasher.digest(before["children"], [node])
    if then is None:
        return "no baseline", "the node %s is not in %s in %s" % (node, pen_file, git.short(base))
    return ("unchanged", "") if then == now else ("changed", "since %s" % git.short(base))


def runs(screens, parts, has_source, budget):
    """[(items, units)] of the runs that adopt the parts and the screens."""
    touched = []
    for screen in screens:
        if screen.kind not in ("changed", "states changed"):
            continue
        edited = 2 if screen.id in has_source else 1
        units = sum(edited if state in screen.changed else 1 for state in screen.states if state not in screen.removed)
        touched.append(("screen " + screen.id, units + 2 * len(screen.added)))
    if not touched:
        return []
    if sum(units for _, units in touched) <= budget:
        return [(parts + [item for item, _ in touched], sum(units for _, units in touched))]
    result = [(parts, 0)] if parts else []
    current, total = [], 0
    for item, units in touched:
        if current and total + units > budget:
            result.append((current, total))
            current, total = [], 0
        current.append(item)
        total += units
    result.append((current, total))
    return result


def main(argv):
    budget, project = parse_args(argv)
    if not os.path.isdir(project):
        stop(2, "no project directory %s" % project)
    os.chdir(project)

    pen_file = design_file()
    if not os.path.isfile(pen_file):
        stop(2, "the design file %s does not exist; run /widgettino:init" % pen_file)
    if not os.path.isfile(DESIGN_MAP):
        stop(2, "no %s; run /widgettino:design first" % DESIGN_MAP)
    git = Git()
    with open(pen_file, encoding="utf-8") as handle:
        try:
            document = json.load(handle)
        except ValueError as error:
            stop(1, "%s is not JSON: %s" % (pen_file, error))
    if not isinstance(document, dict) or not isinstance(document.get("children"), list):
        stop(1, "%s is not a pen.dev document" % pen_file)
    try:
        entries, components = design_map(DESIGN_MAP)
    except status.MapError as error:
        stop(1, "%s does not parse: %s" % (DESIGN_MAP, error))

    screens = [Screen(entry) for entry in entries]
    paths = []
    for screen in screens:
        if not built(screen.entry):
            screen.kind = "not built"
            continue
        for path in goldens(screen.id).values():
            with open(path, "rb") as handle:
                if handle.read(len(PNG)) != PNG:
                    stop(1, "%s is not a PNG" % path)
            paths.append(path)
    pngs = git.hashes(paths)
    screen_ids = [screen.id for screen in screens]
    component_ids = [component["id"] for component in components]
    tasks = set(["data contract", "theme", "navigation", "sync theme", "adopt theme"])
    tasks.update(task % i for i in screen_ids for task in ("screen %s", "sync %s", "adopt %s"))
    tasks.update(task % i for i in component_ids for task in ("component %s", "adopt component %s"))
    sources = Sources(git, tasks)
    for screen in screens:
        if screen.kind is None:
            compare(screen, git, pngs, sources.written)

    baselines = [screen.baseline for screen in screens if screen.baseline is not None]
    oldest = max(baselines) if baselines else None

    lines = ["screen\t%s\t%s\t%s" % (screen.id, screen.kind, screen.detail) for screen in screens]

    index, memo = node_index(document), {}
    parts = []
    claimed = set(component["dart"] for component in components if component["dart"])
    for screen in screens:
        if screen.entry["dart"]:
            claimed.update(screen_files(screen.entry))
    for component in components:
        if not component["dart"]:
            continue
        own = git.newest(set(["component " + component["id"], "adopt component " + component["id"]]))
        base = own if own is not None else oldest
        if base is None or not sources.changed(component["dart"], base):
            continue
        states = ["%s.%s" % (screen.id, state) for screen in screens for state in screen.changed
                  if screen.nodes[state] in index and component["pen_node"] in reach(index[screen.nodes[state]], index, memo)]
        lines.append("source\tcomponent\t%s\t%s\t%s" % (component["id"], component["dart"], ",".join(states) or "-"))
        if states:
            parts.append("component " + component["id"])

    theme = git.newest(set(["theme", "sync theme", "adopt theme"]))
    theme = theme if theme is not None else oldest
    if theme is not None:
        files = [path for path in sources.candidates(theme, THEME)
                 if path not in claimed and sources.changed(path, theme)]
        if files:
            lines.append("source\ttheme\t-\t%s" % ",".join(files))
            parts.insert(0, "theme")

    has_source = set()
    for screen in screens:
        if screen.baseline is None:
            continue
        files = [path for path in screen_files(screen.entry) if sources.changed(path, screen.baseline)]
        if files:
            lines.append("source\tscreen\t%s\t%s" % (screen.id, ",".join(files)))
            has_source.add(screen.id)

    if oldest is not None:
        for path in sources.candidates(oldest, "lib/"):
            if path not in claimed and not path.startswith(THEME) and sources.changed(path, oldest):
                lines.append("source\twidget\t-\t%s" % path)

    sync_index = git.newest(set(["sync theme"]) | set("sync " + i for i in screen_ids))
    parsed = {}
    for component in components:
        kind, detail = design_side(component, git, pen_file, document, sync_index, parsed)
        lines.append("component\t%s\t%s\t%s" % (component["id"], kind, detail))

    for number, (items, units) in enumerate(runs(screens, parts, has_source, budget), 1):
        lines.append("run\t%d\t%s\t%d" % (number, ", ".join(items), units))
    for line in lines:
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
