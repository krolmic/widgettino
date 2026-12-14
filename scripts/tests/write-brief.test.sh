#!/usr/bin/env bash
# Tests for scripts/write-brief.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/write-brief.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/write-brief"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
umask 022

# project <dir>: creates an initialized project with a config and no brief.
project() {
  mkdir -p "$1/.widgettino"
  cp "$FIXTURES/config.yaml" "$1/.widgettino/config.yaml"
}

# snapshot <dir>: prints every file and directory under <dir> with a checksum.
snapshot() {
  (cd "$1" && find . -print | sort | while read -r path; do
    if [ -f "$path" ]; then printf '%s %s\n' "$path" "$(cksum < "$path")"; else printf '%s/\n' "$path"; fi
  done)
}

sed 's/^- Tone: calm, encouraging$/- Tone: calm, playful/' "$FIXTURES/brief.md" > "$TMP/revised.md"
sed 's/^- Font: Inter$/- Font:/' "$FIXTURES/brief.md" > "$TMP/invalid.md"

project "$TMP/fresh"
assert_eq "writes the brief" \
  "$(printf 'wrote\t.widgettino/brief.md')" \
  "$("$SCRIPT" "$TMP/fresh" < "$FIXTURES/brief.md")"
assert_eq "writes the draft as it is" "$(cat "$FIXTURES/brief.md")" "$(cat "$TMP/fresh/.widgettino/brief.md")"
assert_eq "writes the brief with the usual file mode" "-rw-r--r--" \
  "$(ls -l "$TMP/fresh/.widgettino/brief.md" | cut -c1-10)"

before="$(snapshot "$TMP/fresh")"
assert_eq "a rerun with the same draft writes nothing" \
  "$(printf 'skipped\t.widgettino/brief.md\tunchanged')" \
  "$("$SCRIPT" "$TMP/fresh" < "$FIXTURES/brief.md")"
assert_eq "a rerun leaves every file as it was" "$before" "$(snapshot "$TMP/fresh")"
assert_eq "--overwrite with the same draft writes nothing either" \
  "$(printf 'skipped\t.widgettino/brief.md\tunchanged')" \
  "$("$SCRIPT" --overwrite "$TMP/fresh" < "$FIXTURES/brief.md")"

output="$("$SCRIPT" "$TMP/fresh" < "$TMP/revised.md")"
status=$?
assert_eq "exits 3 when the brief differs from the draft" "exit 3" "exit $status"
assert_eq "names the brief that differs, then diffs it against the draft" \
  "$(printf 'differs\t.widgettino/brief.md\n--- .widgettino/brief.md\n+++ draft')" \
  "$(printf '%s\n' "$output" | sed -n '1,3p')"
assert_eq "the diff shows the changed line" \
  "$(printf -- '-- Tone: calm, encouraging\n+- Tone: calm, playful')" \
  "$(printf '%s\n' "$output" | grep -E '^[-+]- Tone:')"
assert_eq "keeps the brief that differs" "$before" "$(snapshot "$TMP/fresh")"

assert_eq "--overwrite replaces a brief that differs" \
  "$(printf 'wrote\t.widgettino/brief.md')" \
  "$("$SCRIPT" --overwrite "$TMP/fresh" < "$TMP/revised.md")"
assert_eq "writes the revised draft" "$(cat "$TMP/revised.md")" "$(cat "$TMP/fresh/.widgettino/brief.md")"
assert_eq "leaves no temporary file" "$(printf './.widgettino/brief.md\n./.widgettino/config.yaml')" \
  "$(cd "$TMP/fresh" && find . -type f | sort)"

before="$(snapshot "$TMP/fresh")"
output="$("$SCRIPT" --overwrite "$TMP/fresh" < "$TMP/invalid.md")"
status=$?
assert_eq "exits 1 when the draft fails the brief check" "exit 1" "exit $status"
assert_eq "prints the findings of the check" 'line 33: field "Font" of "## Brand inputs" is empty' "$output"
assert_eq "keeps the brief when the draft fails, even with --overwrite" "$before" "$(snapshot "$TMP/fresh")"

project "$TMP/invalid"
assert_status "exits 1 for an invalid first draft" 1 "$SCRIPT" "$TMP/invalid" < "$TMP/invalid.md"
assert_eq "writes no brief from an invalid draft" "$(printf './\n./.widgettino/\n./.widgettino/config.yaml %s' "$(cksum < "$FIXTURES/config.yaml")")" \
  "$(snapshot "$TMP/invalid")"

mkdir "$TMP/no-config"
assert_status "exits 4 without .widgettino/config.yaml" 4 "$SCRIPT" "$TMP/no-config" < "$FIXTURES/brief.md"
assert_eq "writes nothing without a config" "./" "$(snapshot "$TMP/no-config")"

assert_status "exits 2 for an unknown option" 2 "$SCRIPT" --force "$TMP/fresh" < "$FIXTURES/brief.md"
assert_status "exits 2 for two project directories" 2 "$SCRIPT" "$TMP/fresh" "$TMP/fresh" < "$FIXTURES/brief.md"
assert_status "exits 2 when the project directory does not exist" 2 "$SCRIPT" "$TMP/missing" < "$FIXTURES/brief.md"

finish
