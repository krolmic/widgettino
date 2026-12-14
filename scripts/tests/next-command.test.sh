#!/usr/bin/env bash
# Tests for scripts/next-command.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/next-command.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/next-command"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# project <name>: copies the fixture project to $TMP/<name> and prints its path.
project() {
  cp -R "$FIXTURES/project" "$TMP/$1"
  printf '%s\n' "$TMP/$1"
}

# expect <command> <reason>: prints the line next-command.sh should print.
expect() {
  printf '%s\t%s' "$1" "$2"
}

mkdir "$TMP/empty"
assert_eq "suggests init without config" \
  "$(expect /widgettino:init 'no .widgettino/config.yaml')" \
  "$("$SCRIPT" "$TMP/empty")"

dir="$(project no-design-file)"
sed -i.bak '/^  file:/d' "$dir/.widgettino/config.yaml"
assert_eq "suggests init when config has no design.file" \
  "$(expect /widgettino:init 'no design.file in .widgettino/config.yaml')" \
  "$("$SCRIPT" "$dir")"

dir="$(project no-brief)"
rm "$dir/.widgettino/brief.md"
assert_eq "suggests brief without a brief" \
  "$(expect /widgettino:brief 'no .widgettino/brief.md')" \
  "$("$SCRIPT" "$dir")"

dir="$(project missing-design)"
rm "$dir/design/app.pen"
assert_eq "suggests design when the design file is missing" \
  "$(expect /widgettino:design 'no annotated screens in design/app.pen')" \
  "$("$SCRIPT" "$dir")"

dir="$(project unannotated)"
cp "$FIXTURES/pens/unannotated.pen" "$dir/design/app.pen"
assert_eq "suggests design when only components are annotated" \
  "$(expect /widgettino:design 'no annotated screens in design/app.pen')" \
  "$("$SCRIPT" "$dir")"

dir="$(project no-progress)"
rm "$dir/.widgettino/progress/habits.md"
assert_eq "suggests implement when screens carry metadata and no progress file exists" \
  "$(expect '/widgettino:implement <feature>' 'no progress file in .widgettino/progress/')" \
  "$("$SCRIPT" "$dir")"

for pen in context-only name-only; do
  dir="$(project "$pen")"
  cp "$FIXTURES/pens/$pen.pen" "$dir/design/app.pen"
  rm -r "$dir/.widgettino/progress"
  assert_eq "reads screen annotations from $pen" \
    "$(expect '/widgettino:implement <feature>' 'no progress file in .widgettino/progress/')" \
    "$("$SCRIPT" "$dir")"
done

dir="$(project open-progress)"
assert_eq "suggests implement for a feature with open tasks" \
  "$(expect '/widgettino:implement habits' '.widgettino/progress/habits.md has open tasks')" \
  "$("$SCRIPT" "$dir")"

dir="$(project first-open)"
printf '# Progress: alpha\n\nStatus: Done\n' > "$dir/.widgettino/progress/alpha.md"
cp "$dir/.widgettino/progress/habits.md" "$dir/.widgettino/progress/zeta.md"
assert_eq "suggests the first feature with open tasks" \
  "$(expect '/widgettino:implement habits' '.widgettino/progress/habits.md has open tasks')" \
  "$("$SCRIPT" "$dir")"

dir="$(project stills)"
python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
d["children"][0]["children"] = [{"type": "ref", "id": "f1e", "ref": "emp01", "name": "Empty state", "descendants": {"emp01i": {"type": "frame", "id": "stl01", "name": "Illustration", "width": 200, "height": 200, "fill": {"type": "image", "enabled": True, "url": "animations/habits_list_empty.png", "mode": "contain"}}}}]
json.dump(d, open(sys.argv[1], "w"), indent=2)
' "$dir/design/app.pen"
assert_eq "a design whose frames hold stills, as animate leaves it, gets the same suggestion" \
  "$("$SCRIPT" "$TMP/open-progress")" "$("$SCRIPT" "$dir")"

dir="$(project unstarted)"
printf '# Progress: habits\n\n## Tasks\n' > "$dir/.widgettino/progress/habits.md"
assert_eq "treats a progress file without task status as open" \
  "$(expect '/widgettino:implement habits' '.widgettino/progress/habits.md has open tasks')" \
  "$("$SCRIPT" "$dir")"

dir="$(project blocked)"
sed -i.bak 's/Open/Blocked/' "$dir/.widgettino/progress/habits.md"
rm "$dir/.widgettino/progress/habits.md.bak"
assert_eq "treats a blocked task as open" \
  "$(expect '/widgettino:implement habits' '.widgettino/progress/habits.md has open tasks')" \
  "$("$SCRIPT" "$dir")"

dir="$(project done)"
sed -i.bak 's/Open/Done/' "$dir/.widgettino/progress/habits.md"
rm "$dir/.widgettino/progress/habits.md.bak"
printf '# Progress: alpha\n\nStatus: Done\n' > "$dir/.widgettino/progress/alpha.md"
assert_eq "suggests design when every task is done" \
  "$(expect /widgettino:design 'every task in .widgettino/progress/ is done')" \
  "$("$SCRIPT" "$dir")"

# A built project, as scripts/tests/fixtures/sync-status holds one: two screens built,
# one drawn and not built, and a theme written from the design's tokens.
# built <name>: copies it to $TMP/<name> with a brief and a finished progress file.
built() {
  cp -R "$ROOT/scripts/tests/fixtures/sync-status/project" "$TMP/$1"
  cp "$FIXTURES/project/.widgettino/brief.md" "$TMP/$1/.widgettino/brief.md"
  mkdir "$TMP/$1/.widgettino/progress"
  printf '# Progress: brews\n\nStatus: Done\n' > "$TMP/$1/.widgettino/progress/brews.md"
  printf '%s\n' "$TMP/$1"
}

dir="$(built new-screen)"
assert_eq "suggests sync when every task is done and the design map holds a screen that is not built" \
  "$(expect /widgettino:sync 'the saved design differs from the built code: brew_create new')" \
  "$("$SCRIPT" "$dir")"

dir="$(built redesigned)"
python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
def walk(n, inside):
    inside = inside or n.get("id") == "bl3"
    if inside and n.get("type") == "text" and isinstance(n.get("content"), str):
        n["content"] += "!"
    for c in n.get("children") or []:
        walk(c, inside)
walk(d, False)
for v in d["variables"].values():
    if v.get("type") == "color":
        v["value"] = "#123456"
json.dump(d, open(sys.argv[1], "w"), indent=2)
' "$dir/design/app.pen"
assert_eq "names every screen that differs, in the map's order, and the changed tokens" \
  "$(expect /widgettino:sync 'the saved design differs from the built code: brews_list redesigned, brew_create new, tokens changed')" \
  "$("$SCRIPT" "$dir")"

# in_sync <name>: a built project whose code matches its design: the screen that is not
# built is no longer in the design map.
in_sync() {
  local dir
  dir="$(built "$1")"
  python3 -I -c '
import sys
t = open(sys.argv[1]).read()
a = t.index("  - id: brew_create")
b = t.index("components:")
open(sys.argv[1], "w").write(t[:a] + t[b:])
' "$dir/.widgettino/design-map.yaml"
  printf '%s\n' "$dir"
}

dir="$(in_sync in-sync)"
assert_eq "suggests design when every task is done and the code matches the design" \
  "$(expect /widgettino:design 'every task in .widgettino/progress/ is done')" \
  "$("$SCRIPT" "$dir")"

# save <dir> <subject>: commits every change of the working tree under a test identity.
save() {
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --no-verify -m "$2"
}

# committed <name> <subject>: an in-sync project as a git repository whose last commit is
# Widgettino's, with that subject.
committed() {
  local dir
  dir="$(in_sync "$1")"
  git -C "$dir" init -q
  save "$dir" 'chore: scaffold'
  printf '// built\n' >> "$dir/lib/features/brews/presentation/brew_detail_view.dart"
  save "$dir" "$2"
  printf '%s\n' "$dir"
}

LIST_VIEW=lib/features/brews/presentation/brews_list_view.dart

dir="$(committed adopt-view 'feat(brews): sync brew_detail')"
printf '// padding 24\n' >> "$dir/$LIST_VIEW"
save "$dir" 'fix: more padding in the brews list'
assert_eq "suggests adopt when a commit after Widgettino's last one changed lib/" \
  "$(expect /widgettino:adopt "lib/ changed after Widgettino's last commit, feat(brews): sync brew_detail")" \
  "$("$SCRIPT" "$dir")"

dir="$(committed adopt-own-feat 'feat(brews): screen brew_detail')"
printf '// sorted by date\n' >> "$dir/$LIST_VIEW"
save "$dir" 'feat(brews): screen reader labels for the brews'
printf '# Notes\n' > "$dir/NOTES.md"
save "$dir" 'docs: add notes'
assert_eq "a conventional commit of the developer is not Widgettino's, and a later commit outside lib/ does not hide it" \
  "$(expect /widgettino:adopt "lib/ changed after Widgettino's last commit, feat(brews): screen brew_detail")" \
  "$("$SCRIPT" "$dir")"

dir="$(committed adopt-test-only 'feat(brews): adopt component card')"
printf '// another case\n' >> "$dir/test/features/brews/presentation/brews_list_view_test.dart"
save "$dir" 'test: cover the empty list'
assert_eq "a commit that changes only test/ suggests no adopt" \
  "$(expect /widgettino:design 'every task in .widgettino/progress/ is done')" \
  "$("$SCRIPT" "$dir")"

dir="$(committed adopt-adopted 'feat(brews): sync brew_detail')"
printf '// padding 24\n' >> "$dir/$LIST_VIEW"
save "$dir" 'fix: more padding in the brews list'
printf '\n' >> "$dir/design/app.pen"
save "$dir" 'feat(brews): adopt brews_list'
assert_eq "a change of lib/ that Widgettino adopted since suggests no adopt" \
  "$(expect /widgettino:design 'every task in .widgettino/progress/ is done')" \
  "$("$SCRIPT" "$dir")"

dir="$(committed adopt-after-design 'feat(brews): sync brew_detail')"
printf '// padding 24\n' >> "$dir/$LIST_VIEW"
save "$dir" 'fix: more padding in the brews list'
python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
for v in d["variables"].values():
    if v.get("type") == "color":
        v["value"] = "#123456"
json.dump(d, open(sys.argv[1], "w"), indent=2)
' "$dir/design/app.pen"
assert_eq "a design change comes before a code change" \
  "$(expect /widgettino:sync 'the saved design differs from the built code: tokens changed')" \
  "$("$SCRIPT" "$dir")"

dir="$(built open-task)"
printf '# Progress: brews\n\nStatus: Open\n' > "$dir/.widgettino/progress/brews.md"
assert_eq "an open task comes before a design change" \
  "$(expect '/widgettino:implement brews' '.widgettino/progress/brews.md has open tasks')" \
  "$("$SCRIPT" "$dir")"

dir="$(built broken-map)"
printf '\tscreens: [\n' > "$dir/.widgettino/design-map.yaml"
assert_eq "suggests design when the design map cannot be read" \
  "$(expect /widgettino:design 'every task in .widgettino/progress/ is done')" \
  "$("$SCRIPT" "$dir")"

assert_eq "defaults to the current directory" \
  "$(expect /widgettino:init 'no .widgettino/config.yaml')" \
  "$(cd "$TMP/empty" && "$SCRIPT")"

assert_status "exits 2 when the project directory does not exist" 2 "$SCRIPT" "$TMP/missing"

finish
