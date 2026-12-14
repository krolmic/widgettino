#!/usr/bin/env bash
# Tests for scripts/adopt-status.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/adopt-status.py"
FIXTURES="$ROOT/scripts/tests/fixtures/adopt-status"
AFTER="$FIXTURES/after.png"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

LIST=lib/features/brews/presentation/brews_list_view.dart
LIST_CUBIT=lib/features/brews/application/brews_list_cubit.dart
LIST_TEST=test/features/brews/presentation/brews_list_view_test.dart
GOLDENS=test/goldens

# commit <dir> <subject>: commits what is staged, or nothing, under a test identity.
commit() {
  git -C "$1" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --no-verify --allow-empty -m "$2"
}

# save <dir> <subject>: commits every change of the working tree.
save() {
  git -C "$1" add -A
  commit "$1" "$2"
}

# project <name>: copies the fixture project to $TMP/<name>, commits it as implement leaves
# it, with one commit per task, and prints its path. brew_stats has no commit of its own.
project() {
  local dir="$TMP/$1" task
  cp -R "$FIXTURES/project" "$dir"
  git -C "$dir" init -q
  # A background repack can change .git while the read-only test copies it.
  git -C "$dir" config maintenance.auto false
  save "$dir" 'chore: scaffold'
  for task in 'data contract' theme 'component card' 'component badge' 'screen brews_list' 'screen brew_detail'; do
    commit "$dir" "feat(brews): $task"
  done
  # The navigation task wires the Pages to the router after the screens.
  printf '// brews_list -> brew_detail\n' >> "$dir/lib/app/router.dart"
  printf '// onBrewTapped: go to brew_detail\n' >> "$dir/lib/features/brews/presentation/brews_list_page.dart"
  save "$dir" 'feat(brews): navigation'
  printf '%s\n' "$dir"
}

# short <dir> <subject>: the abbreviated hash of the newest commit with exactly that subject.
short() {
  git -C "$1" log --format='%h %s' | awk -v s="$2" 'substr($0, index($0, " ") + 1) == s { print $1; exit }'
}

# edit <dir> <python>: runs the Python statements on the project's design file as `d`, with
# `top` as the nodes of its page and node(<id>) returning the node with that id, and writes
# the file back.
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

# remap <dir> <python>: runs the Python statements on the text of the project's design map
# as `t`, and writes it back.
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

# line <dir> <prefix> [args]: the output lines that start with the prefix.
line() {
  local dir="$1" prefix="$2"
  shift 2
  "$SCRIPT" "$@" "$dir" | grep "^$prefix"
}

tab() {
  local IFS="$(printf '\t')"
  printf '%s\n' "$*"
}

LIST_UNCHANGED="$(tab screen brews_list unchanged '')"
DETAIL_UNCHANGED="$(tab screen brew_detail unchanged '')"
CREATE="$(tab screen brew_create 'not built' '')"
STATS="$(tab screen brew_stats 'no baseline' 'no feat(<feature>): (screen|sync|adopt) brew_stats commit')"
CARD="$(tab component card unchanged '')"
BADGE="$(tab component badge unchanged '')"
BASE="$(printf '%s\n' "$LIST_UNCHANGED" "$DETAIL_UNCHANGED" "$CREATE" "$STATS" "$CARD" "$BADGE")"

# The project as implement left it.
dir="$(project base)"
assert_eq "reports every screen in the map's order, then the design side of every component" \
  "$BASE" "$("$SCRIPT" "$dir")"
assert_status "exits 0" 0 "$SCRIPT" "$dir"
assert_eq "reads the current directory by default" "$BASE" "$(cd "$dir" && "$SCRIPT")"
assert_eq "what Widgettino's navigation task wrote after the screens is no source" "" "$(line "$dir" source)"
assert_eq "nothing changed, so no run" "" "$(line "$dir" run)"

# The two commands use the same project but answer different questions. Remove
# the unbuilt screen from this map so it does not itself block adopt.
dir="$(project directions)"
edit "$dir" 'top.remove(node("bc1"))'
remap "$dir" 't = t[:t.index("  - id: brew_create")] + t[t.index("  - id: brew_stats"):]'
save "$dir" 'feat(brews): screen brews_list'
baseline="$(git -C "$dir" rev-parse HEAD)"
sync="$ROOT/scripts/sync-status.py"
assert_eq "all three built screens have their original frame hashes" \
  "$(printf '%s\n' "$LIST_UNCHANGED" "$DETAIL_UNCHANGED" "$(tab screen brew_stats unchanged '')" "$(tab tokens unchanged)")" \
  "$("$sync" "$dir")"
sed -i.bak 's/const SizedBox()/const SizedBox(height: 24)/' "$dir/$LIST"
rm "$dir/$LIST.bak"
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
save "$dir" 'fix: give the brew list more space'
assert_eq "a committed code change is a source for adopt" \
  "$(tab source screen brews_list "$LIST")" "$(line "$dir" source)"
assert_eq "the new rendering differs from the committed screen baseline" \
  "$(tab screen brews_list changed filled)" "$(line "$dir" "$(tab screen brews_list)")"
assert_eq "a code-only edit is not a redesign" "$LIST_UNCHANGED" "$("$sync" "$dir" | head -1)"

# A real design edit as well. The historical map must still point at bl3,
# even though the latest map has a different node id for that state.
edit "$dir" 'node("bl3t")["content"] = "Favorite brews"; node("bl3")["id"] = "new3"'
remap "$dir" 't = t.replace("filled: bl3", "filled: new3")'
save "$dir" 'design: change the list heading'
assert_eq "the design change blocks adopt even with a committed code edit" \
  "$(tab screen brews_list redesigned '')" "$("$sync" "$dir" | head -1)"
assert_eq "the hand edit remains visible alongside the design change" \
  "$(tab source screen brews_list "$LIST")" "$(line "$dir" source)"
git -C "$dir" show "$baseline:.widgettino/design-map.yaml" > "$TMP/previous.yaml"
git -C "$dir" show "$baseline:design/app.pen" > "$TMP/previous.pen"
assert_eq "the earlier map identifies the previous state frame" bl3 \
  "$(awk '$1 == "filled:" {print $2; exit}' "$TMP/previous.yaml")"
assert_eq "the earlier design, in the earlier map's order, matches last_synced" \
  "$(awk -F '"' '/last_synced:/ {print $2; exit}' "$dir/.widgettino/design-map.yaml")" \
  "$("$ROOT/scripts/pen-hash.py" "$TMP/previous.pen" bl1 bl2 bl3 bl4)"
assert_eq "neither status check replaces the baseline or changes either side" "" "$(git -C "$dir" status --porcelain)"

# Screen lines.
dir="$(project changed)"
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
assert_eq "a state whose golden differs from the baseline's is changed" \
  "$(tab screen brews_list changed filled)" "$(line "$dir" 'screen	brews_list')"
assert_eq "the other screens stay as they were" \
  "$(printf '%s\n' "$DETAIL_UNCHANGED" "$CREATE" "$STATS")" "$("$SCRIPT" "$dir" | sed -n '2,4p')"

dir="$(project swapped)"
mv "$dir/$GOLDENS/brews_list/filled.png" "$TMP/filled.png"
mv "$dir/$GOLDENS/brews_list/empty.png" "$dir/$GOLDENS/brews_list/filled.png"
mv "$TMP/filled.png" "$dir/$GOLDENS/brews_list/empty.png"
assert_eq "each state is compared with its own golden, and the states follow the map's order" \
  "$(tab screen brews_list changed empty,filled)" "$(line "$dir" 'screen	brews_list')"

dir="$(project golden-committed)"
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
save "$dir" 'test: update the goldens'
assert_eq "a golden the developer updated and committed after Widgettino's commit is changed" \
  "$(tab screen brews_list changed filled)" "$(line "$dir" 'screen	brews_list')"
commit "$dir" 'feat(brews): adopt brews_list'
assert_eq "an adopt commit is the screen's newer baseline" "$LIST_UNCHANGED" "$(line "$dir" 'screen	brews_list')"

dir="$(project theme-synced)"
cp "$AFTER" "$dir/$GOLDENS/brew_detail/default.png"
printf '// a darker primary\n' >> "$dir/lib/theme/app_colors.dart"
save "$dir" 'feat(brews): sync theme'
assert_eq "a golden that Widgettino's sync theme commit rendered again is compared with that commit's" \
  "$DETAIL_UNCHANGED" "$(line "$dir" 'screen	brew_detail')"
assert_eq "and what that commit wrote in lib/theme/ is no source" "" "$(line "$dir" source)"
cp "$AFTER" "$dir/$GOLDENS/brew_detail/loading.png"
assert_eq "the other states of the screen are still compared with its baseline" \
  "$(tab screen brew_detail changed loading)" "$(line "$dir" 'screen	brew_detail')"

dir="$(project states)"
cp "$AFTER" "$dir/$GOLDENS/brews_list/offline.png"
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
rm "$dir/$GOLDENS/brews_list/error.png"
assert_eq "a golden for a state the map does not list and a listed state without one change the states" \
  "$(tab screen brews_list 'states changed' '+offline -error filled')" "$(line "$dir" 'screen	brews_list')"

dir="$(project states-added)"
cp "$AFTER" "$dir/$GOLDENS/brews_list/saving.png"
cp "$AFTER" "$dir/$GOLDENS/brews_list/offline.png"
assert_eq "added states alone, by name" \
  "$(tab screen brews_list 'states changed' '+offline +saving')" "$(line "$dir" 'screen	brews_list')"

dir="$(project states-removed)"
rm "$dir/$GOLDENS/brew_detail/loading.png"
assert_eq "a removed state alone" \
  "$(tab screen brew_detail 'states changed' '-loading')" "$(line "$dir" 'screen	brew_detail')"

dir="$(project files-gone)"
rm "$dir/test/features/brews/presentation/brew_detail_view_test.dart"
assert_eq "a screen whose files are gone is not built" \
  "$(tab screen brew_detail 'not built' '')" "$(line "$dir" 'screen	brew_detail')"

dir="$(project no-goldens)"
git -C "$dir" rm -rq --cached "$GOLDENS/brew_detail"
commit "$dir" 'feat(brews): sync brew_detail'
assert_eq "a sync commit is a baseline, and one without the screen's goldens is no baseline" \
  "$(tab screen brew_detail 'no baseline' "the commit $(short "$dir" 'feat(brews): sync brew_detail') holds no goldens in $GOLDENS/brew_detail/")" \
  "$(line "$dir" 'screen	brew_detail')"

dir="$(project not-png)"
printf 'not a png' > "$dir/$GOLDENS/brews_list/filled.png"
assert_status "exits 1 when a golden is not a PNG" 1 "$SCRIPT" "$dir"
assert_eq "names it and prints no line" "adopt-status.py: $GOLDENS/brews_list/filled.png is not a PNG" \
  "$("$SCRIPT" "$dir" 2>/dev/null)"

# Source lines.
dir="$(project component)"
printf '// radius 24 and a shadow\n' >> "$dir/lib/shared/widgets/app_card.dart"
save "$dir" 'style: rounder cards'
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
cp "$AFTER" "$dir/$GOLDENS/brews_list/empty.png"
cp "$AFTER" "$dir/$GOLDENS/brew_detail/default.png"
assert_eq "a component line names the changed states whose frames hold an instance of the component" \
  "$(tab source component card lib/shared/widgets/app_card.dart brews_list.filled)" "$(line "$dir" source)"
assert_eq "one run when the change fits the budget" \
  "$(tab run 1 'component card, screen brews_list, screen brew_detail' 6)" "$(line "$dir" run)"

dir="$(project nested)"
printf '// a bolder label\n' >> "$dir/lib/shared/widgets/app_badge.dart"
save "$dir" 'style: bolder badges'
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
cp "$AFTER" "$dir/$GOLDENS/brew_detail/default.png"
assert_eq "an instance inside another component's instance counts" \
  "$(tab source component badge lib/shared/widgets/app_badge.dart brews_list.filled,brew_detail.default)" \
  "$(line "$dir" source)"

dir="$(project component-unseen)"
printf '// a tap ripple\n' >> "$dir/lib/shared/widgets/app_card.dart"
save "$dir" 'feat(brews): a tap ripple on cards'
assert_eq "a component whose change no golden shows names no state" \
  "$(tab source component card lib/shared/widgets/app_card.dart -)" "$(line "$dir" source)"
assert_eq "and proposes no run" "" "$(line "$dir" run)"
commit "$dir" 'feat(brews): adopt component card'
assert_eq "an adopt component commit is the component's newer baseline" "" "$(line "$dir" source)"

dir="$(project theme)"
printf '// primary #B5683A\n' >> "$dir/lib/theme/app_colors.dart"
printf '// a card shadow\n' >> "$dir/lib/theme/app_theme.dart"
save "$dir" 'style: a darker primary'
assert_eq "the changed files of lib/theme/ are one theme line" \
  "$(tab source theme - lib/theme/app_colors.dart,lib/theme/app_theme.dart)" "$(line "$dir" source)"
commit "$dir" 'feat(brews): sync theme'
assert_eq "a sync theme commit is the theme's newer baseline" "" "$(line "$dir" source)"

dir="$(project screen)"
printf '// padding 24\n' >> "$dir/$LIST"
printf '// emits saving\n' >> "$dir/$LIST_CUBIT"
printf '// expects saving\n' >> "$dir/$LIST_TEST"
printf '// stats\n' >> "$dir/lib/features/brews/presentation/brew_stats_view.dart"
save "$dir" 'style: more padding on the brews'
assert_eq "a screen's changed View, Cubit and test are one screen line, its Page changed by navigation is not" \
  "$(tab source screen brews_list "$LIST,$LIST_CUBIT,$LIST_TEST")" "$(line "$dir" source)"
commit "$dir" 'feat(brews): adopt brews_list'
assert_eq "the screen's adopt commit is its newer baseline, and a screen without one has no line" \
  "" "$(line "$dir" source)"

dir="$(project widget)"
printf '// padding 12\n' >> "$dir/lib/shared/widgets/brew_tile.dart"
printf '// a stats route\n' >> "$dir/lib/app/router.dart"
printf 'class BrewChip {}\n' > "$dir/lib/shared/widgets/brew_chip.dart"
git -C "$dir" rm -q lib/features/brews/data/fake_brew_repository.dart
save "$dir" 'feat(brews): favorite brews'
assert_eq "every other file under lib/ changed, added or deleted since the oldest screen baseline is a widget line" \
  "$(printf '%s\n' "$(tab source widget - lib/app/router.dart)" \
    "$(tab source widget - lib/features/brews/data/fake_brew_repository.dart)" \
    "$(tab source widget - lib/shared/widgets/brew_chip.dart)" \
    "$(tab source widget - lib/shared/widgets/brew_tile.dart)")" \
  "$(line "$dir" source)"

dir="$(project sources)"
printf '// a darker primary\n' >> "$dir/lib/theme/app_colors.dart"
printf '// padding 24\n' >> "$dir/$LIST"
printf '// padding 12\n' >> "$dir/lib/shared/widgets/brew_tile.dart"
printf '// radius 24\n' >> "$dir/lib/shared/widgets/app_card.dart"
save "$dir" 'style: the coffee look'
assert_eq "the components first, then the theme, the screens and the widgets" \
  "$(printf '%s\n' "$(tab source component card lib/shared/widgets/app_card.dart -)" \
    "$(tab source theme - lib/theme/app_colors.dart)" "$(tab source screen brews_list "$LIST")" \
    "$(tab source widget - lib/shared/widgets/brew_tile.dart)")" \
  "$(line "$dir" source)"

# Component lines: the design side.
dir="$(project design-changed)"
edit "$dir" 'node("crd01")["cornerRadius"] = 16'
assert_eq "a component whose node changed since its baseline is changed" \
  "$(printf '%s\n' "$(tab component card changed "since $(short "$dir" 'feat(brews): component card')")" "$BADGE")" \
  "$(line "$dir" component)"
save "$dir" 'design: rounder cards'
assert_eq "a commit that is not Widgettino's moves no baseline" \
  "$(tab component card changed "since $(short "$dir" 'feat(brews): component card')")" "$(line "$dir" 'component	card')"

dir="$(project design-synced)"
edit "$dir" 'node("crd01")["cornerRadius"] = 16'
save "$dir" 'feat(brews): sync brews_list'
assert_eq "a component whose change is in the design file of a later sync commit is unchanged" \
  "$CARD" "$(line "$dir" 'component	card')"

dir="$(project design-node-gone)"
edit "$dir" 'top.remove(node("bdg01"))'
assert_eq "a component whose node is gone from the design file is changed" \
  "$(tab component badge changed 'the node bdg01 is not in design/app.pen')" "$(line "$dir" 'component	badge')"

dir="$(project design-no-baseline)"
remap "$dir" 't = t.replace("theme:\n", "  - id: tag\n    pen_node: tag01\n    dart: lib/shared/widgets/app_tag.dart\ntheme:\n")'
assert_eq "a component without a commit and without a sync commit has no baseline" \
  "$(tab component tag 'no baseline' 'no feat(<feature>): (component|adopt component) tag or sync commit')" \
  "$(line "$dir" 'component	tag')"
edit "$dir" 'tag = node("tag01"); top.remove(tag)'
save "$dir" 'feat(brews): component tag'
edit "$dir" 'top.append({"type": "frame", "id": "tag01", "name": "Tag", "reusable": True, "children": []})'
assert_eq "nor one whose node is not in the design file of its baseline" \
  "$(tab component tag 'no baseline' "the node tag01 is not in design/app.pen in $(short "$dir" 'feat(brews): component tag')")" \
  "$(line "$dir" 'component	tag')"

# Run lines.
dir="$(project runs)"
printf '// radius 24\n' >> "$dir/lib/shared/widgets/app_card.dart"
printf '// a bolder label\n' >> "$dir/lib/shared/widgets/app_badge.dart"
printf '// a darker primary\n' >> "$dir/lib/theme/app_colors.dart"
printf '// padding 24\n' >> "$dir/$LIST"
save "$dir" 'style: the coffee look'
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
cp "$AFTER" "$dir/$GOLDENS/brews_list/empty.png"
cp "$AFTER" "$dir/$GOLDENS/brew_detail/default.png"
assert_eq "a changed state of a screen with a screen line counts 2, a state that is only verified 1" \
  "$(tab run 1 'theme, component card, component badge, screen brews_list, screen brew_detail' 8)" \
  "$(line "$dir" run)"
assert_eq "above the budget, run 1 holds the tokens and the components, the screens follow by the budget" \
  "$(printf '%s\n' "$(tab run 1 'theme, component card, component badge' 0)" \
    "$(tab run 2 'screen brews_list' 6)" "$(tab run 3 'screen brew_detail' 2)")" \
  "$(line "$dir" run --budget 7)"
assert_eq "a screen above the budget runs alone" \
  "$(printf '%s\n' "$(tab run 1 'theme, component card, component badge' 0)" \
    "$(tab run 2 'screen brews_list' 6)" "$(tab run 3 'screen brew_detail' 2)")" \
  "$(line "$dir" run --budget 4)"
cp "$AFTER" "$dir/$GOLDENS/brews_list/offline.png"
rm "$dir/$GOLDENS/brews_list/error.png"
assert_eq "an added state counts 2 and a removed one 0, and the default budget is 8" \
  "$(printf '%s\n' "$(tab run 1 'theme, component card, component badge' 0)" \
    "$(tab run 2 'screen brews_list' 7)" "$(tab run 3 'screen brew_detail' 2)")" \
  "$(line "$dir" run)"
assert_eq "the budget changes the runs only" \
  "$("$SCRIPT" "$dir" | grep -v '^run')" "$("$SCRIPT" --budget 3 "$dir" | grep -v '^run')"

dir="$(project runs-screens)"
commit "$dir" 'feat(brews): screen brew_stats'
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
cp "$AFTER" "$dir/$GOLDENS/brew_detail/default.png"
cp "$AFTER" "$dir/$GOLDENS/brew_stats/default.png"
assert_eq "without the tokens or a component, the screens start at run 1 and share a run while they fit" \
  "$(printf '%s\n' "$(tab run 1 'screen brews_list, screen brew_detail' 6)" "$(tab run 2 'screen brew_stats' 1)")" \
  "$(line "$dir" run --budget 6)"

# The same inputs give the same lines, and nothing is written.
dir="$(project read-only)"
printf '// radius 24\n' >> "$dir/lib/shared/widgets/app_card.dart"
save "$dir" 'style: rounder cards'
cp "$AFTER" "$dir/$GOLDENS/brews_list/filled.png"
edit "$dir" 'node("crd01")["cornerRadius"] = 16'
cp -R "$dir" "$TMP/read-only-before" || exit 1
first="$("$SCRIPT" "$dir")"
assert_eq "a second run prints the same lines" "$first" "$("$SCRIPT" "$dir")"
assert_eq "no run changes a file of the project or its repository" "" "$(diff -r "$TMP/read-only-before" "$dir")"

# Failures.
dir="$(project not-json)"
printf 'not json' > "$dir/design/app.pen"
assert_status "exits 1 when the design file is not JSON" 1 "$SCRIPT" "$dir"
assert_eq "says so and prints no line" "adopt-status.py: design/app.pen is not JSON" \
  "$("$SCRIPT" "$dir" 2>/dev/null | cut -d: -f1-2)"

dir="$(project map-tab)"
remap "$dir" 't = t.replace("    dart: \"\"", "\tdart: \"\"")'
assert_status "exits 1 when the design map does not parse" 1 "$SCRIPT" "$dir"
assert_eq "names the line" "adopt-status.py: .widgettino/design-map.yaml does not parse: line 28 is indented with a tab" \
  "$("$SCRIPT" "$dir" 2>/dev/null)"

dir="$(project map-components)"
remap "$dir" 't = t.replace("    pen_node: crd01\n", "    pen_node: [crd01]\n")'
assert_status "exits 1 when a component's pen_node is no value" 1 "$SCRIPT" "$dir"

dir="$(project no-git)"
rm -rf "$dir/.git"
assert_status "exits 2 outside a git repository" 2 "$SCRIPT" "$dir"

dir="$(project no-commits)"
rm -rf "$dir/.git"
git -C "$dir" init -q
assert_eq "a repository without commits has no baselines" \
  "$(printf '%s\n' "$(tab screen brews_list 'no baseline' 'no feat(<feature>): (screen|sync|adopt) brews_list commit')" \
    "$(tab screen brew_detail 'no baseline' 'no feat(<feature>): (screen|sync|adopt) brew_detail commit')" \
    "$CREATE" "$STATS" \
    "$(tab component card 'no baseline' 'no feat(<feature>): (component|adopt component) card or sync commit')" \
    "$(tab component badge 'no baseline' 'no feat(<feature>): (component|adopt component) badge or sync commit')")" \
  "$("$SCRIPT" "$dir")"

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
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" --help
assert_status "exits 2 for two directories" 2 "$SCRIPT" "$TMP" "$TMP"
assert_status "exits 2 for a budget of 0" 2 "$SCRIPT" --budget 0 "$TMP/base"
assert_status "exits 2 for a budget that is no number" 2 "$SCRIPT" --budget many "$TMP/base"
assert_status "exits 2 for a budget without a value" 2 "$SCRIPT" --budget

finish
