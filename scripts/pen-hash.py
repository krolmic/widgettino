#!/usr/bin/env python3
# Computes one stable content hash over one or more node subtrees of a saved .pen file.
# implement-screen records it as a screen's last_synced in .widgettino/design-map.yaml,
# over the screen's state frames in state order, so a later sync can tell whether the
# frames changed since the code was written.
#
# Usage: scripts/pen-hash.py <file.pen> <node_id>...
#
# Prints the SHA-256 hex digest, 64 characters, of the canonical JSON of the subtrees in
# the order given: the same subtrees give the same hash whatever the file's formatting
# or the order of a node's properties, and any other order of the nodes gives another
# hash. The hash ignores:
#   - node ids, every "id" in the subtrees, also in a replaced descendant of an
#     instance, because Pen.app assigns them and a Replace changes them
#   - "placeholder", which design-screen sets while it draws a frame
#   - the position (x, y) of each given node, which only says where the frame sits on
#     the canvas. A position inside a subtree is kept: it places a node in a frame
#     without layout
#   - "fontWeight": "normal" on a text node, which equals no fontWeight. Pen.app 2.0.2
#     writes it into every text without a weight when it saves, so a file drawn with an
#     earlier version would otherwise hash differently after any save. In an instance's
#     descendants override it is kept: there it may replace the component's weight
# Everything else counts, including the "ref" of a component instance and the part ids
# that key its descendants overrides, so an instance of another component hashes
# differently. A component's own subtree is not followed: hash its node to track it.
#
# The file is only read; Pen.app writes it. Exits 1 when the file is not JSON or a node
# is not in it, and 2 for usage errors and a missing file. scripts/sync-status.py
# computes the same hash through digest().
import hashlib
import json
import os
import sys

NAME = "pen-hash.py"
IGNORED = ("id", "placeholder")


def usage():
    sys.stderr.write("Usage: %s <file.pen> <node_id>...\n" % NAME)
    sys.exit(2)


def find(children, node_id):
    stack = list(children)
    while stack:
        node = stack.pop()
        if not isinstance(node, dict):
            continue
        if node.get("id") == node_id:
            return node
        stack.extend(node.get("children") or [])
    return None


def strip(value):
    """The value without the ignored keys and without a text's default weight, through
    nested lists and objects."""
    if isinstance(value, dict):
        default_weight = value.get("type") == "text" and value.get("fontWeight") == "normal"
        return dict((k, strip(v)) for k, v in value.items()
                    if k not in IGNORED and not (default_weight and k == "fontWeight"))
    if isinstance(value, list):
        return [strip(v) for v in value]
    return value


def digest(children, node_ids):
    """(the hash over the subtrees of the nodes, in the order given, None), or
    (None, the first node id that is not under the children)."""
    subtrees = []
    for node_id in node_ids:
        node = find(children, node_id)
        if node is None:
            return None, node_id
        subtree = strip(node)
        subtree.pop("x", None)
        subtree.pop("y", None)
        subtrees.append(subtree)
    canonical = json.dumps(subtrees, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest(), None


def main(argv):
    if len(argv) < 2 or any(a.startswith("-") for a in argv) or not os.path.isfile(argv[0]):
        usage()
    path, node_ids = argv[0], argv[1:]
    with open(path, encoding="utf-8") as handle:
        try:
            document = json.load(handle)
        except ValueError as error:
            print("%s: %s is not JSON: %s" % (NAME, path, error))
            return 1
    children = document.get("children") if isinstance(document, dict) else None
    if not isinstance(children, list):
        print("%s: %s is not a pen.dev document" % (NAME, path))
        return 1
    value, missing = digest(children, node_ids)
    if value is None:
        print("%s: no node %s in %s" % (NAME, missing, path))
        return 1
    print(value)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
