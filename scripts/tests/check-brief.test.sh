#!/usr/bin/env bash
# Tests for scripts/check-brief.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/check-brief.sh"
VALID="$ROOT/scripts/tests/fixtures/check-brief/valid.md"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# variant <name> <sed script>: writes valid.md edited by the sed script to $TMP/<name>.md.
variant() {
  sed -e "$2" "$VALID" > "$TMP/$1.md"
}

# assert_finding <description> <brief> <finding>: the check exits 1 and reports the finding.
assert_finding() {
  local output status
  output="$("$SCRIPT" "$2")"
  status=$?
  assert_eq "$1: exits 1" "exit 1" "exit $status"
  if printf '%s\n' "$output" | grep -qxF "$3"; then
    pass "$1: reports it"
  else
    fail "$1: reports it"
    printf '    expected the line: %s\n    got:\n%s\n' "$3" "$(printf '%s\n' "$output" | sed 's/^/      /')"
  fi
}

assert_eq "prints the screens of a valid brief" \
  "$(printf 'habits_list\t/habits\tloading,empty,filled,error\tHabits\nhabit_detail\t/habits/:id\tdefault,loading\tHabit\nhabit_create\t/habits/new\tdefault,invalid\tNew habit')" \
  "$("$SCRIPT" "$VALID")"
assert_status "exits 0 for a valid brief" 0 "$SCRIPT" "$VALID"

# The template is the contract: filled in, it passes the check.
sed -e 's/{{screen_id}}/habits_list/' -e 's|{{route}}|/habits|' -e 's/{{states}}/filled/' \
  -e 's/{{colors}}/primary #2F7D5B/' -e 's/{{[a-z_]*}}/text/g' \
  "$ROOT/templates/brief.md" > "$TMP/template-filled.md"
assert_eq "the filled-in template passes" \
  "$(printf 'habits_list\t/habits\tfilled\ttext')" \
  "$("$SCRIPT" "$TMP/template-filled.md")"
assert_finding "the unfilled template fails" "$ROOT/templates/brief.md" \
  'line 1: placeholder {{app_name}} is not filled'

awk '{ printf "%s\r\n", $0 }' "$VALID" > "$TMP/crlf.md"
assert_eq "reads CRLF line endings" \
  "$("$SCRIPT" "$VALID")" \
  "$("$SCRIPT" "$TMP/crlf.md")"

variant multiline-comment 's/^<!-- \(.*\) -->$/<!--\
\1\
-->/'
assert_eq "ignores a comment over several lines" \
  "$("$SCRIPT" "$VALID")" \
  "$("$SCRIPT" "$TMP/multiline-comment.md")"

variant extra-section '/^## Constraints/i\
## Notes\
\
Anything.\
'
assert_eq "ignores a section the template does not have" \
  "$("$SCRIPT" "$VALID")" \
  "$("$SCRIPT" "$TMP/extra-section.md")"

variant extra-field '/^- Route: `\/habits`/a\
- Notes: sorted by name'
assert_eq "ignores a screen field the template does not have" \
  "$("$SCRIPT" "$VALID")" \
  "$("$SCRIPT" "$TMP/extra-field.md")"

variant no-title '1d'
assert_finding "a brief needs a title" "$TMP/no-title.md" \
  'no "# <app name>" heading before the first section'

variant no-users '/^## Users/,/^## Platforms/{/^## Platforms/!d;}'
assert_finding "every section is required" "$TMP/no-users.md" 'missing section "## Users"'

variant empty-users '/^- People who want/d'
assert_finding "no section is empty" "$TMP/empty-users.md" 'line 9: section "## Users" is empty'

variant comment-only-users 's/^- People who want.*/<!-- users -->/'
assert_finding "a comment does not fill a section" "$TMP/comment-only-users.md" \
  'line 9: section "## Users" is empty'

variant swapped 's/^## Users$/## PLATFORMS/;s/^## Platforms$/## Users/;s/^## PLATFORMS$/## Platforms/'
assert_finding "sections keep the template order" "$TMP/swapped.md" \
  'line 13: section "## Users" comes after "## Platforms"'

variant twice '/^## Out of scope/i\
## Users\
\
- Everyone.\
'
assert_finding "a section appears once" "$TMP/twice.md" 'line 64: section "## Users" appears twice'

variant placeholder 's/^- Font: Inter$/- Font: {{font}}/'
assert_finding "no placeholder is left" "$TMP/placeholder.md" 'line 55: placeholder {{font}} is not filled'

variant no-screens '/^### /,/^## Brand inputs/{/^## Brand inputs/!d;}'
assert_finding "the inventory needs a screen" "$TMP/no-screens.md" \
  'line 23: section "## Screen inventory" is empty'

variant prose-screens '/^### habits_list/,/^## Brand inputs/{/^## Brand inputs/!d;}
/^## Screen inventory/a\
\
Three screens.\
'
assert_finding "prose is not a screen" "$TMP/prose-screens.md" \
  'line 23: section "## Screen inventory" has no "### <screen_id>" block'

variant camel-id 's/^### habit_detail$/### HabitDetail/'
assert_finding "screen ids are snake_case" "$TMP/camel-id.md" \
  'line 34: screen id "HabitDetail" is not snake_case'

variant duplicate-id 's/^### habit_create$/### habit_detail/;s|`/habits/new`|`/habits/create`|'
assert_finding "screen ids are unique" "$TMP/duplicate-id.md" \
  'line 43: screen id "habit_detail" appears twice'

variant no-route '/^- Route: `\/habits\/:id`/d'
assert_finding "every screen field is required" "$TMP/no-route.md" \
  'line 34: screen "habit_detail" has no "- Route:" field'

variant empty-purpose 's/^- Purpose: Creates a habit from a name.$/- Purpose:/'
assert_finding "no screen field is empty" "$TMP/empty-purpose.md" \
  'line 46: field "Purpose" of screen "habit_create" is empty'

variant two-names '/^- Name: Habit$/a\
- Name: Detail'
assert_finding "a screen field appears once" "$TMP/two-names.md" \
  'line 37: screen "habit_detail" has "- Name:" twice'

variant relative-route 's|`/habits/new`|`habits/new`|'
assert_finding "routes start with a slash" "$TMP/relative-route.md" \
  'line 49: route "habits/new" of screen "habit_create" must start with / and have no spaces'

variant spaced-route 's|`/habits/new`|/habits/new habit|'
assert_finding "routes have no spaces" "$TMP/spaced-route.md" \
  'line 49: route "/habits/new habit" of screen "habit_create" must start with / and have no spaces'

variant shared-route 's|`/habits/new`|`/habits`|'
assert_finding "routes are unique" "$TMP/shared-route.md" \
  'line 49: route "/habits" of screen "habit_create" is also the route of "habits_list"'

variant camel-state 's/^- States: default, invalid$/- States: default, Invalid/'
assert_finding "states are snake_case" "$TMP/camel-state.md" \
  'line 50: state "Invalid" of screen "habit_create" is not snake_case'

variant duplicate-state 's/^- States: default, loading$/- States: default, loading, loading/'
assert_finding "states are unique" "$TMP/duplicate-state.md" \
  'line 41: state "loading" of screen "habit_detail" appears twice'

variant no-base-state 's/^- States: default, invalid$/- States: invalid/'
assert_finding "every screen has default or filled" "$TMP/no-base-state.md" \
  'line 50: screen "habit_create" has neither a default nor a filled state'

variant no-tone '/^- Tone: /d'
assert_finding "every brand field is required" "$TMP/no-tone.md" \
  'line 52: section "## Brand inputs" has no "- Tone:" field'

variant empty-references 's/^- References: .*/- References:/'
assert_finding "no brand field is empty" "$TMP/empty-references.md" \
  'line 57: field "References" of "## Brand inputs" is empty'

variant named-colors 's/^- Colors: .*/- Colors: calm green and warm amber/'
assert_finding "colors name a hex value" "$TMP/named-colors.md" \
  'line 54: field "Colors" names no #RRGGBB color'

assert_eq "--fonts prints one family as heading and body" \
  "$(printf 'heading\tInter\nbody\tInter')" \
  "$("$SCRIPT" --fonts "$VALID")"

variant two-fonts 's/^- Font: Inter$/- Font: Source Serif 4 (headings), Inter (body)/'
assert_eq "--fonts prints a heading family and a body family" \
  "$(printf 'heading\tSource Serif 4\nbody\tInter')" \
  "$("$SCRIPT" --fonts "$TMP/two-fonts.md")"
assert_eq "a heading and a body family pass the check" \
  "$("$SCRIPT" "$VALID")" \
  "$("$SCRIPT" "$TMP/two-fonts.md")"

variant tight-fonts 's/^- Font: Inter$/- Font: Fraunces (headings),Inter (body)/'
assert_eq "--fonts reads the families without a space after the comma" \
  "$(printf 'heading\tFraunces\nbody\tInter')" \
  "$("$SCRIPT" --fonts "$TMP/tight-fonts.md")"

FONT_FINDING='line 55: field "Font" is neither "<family>" nor "<family> (headings), <family> (body)"'
variant prose-font 's/^- Font: Inter$/- Font: Fraunces for headings, Inter for body/'
assert_finding "a font in prose fails" "$TMP/prose-font.md" "$FONT_FINDING"
variant swapped-fonts 's/^- Font: Inter$/- Font: Inter (body), Fraunces (headings)/'
assert_finding "the heading family comes first" "$TMP/swapped-fonts.md" "$FONT_FINDING"
variant heading-only 's/^- Font: Inter$/- Font: Fraunces (headings)/'
assert_finding "a heading family needs a body family" "$TMP/heading-only.md" "$FONT_FINDING"
variant three-fonts 's/^- Font: Inter$/- Font: Fraunces (headings), Inter (body), Roboto Mono (numbers)/'
assert_finding "a third family fails" "$TMP/three-fonts.md" "$FONT_FINDING"
assert_eq "--fonts reports the findings of a brief that fails, and no family" \
  "$FONT_FINDING" \
  "$("$SCRIPT" --fonts "$TMP/prose-font.md")"
assert_status "--fonts exits 1 for a brief that fails" 1 "$SCRIPT" --fonts "$TMP/named-colors.md"

# Reference paths are relative to the current directory, the project root.
mkdir -p "$TMP/project/design/references"
printf 'png\n' > "$TMP/project/design/references/ref-4b1df88a4559.png"
printf 'png\n' > "$TMP/project/design/references/My board.png"
NOTE='(lends its soft green on the cards and its large numerals; not its tab bar, its arrangement)'
variant references "s|^- References: .*|- References: Streaks; https://dribbble.com/shots/1-habits; design/references/ref-4b1df88a4559.png $NOTE; \`design/references/My board.png\` (lends its accent #F2A541 (warm amber) as whole areas; not its arrangement)|"
variant missing-reference "s|^- References: .*|- References: Streaks; \`design/references/ref-000000000000.png\` $NOTE|"
variant missing-bare-reference "s|^- References: .*|- References: design/references/gone.png $NOTE|"
variant borrow-note "s|^- References: .*|- References: Streaks; \`design/references/ref-4b1df88a4559.png\` (soft green cards); \`design/references/My board.png\` $NOTE|"
variant bare-borrow-note 's|^- References: .*|- References: design/references/ref-4b1df88a4559.png (soft green cards)|'
variant no-note 's|^- References: .*|- References: `design/references/ref-4b1df88a4559.png`; Streaks|'
variant no-not 's|^- References: .*|- References: `design/references/ref-4b1df88a4559.png` (lends its soft green on the cards)|'
variant no-arrangement 's|^- References: .*|- References: `design/references/ref-4b1df88a4559.png` (lends its soft green on the cards; not its tab bar)|'
variant next-note "s|^- References: .*|- References: \`design/references/ref-4b1df88a4559.png\` (lends its soft green); \`design/references/My board.png\` $NOTE|"
variant links-only 's|^- References: .*|- References: Streaks; https://dribbble.com/shots/1-habits (soft green cards)|'
cd "$TMP/project" || exit 1
assert_eq "accepts references saved in design/references, plain or in backticks" \
  "$("$SCRIPT" "$VALID")" \
  "$("$SCRIPT" "$TMP/references.md")"
assert_finding "a reference in backticks exists" "$TMP/missing-reference.md" \
  'line 57: reference "design/references/ref-000000000000.png" does not exist'
assert_finding "a plain reference exists" "$TMP/missing-bare-reference.md" \
  'line 57: reference "design/references/gone.png" does not exist'

# A saved image says what it lends and what it does not, and never lends its arrangement.
NOTE_FINDING='line 57: reference "design/references/ref-4b1df88a4559.png" needs a note of the form "(lends <traits>; not <what else it does not lend,> its arrangement)"'
assert_finding "a note on what to borrow fails" "$TMP/borrow-note.md" "$NOTE_FINDING"
assert_eq "and only the image with that note is reported" "$NOTE_FINDING" "$("$SCRIPT" "$TMP/borrow-note.md")"
assert_finding "a plain reference needs the note too" "$TMP/bare-borrow-note.md" "$NOTE_FINDING"
assert_finding "a saved image needs a note" "$TMP/no-note.md" "$NOTE_FINDING"
assert_finding "a note says what the image does not lend" "$TMP/no-not.md" "$NOTE_FINDING"
assert_finding "a note ends with the arrangement" "$TMP/no-arrangement.md" "$NOTE_FINDING"
assert_finding "a note does not borrow the ending of the next image's note" "$TMP/next-note.md" "$NOTE_FINDING"
assert_eq "app names and links need no note" \
  "$("$SCRIPT" "$VALID")" \
  "$("$SCRIPT" "$TMP/links-only.md")"

assert_status "exits 2 without a file" 2 "$SCRIPT"
assert_status "exits 2 for a missing file" 2 "$SCRIPT" "$TMP/missing.md"
assert_status "exits 2 for two files" 2 "$SCRIPT" "$VALID" "$VALID"
assert_status "exits 2 for --fonts without a file" 2 "$SCRIPT" --fonts
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" --screens "$VALID"

finish
