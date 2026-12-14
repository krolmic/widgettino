#!/usr/bin/env bash
# Runs the script tests without Pen.app or Flutter.
#
# Usage: scripts/tests/run.sh [name ...]
#
# Every file in scripts/ needs a test named scripts/tests/<name>.test.<ext>, where
# <name> is the script's file name without its extension. A test is an executable
# file with a shebang that exits non-zero on failure; fixtures live under
# scripts/tests/fixtures/<name>/. Pass names to run only those tests.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TESTS="$ROOT/scripts/tests"
passed=0
failed=0

if [ $# -eq 0 ]; then
  for script in "$ROOT"/scripts/*; do
    [ -f "$script" ] || continue
    file="$(basename "$script")"
    if ! ls "$TESTS/${file%.*}".test.* >/dev/null 2>&1; then
      printf 'FAIL scripts/%s has no test at scripts/tests/%s.test.*\n' "$file" "${file%.*}"
      failed=$((failed + 1))
    fi
  done
fi

for test in "$TESTS"/*.test.*; do
  [ -f "$test" ] || continue
  name="$(basename "$test")"
  name="${name%%.test.*}"
  if [ $# -gt 0 ] && ! printf '%s\n' "$@" | grep -qxF "$name"; then
    continue
  fi
  printf '%s\n' "$name"
  if "$test"; then
    printf 'PASS %s\n' "$name"
    passed=$((passed + 1))
  else
    printf 'FAIL %s\n' "$name"
    failed=$((failed + 1))
  fi
done

printf '\n%d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
