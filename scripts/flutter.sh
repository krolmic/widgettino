#!/usr/bin/env bash
# Runs Flutter the way the project expects:
#
#   fvm flutter <args>   when fvm is installed or .fvmrc exists in the current directory
#   flutter <args>       otherwise
#
# Usage: scripts/flutter.sh [flutter arguments...]
#
# Passes every argument through unchanged and exits with Flutter's exit code. Exits
# 127 with the fix when .fvmrc exists but fvm is missing, or when flutter is missing.
set -u

if command -v fvm >/dev/null 2>&1; then
  exec fvm flutter "$@"
fi
if [ -f .fvmrc ]; then
  printf '%s: .fvmrc pins the Flutter version, but fvm is not installed. Install it: %s\n' \
    "$(basename "$0")" https://fvm.app/documentation/getting-started/installation >&2
  exit 127
fi
if ! command -v flutter >/dev/null 2>&1; then
  printf '%s: flutter is not on PATH. Install Flutter: %s\n' \
    "$(basename "$0")" https://docs.flutter.dev/get-started/install >&2
  exit 127
fi
exec flutter "$@"
