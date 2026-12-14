# Assertion helpers for scripts/tests/*.test.sh. Source this file; do not run it.

FAILURES=0

pass() {
  printf '  ok - %s\n' "$1"
}

fail() {
  printf '  not ok - %s\n' "$1"
  FAILURES=$((FAILURES + 1))
}

# assert_eq <description> <expected> <actual>
assert_eq() {
  if [ "$2" = "$3" ]; then
    pass "$1"
  else
    fail "$1"
    diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | sed 's/^/    /'
  fi
}

# assert_status <description> <expected exit code> <command> [args...]
assert_status() {
  local description="$1" expected="$2" actual
  shift 2
  "$@" >/dev/null 2>&1
  actual=$?
  assert_eq "$description" "exit $expected" "exit $actual"
}

# stub <dir> <name> <body>: writes an executable /bin/sh script <dir>/<name> that runs <body>.
stub() {
  mkdir -p "$1"
  printf '#!/bin/sh\n%s\n' "$3" > "$1/$2"
  chmod +x "$1/$2"
}

# link_tools <dir> <command>...: links each command from PATH into <dir>, so a test
# can run a script with PATH set to its stubs and <dir> only.
link_tools() {
  local dir="$1" tool
  shift
  mkdir -p "$dir"
  for tool in "$@"; do
    ln -sf "$(command -v "$tool")" "$dir/$tool"
  done
}

# finish: call last; the test file exits 1 when any assertion failed.
finish() {
  [ "$FAILURES" -eq 0 ]
}
