#!/usr/bin/env bash
# Project protection applies even when the Widgettino config is valid.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"
S="$ROOT/scripts"
FIXTURES="$S/tests/fixtures"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

assert_status "a new project is safe" 0 "$S/check-project.sh" "$TMP"
assert_status "a missing project is an error" 2 "$S/check-project.sh" "$TMP/absent"

# These writers normally run from the project root. Stub external tools so
# even a regression cannot start Flutter, contact a server or save a document.
for tool in pen curl fvm flutter; do
  stub "$TMP/bin" "$tool" 'echo "$0" >> "$EXTERNAL_LOG"; exit 1'
done
export EXTERNAL_LOG="$TMP/external"
export PATH="$TMP/bin:$PATH"

for kind in original mixed; do
  dir="$TMP/$kind"
  mkdir -p "$dir/.flutteria" "$dir/design"
  cp "$FIXTURES/detect-project/greenfield/pubspec.yaml" "$dir"
  printf 'version: 1\ndesign:\n  file: design/habits.pen\n' > "$dir/.flutteria/config.yaml"
  printf 'screens: []\n' > "$dir/.flutteria/design-map.yaml"
  printf '%s\n' '{"version":"2.26","children":[{"type":"frame","id":"a","metadata":{"type":"flutteria.screen"}}]}' > "$dir/design/habits.pen"
  if [ "$kind" = mixed ]; then
    mkdir "$dir/.widgettino"
    cp "$FIXTURES/init-project/config.yaml" "$dir/.widgettino/"
    printf 'Keep this brief.\n' > "$dir/.widgettino/brief.md"
  fi
  cp -R "$dir" "$dir.before"
  for script in check-project detect-project next-command; do
    assert_status "$kind stops $script" 1 "$S/$script.sh" "$dir"
    message="$("$S/$script.sh" "$dir" 2>&1)"
    assert_eq "$kind gets the original plugin's help from $script" yes \
      "$(printf '%s\n' "$message" | grep -qF '.flutteria/' && printf '%s\n' "$message" | grep -qF /flutteria:help && echo yes)"
  done
  assert_status "$kind refuses init" 1 "$S/init-project.sh" --architecture bloc --router go_router --design-file design/new.pen "$dir"
  assert_status "$kind refuses an explicit brief replacement" 1 "$S/write-brief.sh" --overwrite "$dir" < "$FIXTURES/check-brief/valid.md"
  assert_status "$kind refuses reference copies" 1 "$S/save-references.sh" --project "$dir" "$FIXTURES/adopt-status/after.png"
  cd "$dir" || exit 1
  assert_status "$kind refuses Pen saves without a manual fallback" 5 "$S/pen-save.sh" design/habits.pen
  assert_status "$kind refuses token writes" 1 "$S/pen-tokens.py" "$FIXTURES/pen-tokens/design.pen" --write tokens.json
  assert_status "$kind refuses a new animation harness" 1 "$S/render-animation.py" --prepare
  assert_status "$kind refuses animation writes" 1 "$S/dark-animation.py" "$FIXTURES/dark-animation/light.json" dark.json --tokens "$FIXTURES/dark-animation/tokens.json"
  assert_status "$kind refuses composites" 1 "$S/verify-compose.py" "$FIXTURES/verify-compose/design.png" "$FIXTURES/verify-compose/impl.png" composite.png
  assert_status "$kind refuses font downloads" 1 "$S/fetch-fonts.sh" --dest assets/fonts Inter:400
  assert_status "$kind refuses icon downloads" 1 "$S/fetch-icons.sh" --dest assets/fonts design/habits.pen
  assert_eq "$kind runs no external tools" "" "$(cat "$EXTERNAL_LOG" 2>/dev/null)"
  assert_eq "$kind leaves both the directory layout and contents alone" "" "$(diff -r "$dir.before" "$dir")"
done

mkdir "$TMP/.flutteria"
assert_status "even an empty original directory is protected" 1 "$S/check-project.sh" "$TMP"

finish
