#!/usr/bin/env bash
# Tests for scripts/init-project.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/init-project.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/init-project"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

VALUES=(--architecture bloc --router go_router --design-file design/habits.pen --min-sdk 3.47.6)

# snapshot <dir>: prints every file and directory under <dir> with a checksum.
snapshot() {
  (cd "$1" && find . -print | sort | while read -r path; do
    if [ -f "$path" ]; then printf '%s %s\n' "$path" "$(cksum < "$path")"; else printf '%s/\n' "$path"; fi
  done)
}

mkdir "$TMP/fresh"
assert_eq "creates the design file and config" \
  "$(printf 'wrote\tdesign/\nwrote\tdesign/habits.pen\nwrote\t.widgettino/config.yaml')" \
  "$("$SCRIPT" "${VALUES[@]}" "$TMP/fresh")"
assert_eq "writes the config from the template with the file's schema version" \
  "$(cat "$FIXTURES/config.yaml")" \
  "$(cat "$TMP/fresh/.widgettino/config.yaml")"
assert_eq "creates the design file as the empty pen.dev document" \
  "$(cat "$ROOT/templates/empty.pen")" \
  "$(cat "$TMP/fresh/design/habits.pen")"

before="$(snapshot "$TMP/fresh")"
assert_eq "a rerun writes nothing" \
  "$(printf 'skipped\tdesign/\texists\nskipped\tdesign/habits.pen\texists\nskipped\t.widgettino/config.yaml\texists')" \
  "$("$SCRIPT" "${VALUES[@]}" "$TMP/fresh")"
assert_eq "a rerun leaves every file as it was" "$before" "$(snapshot "$TMP/fresh")"

assert_eq "a rerun without values keeps the existing config" \
  "$(printf 'skipped\tdesign/\texists\nskipped\tdesign/habits.pen\texists\nskipped\t.widgettino/config.yaml\texists')" \
  "$("$SCRIPT" "$TMP/fresh")"

rm -r "$TMP/fresh/design"
assert_eq "recreates the missing folder and the design file named in the config" \
  "$(printf 'wrote\tdesign/\nwrote\tdesign/habits.pen\nskipped\t.widgettino/config.yaml\texists')" \
  "$("$SCRIPT" --architecture mvvm_provider --router navigator --design-file design/other.pen "$TMP/fresh")"
assert_eq "never rewrites an existing config" \
  "$(cat "$FIXTURES/config.yaml")" \
  "$(cat "$TMP/fresh/.widgettino/config.yaml")"

mkdir -p "$TMP/existing/design"
cp "$FIXTURES/minified.pen" "$TMP/existing/design/habits.pen"
"$SCRIPT" "${VALUES[@]}" "$TMP/existing" >/dev/null
assert_eq "pins the version an existing design file reports" \
  '  pen_schema_version: "2.19"' \
  "$(grep pen_schema_version "$TMP/existing/.widgettino/config.yaml")"
assert_eq "leaves an existing design file untouched" \
  "$(cat "$FIXTURES/minified.pen")" \
  "$(cat "$TMP/existing/design/habits.pen")"

mkdir "$TMP/no-sdk"
"$SCRIPT" --architecture bloc --router go_router --design-file design/habits.pen "$TMP/no-sdk" >/dev/null
assert_eq "writes an empty min_sdk when none is given" \
  '  min_sdk: ""' \
  "$(grep min_sdk "$TMP/no-sdk/.widgettino/config.yaml")"

mkdir -p "$TMP/unreadable/design"
printf 'not json\n' > "$TMP/unreadable/design/habits.pen"
assert_status "exits 1 when the design file reports no version" 1 "$SCRIPT" "${VALUES[@]}" "$TMP/unreadable"
assert_eq "writes nothing when the design file reports no version" \
  "$(printf './\n./design/\n./design/habits.pen %s' "$(cksum < "$TMP/unreadable/design/habits.pen")")" \
  "$(snapshot "$TMP/unreadable")"

mkdir "$TMP/invalid"
assert_status "exits 2 without values and without a config" 2 "$SCRIPT" "$TMP/invalid"
assert_status "exits 2 for an architecture that is not snake_case" 2 \
  "$SCRIPT" --architecture Bloc --router go_router --design-file design/habits.pen "$TMP/invalid"
assert_status "exits 2 for a design file outside the project" 2 \
  "$SCRIPT" --architecture bloc --router go_router --design-file ../habits.pen "$TMP/invalid"
assert_status "exits 2 for a design file that is not a .pen file" 2 \
  "$SCRIPT" --architecture bloc --router go_router --design-file design/habits.json "$TMP/invalid"
assert_status "exits 2 for a min_sdk that is not a version" 2 \
  "$SCRIPT" "${VALUES[@]}" --min-sdk stable "$TMP/invalid"
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" "${VALUES[@]}" --force "$TMP/invalid"
assert_eq "writes nothing for invalid values" "./" "$(snapshot "$TMP/invalid")"
assert_status "exits 2 when the project directory does not exist" 2 "$SCRIPT" "${VALUES[@]}" "$TMP/missing"

finish
