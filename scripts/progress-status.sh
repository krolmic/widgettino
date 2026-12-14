#!/usr/bin/env bash
# Reports how far /widgettino:implement <feature> has come, from .widgettino/progress/<feature>.md
# and the commits of the current branch, so the command knows where to resume and whether
# the pull request can be opened:
#
#   next <TAB> <task> <TAB> Open|Blocked <TAB> <run heading>      the first task not done
#   missing <TAB> <task> <TAB> feat(<feature>): <task>           a done task without its commit
#   line <n>: <finding>, or <task>: <finding>                     the file is not in the template's shape
#   complete <TAB> <n> tasks[, <n> commits]                       every task done, and committed
#
# Usage: scripts/progress-status.sh <feature> [project-dir]   (default: the current directory)
#
# The progress file is written from templates/progress.md: "# Progress: <feature>" first,
# HTML comments, one "## Run <n>: <items>" heading per run and one "### <task>" heading
# per task, each task with "Status: Open", "Status: Done" or "Status: Blocked", a
# "Blocker: <report>" line only while it is blocked, and "Assumptions: none" or
# "Assumptions:" followed by "- " lines, which a done task must have. Any other line,
# a task before the first run, a task named twice, a task without a Status line or an
# unknown status is a finding, because the file records the run and copies nothing
# from the design.
#
# When git.commit_per_task is true in .widgettino/config.yaml, or the key is missing,
# every done task needs a commit on the current branch whose subject is exactly
# "feat(<feature>): <task>".
#
# Exits 0 and prints the complete line when every task is done, every done task has its
# commit and the file has no finding. Exits 1 otherwise, printing the next task, the
# missing commits and the findings. Exits 2 for usage errors, a missing project
# directory, config or progress file, or when the commits are checked outside a git
# repository.
set -u
export LC_ALL=C

usage() {
  printf 'Usage: %s <feature> [project-dir]\n' "$(basename "$0")" >&2
  exit 2
}

[ $# -ge 1 ] && [ $# -le 2 ] || usage
case "$1" in -*|"") usage ;; esac
feature="$1"
project="${2:-.}"
[ -d "$project" ] || usage
cd "$project" || exit 2

config=.widgettino/config.yaml
progress=".widgettino/progress/$feature.md"
if [ ! -f "$config" ]; then
  printf '%s: no %s; run /widgettino:init first\n' "$(basename "$0")" "$config" >&2
  exit 2
fi
if [ ! -f "$progress" ]; then
  printf '%s: no %s; /widgettino:implement %s writes it on its first run\n' "$(basename "$0")" "$progress" "$feature" >&2
  exit 2
fi

commit_per_task="$(awk '
  /^[^ \t#]/ { in_git = ($0 ~ /^git:[ \t]*$/); next }
  in_git && /^[ \t]+commit_per_task:/ {
    sub(/^[ \t]+commit_per_task:[ \t]*/, "")
    sub(/[ \t]+#.*$/, "")
    gsub(/^["'\'']|["'\'']$/, "")
    print
    exit
  }
' "$config")"
[ -n "$commit_per_task" ] || commit_per_task=true

# The commit subjects go through a file: BSD awk takes no -v value with newlines.
subjects="$(mktemp)"
trap 'rm -f "$subjects"' EXIT
if [ "$commit_per_task" = true ]; then
  if ! git log --format=%s > "$subjects" 2>/dev/null; then
    printf '%s: %s is not in a git repository with commits, and git.commit_per_task is true\n' "$(basename "$0")" "$project" >&2
    exit 2
  fi
fi

report="$(awk -v feature="$feature" -v check_commits="$commit_per_task" -v subjects="$subjects" '
  function finish() {
    if (task == "") return
    if (status == "") print "finding\t" task ": no Status line"
    else if (status != "Open" && status != "Done" && status != "Blocked") print "finding\t" task ": the status is \"" status "\", not Open, Done or Blocked"
    if (status == "Blocked" && !blocker) print "finding\t" task ": blocked without a Blocker line"
    if (status != "Blocked" && blocker) print "finding\t" task ": has a Blocker line but is not Blocked"
    if (status == "Done" && !assumptions) print "finding\t" task ": no Assumptions line"
    else if (status == "Done" && assumptions == 1 && items == 0) print "finding\t" task ": done without Assumptions: none or a \"- \" line"
    if (status == "Done") {
      done++
      if (check_commits == "true") {
        subject = "feat(" feature "): " task
        if (subject in committed) commits++
        else print "missing\t" task "\t" subject
      }
    } else if (next_task == "") {
      next_task = task "\t" (status == "" ? "-" : status) "\t" run
    }
    tasks++
  }
  BEGIN {
    while ((getline subject < subjects) > 0) committed[subject] = 1
    close(subjects)
    task = ""; run = ""; next_task = ""; tasks = 0; done = 0; commits = 0; comment = 0
  }
  {
    line = $0
    sub(/[ \t]+$/, "", line)
    if (comment) { if (line ~ /-->/) comment = 0; next }
    if (line ~ /^<!--/) { if (line !~ /-->/) comment = 1; next }
    if (line == "") next
    if (NR == 1 || !seen_title) {
      if (line == "# Progress: " feature) { seen_title = 1; next }
      print "finding\tline " NR ": the first line is not \"# Progress: " feature "\""
      seen_title = 1
      next
    }
    if (line ~ /^## /) {
      finish(); task = ""
      run = substr(line, 4)
      if (run !~ /^Run [1-9][0-9]*: ./) print "finding\tline " NR ": the run heading is not \"## Run <n>: <items>\""
      next
    }
    if (line ~ /^### /) {
      finish()
      task = substr(line, 5)
      status = ""; blocker = 0; assumptions = 0; items = 0
      if (run == "") print "finding\tline " NR ": task " task " comes before the first run heading"
      if (task in named) print "finding\tline " NR ": task " task " is named twice"
      named[task] = 1
      next
    }
    if (task == "") { print "finding\tline " NR ": not a heading, Status, Blocker or Assumptions line"; next }
    if (line ~ /^Status:/) {
      if (status != "") print "finding\tline " NR ": a second Status line for " task
      status = line; sub(/^Status:[ \t]*/, "", status)
      in_assumptions = 0
      next
    }
    if (line ~ /^Blocker:/) { blocker = 1; in_assumptions = 0; next }
    if (line ~ /^Assumptions:/) {
      assumptions = 1; in_assumptions = 1
      rest = line; sub(/^Assumptions:[ \t]*/, "", rest)
      if (rest == "none") { assumptions = 2; in_assumptions = 0 }
      else if (rest != "") print "finding\tline " NR ": Assumptions takes none or \"- \" lines below it"
      next
    }
    if (line ~ /^- / && in_assumptions) { items++; next }
    print "finding\tline " NR ": not a heading, Status, Blocker or Assumptions line"
  }
  END {
    finish()
    if (tasks == 0) print "finding\tno task in the file"
    if (next_task != "") print "next\t" next_task
    if (check_commits == "true") print "summary\t" tasks "\t" done "\t" commits
    else print "summary\t" tasks "\t" done "\t-"
  }
' "$progress")"

printf '%s\n' "$report" | awk -F'\t' '$1 == "next" { print "next\t" $2 "\t" $3 "\t" $4 }'
printf '%s\n' "$report" | awk -F'\t' '$1 == "missing" { print "missing\t" $2 "\t" $3 }'
printf '%s\n' "$report" | awk -F'\t' '$1 == "finding" { print $2 }'

if printf '%s\n' "$report" | grep -Eq '^(next|missing|finding)	'; then
  exit 1
fi
printf '%s\n' "$report" | awk -F'\t' '$1 == "summary" {
  if ($4 == "-") printf "complete\t%d tasks\n", $2
  else printf "complete\t%d tasks, %d commits\n", $2, $4
}'
