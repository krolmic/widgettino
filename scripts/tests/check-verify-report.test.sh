#!/usr/bin/env bash
# Tests for scripts/check-verify-report.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/check-verify-report.sh"
PROJECT="$ROOT/scripts/tests/fixtures/check-verify-report/project"
REPORT=".widgettino/verify/habits_list/report.md"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# variant <name> <python>: copies the project to $TMP/<name> and runs the Python
# statements on the report's text as `s`, writing it back.
variant() {
  rm -rf "$TMP/$1"
  cp -R "$PROJECT" "$TMP/$1"
  python3 -I -c '
import sys
path = sys.argv[1]
s = open(path).read()
exec(sys.argv[2])
open(path, "w").write(s)
' "$TMP/$1/$REPORT" "$2"
}

assert_eq "a valid report prints its counts" "valid: 4 states (2 match, 1 mismatch, 1 unverified)" "$("$SCRIPT" habits_list "$PROJECT")"
assert_status "and exits 0" 0 "$SCRIPT" habits_list "$PROJECT"
assert_eq "the project directory defaults to the current one" "valid: 4 states (2 match, 1 mismatch, 1 unverified)" \
  "$(cd "$PROJECT" && "$SCRIPT" habits_list)"

variant missing-state 's = s[:s.index("## error")]'
assert_eq "a state without a section is a finding" "error: no section in the report" "$("$SCRIPT" habits_list "$TMP/missing-state")"
assert_status "and exits 1" 1 "$SCRIPT" habits_list "$TMP/missing-state"

variant everything '
s = s.replace("## loading\n\nVerdict: match (self-reviewed)\nCompared: spacing, colors, shapes of the skeletons\n", "## loading\n\nVerdict: match\n")
s = s.replace("## empty\n\nVerdict: match (self-reviewed)", "## empty\n\nVerdict: ok (self-reviewed)")
s = s.replace("- Habit icons: the design draws outlined droplet and book icons; the implementation draws Material'"'"'s filled water_drop and menu_book.\n- Date line: the design places it 164 px from the top; the implementation 168 px.\n", "")
s = s.replace("Image: filled.side-by-side.png", "Image: filled.png")
s = s.replace("Reason: Pen.app is not connected, so the frame was not exported.", "Reason:")
s += "\n## loading\n\nVerdict: match (self-reviewed)\nVerdict: match (self-reviewed)\nCompared: colors\nImage: loading.side-by-side.png\n"
s += "\n## bogus\n\nVerdict: match (self-reviewed)\nCompared: colors\nImage: bogus.side-by-side.png\n"
s += "\n## empty\n\nCompared: colors\n"
'
assert_eq "a report that breaks every rule has every finding" "$(cat <<'END'
loading: the verdict is not labeled (self-reviewed)
loading: a match names what was compared on a Compared line
empty: the verdict is "ok", not match, mismatch or unverified
filled: a mismatch names at least one difference, a "- " line under Differences
filled: no "Image: filled.side-by-side.png" line
error: an unverified verdict gives its reason on a Reason line
loading: 2 Verdict lines, expected one
bogus: not a state of habits_list in .widgettino/design-map.yaml
empty: no Verdict line
loading: 2 sections, expected one
empty: 2 sections, expected one
END
)" "$("$SCRIPT" habits_list "$TMP/everything")"

variant missing-image 's = s'
rm "$TMP/missing-image/.widgettino/verify/habits_list/empty.side-by-side.png"
assert_eq "a match whose side-by-side image is missing is a finding" \
  "empty: .widgettino/verify/habits_list/empty.side-by-side.png does not exist" "$("$SCRIPT" habits_list "$TMP/missing-image")"

variant unverified-with-image 's = s.replace("Reason: Pen.app is not connected, so the frame was not exported.", "Reason: The fonts are not bundled.\nImage: error.side-by-side.png")'
assert_eq "an unverified state may name an image that does not exist" "valid: 4 states (2 match, 1 mismatch, 1 unverified)" \
  "$("$SCRIPT" habits_list "$TMP/unverified-with-image")"

variant differences-elsewhere 's = s.replace("Differences:\n- Habit icons", "Notes:\n- Habit icons")'
assert_eq "a difference counts only under Differences" "filled: a mismatch names at least one difference, a \"- \" line under Differences" \
  "$("$SCRIPT" habits_list "$TMP/differences-elsewhere")"

variant unlisted-order 's = s.replace("## loading", "## loading ")'
assert_eq "trailing spaces after a state name are ignored" "valid: 4 states (2 match, 1 mismatch, 1 unverified)" \
  "$("$SCRIPT" habits_list "$TMP/unlisted-order")"

assert_status "exits 2 without a screen" 2 "$SCRIPT"
assert_status "exits 2 for an option" 2 "$SCRIPT" --all "$PROJECT"
assert_status "exits 2 for a missing project directory" 2 "$SCRIPT" habits_list "$TMP/nowhere"
assert_status "exits 2 for a screen the design map does not list" 2 "$SCRIPT" nope "$PROJECT"
assert_eq "and names it" "check-verify-report.sh: no screen nope with states in .widgettino/design-map.yaml" \
  "$("$SCRIPT" nope "$PROJECT" 2>&1)"
assert_status "exits 2 for a screen without a report" 2 "$SCRIPT" habit_detail "$PROJECT"
assert_eq "and names the report" "check-verify-report.sh: no .widgettino/verify/habit_detail/report.md" \
  "$("$SCRIPT" habit_detail "$PROJECT" 2>&1)"
mkdir -p "$TMP/no-map" && assert_status "exits 2 without a design map" 2 "$SCRIPT" habits_list "$TMP/no-map"

finish
