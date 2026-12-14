#!/usr/bin/env bash
# Tests for scripts/list-skills.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/list-skills.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/list-skills"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

assert_eq "prints one line per skill from frontmatter" \
  "$(cat "$FIXTURES/expected.tsv")" \
  "$("$SCRIPT" "$FIXTURES/skills")"

cp -R "$FIXTURES/skills" "$TMP/skills"
mkdir "$TMP/skills/zeta"
printf -- '---\nname: zeta\ndescription: Added later.\nargument-hint: <x>\nmetadata:\n  kind: primitive\n---\n' \
  > "$TMP/skills/zeta/SKILL.md"
assert_eq "a new skill folder adds a line without editing the script" \
  "$(cat "$FIXTURES/expected.tsv"; printf 'zeta\tprimitive\t<x>\tAdded later.')" \
  "$("$SCRIPT" "$TMP/skills")"

mkdir -p "$TMP/crlf/eta"
printf -- '---\r\nname: eta\r\ndescription: Saved on Windows.\r\nargument-hint: <y>\r\n---\r\n' \
  > "$TMP/crlf/eta/SKILL.md"
assert_eq "reads frontmatter with CRLF line endings" \
  "$(printf 'eta\t\t<y>\tSaved on Windows.')" \
  "$("$SCRIPT" "$TMP/crlf")"

assert_status "exits 2 without arguments" 2 "$SCRIPT"
assert_status "exits 2 when the directory does not exist" 2 "$SCRIPT" "$TMP/missing"

skill_count="$(find "$ROOT/skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l | tr -d ' ')"
assert_eq "lists every skill in the plugin" \
  "$skill_count" \
  "$("$SCRIPT" "$ROOT/skills" | wc -l | tr -d ' ')"
assert_eq "lists help as a command" \
  "help	command" \
  "$("$SCRIPT" "$ROOT/skills" | grep '^help	' | cut -f1,2)"

finish
