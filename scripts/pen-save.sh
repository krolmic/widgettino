#!/usr/bin/env bash
# Saves a .pen document that is open in Pen.app to disk through the pen CLI:
#
#   pen status
#   printf 'save()\nexit()\n' | pen interactive --app desktop --in <absolute file>
#
# Usage: scripts/pen-save.sh [--dry-run] <file.pen>
#
# --dry-run prints those commands and runs nothing. Exit codes: 0 saved, 1 pen
# interactive failed, 2 usage or missing file, 3 pen CLI not installed, 4 pen CLI
# not logged in, 5 project check failed. On 1, 3 or 4, fall back to the manual save that
# references/pen-save.md describes.
set -u
"${0%/*}/check-project.sh" || exit 5

name="$(basename "$0")"
dry_run=""
file=""

usage() {
  printf 'Usage: %s [--dry-run] <file.pen>\n' "$name" >&2
  exit 2
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=1 ;;
    -*) usage ;;
    *) [ -z "$file" ] || usage; file="$arg" ;;
  esac
done
[ -n "$file" ] || usage
if [ ! -f "$file" ]; then
  printf '%s: %s does not exist.\n' "$name" "$file" >&2
  exit 2
fi
# Pen.app resolves directory symlinks. Passing the alias to the CLI can
# open a second tab with the old contents and save that over the edits.
directory="$(cd "$(dirname "$file")" && pwd -P)" || exit 2
absolute="$directory/$(basename "$file")"

if [ -n "$dry_run" ]; then
  printf 'pen status\n'
  printf "printf 'save()\\\\nexit()\\\\n' | pen interactive --app desktop --in %q\n" "$absolute"
  exit 0
fi

if ! command -v pen >/dev/null 2>&1; then
  printf '%s: the pen CLI is not installed. Install it with `npm install -g @pen.dev/cli`, then run `pen login`.\n' "$name" >&2
  exit 3
fi
if ! pen status >/dev/null 2>&1; then
  printf '%s: the pen CLI is not logged in. Run `pen login`.\n' "$name" >&2
  exit 4
fi

printf 'save()\nexit()\n' | pen interactive --app desktop --in "$absolute"
status=$?
if [ "$status" -ne 0 ]; then
  printf '%s: pen interactive exited %s; %s may not be saved.\n' "$name" "$status" "$file" >&2
  exit 1
fi
