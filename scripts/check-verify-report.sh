#!/usr/bin/env bash
# Checks the verify report of one screen, .widgettino/verify/<screen>/report.md, which
# verify-screen writes from templates/verify-report.md, against the screen's states in
# .widgettino/design-map.yaml:
#
#   - every state of the screen has exactly one "## <state>" section, and no section
#     names a state the design map does not list
#   - every section has exactly one "Verdict: <verdict> (self-reviewed)" line, with
#     match, mismatch or unverified as the verdict
#   - a match names what was compared on a "Compared:" line
#   - a mismatch names at least one difference, a "- " line under "Differences:"
#   - an unverified gives its reason on a "Reason:" line
#   - a match or mismatch has "Image: <state>.side-by-side.png", and that file exists
#     next to the report
#
# Usage: scripts/check-verify-report.sh <screen> [project-dir]   (default: the current directory)
#
# Prints "valid: <n> states (<m> match, <k> mismatch, <u> unverified)" and exits 0, or
# one finding per line and exits 1. Exits 2 for usage errors, a missing project
# directory, design map, screen entry or report.
set -u
export LC_ALL=C

usage() {
  printf 'Usage: %s <screen> [project-dir]\n' "$(basename "$0")" >&2
  exit 2
}

[ $# -ge 1 ] && [ $# -le 2 ] || usage
case "$1" in -*|"") usage ;; esac
screen="$1"
project="${2:-.}"
[ -d "$project" ] || usage
cd "$project" || exit 2

map=.widgettino/design-map.yaml
report=".widgettino/verify/$screen/report.md"
if [ ! -f "$map" ]; then
  printf '%s: no %s\n' "$(basename "$0")" "$map" >&2
  exit 2
fi

# The screen's states, in the order of its entry.
states="$(awk -v id="$screen" '
  /^screens:/ { in_screens = 1; next }
  in_screens && /^[A-Za-z]/ { in_screens = 0 }
  in_screens && /^  - id: / { entry = ($3 == id); in_states = 0; next }
  entry && /^    states:/ { in_states = 1; next }
  entry && in_states {
    if ($0 ~ /^      [A-Za-z0-9_]+: /) { name = $1; sub(/:$/, "", name); print name }
    else { in_states = 0 }
  }
' "$map")"
if [ -z "$states" ]; then
  printf '%s: no screen %s with states in %s\n' "$(basename "$0")" "$screen" "$map" >&2
  exit 2
fi
if [ ! -f "$report" ]; then
  printf '%s: no %s\n' "$(basename "$0")" "$report" >&2
  exit 2
fi

findings="$(awk -v states="$(printf '%s' "$states" | tr '\n' ',')" -v screen="$screen" -v folder="$(dirname "$report")" '
  function exists(path,  line, result) {
    result = (getline line < path) >= 0
    close(path)
    return result
  }
  function finish(  file) {
    if (state == "") return
    if (!(state in listed)) {
      print state ": not a state of " screen " in .widgettino/design-map.yaml"
      return
    }
    seen[state]++
    if (verdicts == 0) print state ": no Verdict line"
    else if (verdicts > 1) print state ": " verdicts " Verdict lines, expected one"
    if (verdicts == 0) return
    if (verdict != "match" && verdict != "mismatch" && verdict != "unverified") {
      print state ": the verdict is \"" verdict "\", not match, mismatch or unverified"
      return
    }
    if (!labeled) print state ": the verdict is not labeled (self-reviewed)"
    if (verdict == "match" && !compared) print state ": a match names what was compared on a Compared line"
    if (verdict == "mismatch" && differences == 0) print state ": a mismatch names at least one difference, a \"- \" line under Differences"
    if (verdict == "unverified" && !reason) print state ": an unverified verdict gives its reason on a Reason line"
    if (verdict == "match" || verdict == "mismatch") {
      file = state ".side-by-side.png"
      if (image != file) print state ": no \"Image: " file "\" line"
      else if (!exists(folder "/" file)) print state ": " folder "/" file " does not exist"
    }
    counts[verdict]++
  }
  BEGIN {
    n = split(states, list, ",")
    for (i = 1; i <= n; i++) listed[list[i]] = i
  }
  /^## / {
    finish()
    state = substr($0, 4); sub(/[ \t]+$/, "", state)
    verdicts = 0; verdict = ""; labeled = 0; compared = 0; differences = 0; reason = 0; image = ""; in_differences = 0
    next
  }
  state == "" { next }
  /^Verdict:/ {
    verdicts++
    verdict = $2
    labeled = index($0, "(self-reviewed)") > 0
    in_differences = 0
    next
  }
  /^Compared:/ { compared = length($0) > 10 && $2 != ""; in_differences = 0; next }
  /^Differences:/ { in_differences = 1; next }
  /^Reason:/ { reason = $2 != ""; in_differences = 0; next }
  /^Image:/ { image = $2; in_differences = 0; next }
  /^- / { if (in_differences && length($0) > 2) differences++; next }
  /^[A-Za-z]/ { in_differences = 0 }
  END {
    finish()
    for (i = 1; i <= n; i++) {
      if (!(list[i] in seen)) print list[i] ": no section in the report"
      else if (seen[list[i]] > 1) print list[i] ": " seen[list[i]] " sections, expected one"
    }
    printf "valid: %d states (%d match, %d mismatch, %d unverified)\n", n, counts["match"], counts["mismatch"], counts["unverified"]
  }
' "$report")"

summary="$(printf '%s\n' "$findings" | grep '^valid: ' || true)"
findings="$(printf '%s\n' "$findings" | grep -v '^valid: ' || true)"
if [ -n "$findings" ]; then
  printf '%s\n' "$findings"
  exit 1
fi
printf '%s\n' "$summary"
