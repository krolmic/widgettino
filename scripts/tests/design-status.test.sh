#!/usr/bin/env bash
# Tests for scripts/design-status.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/design-status.py"
FIXTURES="$ROOT/scripts/tests/fixtures/design-status"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# project <name>: copies the fixture project to $TMP/<name> and prints its path.
project() {
  cp -R "$FIXTURES/project" "$TMP/$1"
  printf '%s\n' "$TMP/$1"
}

# edit <dir> <python>: runs the Python statements on the project's design file as `d`,
# with node(<id>) returning the node with that id, and writes the file back.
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
' "$1/design/app.pen" "$2"
}

# line <dir> <prefix>: the output line that starts with the prefix, such as
# "screen<TAB>habits_list".
line() {
  "$SCRIPT" "$1" | grep "^$2"
}

SYSTEM_DONE="$(printf 'system\tdone\t3 variables, 6 components, .widgettino/tokens.json')"
LIST_DONE="$(printf 'screen\thabits_list\tdone\tloading,empty,filled,error\t4 frames, registered')"
DETAIL_DONE="$(printf 'screen\thabit_detail\tdone\tdefault,loading\t2 frames, registered')"
CREATE_TODO="$(printf 'screen\thabit_create\ttodo\tdefault,invalid\tno frame for default, invalid')"

dir="$(project base)"
assert_eq "reports the system, every screen in inventory order and the feature" \
  "$(printf '%s\n' "$SYSTEM_DONE" "$LIST_DONE" "$DETAIL_DONE" "$CREATE_TODO" "$(printf 'feature\thabits')")" \
  "$("$SCRIPT" "$dir")"
assert_eq "reads the current directory by default" "$("$SCRIPT" "$dir")" "$(cd "$dir" && "$SCRIPT")"
assert_status "exits 0" 0 "$SCRIPT" "$dir"
assert_eq "leaves the project as it was" "" "$(diff -r "$FIXTURES/project" "$dir")"

# Pen.app 2.0 saves the canvas in pages (version 2.26).
paged="$(project paged)"
edit "$paged" 'd["version"] = "2.26"; d["children"] = [{"type": "page", "id": "page", "name": "Page 1", "children": d["children"]}]'
assert_eq "frames on a page are top-level frames" "$("$SCRIPT" "$dir")" "$("$SCRIPT" "$paged")"

# The system.
dir="$(project no-variables)"
edit "$dir" 'd["variables"] = {}'
assert_eq "the system is todo without variables" "$(printf 'system\ttodo\tno variables')" "$(line "$dir" system)"

dir="$(project no-variables-key)"
edit "$dir" 'del d["variables"]'
assert_eq "the system is todo when the file has no variables key, as Pen.app saves it" \
  "$(printf 'system\ttodo\tno variables')" "$(line "$dir" system)"

dir="$(project missing-components)"
edit "$dir" 'd["children"] = [n for n in d["children"] if n["id"] not in ("til01", "emp01")]'
assert_eq "names the components that are missing" \
  "$(printf 'system\ttodo\tno component list_tile, empty_state')" "$(line "$dir" system)"

dir="$(project not-reusable)"
edit "$dir" 'node("btn01")["reusable"] = False'
assert_eq "a component annotation on a node that is not reusable does not count" \
  "$(printf 'system\ttodo\tno component button')" "$(line "$dir" system)"

dir="$(project context-component)"
edit "$dir" 'n = node("btn01"); del n["metadata"]; n["context"] = "widgettino:" + json.dumps({"type": "widgettino.component", "id": "button", "dart": "AppButton"})'
assert_eq "a component annotated through context counts" "$SYSTEM_DONE" "$(line "$dir" system)"

dir="$(project no-tokens)"
rm "$dir/.widgettino/tokens.json"
assert_eq "the system is todo without tokens.json" \
  "$(printf 'system\ttodo\tno .widgettino/tokens.json')" "$(line "$dir" system)"

dir="$(project empty)"
edit "$dir" 'd["variables"] = {}; d["children"] = []'
rm "$dir/.widgettino/tokens.json" "$dir/.widgettino/design-map.yaml"
assert_eq "an empty design has everything to do" "$(printf '%s\n' \
  'system	todo	no variables; no component button, text_input, card, app_bar, list_tile, empty_state; no .widgettino/tokens.json' \
  'screen	habits_list	todo	loading,empty,filled,error	no frame for loading, empty, filled, error' \
  'screen	habit_detail	todo	default,loading	no frame for default, loading' \
  'screen	habit_create	todo	default,invalid	no frame for default, invalid' \
  'feature	habits')" "$("$SCRIPT" "$dir")"

# A design whose frames hold stills, as animate leaves it.
dir="$(project stills)"
edit "$dir" 'for i in ("hl2", "hl4"): node(i)["children"].append({"type": "ref", "id": i + "e", "ref": "emp01", "name": "Empty state", "descendants": {"emp01t": {"type": "frame", "id": "stl01", "name": "Illustration", "width": 200, "height": 200, "fill": {"type": "image", "enabled": True, "url": "animations/habits_list_empty.png", "mode": "contain"}}}})'
assert_eq "a design with stills reads as the design without them" "$("$SCRIPT" "$TMP/base")" "$("$SCRIPT" "$dir")"

# The frames.
dir="$(project missing-state)"
edit "$dir" 'd["children"] = [n for n in d["children"] if n["id"] != "hl4"]'
assert_eq "a screen with a state missing is todo" \
  "$(printf 'screen\thabits_list\ttodo\tloading,empty,filled,error\tno frame for error')" "$(line "$dir" 'screen	habits_list')"

dir="$(project placeholder)"
edit "$dir" 'node("hd2")["placeholder"] = True'
assert_eq "a frame left with placeholder: true is not done" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tScreen/habit_detail/loading (hd2) keeps placeholder: true')" \
  "$(line "$dir" 'screen	habit_detail')"

dir="$(project size)"
edit "$dir" 'node("hl3")["height"] = 1090; del node("hl3")["clip"]'
assert_eq "names a frame of the wrong size and without clip" \
  "$(printf 'screen\thabits_list\ttodo\tloading,empty,filled,error\tScreen/habits_list/filled (hl3) is 390x1090, not 390x844; Screen/habits_list/filled (hl3) does not set clip: true')" \
  "$(line "$dir" 'screen	habits_list')"

dir="$(project name-only)"
edit "$dir" 'del node("hd1")["metadata"]'
assert_eq "a frame annotated by its name only is not done" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tScreen/habit_detail/default (hd1) has no widgettino.screen annotation')" \
  "$(line "$dir" 'screen	habit_detail')"

dir="$(project renamed)"
edit "$dir" 'node("hd1")["name"] = "Habit detail"'
assert_eq "a frame whose annotation names the state but whose name differs is not done" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tHabit detail (hd1) is not named Screen/habit_detail/default')" \
  "$(line "$dir" 'screen	habit_detail')"

dir="$(project route)"
edit "$dir" 'node("hd1")["metadata"]["route"] = "/habit/:id"'
assert_eq "a frame with another route than the brief's is not done" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tScreen/habit_detail/default (hd1) has route /habit/:id, not /habits/:id')" \
  "$(line "$dir" 'screen	habit_detail')"

dir="$(project context-frame)"
edit "$dir" 'n = node("hd1"); n["metadata"]["state"] = "loading"; n["context"] = "widgettino:" + json.dumps({"type": "widgettino.screen", "id": "habit_detail", "route": "/habits/:id", "state": "default"})'
assert_eq "context comes before metadata" "$DETAIL_DONE" "$(line "$dir" 'screen	habit_detail')"

dir="$(project duplicate)"
edit "$dir" 'c = json.loads(json.dumps(node("hl2"))); c["id"] = "hl9"; c["x"] = 5000; d["children"].append(c)'
assert_eq "two frames for one state are not done" \
  "$(printf 'screen\thabits_list\ttodo\tloading,empty,filled,error\t2 frames for empty: hl2, hl9')" \
  "$(line "$dir" 'screen	habits_list')"

dir="$(project nested)"
edit "$dir" 'f = node("hd2"); d["children"].remove(f); node("hd1")["children"].append(f)'
assert_eq "a screen frame inside another frame does not count" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tno frame for loading')" \
  "$(line "$dir" 'screen	habit_detail')"

dir="$(project extra-state)"
edit "$dir" 'c = json.loads(json.dumps(node("hd2"))); c["id"] = "hd9"; c["name"] = "Screen/habit_detail/archived"; c["metadata"]["state"] = "archived"; d["children"].append(c)'
assert_eq "a frame for a state the brief does not name does not matter" "$DETAIL_DONE" "$(line "$dir" 'screen	habit_detail')"

# The design map.
dir="$(project unregistered)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t[:t.index("  - id: habit_detail")] + "components: []\ndecisions: []\n")' \
  "$dir/.widgettino/design-map.yaml"
assert_eq "a screen with its frames but no design-map entry is todo" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tnot in .widgettino/design-map.yaml')" \
  "$(line "$dir" 'screen	habit_detail')"
assert_eq "the screens before it stay done" "$LIST_DONE" "$(line "$dir" 'screen	habits_list')"

dir="$(project no-design-map)"
rm "$dir/.widgettino/design-map.yaml"
assert_eq "without a design map no screen is done" \
  "$(printf 'screen\thabits_list\ttodo\tloading,empty,filled,error\tno .widgettino/design-map.yaml')" \
  "$(line "$dir" 'screen	habits_list')"

dir="$(project other-node)"
sed -i.bak 's/      loading: hd2/      loading: zz9/' "$dir/.widgettino/design-map.yaml"
assert_eq "an entry naming another node differs" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tdiffers in .widgettino/design-map.yaml')" \
  "$(line "$dir" 'screen	habit_detail')"

dir="$(project order)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t.replace("      default: hd1\n      loading: hd2\n", "      loading: hd2\n      default: hd1\n"))' \
  "$dir/.widgettino/design-map.yaml"
assert_eq "an entry with the states in another order differs" \
  "$(printf 'screen\thabit_detail\ttodo\tdefault,loading\tdiffers in .widgettino/design-map.yaml')" \
  "$(line "$dir" 'screen	habit_detail')"

dir="$(project pen-file)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t.replace("pen_file: design/app.pen", "pen_file: \"design/old.pen\"", 1))' \
  "$dir/.widgettino/design-map.yaml"
assert_eq "an entry with another pen_file differs" \
  "$(printf 'screen\thabits_list\ttodo\tloading,empty,filled,error\tdiffers in .widgettino/design-map.yaml')" \
  "$(line "$dir" 'screen	habits_list')"

dir="$(project quoted)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t.replace("pen_file: design/app.pen", "pen_file: \"design/app.pen\"").replace("loading: hl1", "loading: \"hl1\"  # first"))' \
  "$dir/.widgettino/design-map.yaml"
assert_eq "reads quoted values and comments in the design map" "$LIST_DONE" "$(line "$dir" 'screen	habits_list')"

dir="$(project decisions)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t.replace("decisions: []\n", "decisions:\n  - \"system: Colors: primary #3D6B35. Basis: the brief\"\n  - \"habits_list: Layout: a list. Basis: ref.png\"\n"))' \
  "$dir/.widgettino/design-map.yaml"
grep -q '^  - "habits_list: Layout' "$dir/.widgettino/design-map.yaml" || fail "the decisions variant holds the decisions"
assert_eq "decisions after the screens do not change them" \
  "$(printf '%s\n' "$SYSTEM_DONE" "$LIST_DONE" "$DETAIL_DONE" "$CREATE_TODO" "$(printf 'feature\thabits')")" \
  "$("$SCRIPT" "$dir")"

# The states and the feature.
dir="$(project states)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t.replace("- States: loading, empty, filled, error", "- States: filled, archived, loading").replace("- States: default, invalid", "- States: saving, default"))' \
  "$dir/.widgettino/brief.md"
assert_eq "a list screen draws loading, empty, filled and error first, then the brief's other states" \
  "$(printf 'screen\thabits_list\ttodo\tloading,empty,filled,error,archived\tno frame for archived')" \
  "$(line "$dir" 'screen	habits_list')"
assert_eq "another screen draws default first, then the brief's other states" \
  "$(printf 'screen\thabit_create\ttodo\tdefault,saving\tno frame for default, saving')" \
  "$(line "$dir" 'screen	habit_create')"

dir="$(project feature)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t.replace("- Route: `/habits/new`", "- Route: `/new-habit`"))' \
  "$dir/.widgettino/brief.md"
assert_eq "without a shared first route segment the feature is the app name in snake_case" \
  "$(printf 'feature\thabitual')" "$(line "$dir" feature)"

dir="$(project feature-segment)"
python3 -I -c 'import sys; p = sys.argv[1]; t = open(p).read(); open(p, "w").write(t.replace("`/habits", "`/daily-habits"))' \
  "$dir/.widgettino/brief.md"
assert_eq "the shared segment is written in snake_case" "$(printf 'feature\tdaily_habits')" "$(line "$dir" feature)"

# Failures.
dir="$(project no-config)"
rm "$dir/.widgettino/config.yaml"
assert_status "exits 2 without a config" 2 "$SCRIPT" "$dir"

dir="$(project no-design-file-key)"
sed -i.bak '/^  file:/d' "$dir/.widgettino/config.yaml"
assert_status "exits 2 without design.file" 2 "$SCRIPT" "$dir"

dir="$(project no-brief)"
rm "$dir/.widgettino/brief.md"
assert_status "exits 2 without a brief" 2 "$SCRIPT" "$dir"

dir="$(project bad-brief)"
sed -i.bak '/^- Route: `\/habits\/new`/d' "$dir/.widgettino/brief.md"
assert_status "exits 1 when the brief fails its check" 1 "$SCRIPT" "$dir"
assert_eq "prints the brief's findings" 'line 43: screen "habit_create" has no "- Route:" field' "$("$SCRIPT" "$dir")"

dir="$(project no-pen)"
rm "$dir/design/app.pen"
assert_status "exits 2 when the design file is missing" 2 "$SCRIPT" "$dir"

dir="$(project not-json)"
printf 'not json' > "$dir/design/app.pen"
assert_status "exits 1 when the design file is not JSON" 1 "$SCRIPT" "$dir"

assert_status "exits 2 for a missing project directory" 2 "$SCRIPT" "$TMP/none"
assert_status "exits 2 for an option" 2 "$SCRIPT" --help
assert_status "exits 2 for two arguments" 2 "$SCRIPT" "$TMP" "$TMP"

finish
