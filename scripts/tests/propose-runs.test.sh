#!/usr/bin/env bash
# Tests for scripts/propose-runs.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/propose-runs.py"
FIXTURES="$ROOT/scripts/tests/fixtures/propose-runs"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# project <name>: copies the fixture project to $TMP/<name> and prints its path.
project() {
  cp -R "$FIXTURES/project" "$TMP/$1"
  printf '%s\n' "$TMP/$1"
}

# edit <dir> <python>: runs the Python statements on the project's design file as `d`
# and writes it back.
edit() {
  python3 -I -c '
import json, sys
path = sys.argv[1]
d = json.load(open(path))
exec(sys.argv[2])
json.dump(d, open(path, "w"), indent=2)
' "$1/design/app.pen" "$2"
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

FIRST='1	data contract, theme, component button, component empty_state, component text_input, component list_tile, component card, component app_bar	0'
LAST_OF_FOUR='4	navigation, checks, pr	0'

dir="$(project base)"
assert_eq "proposes the demo's four runs with the defaults" "$(printf '%s\n' \
  "$FIRST" \
  '2	screen habits_list	4' \
  '3	screen habit_detail, screen habit_create	4' \
  "$LAST_OF_FOUR")" "$("$SCRIPT" habits "$dir")"
assert_status "exits 0" 0 "$SCRIPT" habits "$dir"
assert_eq "reads the current directory by default" "$("$SCRIPT" habits "$dir")" "$(cd "$dir" && "$SCRIPT" habits)"
assert_eq "leaves the project as it was" "" "$(diff -r "$FIXTURES/project" "$dir")"

# Pen.app 2.0 saves the canvas in pages (version 2.26).
paged="$(project paged)"
edit "$paged" 'd["version"] = "2.26"; d["children"] = [{"type": "page", "id": "page", "name": "Page 1", "children": d["children"]}]'
assert_eq "a design on a page gives the same runs" "$("$SCRIPT" habits "$dir")" "$("$SCRIPT" habits "$paged")"

# A design whose frames hold stills, as animate leaves it.
stills="$(project stills)"
edit "$stills" '
for frame in d["children"]:
    if frame["id"] in ("hl2", "hl4"):
        frame["children"] = [{"type": "ref", "id": frame["id"] + "e", "ref": "emp01", "name": "Empty state", "descendants": {"emp01t": {"type": "frame", "id": "stl01", "name": "Illustration", "width": 200, "height": 200, "fill": {"type": "image", "enabled": True, "url": "animations/habits_list_empty.png", "mode": "contain"}}}}]
'
assert_eq "a design with stills gives the same runs" "$("$SCRIPT" habits "$dir")" "$("$SCRIPT" habits "$stills")"

# The components.
assert_eq "a component comes after the components its subtree holds instances of, else in document order" \
  "component button, component empty_state, component text_input, component list_tile, component card, component app_bar" \
  "$("$SCRIPT" habits "$dir" | head -1 | cut -f2 | sed 's/^data contract, theme, //')"

assert_eq "splits the components past their budget, the first run keeping the data contract and the theme" "$(printf '%s\n' \
  '1	data contract, theme, component button, component empty_state, component text_input, component list_tile	0' \
  '2	component card, component app_bar	0' \
  '3	screen habits_list	4' \
  '4	screen habit_detail, screen habit_create	4' \
  '5	navigation, checks, pr	0')" "$("$SCRIPT" habits --components 4 "$dir")"

assert_eq "one component per run when asked" "$(printf '%s\n' '1	data contract, theme, component button	0' '2	component empty_state	0')" \
  "$("$SCRIPT" habits --components 1 "$dir" | head -2)"

dir="$(project no-components)"
edit "$dir" 'd["children"] = [n for n in d["children"] if n.get("metadata", {}).get("type") != "widgettino.component"]'
assert_eq "without components the first run holds the data contract and the theme" '1	data contract, theme	0' "$("$SCRIPT" habits "$dir" | head -1)"

dir="$(project not-reusable)"
edit "$dir" 'next(n for n in d["children"] if n["id"] == "inp01")["reusable"] = False'
assert_eq "a component annotation on a node that is not reusable is not a component" \
  '1	data contract, theme, component button, component empty_state, component list_tile, component card, component app_bar	0' \
  "$("$SCRIPT" habits "$dir" | head -1)"

dir="$(project cycle)"
edit "$dir" 'next(n for n in d["children"] if n["id"] == "btn01")["children"].append({"type": "ref", "id": "btn01r", "name": "Loop", "ref": "emp01"})'
assert_eq "two components holding instances of each other keep document order" \
  '1	data contract, theme, component button, component empty_state, component text_input, component list_tile, component card, component app_bar	0' \
  "$("$SCRIPT" habits "$dir" | head -1)"

# The screens.
dir="$(project base)"
assert_eq "groups the screens while their states stay within the budget" "$(printf '%s\n' \
  '2	screen habits_list, screen habit_detail, screen habit_create	8' \
  '3	navigation, checks, pr	0')" "$("$SCRIPT" habits --states 8 "$dir" | tail -2)"
assert_eq "a screen with more states than the budget runs alone" "$(printf '%s\n' \
  '2	screen habits_list	4' \
  '3	screen habit_detail	2' \
  '4	screen habit_create	2' \
  '5	navigation, checks, pr	0')" "$("$SCRIPT" habits --states 3 "$dir" | tail -4)"
assert_eq "a screen's states are never split" '2	screen habits_list	4' "$("$SCRIPT" habits --states 1 "$dir" | sed -n 2p)"

dir="$(project reordered)"
map_edit "$dir" '
a = s.index("  - id: habit_detail"); b = s.index("  - id: habit_create"); c = s.index("components:")
s = s[:a] + s[b:c] + s[a:b] + s[c:]
'
assert_eq "the screens follow the order of the design map" "$(printf '%s\n' \
  '2	screen habits_list	4' \
  '3	screen habit_create, screen habit_detail	4')" "$("$SCRIPT" habits "$dir" | sed -n '2,3p')"

dir="$(project five-states)"
map_edit "$dir" 's = s.replace("      error: hl4\n", "      error: hl4\n      offline: hl5\n")'
assert_eq "counts the states of the design map" '2	screen habits_list	5' "$("$SCRIPT" habits "$dir" | sed -n 2p)"

dir="$(project no-screens)"
map_edit "$dir" 's = s[:s.index("screens:")] + "screens: []\ncomponents: []\ndecisions: []\n"'
assert_eq "without screens the runs are the first and the last" "$(printf '%s\n' "$FIRST" '2	navigation, checks, pr	0')" "$("$SCRIPT" habits "$dir")"

# Failures.
dir="$(project confirmed)"
mkdir -p "$dir/.widgettino/progress" && printf '# Progress: habits\n' > "$dir/.widgettino/progress/habits.md"
assert_status "exits 1 when the feature has a progress file" 1 "$SCRIPT" habits "$dir"
assert_eq "and says the runs are confirmed" \
  "propose-runs.py: the runs are confirmed in .widgettino/progress/habits.md; a rerun resumes there" "$("$SCRIPT" habits "$dir")"
assert_status "another feature is still proposed" 0 "$SCRIPT" other "$dir"

dir="$(project not-json)"
printf 'not json' > "$dir/design/app.pen"
assert_status "exits 1 when the design file is not JSON" 1 "$SCRIPT" habits "$dir"

dir="$(project no-config)"
rm "$dir/.widgettino/config.yaml"
assert_status "exits 2 without a config" 2 "$SCRIPT" habits "$dir"

dir="$(project no-design-file-key)"
sed -i.bak '/^  file:/d' "$dir/.widgettino/config.yaml"
assert_status "exits 2 without design.file" 2 "$SCRIPT" habits "$dir"

dir="$(project no-pen)"
rm "$dir/design/app.pen"
assert_status "exits 2 when the design file is missing" 2 "$SCRIPT" habits "$dir"

dir="$(project no-map)"
rm "$dir/.widgettino/design-map.yaml"
assert_status "exits 2 without a design map" 2 "$SCRIPT" habits "$dir"

dir="$(project base)"
assert_status "exits 2 without a feature" 2 "$SCRIPT"
assert_status "exits 2 for a feature that is not snake_case" 2 "$SCRIPT" Habits "$dir"
assert_status "exits 2 for a missing project directory" 2 "$SCRIPT" habits "$TMP/none"
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" habits --screens 2 "$dir"
assert_status "exits 2 for a budget that is not a positive number" 2 "$SCRIPT" habits --states 0 "$dir"
assert_status "exits 2 for a budget without a number" 2 "$SCRIPT" habits --states "$dir"
assert_status "exits 2 for three arguments" 2 "$SCRIPT" habits "$dir" "$dir"

finish
