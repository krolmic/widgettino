#!/usr/bin/env bash
# Writes .widgettino/brief.md from the draft on stdin once scripts/check-brief.sh
# passes it, and never replaces a different brief unasked. Prints one line:
#
#   wrote <TAB> .widgettino/brief.md
#   skipped <TAB> .widgettino/brief.md <TAB> unchanged
#
# Usage: scripts/write-brief.sh [--overwrite] [project-dir] < draft.md
#
# A draft identical to the brief writes nothing. A brief that differs from the
# draft is replaced only with --overwrite; without it, the script prints
# `differs <TAB> .widgettino/brief.md` and a unified diff from the brief to the
# draft, and exits 3. Exits 1 with the findings of check-brief.sh when the draft
# fails them or on a Flutteria project, 2 for usage errors and 4 when the project has no
# .widgettino/config.yaml. Every exit but 0 writes nothing.
set -u
export LC_ALL=C

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
name="$(basename "$0")"
overwrite=""
project="."

usage() {
  printf 'Usage: %s [--overwrite] [project-dir] < draft.md\n' "$name" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --overwrite)
      overwrite=1
      shift
      ;;
    -*) usage ;;
    *)
      [ "$project" = . ] || usage
      project="$1"
      shift
      ;;
  esac
done
[ -d "$project" ] || usage
[ -t 0 ] && usage
cd "$project" || exit 2
"$ROOT/scripts/check-project.sh" || exit 1

if [ ! -f .widgettino/config.yaml ]; then
  printf '%s: no .widgettino/config.yaml in %s. Run /widgettino:init first.\n' "$name" "$(pwd)" >&2
  exit 4
fi

brief=.widgettino/brief.md
draft="$(mktemp)"
trap 'rm -f "$draft" "$brief.tmp"' EXIT
cat > "$draft"

if ! findings="$("$ROOT/scripts/check-brief.sh" "$draft")"; then
  printf '%s\n' "$findings"
  exit 1
fi

if [ -f "$brief" ] && cmp -s "$draft" "$brief"; then
  printf 'skipped\t%s\tunchanged\n' "$brief"
  exit 0
fi

if [ -f "$brief" ] && [ -z "$overwrite" ]; then
  printf 'differs\t%s\n' "$brief"
  diff -u "$brief" "$draft" | sed -e "1s|^--- .*|--- $brief|" -e '2s|^+++ .*|+++ draft|'
  exit 3
fi

cat "$draft" > "$brief.tmp" && mv "$brief.tmp" "$brief" && printf 'wrote\t%s\n' "$brief"
