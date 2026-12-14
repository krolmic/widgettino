#!/usr/bin/env bash
# Tests for scripts/sync-status.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/sync-status.py"
FIXTURES="$ROOT/scripts/tests/fixtures/sync-status"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# project <name>: copies the fixture project to $TMP/<name> and prints its path.
project() {
  cp -R "$FIXTURES/project" "$TMP/$1"
  printf '%s\n' "$TMP/$1"
}

# edit <dir> <python>: runs the Python statements on the project's design file as `d`,
# with `top` as the list of its top-level nodes and node(<id>) returning the node with
# that id, and writes the file back.
edit() {
  python3 -I -c '
import json, sys
path = sys.argv[1]
d = json.load(open(path))
top = d["children"][0]["children"]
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

# remap <dir> <python>: runs the Python statements on the text of the project's design
# map as `t`, and writes it back.
remap() {
  python3 -I -c '
import sys
path = sys.argv[1]
t = open(path).read()
before = t
exec(sys.argv[2])
assert t != before, "the design map did not change"
open(path, "w").write(t)
' "$1/.widgettino/design-map.yaml" "$2"
}

# line <dir> <prefix>: the output lines that start with the prefix, such as
# "screen<TAB>brews_list".
line() {
  "$SCRIPT" "$1" | grep "^$2"
}

# A frame for another state of brews_list, appended to the top-level nodes.
OFFLINE='c = json.loads(json.dumps(node("bl4"))); c["id"] = "bl5"; c["name"] = "Screen/brews_list/offline"; c["metadata"]["state"] = "offline"; c["children"][0]["id"] = "bl5b"; top.append(c)'
# The animation of the empty state of brews_list, as animate records it.
ANIMATION='t = t.replace("animations: []\n", "animations:\n  - id: brews_list_empty\n    places:\n      - brews_list.empty\n    light: assets/animations/brews_list_empty.json\n    dark: assets/animations/brews_list_empty_dark.json\n    still: design/animations/brews_list_empty.png\n    play: loop\n")'
# The still that animate puts into the empty frame.
STILL='node("bl2")["children"].append({"type": "frame", "id": "stl01", "name": "Illustration", "width": 200, "height": 200, "fill": {"type": "image", "enabled": True, "url": "animations/brews_list_empty.png", "mode": "contain"}})'

LIST_UNCHANGED="$(printf 'screen\tbrews_list\tunchanged\t')"
DETAIL_UNCHANGED="$(printf 'screen\tbrew_detail\tunchanged\t')"
CREATE_NEW="$(printf 'screen\tbrew_create\tnew\tdefault,invalid')"
TOKENS_UNCHANGED="$(printf 'tokens\tunchanged')"
BASE="$(printf '%s\n' "$LIST_UNCHANGED" "$DETAIL_UNCHANGED" "$CREATE_NEW" "$TOKENS_UNCHANGED")"

# The project as implement left it: two screens built, one drawn and not built.
dir="$(project base)"
assert_eq "reports every screen in the map's order, then the tokens: unchanged, new and tokens unchanged" \
  "$BASE" "$("$SCRIPT" "$dir")"
assert_status "exits 0" 0 "$SCRIPT" "$dir"
assert_eq "reads the current directory by default" "$BASE" "$(cd "$dir" && "$SCRIPT")"
assert_eq "a second run prints the same lines" "$("$SCRIPT" "$dir")" "$("$SCRIPT" "$dir")"
assert_eq "leaves the project as it was" "" "$(diff -r "$FIXTURES/project" "$dir")"

# Pen.app before 2.0 saved the frames directly under the document.
dir="$(project unpaged)"
edit "$dir" 'd["version"] = "2.21"; d["children"] = top'
assert_eq "frames directly under the document read as frames on a page" "$BASE" "$("$SCRIPT" "$dir")"

dir="$(project reformatted)"
edit "$dir" 'node("bl3")["x"] = 9000; node("bl3")["id"] = "bl3"; d["children"][0]["children"] = top[:6] + top[6:][::-1]'
assert_eq "moved frames and another order of the nodes change nothing" "$BASE" "$("$SCRIPT" "$dir")"

# redesigned
dir="$(project redesigned)"
edit "$dir" 'node("bl3t")["content"] = "Evening V60"'
assert_eq "a built screen whose frames changed is redesigned" \
  "$(printf 'screen\tbrews_list\tredesigned\t')" "$(line "$dir" 'screen	brews_list')"
assert_eq "the other screens and the tokens stay as they were" \
  "$(printf '%s\n' "$DETAIL_UNCHANGED" "$CREATE_NEW" "$TOKENS_UNCHANGED")" "$("$SCRIPT" "$dir" | sed 1d)"
assert_eq "a changed project gives the same lines on a second run" "$("$SCRIPT" "$dir")" "$("$SCRIPT" "$dir")"

dir="$(project no-goldens)"
edit "$dir" 'node("bl3t")["content"] = "Evening V60"'
rm -r "$dir/test/goldens/brews_list"
assert_eq "a changed screen without a goldens folder is redesigned" \
  "$(printf 'screen\tbrews_list\tredesigned\t')" "$(line "$dir" 'screen	brews_list')"

dir="$(project never-synced)"
remap "$dir" 'import re; t = re.sub(r"last_synced: \"[0-9a-f]{64}\"", "last_synced: \"\"", t, count=1)'
assert_eq "a built screen without a last_synced is redesigned" \
  "$(printf 'screen\tbrews_list\tredesigned\t')" "$(line "$dir" 'screen	brews_list')"

# redesigned, with an animation added
dir="$(project animation)"
edit "$dir" "$STILL"
remap "$dir" "$ANIMATION"
assert_eq "names the animation whose still changed the frame and which the code does not play yet" \
  "$(printf 'screen\tbrews_list\tredesigned\tanimation brews_list_empty added')" "$(line "$dir" 'screen	brews_list')"
assert_eq "an animation is no detail of a screen that is none of its places" \
  "$DETAIL_UNCHANGED" "$(line "$dir" 'screen	brew_detail')"

dir="$(project animation-played)"
edit "$dir" "$STILL; node(\"bl3t\")[\"content\"] = \"Evening V60\""
remap "$dir" "$ANIMATION"
printf "  static const empty = AppAnimation('brews_list_empty');\n" >> "$dir/lib/features/brews/presentation/brews_list_view.dart"
assert_eq "an animation the code plays already is not added" \
  "$(printf 'screen\tbrews_list\tredesigned\t')" "$(line "$dir" 'screen	brews_list')"

dir="$(project animation-path)"
edit "$dir" "$STILL"
remap "$dir" "$ANIMATION"
printf "  static const empty = 'assets/animations/brews_list_empty.json';\n" >> "$dir/lib/features/brews/presentation/brews_list_view.dart"
assert_eq "the path of the light file is a reference too" \
  "$(printf 'screen\tbrews_list\tredesigned\t')" "$(line "$dir" 'screen	brews_list')"

dir="$(project two-animations)"
edit "$dir" "$STILL"
remap "$dir" "$ANIMATION"
remap "$dir" 't = t.replace("    play: loop\n", "    play: loop\n  - id: error\n    places: [brews_list.error, beans_list.error]\n    light: assets/animations/error.json\n    dark: assets/animations/error_dark.json\n    still: design/animations/error.png\n    play: once\n")'
assert_eq "names every animation that is added" \
  "$(printf 'screen\tbrews_list\tredesigned\tanimation brews_list_empty added; animation error added')" \
  "$(line "$dir" 'screen	brews_list')"

# states changed
dir="$(project states)"
edit "$dir" "$OFFLINE; top.remove(node(\"bl4\"))"
remap "$dir" 't = t.replace("      error: bl4\n", "      offline: bl5\n")'
assert_eq "a built screen whose states are not the ones of its goldens has its states changed" \
  "$(printf 'screen\tbrews_list\tstates changed\t+offline,-error')" "$(line "$dir" 'screen	brews_list')"
assert_eq "the frame of the new state is listed, so nothing is unlisted" "" "$(line "$dir" unlisted)"

dir="$(project state-added)"
edit "$dir" "$OFFLINE"
remap "$dir" 't = t.replace("      error: bl4\n", "      error: bl4\n      offline: bl5\n")'
assert_eq "an added state alone" \
  "$(printf 'screen\tbrews_list\tstates changed\t+offline')" "$(line "$dir" 'screen	brews_list')"

# new
dir="$(project files-gone)"
rm "$dir/test/features/brews/presentation/brew_detail_view_test.dart"
assert_eq "a screen whose files are gone is new" \
  "$(printf 'screen\tbrew_detail\tnew\tdefault,loading')" "$(line "$dir" 'screen	brew_detail')"

# findings
dir="$(project findings)"
edit "$dir" 'node("bl3t")["fill"] = "#18261A"'
assert_eq "a changed screen with a finding about a node in its frames has findings, with the first one" \
  "$(printf 'screen\tbrews_list\tfindings\tnode bl3t (Brew): literal color #18261A in fill; use $--foreground')" \
  "$(line "$dir" 'screen	brews_list')"
assert_eq "a finding about another screen's frame leaves a screen as it was" \
  "$(printf '%s\n' "$DETAIL_UNCHANGED" "$CREATE_NEW")" "$("$SCRIPT" "$dir" | sed -n '2,3p')"

dir="$(project findings-new)"
edit "$dir" 'node("bc2")["placeholder"] = True'
assert_eq "a screen that is not built has findings before it is new" \
  "$(printf 'screen\tbrew_create\tfindings\tnode bc2 (Screen/brew_create/invalid): placeholder: true is left')" \
  "$(line "$dir" 'screen	brew_create')"

dir="$(project findings-screen)"
edit "$dir" 'c = json.loads(json.dumps(node("bc1"))); c["id"] = "bc9"; c["children"][0]["id"] = "bc9b"; top.append(c)'
assert_eq "a finding that names the screen by its id counts" \
  "$(printf 'screen\tbrew_create\tfindings\tscreen brew_create/default has more than one frame: bc1, bc9')" \
  "$(line "$dir" 'screen	brew_create')"
assert_eq "a second frame for a state the map lists is not unlisted" "" "$(line "$dir" unlisted)"

dir="$(project frame-missing)"
edit "$dir" 'top.remove(node("bd2"))'
assert_eq "a screen with one of its frames gone has findings" \
  "$(printf 'screen\tbrew_detail\tfindings\tthe frame bd2 of the state loading is not in the design file')" \
  "$(line "$dir" 'screen	brew_detail')"

# removed
dir="$(project removed)"
edit "$dir" 'top.remove(node("bd1")); top.remove(node("bd2"))'
assert_eq "a screen with none of its frames in the design is removed" \
  "$(printf 'screen\tbrew_detail\tremoved\t')" "$(line "$dir" 'screen	brew_detail')"
assert_eq "its code is left alone and the others stay" \
  "$(printf '%s\n' "$LIST_UNCHANGED" "$CREATE_NEW")" "$("$SCRIPT" "$dir" | sed -n '1p;3p')"

# unlisted
dir="$(project unlisted)"
edit "$dir" "$OFFLINE"'; c = json.loads(json.dumps(node("bd1"))); c["id"] = "bs1"; c["name"] = "Screen/brew_stats/default"; c["metadata"].update(id="brew_stats", route="/brews/stats"); c["children"] = []; top.append(c)'
assert_eq "frames for a state and for a screen the map does not list follow the screens, in document order" \
  "$(printf '%s\n' "$LIST_UNCHANGED" "$DETAIL_UNCHANGED" "$CREATE_NEW" \
    "$(printf 'unlisted\tbrews_list\toffline\tScreen/brews_list/offline')" \
    "$(printf 'unlisted\tbrew_stats\tdefault\tScreen/brew_stats/default')" "$TOKENS_UNCHANGED")" \
  "$("$SCRIPT" "$dir")"

dir="$(project unlisted-nested)"
edit "$dir" "$OFFLINE"'; top.remove(c); node("bl1")["children"].append(c)'
assert_eq "a screen frame inside another frame is not unlisted" "" "$(line "$dir" unlisted)"

# tokens
dir="$(project tokens-changed)"
edit "$dir" 'd["variables"]["--card"]["value"][0]["value"] = "#FAFAF7"'
assert_eq "a changed variable changes the tokens and no screen" \
  "$(printf '%s\n' "$LIST_UNCHANGED" "$DETAIL_UNCHANGED" "$CREATE_NEW" "$(printf 'tokens\tchanged')")" "$("$SCRIPT" "$dir")"

dir="$(project tokens-stale-file)"
printf '{}\n' > "$dir/.widgettino/tokens.json"
assert_eq "a tokens.json that differs from the design file changes nothing" "$TOKENS_UNCHANGED" "$(line "$dir" tokens)"
rm "$dir/.widgettino/tokens.json"
assert_eq "nor does a missing one" "$TOKENS_UNCHANGED" "$(line "$dir" tokens)"

dir="$(project tokens-unrecorded)"
remap "$dir" 'import re; t = re.sub(r"theme:\n  dart: .*\n  last_synced: .*\n", "", t)'
assert_eq "a design map without a theme entry, as before sync, has unrecorded tokens" \
  "$(printf '%s\n' "$LIST_UNCHANGED" "$DETAIL_UNCHANGED" "$CREATE_NEW" "$(printf 'tokens\tunrecorded')")" "$("$SCRIPT" "$dir")"

dir="$(project tokens-hash)"
recorded="$(sed -n '/^theme:/,/last_synced/s/^  last_synced: "\(.*\)"$/\1/p' "$dir/.widgettino/design-map.yaml")"
assert_eq "the recorded hash is the one pen-tokens.py prints for the design file" \
  "$recorded" "$("$ROOT/scripts/pen-tokens.py" "$dir/design/app.pen" --hash)"
assert_eq "and for the tokens.json written from it" \
  "$recorded" "$("$ROOT/scripts/pen-tokens.py" --hash-file "$dir/.widgettino/tokens.json")"
assert_eq "a screen's recorded hash is the one pen-hash.py prints for its frames" \
  "$(printf '    last_synced: "%s"' "$("$ROOT/scripts/pen-hash.py" "$dir/design/app.pen" bd1 bd2)")" \
  "$(grep -A8 'id: brew_detail' "$dir/.widgettino/design-map.yaml" | grep last_synced)"

# The design map as text.
dir="$(project quoted)"
remap "$dir" 't = t.replace("loading: bl1", "loading: \"bl1\"  # first").replace("dart: lib/features/brews/presentation/brews_list_view.dart", "dart: \"lib/features/brews/presentation/brews_list_view.dart\"")'
assert_eq "reads quoted values and comments in the design map" "$BASE" "$("$SCRIPT" "$dir")"

dir="$(project map-order)"
remap "$dir" 't = t.replace("      default: bd1\n      loading: bd2\n", "      loading: bd2\n      default: bd1\n")'
assert_eq "the hash follows the order of the map's states" \
  "$(printf 'screen\tbrew_detail\tredesigned\t')" "$(line "$dir" 'screen	brew_detail')"

# Failures.
dir="$(project not-json)"
printf 'not json' > "$dir/design/app.pen"
assert_status "exits 1 when the design file is not JSON" 1 "$SCRIPT" "$dir"
assert_eq "says so and prints no line" "sync-status.py: design/app.pen is not JSON" \
  "$("$SCRIPT" "$dir" 2>/dev/null | cut -d: -f1-2)"

dir="$(project map-tab)"
remap "$dir" 't = t.replace("    dart: \"\"", "\tdart: \"\"")'
assert_status "exits 1 when the design map is indented with a tab" 1 "$SCRIPT" "$dir"
assert_eq "names the line" "sync-status.py: .widgettino/design-map.yaml does not parse: line 28 is indented with a tab" \
  "$("$SCRIPT" "$dir" 2>/dev/null)"

dir="$(project map-broken)"
remap "$dir" 't = t.replace("    states:\n      loading: bl1", "    states:\n      loading bl1")'
assert_status "exits 1 when a line of the design map is no key with a value" 1 "$SCRIPT" "$dir"

dir="$(project map-shape)"
remap "$dir" 't = t.replace("screens:\n", "screens: yes\nscreen_list:\n")'
assert_status "exits 1 when the screens of the design map are no list" 1 "$SCRIPT" "$dir"

dir="$(project no-tokens-in-design)"
edit "$dir" 'del d["variables"]["--font-primary"]'
assert_status "exits 1 when the map records a theme and the design file's tokens cannot be extracted" 1 "$SCRIPT" "$dir"
remap "$dir" 'import re; t = re.sub(r"theme:\n  dart: .*\n  last_synced: .*\n", "", t)'
assert_eq "without a recorded theme the tokens are not extracted" "$(printf 'tokens\tunrecorded')" "$(line "$dir" tokens)"

dir="$(project no-config)"
rm "$dir/.widgettino/config.yaml"
assert_status "exits 2 without a config" 2 "$SCRIPT" "$dir"

dir="$(project no-design-file-key)"
sed -i.bak '/^  file:/d' "$dir/.widgettino/config.yaml"
assert_status "exits 2 without design.file" 2 "$SCRIPT" "$dir"

dir="$(project no-pen)"
rm "$dir/design/app.pen"
assert_status "exits 2 when the design file is missing" 2 "$SCRIPT" "$dir"

dir="$(project no-design-map)"
rm "$dir/.widgettino/design-map.yaml"
assert_status "exits 2 without a design map" 2 "$SCRIPT" "$dir"

assert_status "exits 2 for a missing project directory" 2 "$SCRIPT" "$TMP/none"
assert_status "exits 2 for an option" 2 "$SCRIPT" --help
assert_status "exits 2 for two arguments" 2 "$SCRIPT" "$TMP" "$TMP"

finish
