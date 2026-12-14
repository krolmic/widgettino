#!/usr/bin/env bash
# Prints one tab-separated line per skill, read from its SKILL.md frontmatter:
#
#   name <TAB> metadata.kind <TAB> argument-hint <TAB> description
#
# Usage: scripts/list-skills.sh <skills-dir>
#
# Lists every <skills-dir>/*/SKILL.md in folder order and skips folders without
# one. Missing fields print empty; a missing name falls back to the folder name.
# Quoted values are unquoted, and wrapped or block-scalar values are joined into
# one line. Exits 2 when <skills-dir> is missing.
set -u
export LC_ALL=C

if [ $# -ne 1 ] || [ ! -d "$1" ]; then
  printf 'Usage: %s <skills-dir>\n' "$(basename "$0")" >&2
  exit 2
fi

for skill in "${1%/}"/*/SKILL.md; do
  [ -f "$skill" ] || continue
  awk -v folder="$(basename "$(dirname "$skill")")" '
    function trim(s) {
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+$/, "", s)
      return s
    }
    function clean(s, first, last) {
      s = trim(s)
      first = substr(s, 1, 1)
      last = substr(s, length(s), 1)
      if (length(s) >= 2 && first == "\"" && last == "\"") {
        s = substr(s, 2, length(s) - 2)
        gsub(/\\"/, "\"", s)
      } else if (length(s) >= 2 && first == "'\''" && last == "'\''") {
        s = substr(s, 2, length(s) - 2)
        gsub(/'\'''\''/, "'\''", s)
      }
      gsub(/\t/, " ", s)
      return s
    }
    function flush() {
      if (key == "name") name = clean(value)
      else if (key == "description") description = clean(value)
      else if (key == "argument-hint") hint = clean(value)
      key = ""
      value = ""
    }
    { sub(/\r$/, "") }
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    /^[A-Za-z0-9_-]+:/ {
      flush()
      key = substr($0, 1, index($0, ":") - 1)
      value = trim(substr($0, index($0, ":") + 1))
      parent = value == "" ? key : ""
      if (value ~ /^[>|][-+0-9]*$/) value = ""
      next
    }
    parent != "" && /^[ \t]+[A-Za-z0-9_-]+:/ {
      line = trim($0)
      if (parent == "metadata" && substr(line, 1, index(line, ":") - 1) == "kind")
        kind = clean(substr(line, index(line, ":") + 1))
      next
    }
    /^[ \t]+[^ \t]/ {
      if (key != "") value = value == "" ? trim($0) : value " " trim($0)
      next
    }
    END {
      flush()
      if (name == "") name = folder
      print name "\t" kind "\t" hint "\t" description
    }
  ' "$skill"
done
