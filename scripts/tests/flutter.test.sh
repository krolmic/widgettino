#!/usr/bin/env bash
# Tests for scripts/flutter.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/flutter.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename
stub "$TMP/fvm" fvm 'for a in "$@"; do printf "fvm[%s]\n" "$a"; done'
stub "$TMP/flutter" flutter 'for a in "$@"; do printf "flutter[%s]\n" "$a"; done; [ "$1" != fail ] || exit 3'
mkdir "$TMP/fvm-project" "$TMP/plain-project"
printf '{\n  "flutter": "3.47.6"\n}\n' > "$TMP/fvm-project/.fvmrc"

# run <project> <PATH> [args...]: runs flutter.sh in <project> with only <PATH>.
run() {
  local project="$1" path="$2"
  shift 2
  (cd "$TMP/$project" && PATH="$path" "$SCRIPT" "$@" 2>&1)
}

assert_eq "uses fvm in a project with .fvmrc" \
  "$(printf 'fvm[flutter]\nfvm[--version]')" \
  "$(run fvm-project "$TMP/fvm:$TMP/flutter:$TMP/sys" --version)"

assert_eq "uses plain flutter without .fvmrc and without fvm" \
  "flutter[--version]" \
  "$(run plain-project "$TMP/flutter:$TMP/sys" --version)"

assert_eq "uses fvm without .fvmrc when fvm is installed" \
  "$(printf 'fvm[flutter]\nfvm[--version]')" \
  "$(run plain-project "$TMP/fvm:$TMP/flutter:$TMP/sys" --version)"

assert_eq "passes every argument through unchanged" \
  "$(printf 'flutter[test]\nflutter[--name=a b]\nflutter[]')" \
  "$(run plain-project "$TMP/flutter:$TMP/sys" test '--name=a b' '')"

assert_status "exits with flutter's exit code" 3 \
  run plain-project "$TMP/flutter:$TMP/sys" fail

assert_status "exits 127 when .fvmrc exists and fvm is missing" 127 \
  run fvm-project "$TMP/flutter:$TMP/sys" --version
assert_eq "names fvm as the fix when .fvmrc exists and fvm is missing" \
  "flutter.sh: .fvmrc pins the Flutter version, but fvm is not installed. Install it: https://fvm.app/documentation/getting-started/installation" \
  "$(run fvm-project "$TMP/flutter:$TMP/sys" --version)"

assert_status "exits 127 when neither fvm nor flutter is installed" 127 \
  run plain-project "$TMP/sys" --version
assert_eq "names flutter as the fix when nothing is installed" \
  "flutter.sh: flutter is not on PATH. Install Flutter: https://docs.flutter.dev/get-started/install" \
  "$(run plain-project "$TMP/sys" --version)"

finish
