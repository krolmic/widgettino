#!/usr/bin/env bash
# Tests for scripts/progress-status.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/progress-status.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/progress-status"
PROGRESS=".widgettino/progress/habits.md"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# project <name> [task ...]: copies the fixture project to $TMP/<name>, makes it a git
# repository with one commit "feat(habits): <task>" per task named, or per task of the
# fixture when none is named, and prints its path.
project() {
  local dir="$TMP/$1" task
  shift
  cp -R "$FIXTURES/project" "$dir"
  git -C "$dir" init -q
  git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'chore: scaffold'
  if [ $# -eq 0 ]; then set -- "data contract" theme "component button" "screen habits_list" navigation; fi
  printf '%s\n' "$@" | while IFS= read -r task; do
    [ -n "$task" ] && git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "feat(habits): $task"
  done
  printf '%s\n' "$dir"
}

# variant <dir> <python>: runs the Python statements on the progress file's text as `s`.
variant() {
  python3 -I -c '
import sys
path = sys.argv[1]
s = open(path).read()
exec(sys.argv[2])
open(path, "w").write(s)
' "$1/$PROGRESS" "$2"
}

dir="$(project complete "data contract" theme "component button" "screen habits_list" navigation)"
assert_eq "a complete progress file with its commits prints the counts" "complete	5 tasks, 5 commits" "$("$SCRIPT" habits "$dir")"
assert_status "and exits 0" 0 "$SCRIPT" habits "$dir"
assert_eq "the project directory defaults to the current one" "complete	5 tasks, 5 commits" "$(cd "$dir" && "$SCRIPT" habits)"
assert_eq "leaves the project as it was" "" "$(diff -r -x .git "$FIXTURES/project" "$dir")"

dir="$(project other-commits "data contract" theme "component button" "screen habits_list" navigation)"
git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'fix(habits): keep the list out of the safe area'
assert_eq "other commits on the branch do not matter" "complete	5 tasks, 5 commits" "$("$SCRIPT" habits "$dir")"

# The next task.
dir="$(project open "data contract" theme "component button")"
variant "$dir" 's = s.replace("### screen habits_list\n\nStatus: Done\nAssumptions:\n- The habit list scrolls when it is longer than the viewport. Basis: the profile'"'"'s View rules\n- The check button has no behavior in the empty state. Basis: no action annotation on it\n", "### screen habits_list\n\nStatus: Open\nAssumptions:\n").replace("### navigation\n\nStatus: Done\nAssumptions: none", "### navigation\n\nStatus: Open\nAssumptions:")'
assert_eq "prints the first task not done with its status and run" "next	screen habits_list	Open	Run 2: screen habits_list" "$("$SCRIPT" habits "$dir")"
assert_status "and exits 1" 1 "$SCRIPT" habits "$dir"

dir="$(project blocked "data contract" theme "component button")"
variant "$dir" 's = s.replace("### screen habits_list\n\nStatus: Done\nAssumptions:\n- The habit list scrolls when it is longer than the viewport. Basis: the profile'"'"'s View rules\n- The check button has no behavior in the empty state. Basis: no action annotation on it\n", "### screen habits_list\n\nStatus: Blocked\nBlocker: flutter test failed twice: a missing import both times; the fake lacks getHabit; add it to the contract\nAssumptions:\n").replace("### navigation\n\nStatus: Done\nAssumptions: none", "### navigation\n\nStatus: Open\nAssumptions:")'
assert_eq "a blocked task is the next task" "next	screen habits_list	Blocked	Run 2: screen habits_list" "$("$SCRIPT" habits "$dir")"

dir="$(project first-open "data contract" "component button" "screen habits_list" navigation)"
variant "$dir" 's = s.replace("### theme\n\nStatus: Done\nAssumptions: none", "### theme\n\nStatus: Open\nAssumptions:")'
assert_eq "the next task is the first in file order, and later done tasks keep their commits" "next	theme	Open	Run 1: data contract, theme, component button" "$("$SCRIPT" habits "$dir")"

# The commits.
dir="$(project missing-commit "data contract" "component button" "screen habits_list" navigation)"
assert_eq "a done task without its commit is missing" "missing	theme	feat(habits): theme" "$("$SCRIPT" habits "$dir")"
assert_status "and exits 1" 1 "$SCRIPT" habits "$dir"

dir="$(project loose-subject "data contract" "component button" "screen habits_list" navigation)"
git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'feat(habits): theme from tokens.json'
assert_eq "the subject must be exactly feat(<feature>): <task>" "missing	theme	feat(habits): theme" "$("$SCRIPT" habits "$dir")"

dir="$(project no-commits-needed)"
sed -i.bak 's/commit_per_task: true/commit_per_task: false/' "$dir/.widgettino/config.yaml"
git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'feat(habits): everything at once'
assert_eq "without commit_per_task the commits are not checked" "complete	5 tasks" "$("$SCRIPT" habits "$dir")"

dir="$(project not-a-repo)"
rm -rf "$dir/.git"
assert_status "exits 2 outside a git repository when the commits are checked" 2 "$SCRIPT" habits "$dir"
sed -i.bak 's/commit_per_task: true/commit_per_task: false/' "$dir/.widgettino/config.yaml"
assert_status "and 0 when they are not" 0 "$SCRIPT" habits "$dir"

dir="$(project key-missing)"
sed -i.bak '/commit_per_task/d' "$dir/.widgettino/config.yaml"
assert_eq "a missing commit_per_task key means true" "complete	5 tasks, 5 commits" "$("$SCRIPT" habits "$dir")"

# The shape.
dir="$(project shape)"
variant "$dir" '
s = s.replace("# Progress: habits", "# Progress: habit tracker")
s = s.replace("## Run 1: data contract, theme, component button", "## First run")
s = s.replace("### theme\n\nStatus: Done\nAssumptions: none", "### theme\n\nStatus: Finished\nAssumptions: none\nRoute: /habits")
s = s.replace("### component button\n\nStatus: Done\nAssumptions: none", "### component button\n\nAssumptions: none\nBlocker: none left")
s = s.replace("### screen habits_list\n\nStatus: Done\nAssumptions:\n", "### screen habits_list\n\nStatus: Done\nAssumptions: Habits scroll\n")
s = s.replace("### navigation\n\nStatus: Done\nAssumptions: none", "### navigation\n\nStatus: Done\nAssumptions:\n\n### navigation\n\nStatus: Done\nAssumptions: none")
'
assert_eq "a file that breaks every rule has every finding" "$(cat <<'END'
next	theme	Finished	First run
line 1: the first line is not "# Progress: habits"
line 5: the run heading is not "## Run <n>: <items>"
line 17: not a heading, Status, Blocker or Assumptions line
theme: the status is "Finished", not Open, Done or Blocked
component button: no Status line
component button: has a Blocker line but is not Blocked
line 29: Assumptions takes none or "- " lines below it
navigation: done without Assumptions: none or a "- " line
line 40: task navigation is named twice
END
)" "$("$SCRIPT" habits "$dir")"
assert_status "and exits 1" 1 "$SCRIPT" habits "$dir"

dir="$(project blocked-without-blocker "data contract" theme "component button" "screen habits_list")"
variant "$dir" 's = s.replace("### navigation\n\nStatus: Done\nAssumptions: none", "### navigation\n\nStatus: Blocked\nAssumptions:")'
assert_eq "a blocked task needs its Blocker line" "$(printf 'next\tnavigation\tBlocked\tRun 3: navigation, checks, pr\nnavigation: blocked without a Blocker line')" "$("$SCRIPT" habits "$dir")"

dir="$(project task-before-run "data contract" theme "component button" "screen habits_list" navigation)"
variant "$dir" 's = s.replace("## Run 1: data contract, theme, component button\n\n", "")'
assert_eq "a task before the first run heading is a finding" "$(printf '%s\n' \
  'line 5: task data contract comes before the first run heading' \
  'line 11: task theme comes before the first run heading' \
  'line 16: task component button comes before the first run heading')" "$("$SCRIPT" habits "$dir")"

dir="$(project multiline-comment)"
variant "$dir" 's = s.replace("<!-- Written by", "<!--\nWritten by").replace("checks it. -->", "checks it.\n-->")'
assert_eq "a comment over several lines is not a finding" "complete	5 tasks, 5 commits" "$("$SCRIPT" habits "$dir")"

dir="$(project empty-file)"
printf '# Progress: habits\n' > "$dir/$PROGRESS"
assert_eq "a file without tasks is a finding" "no task in the file" "$("$SCRIPT" habits "$dir")"

# Failures.
assert_status "exits 2 without a feature" 2 "$SCRIPT"
assert_status "exits 2 for an option" 2 "$SCRIPT" --help
dir="$(project base)"
assert_status "exits 2 for a feature without a progress file" 2 "$SCRIPT" other "$dir"
assert_eq "and names the file" "progress-status.sh: no .widgettino/progress/other.md; /widgettino:implement other writes it on its first run" "$("$SCRIPT" other "$dir" 2>&1)"
rm "$dir/.widgettino/config.yaml"
assert_status "exits 2 without a config" 2 "$SCRIPT" habits "$dir"
assert_status "exits 2 for a missing project directory" 2 "$SCRIPT" habits "$TMP/nowhere"
assert_status "exits 2 for three arguments" 2 "$SCRIPT" habits "$dir" "$dir"

finish
