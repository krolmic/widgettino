#!/usr/bin/env bash
# Prints the next Widgettino command for a project, decided from its artifacts only:
#
#   command <TAB> reason
#
# Usage: scripts/next-command.sh [project-dir]   (default: the current directory)
#
# Rules, first match wins:
#   no .widgettino/config.yaml, or no design.file in it  -> /widgettino:init
#   no .widgettino/brief.md                              -> /widgettino:brief
#   no annotated screen in the design file              -> /widgettino:design
#   no .widgettino/progress/*.md                         -> /widgettino:implement <feature>
#   first progress file (by name) with an open task     -> /widgettino:implement <its feature>
#   every task in every progress file done, and the saved
#   design differs from the built code                  -> /widgettino:sync
#   every task in every progress file done, and a commit
#   after Widgettino's last commit changed lib/           -> /widgettino:adopt
#   every task in every progress file done              -> /widgettino:design
#
# An annotated screen is a node of type widgettino.screen (in metadata or a
# widgettino: context string) or a frame named Screen/<id>/<state>. implement records
# its progress in .widgettino/progress/<feature>.md. A task is done when its status
# line reads `Status: Done` or `**Status:** Done` at the start of a line; a progress
# file with any other status line, or with none, has open tasks. The design differs
# from the code when scripts/sync-status.py prints a screen line whose kind is not
# unchanged, or tokens that are changed; the reason names each. When that script
# cannot read the project, or python3 is missing, the rule for adopt is next.
# Widgettino's commits are those whose subject is feat(<feature>): <task>, where the task
# is data contract, theme, navigation, or screen, component, sync, adopt or adopt
# component followed by one snake_case id, such as screen brews_list, sync theme or adopt
# component card. The code changed when
# a commit after the newest of them, not counting merges, changes a file under lib/; the
# reason names that commit. Without git or such a commit, the last rule applies.
# Exits 1 on a Flutteria project and 2 when the project directory is missing.
set -u
export LC_ALL=C

HERE="$(cd "$(dirname "$0")" && pwd)"

if [ $# -gt 1 ] || [ ! -d "${1:-.}" ]; then
  printf 'Usage: %s [project-dir]\n' "$(basename "$0")" >&2
  exit 2
fi
cd "${1:-.}" || exit 2
"$HERE/check-project.sh" || exit 1

suggest() {
  printf '%s\t%s\n' "$1" "$2"
  exit 0
}

[ -f .widgettino/config.yaml ] || suggest /widgettino:init 'no .widgettino/config.yaml'

design_file="$(awk '
  /^[^ \t#]/ { in_design = ($0 ~ /^design:[ \t]*$/); next }
  in_design && /^[ \t]+file:/ {
    sub(/^[ \t]+file:[ \t]*/, "")
    sub(/[ \t]+#.*$/, "")
    gsub(/^["'\'']|["'\'']$/, "")
    print
    exit
  }
' .widgettino/config.yaml)"
[ -n "$design_file" ] || suggest /widgettino:init 'no design.file in .widgettino/config.yaml'

[ -f .widgettino/brief.md ] || suggest /widgettino:brief 'no .widgettino/brief.md'

if [ ! -f "$design_file" ] ||
  ! grep -Eq 'widgettino\.screen|"name"[[:space:]]*:[[:space:]]*"Screen/' "$design_file"; then
  suggest /widgettino:design "no annotated screens in $design_file"
fi

status_line='^[[:space:]]*(\*\*)?Status:(\*\*)?'
has_progress=""
for progress in .widgettino/progress/*.md; do
  [ -f "$progress" ] || continue
  has_progress=1
  if ! grep -Eq "$status_line" "$progress" ||
    grep -E "$status_line" "$progress" | grep -Evq "${status_line}[[:space:]]*Done"; then
    suggest "/widgettino:implement $(basename "$progress" .md)" "$progress has open tasks"
  fi
done

[ -n "$has_progress" ] || suggest '/widgettino:implement <feature>' 'no progress file in .widgettino/progress/'

changes="$("$HERE/sync-status.py" 2>/dev/null | awk -F '\t' '
  $1 == "screen" && $3 != "unchanged" { printf "%s%s %s", sep, $2, $3; sep = ", " }
  $1 == "tokens" && $2 == "changed" { printf "%stokens changed", sep; sep = ", " }
')"
[ -z "$changes" ] || suggest /widgettino:sync "the saved design differs from the built code: $changes"

widgettino='^feat\([a-z][a-z0-9_]*\): (data contract|theme|navigation|(screen|component|sync|adopt|adopt component) [a-z][a-z0-9_]*)$'
last="$(git log -1 --format='%H %s' --extended-regexp --grep="$widgettino" 2>/dev/null)"
if [ -n "$last" ] && [ -n "$(git log --no-merges --format=%H "${last%% *}..HEAD" -- lib 2>/dev/null)" ]; then
  suggest /widgettino:adopt "lib/ changed after Widgettino's last commit, ${last#* }"
fi

suggest /widgettino:design 'every task in .widgettino/progress/ is done'
