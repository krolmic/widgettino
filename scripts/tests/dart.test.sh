#!/usr/bin/env bash
# Tests for scripts/dart.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/dart.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename
stub "$TMP/fvm" fvm 'for a in "$@"; do printf "fvm[%s]\n" "$a"; done'
stub "$TMP/dart" dart 'for a in "$@"; do printf "dart[%s]\n" "$a"; done; [ "$1" != fail ] || exit 3'
mkdir "$TMP/fvm-project" "$TMP/plain-project"
printf '{\n  "flutter": "3.47.6"\n}\n' > "$TMP/fvm-project/.fvmrc"

# run <project> <PATH> [args...]: runs dart.sh in <project> with only <PATH>.
run() {
  local project="$1" path="$2"
  shift 2
  (cd "$TMP/$project" && PATH="$path" "$SCRIPT" "$@" 2>&1)
}

assert_eq "uses fvm in a project with .fvmrc" \
  "$(printf 'fvm[dart]\nfvm[--version]')" \
  "$(run fvm-project "$TMP/fvm:$TMP/dart:$TMP/sys" --version)"

assert_eq "uses plain dart without .fvmrc and without fvm" \
  "dart[--version]" \
  "$(run plain-project "$TMP/dart:$TMP/sys" --version)"

assert_eq "uses fvm without .fvmrc when fvm is installed" \
  "$(printf 'fvm[dart]\nfvm[--version]')" \
  "$(run plain-project "$TMP/fvm:$TMP/dart:$TMP/sys" --version)"

assert_eq "passes every argument through unchanged" \
  "$(printf 'dart[test]\ndart[--name=a b]\ndart[]')" \
  "$(run plain-project "$TMP/dart:$TMP/sys" test '--name=a b' '')"

assert_status "exits with dart's exit code" 3 \
  run plain-project "$TMP/dart:$TMP/sys" fail

assert_status "exits 127 when .fvmrc exists and fvm is missing" 127 \
  run fvm-project "$TMP/dart:$TMP/sys" --version
assert_eq "names fvm as the fix when .fvmrc exists and fvm is missing" \
  "dart.sh: .fvmrc pins the Flutter version, but fvm is not installed. Install it: https://fvm.app/documentation/getting-started/installation" \
  "$(run fvm-project "$TMP/dart:$TMP/sys" --version)"

assert_status "exits 127 when neither fvm nor dart is installed" 127 \
  run plain-project "$TMP/sys" --version
assert_eq "names dart as the fix when nothing is installed" \
  "dart.sh: dart is not on PATH. Install Flutter, which includes Dart: https://docs.flutter.dev/get-started/install" \
  "$(run plain-project "$TMP/sys" --version)"

finish
