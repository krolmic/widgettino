#!/usr/bin/env bash
# Runs Dart the way the project expects:
#
#   fvm dart <args>   when fvm is installed or .fvmrc exists in the current directory
#   dart <args>       otherwise
#
# Usage: scripts/dart.sh [dart arguments...]
#
# Passes every argument through unchanged and exits with Dart's exit code. Exits 127
# with the fix when .fvmrc exists but fvm is missing, or when dart is missing.
set -u

if command -v fvm >/dev/null 2>&1; then
  exec fvm dart "$@"
fi
if [ -f .fvmrc ]; then
  printf '%s: .fvmrc pins the Flutter version, but fvm is not installed. Install it: %s\n' \
    "$(basename "$0")" https://fvm.app/documentation/getting-started/installation >&2
  exit 127
fi
if ! command -v dart >/dev/null 2>&1; then
  printf '%s: dart is not on PATH. Install Flutter, which includes Dart: %s\n' \
    "$(basename "$0")" https://docs.flutter.dev/get-started/install >&2
  exit 127
fi
exec dart "$@"
