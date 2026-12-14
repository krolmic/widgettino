#!/usr/bin/env bash
# Tests for scripts/pen-hash.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/pen-hash.py"
DESIGN="$ROOT/scripts/tests/fixtures/pen-hash/design.pen"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# variant <name> <python>: writes design.pen to $TMP/<name>.pen after running the Python
# statements on it as `d`, with node(<id>) returning the node with that id.
variant() {
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
def node(i):
    stack = list(d["children"])
    while stack:
        n = stack.pop()
        if n.get("id") == i:
            return n
        stack.extend(n.get("children") or [])
    raise KeyError(i)
exec(sys.argv[3])
json.dump(d, open(sys.argv[2], "w"), indent=2)
' "$DESIGN" "$TMP/$1.pen" "$2"
}

FILLED="$("$SCRIPT" "$DESIGN" scr10)"
EMPTY="$("$SCRIPT" "$DESIGN" scr20)"
BOTH="$("$SCRIPT" "$DESIGN" scr10 scr20)"

assert_eq "prints a 64-character hex digest" "64" "$(printf '%s' "$FILLED" | grep -cE '^[0-9a-f]{64}$' | sed 's/1/64/')"
assert_status "exits 0 for a node in the file" 0 "$SCRIPT" "$DESIGN" scr10
assert_eq "the same subtree gives the same hash" "$FILLED" "$("$SCRIPT" "$DESIGN" scr10)"
assert_eq "different subtrees give different hashes" "differ" "$([ "$FILLED" != "$EMPTY" ] && echo differ)"

python3 -I -c 'import json, sys; json.dump(json.load(open(sys.argv[1])), open(sys.argv[2], "w"), separators=(",", ":"))' \
  "$DESIGN" "$TMP/minified.pen"
assert_eq "the file's formatting does not change the hash" "$FILLED" "$("$SCRIPT" "$TMP/minified.pen" scr10)"
variant reordered-keys '
n = node("scr12")
items = list(n.items())
n.clear()
n.update(reversed(items))
'
assert_eq "the order of a node's properties does not change the hash" "$FILLED" "$("$SCRIPT" "$TMP/reordered-keys.pen" scr10)"

# Both annotation channels are part of the baseline. A namespace change alone
# must not be hidden by dropping metadata or context from the digest.
variant changed-type 'node("scr10")["metadata"]["type"] = "flutteria.screen"'
assert_eq "a screen annotation changes the hash" "differ" \
  "$([ "$("$SCRIPT" "$TMP/changed-type.pen" scr10)" != "$FILLED" ] && echo differ)"
variant changed-context 'n = node("scr13"); n["context"] = n["context"].replace("widgettino", "flutteria")'
assert_eq "an action context changes the hash" "differ" \
  "$([ "$("$SCRIPT" "$TMP/changed-context.pen" scr10)" != "$FILLED" ] && echo differ)"

variant changed-text 'node("scr12")["content"] = "Tomorrow"'
assert_eq "changed text gives a different hash" "differ" "$([ "$("$SCRIPT" "$TMP/changed-text.pen" scr10)" != "$FILLED" ] && echo differ)"
variant changed-override 'node("scr13")["descendants"]["btn02"]["content"] = "Add a habit"'
assert_eq "a changed instance override gives a different hash" "differ" "$([ "$("$SCRIPT" "$TMP/changed-override.pen" scr10)" != "$FILLED" ] && echo differ)"
variant changed-variable 'node("scr11")["gap"] = "$--space-l"'
assert_eq "a changed variable binding gives a different hash" "differ" "$([ "$("$SCRIPT" "$TMP/changed-variable.pen" scr10)" != "$FILLED" ] && echo differ)"
variant reordered-children 'node("scr11")["children"].reverse()'
assert_eq "reordered children give a different hash" "differ" "$([ "$("$SCRIPT" "$TMP/reordered-children.pen" scr10)" != "$FILLED" ] && echo differ)"
variant other-component 'node("scr13")["ref"] = "btn99"'
assert_eq "an instance of another component gives a different hash" "differ" "$([ "$("$SCRIPT" "$TMP/other-component.pen" scr10)" != "$FILLED" ] && echo differ)"

variant renamed-ids '
node("scr10")["id"] = "new10"
node("scr11")["id"] = "new11"
node("scr12")["id"] = "new12"
'
assert_eq "node ids do not change the hash" "$FILLED" "$("$SCRIPT" "$TMP/renamed-ids.pen" new10)"
variant placeholder 'node("scr10")["placeholder"] = True; node("scr11")["placeholder"] = False'
assert_eq "placeholder does not change the hash" "$FILLED" "$("$SCRIPT" "$TMP/placeholder.pen" scr10)"
variant moved 'node("scr10")["x"] = 1200; node("scr10")["y"] = 50'
assert_eq "the position of the given node on the canvas does not change the hash" "$FILLED" "$("$SCRIPT" "$TMP/moved.pen" scr10)"
variant moved-child 'node("scr12")["x"] = 10; node("scr12")["y"] = 10'
assert_eq "the position of a node inside the subtree does change the hash" "differ" "$([ "$("$SCRIPT" "$TMP/moved-child.pen" scr10)" != "$FILLED" ] && echo differ)"
variant normal-weight 'assert "fontWeight" not in node("scr12"); node("scr12")["fontWeight"] = "normal"'
assert_eq "a text's weight written as normal, as Pen.app 2.0.2 saves a text without one, does not change the hash" "$FILLED" "$("$SCRIPT" "$TMP/normal-weight.pen" scr10)"
variant bold-weight 'node("scr12")["fontWeight"] = "700"'
assert_eq "another weight gives a different hash" "differ" "$([ "$("$SCRIPT" "$TMP/bold-weight.pen" scr10)" != "$FILLED" ] && echo differ)"
variant normal-override 'node("scr13")["descendants"]["btn02"]["fontWeight"] = "normal"'
assert_eq "a normal weight in an instance override gives a different hash" "differ" "$([ "$("$SCRIPT" "$TMP/normal-override.pen" scr10)" != "$FILLED" ] && echo differ)"
variant other-frame-changed 'node("scr21")["content"] = "Nothing here"'
assert_eq "a change outside the subtree does not change the hash" "$FILLED" "$("$SCRIPT" "$TMP/other-frame-changed.pen" scr10)"

assert_eq "several nodes give one hash" "1" "$(printf '%s\n' "$BOTH" | wc -l | tr -d ' ')"
assert_eq "which differs from each node's own hash" "differ" "$([ "$BOTH" != "$FILLED" ] && [ "$BOTH" != "$EMPTY" ] && echo differ)"
assert_eq "and from the hash of the nodes in another order" "differ" "$([ "$("$SCRIPT" "$DESIGN" scr20 scr10)" != "$BOTH" ] && echo differ)"
assert_eq "and changes when any subtree changes" "differ differ" \
  "$([ "$("$SCRIPT" "$TMP/changed-text.pen" scr10 scr20)" != "$BOTH" ] && printf differ) $([ "$("$SCRIPT" "$TMP/other-frame-changed.pen" scr10 scr20)" != "$BOTH" ] && printf differ)"
assert_eq "a nested node can be hashed" "differ" "$([ "$("$SCRIPT" "$DESIGN" scr11)" != "$FILLED" ] && echo differ)"
assert_status "exits 0 for a nested node" 0 "$SCRIPT" "$DESIGN" scr11

assert_eq "names a node that is not in the file" "pen-hash.py: no node scr99 in $DESIGN" "$("$SCRIPT" "$DESIGN" scr10 scr99 2>&1)"
assert_status "exits 1 for a node that is not in the file" 1 "$SCRIPT" "$DESIGN" scr99
printf '{"version": "2.21", "children": [' > "$TMP/broken.pen"
assert_status "exits 1 for a file that is not JSON" 1 "$SCRIPT" "$TMP/broken.pen" scr10
assert_status "exits 2 without a node" 2 "$SCRIPT" "$DESIGN"
assert_status "exits 2 without a file" 2 "$SCRIPT"
assert_status "exits 2 for a missing file" 2 "$SCRIPT" "$TMP/missing.pen" scr10
assert_status "exits 2 for an option" 2 "$SCRIPT" "$DESIGN" --all

finish
