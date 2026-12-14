#!/usr/bin/env bash
# Tests for scripts/animation-places.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/animation-places.py"
FIXTURES="$ROOT/scripts/tests/fixtures/animation-places"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# project <name>: copies the fixture project to $TMP/<name> and prints its path.
project() {
  cp -R "$FIXTURES/project" "$TMP/$1"
  printf '%s\n' "$TMP/$1"
}

# edit <file> <python>: runs the Python statements on a JSON file as `d`, with node(<id>)
# returning the node of a design file with that id, and writes the file back.
edit() {
  python3 -I -c '
import json, sys
path = sys.argv[1]
d = json.load(open(path))
def node(i):
    stack = list(d["children"])
    while stack:
        n = stack.pop()
        if n.get("id") == i:
            return n
        stack.extend(n.get("children") or [])
    raise KeyError(i)
exec(sys.argv[2])
json.dump(d, open(path, "w"), indent=2)
' "$1" "$2"
}

# map_edit <dir> <python>: runs the Python statements on the design map's text as `s`.
map_edit() {
  python3 -I -c '
import sys
path = sys.argv[1]
s = open(path).read()
exec(sys.argv[2])
open(path, "w").write(s)
' "$1/.widgettino/design-map.yaml" "$2"
}

# animations <dir> <entry>...: writes the entries as the design map's animations list.
animations() {
  local dir="$1" entries
  shift
  entries="$(printf '%s\n' "$@")"
  ENTRIES="$entries" map_edit "$dir" 'import os; s = s.replace("animations: []", "animations:\n" + os.environ["ENTRIES"])'
}

# line <dir> <prefix>: the output lines that start with the prefix.
line() {
  "$SCRIPT" "$1" | grep "^$2"
}

EMPTY_ENTRY='  - id: brews_list_empty
    places:
      - brews_list.empty
    light: assets/animations/brews_list_empty.json
    dark: assets/animations/brews_list_empty_dark.json
    still: design/animations/brews_list_empty.png
    play: loop'
ERROR_ENTRY='  - id: error
    places:
      - brews_list.error
    light: assets/animations/error.json
    dark: assets/animations/error_dark.json
    still: design/animations/error.png
    play: once'
STILL='{"type": "frame", "id": "new01", "name": "Illustration", "width": 200, "height": 200, "fill": {"type": "image", "enabled": True, "url": "animations/brews_list_empty.png", "mode": "contain"}}'

dir="$(project base)"
assert_eq "lists the places in the design map's order, then the animations to draw, then the states that are no place" "$(printf '%s\n' \
  'place	brews_list.empty	brews_list_empty	todo	bl2	bl2e/emp01i	no animation yet' \
  'place	brews_list.error	error	todo	bl4	bl4e/emp01i	no animation yet' \
  'place	beans_list.empty	beans_list_empty	todo	be2	be2e/emp01i	no animation yet' \
  'animation	brews_list_empty	loop	draw	no entry in .widgettino/design-map.yaml' \
  'animation	error	once	draw	no entry in .widgettino/design-map.yaml' \
  'animation	beans_list_empty	loop	draw	no entry in .widgettino/design-map.yaml' \
  'skip	beans_list.error	no Empty state instance in its frame')" "$("$SCRIPT" "$dir")"

# Pen.app 2.0 saves the canvas in pages (version 2.26).
paged="$(project paged)"
edit "$paged/design/app.pen" 'd["version"] = "2.26"; d["children"] = [{"type": "page", "id": "page", "name": "Page 1", "children": d["children"]}]'
assert_eq "reads frames on a page as frames under the document" "$("$SCRIPT" "$dir")" "$("$SCRIPT" "$paged")"
assert_eq "reads the current directory by default" "$("$SCRIPT" "$dir")" "$(cd "$dir" && "$SCRIPT")"
assert_status "exits 0" 0 "$SCRIPT" "$dir"
assert_eq "leaves the project as it was" "" "$(diff -r "$FIXTURES/project" "$dir")"

dir="$(project no-key)"
map_edit "$dir" 's = s.replace("animations: []\n", "")'
assert_eq "a design map without animations has none" "$("$SCRIPT" "$FIXTURES/project")" "$("$SCRIPT" "$dir")"

# Animations that exist are kept.
dir="$(project drawn)"
animations "$dir" "$EMPTY_ENTRY" "$ERROR_ENTRY"
assert_eq "an animation with an entry and files that pass the check is kept, and its places are done" "$(printf '%s\n' \
  'place	brews_list.empty	brews_list_empty	done	bl2	bl2e/emp01i	a place of brews_list_empty' \
  'place	brews_list.error	error	done	bl4	bl4e/emp01i	a place of error' \
  'place	beans_list.empty	beans_list_empty	todo	be2	be2e/emp01i	no animation yet' \
  'animation	brews_list_empty	loop	keep	assets/animations/brews_list_empty.json and assets/animations/brews_list_empty_dark.json pass the check' \
  'animation	error	once	keep	assets/animations/error.json and assets/animations/error_dark.json pass the check' \
  'animation	beans_list_empty	loop	draw	no entry in .widgettino/design-map.yaml' \
  'skip	beans_list.error	no Empty state instance in its frame')" "$("$SCRIPT" "$dir")"

dir="$(project flow)"
animations "$dir" "$(printf '%s\n' "$ERROR_ENTRY" | sed -e '/^    places:$/d' -e 's/^      - brews_list.error$/    places: [brews_list.error]/')"
assert_eq "reads places written as a flow list" \
  'place	brews_list.error	error	done	bl4	bl4e/emp01i	a place of error' "$(line "$dir" 'place	brews_list.error')"

dir="$(project replaced)"
edit "$dir/design/app.pen" "node('bl2e')['descendants']['emp01i'] = $STILL"
assert_eq "a part that a still replaced is named by the new node" \
  'place	brews_list.empty	brews_list_empty	todo	bl2	bl2e/new01	no animation yet' "$(line "$dir" 'place	brews_list.empty')"

# The shared error animation.
dir="$(project second-error)"
animations "$dir" "$ERROR_ENTRY"
edit "$dir/design/app.pen" 'node("be4c")["children"] = [{"type": "ref", "id": "be4e", "ref": "emp01", "name": "Load error message"}]'
assert_eq "every error state shares one animation, and a new place of a kept animation is todo" "$(printf '%s\n' \
  'place	brews_list.error	error	done	bl4	bl4e/emp01i	a place of error' \
  'place	beans_list.error	error	todo	be4	be4e/emp01i	error exists; its still is not in this frame yet' \
  'animation	error	once	keep	assets/animations/error.json and assets/animations/error_dark.json pass the check')" \
  "$("$SCRIPT" "$dir" | grep error)"

# Screens that implement has built.
dir="$(project built)"
map_edit "$dir" 's = s.replace("dart: \"\"", "dart: lib/features/brews/presentation/brews_list_view.dart", 1)'
assert_eq "the places of a built screen are offered like the others, and a built line names the screen" "$(printf '%s\n' \
  'place	brews_list.empty	brews_list_empty	todo	bl2	bl2e/emp01i	no animation yet' \
  'place	brews_list.error	error	todo	bl4	bl4e/emp01i	no animation yet' \
  'place	beans_list.empty	beans_list_empty	todo	be2	be2e/emp01i	no animation yet' \
  'animation	brews_list_empty	loop	draw	no entry in .widgettino/design-map.yaml' \
  'animation	error	once	draw	no entry in .widgettino/design-map.yaml' \
  'animation	beans_list_empty	loop	draw	no entry in .widgettino/design-map.yaml' \
  'built	brews_list' \
  'skip	beans_list.error	no Empty state instance in its frame')" "$("$SCRIPT" "$dir")"
animations "$dir" "$EMPTY_ENTRY" "$ERROR_ENTRY"
assert_eq "a built screen's place with its animation is done, and the built line stays" "$(printf '%s\n' \
  'place	brews_list.empty	brews_list_empty	done	bl2	bl2e/emp01i	a place of brews_list_empty' \
  'place	brews_list.error	error	done	bl4	bl4e/emp01i	a place of error' \
  'built	brews_list')" "$("$SCRIPT" "$dir" | grep -E '^(place	brews_list|built)')"
assert_eq "a project without a built screen has no built line" "" "$("$SCRIPT" "$TMP/base" | grep '^built')"

# Animations whose files do not hold.
dir="$(project no-light)"
animations "$dir" "$EMPTY_ENTRY"
rm "$dir/assets/animations/brews_list_empty.json"
assert_eq "an animation without its light file is drawn" \
  'animation	brews_list_empty	loop	draw	assets/animations/brews_list_empty.json does not exist' "$(line "$dir" 'animation	brews_list_empty')"
assert_eq "its place is todo" \
  'place	brews_list.empty	brews_list_empty	todo	bl2	bl2e/emp01i	no animation yet' "$(line "$dir" 'place	brews_list.empty')"

dir="$(project no-dark)"
animations "$dir" "$EMPTY_ENTRY"
rm "$dir/assets/animations/brews_list_empty_dark.json"
assert_eq "an animation without its dark file is drawn" \
  'animation	brews_list_empty	loop	draw	assets/animations/brews_list_empty_dark.json does not exist' "$(line "$dir" 'animation	brews_list_empty')"

dir="$(project invalid)"
animations "$dir" "$EMPTY_ENTRY"
edit "$dir/assets/animations/brews_list_empty.json" 'd["w"] = 512'
assert_eq "an animation whose light file fails the check is drawn, with the first finding" \
  'animation	brews_list_empty	loop	draw	assets/animations/brews_list_empty.json fails its check: the composition is 512x400, not 400x400' \
  "$(line "$dir" 'animation	brews_list_empty')"

dir="$(project light-as-dark)"
animations "$dir" "$EMPTY_ENTRY"
cp "$dir/assets/animations/brews_list_empty.json" "$dir/assets/animations/brews_list_empty_dark.json"
assert_eq "a dark file is checked against the dark tokens" \
  'animation	brews_list_empty	loop	draw	assets/animations/brews_list_empty_dark.json fails its check: layer "Bean" / group "Body" / stroke "Outline": color #2B1D14 is no dark color token' \
  "$(line "$dir" 'animation	brews_list_empty')"

dir="$(project too-long)"
animations "$dir" "$(printf '%s\n' "$ERROR_ENTRY" | sed 's|animations/error|animations/brews_list_empty|')"
assert_eq "the shared error animation is checked as one that plays once" \
  'animation	error	once	draw	assets/animations/brews_list_empty.json fails its check: an animation that plays once lasts at most 2 seconds; this one lasts 3 (180 frames)' \
  "$(line "$dir" 'animation	error')"

dir="$(project no-dark-key)"
animations "$dir" "$(printf '%s\n' "$EMPTY_ENTRY" | grep -v '    dark:')"
assert_eq "an entry that names no dark file is drawn" \
  'animation	brews_list_empty	loop	draw	its entry in .widgettino/design-map.yaml names no dark file' "$(line "$dir" 'animation	brews_list_empty')"

# States that are no place.
dir="$(project no-component)"
edit "$dir/design/app.pen" 'del node("emp01")["metadata"]'
assert_eq "without an Empty state component no state is a place" "$(printf '%s\n' \
  'skip	brews_list.empty	the design has no Empty state component' \
  'skip	brews_list.error	the design has no Empty state component' \
  'skip	beans_list.empty	the design has no Empty state component' \
  'skip	beans_list.error	the design has no Empty state component')" "$("$SCRIPT" "$dir")"

dir="$(project no-part)"
edit "$dir/design/app.pen" 'node("emp01i")["name"] = "Icon circle"'
assert_eq "a component without an Illustration part gives no place" \
  'skip	brews_list.empty	the Empty state component has no part named Illustration' "$(line "$dir" 'skip	brews_list.empty')"

dir="$(project no-frame)"
map_edit "$dir" 's = s.replace("empty: bl2", "empty: gone1")'
assert_eq "a state whose frame is not in the design file is no place" \
  'skip	brews_list.empty	its frame gone1 is not in design/app.pen' "$(line "$dir" 'skip	brews_list.empty')"

dir="$(project context-component)"
edit "$dir/design/app.pen" 'n = node("emp01"); del n["metadata"]; n["context"] = "widgettino:" + json.dumps({"type": "widgettino.component", "id": "empty_state", "dart": "AppEmptyState"})'
assert_eq "a component annotated through context counts" "$("$SCRIPT" "$FIXTURES/project")" "$("$SCRIPT" "$dir")"

# What the script needs.
mkdir "$TMP/empty"
assert_status "exits 2 without a config" 2 "$SCRIPT" "$TMP/empty"
dir="$(project no-design)"
rm "$dir/design/app.pen"
assert_status "exits 2 without the design file" 2 "$SCRIPT" "$dir"
dir="$(project no-map)"
rm "$dir/.widgettino/design-map.yaml"
assert_status "exits 2 without a design map" 2 "$SCRIPT" "$dir"
assert_eq "names design as the fix" "animation-places.py: no .widgettino/design-map.yaml; run /widgettino:design first" \
  "$("$SCRIPT" "$dir" 2>&1)"
dir="$(project no-tokens)"
rm "$dir/.widgettino/tokens.json"
assert_status "exits 2 without tokens" 2 "$SCRIPT" "$dir"
dir="$(project broken)"
printf '{"version": "2.22", "children": [' > "$dir/design/app.pen"
assert_status "exits 1 for a design file that is not JSON" 1 "$SCRIPT" "$dir"
assert_status "exits 2 for a missing project directory" 2 "$SCRIPT" "$TMP/missing"
assert_status "exits 2 for an option" 2 "$SCRIPT" --json
assert_status "exits 2 for two project directories" 2 "$SCRIPT" "$TMP/base" "$TMP/drawn"

finish
