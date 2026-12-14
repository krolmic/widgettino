#!/usr/bin/env bash
# Usage: scripts/check-project.sh [project-dir]   (default: current directory)
# A legacy directory takes precedence over any Widgettino config. Check the
# directory itself so even an empty or partially initialized project is safe.
set -u

if [ $# -gt 1 ] || [ ! -d "${1:-.}" ]; then
  printf 'Usage: check-project.sh [project-dir]\n' >&2
  exit 2
fi
project="${1:-.}"
if [ -d "$project/.flutteria" ]; then
  printf '%s\n' 'Found .flutteria/. Widgettino cannot work on a Flutteria project, even when .widgettino/ also exists. Leave both paths as they are and run /flutteria:help with the original Flutteria plugin.' >&2
  exit 1
fi
