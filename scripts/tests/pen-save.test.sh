#!/usr/bin/env bash
# Tests for scripts/pen-save.sh. A stub pen CLI stands in for @pen.dev/cli.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/pen-save.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename dirname cat
mkdir -p "$TMP/project/design" "$TMP/with space"
printf '{"version":"2.21","children":[]}\n' > "$TMP/project/design/app.pen"
cp "$TMP/project/design/app.pen" "$TMP/with space/app.pen"
PEN="$TMP/project/design/app.pen"

# The logged-in stub records its arguments and stdin; PEN_STUB_EXIT sets the exit
# code of `interactive`.
stub "$TMP/pen" pen '
if [ "$1" = status ]; then exit 0; fi
printf "%s\n" "$@" > "$PEN_STUB_LOG.args"
cat > "$PEN_STUB_LOG.stdin"
exit "${PEN_STUB_EXIT:-0}"'
stub "$TMP/pen-logged-out" pen '
if [ "$1" = status ]; then echo "Not authenticated"; exit 1; fi
echo "interactive must not run" >&2; exit 9'

# run <PATH> [args...]: runs pen-save.sh from the project with only <PATH>.
run() {
  local path="$1"
  shift
  (cd "$TMP/project" && PATH="$path" PEN_STUB_LOG="$TMP/log" "$SCRIPT" "$@" 2>&1)
}

assert_eq "dry run prints the commands with an absolute path" \
  "$(printf "pen status\nprintf 'save()\\\\nexit()\\\\n' | pen interactive --app desktop --in %s" "$PEN")" \
  "$(run "$TMP/sys" --dry-run design/app.pen)"

assert_eq "dry run quotes a path with spaces" \
  "$(printf "pen status\nprintf 'save()\\\\nexit()\\\\n' | pen interactive --app desktop --in %s" "$(printf '%q' "$TMP/with space/app.pen")")" \
  "$(run "$TMP/sys" --dry-run "$TMP/with space/app.pen")"

rm -f "$TMP/log".*
run "$TMP/sys" --dry-run design/app.pen >/dev/null
assert_eq "dry run runs nothing" "" "$(ls "$TMP" | grep '^log\.' || true)"

assert_status "saves through pen interactive" 0 run "$TMP/pen:$TMP/sys" design/app.pen
assert_eq "drives the desktop app with the absolute file path" \
  "$(printf 'interactive\n--app\ndesktop\n--in\n%s' "$PEN")" \
  "$(cat "$TMP/log.args")"
assert_eq "sends save() then exit()" \
  "$(printf 'save()\nexit()')" \
  "$(cat "$TMP/log.stdin")"

# Pen.app opens the physical path on macOS, where /tmp points to /private/tmp.
ln -s "$TMP/project" "$TMP/alias"
assert_status "saves a design reached through a directory alias" 0 run "$TMP/pen:$TMP/sys" "$TMP/alias/design/app.pen"
assert_eq "the CLI receives the same physical path as the active Pen document" \
  "$(printf 'interactive\n--app\ndesktop\n--in\n%s' "$PEN")" \
  "$(cat "$TMP/log.args")"

assert_status "exits 3 when the pen CLI is missing" 3 run "$TMP/sys" design/app.pen
assert_eq "names the install and login as the fix when the CLI is missing" \
  "pen-save.sh: the pen CLI is not installed. Install it with \`npm install -g @pen.dev/cli\`, then run \`pen login\`." \
  "$(run "$TMP/sys" design/app.pen)"

assert_status "exits 4 when the pen CLI is not logged in" 4 run "$TMP/pen-logged-out:$TMP/sys" design/app.pen
assert_eq "names pen login as the fix when the CLI is not logged in" \
  "pen-save.sh: the pen CLI is not logged in. Run \`pen login\`." \
  "$(run "$TMP/pen-logged-out:$TMP/sys" design/app.pen)"

export PEN_STUB_EXIT=6
assert_status "exits 1 when pen interactive fails" 1 run "$TMP/pen:$TMP/sys" design/app.pen
assert_eq "reports the exit code of a failed pen interactive" \
  "pen-save.sh: pen interactive exited 6; design/app.pen may not be saved." \
  "$(run "$TMP/pen:$TMP/sys" design/app.pen)"
unset PEN_STUB_EXIT

assert_status "exits 2 without a file" 2 run "$TMP/pen:$TMP/sys"
assert_status "exits 2 when the file does not exist" 2 run "$TMP/pen:$TMP/sys" design/missing.pen
assert_status "exits 2 with an unknown option" 2 run "$TMP/pen:$TMP/sys" --force design/app.pen

finish
