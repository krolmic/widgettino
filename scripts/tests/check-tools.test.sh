#!/usr/bin/env bash
# Tests for scripts/check-tools.sh. Stubs stand in for fvm, gh, pen, python3 and brew.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/check-tools.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename grep head sed
stub "$TMP/ok" fvm 'echo 4.0.5'
stub "$TMP/ok" gh '[ "$1 $2" = "auth status" ]'
stub "$TMP/ok" pen 'case "$1" in status) exit 0 ;; version) echo "pen 0.3.10" ;; esac'
stub "$TMP/ok" python3 'case "$2" in *EXTERNALLY*) echo "${EXTERNALLY:-False}" ;; *PIL*) echo 12.3.0 ;; esac'
stub "$TMP/bad" gh 'echo "You are not logged into any GitHub hosts." >&2; exit 1'
stub "$TMP/bad" pen 'case "$1" in status) echo "Not authenticated"; exit 1 ;; version) echo "pen 0.3.10" ;; esac'
stub "$TMP/bad" python3 'case "$2" in *EXTERNALLY*) echo "${EXTERNALLY:-False}" ;; *PIL*) exit 1 ;; esac'
stub "$TMP/brew" brew 'exit 0'
# pen 0.3.10 prints a boxed update notice, after an empty line, before its version.
stub "$TMP/notice" pen 'case "$1" in status) exit 0 ;; version) printf "\n  ╭──╮\n  │  Update available: 0.3.10 → 0.3.15  │\n  ╰──╯\n\npen 0.3.10\n" ;; esac'
mkdir "$TMP/fvm-project" "$TMP/plain-project"
printf '{\n  "flutter": "3.47.6"\n}\n' > "$TMP/fvm-project/.fvmrc"

# line <tool> <status> <detail>: prints one line as check-tools.sh does.
line() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$3"
}

# run <project> <PATH>: runs check-tools.sh on <project> with only <PATH>.
run() {
  PATH="$2" "$SCRIPT" "$TMP/$1"
}

assert_eq "reports every tool as ok" \
  "$(line fvm ok 'fvm 4.0.5, .fvmrc pins Flutter 3.47.6'
    line gh ok 'logged in'
    line pen ok 'pen 0.3.10, logged in'
    line pillow ok 'Pillow 12.3.0')" \
  "$(run fvm-project "$TMP/ok:$TMP/sys")"

assert_eq "names the fix for every tool that is not ready" \
  "$(line fvm fix '.fvmrc pins Flutter 3.47.6, but fvm is not installed. Install it: https://fvm.app/documentation/getting-started/installation'
    line gh fix 'run `gh auth login`'
    line pen fix 'run `pen login`'
    line pillow fix 'run `python3 -m pip install Pillow`')" \
  "$(run fvm-project "$TMP/bad:$TMP/sys")"

assert_eq "names the install when a tool is missing" \
  "$(line fvm ok 'not used, scripts/flutter.sh runs flutter from PATH'
    line gh fix 'install the GitHub CLI (https://cli.github.com), then run `gh auth login`'
    line pen fix 'install the pen CLI with `npm install -g @pen.dev/cli`, then run `pen login`'
    line pillow fix 'install Python 3 (https://www.python.org/downloads/), then run `python3 -m pip install Pillow`')" \
  "$(run plain-project "$TMP/sys")"

assert_eq "reads the pen version after an update notice" \
  "$(line pen ok 'pen 0.3.10, logged in')" \
  "$(run fvm-project "$TMP/notice:$TMP/ok:$TMP/sys" | grep '^pen	')"

assert_eq "uses fvm's default Flutter without .fvmrc" \
  "$(line fvm ok "fvm 4.0.5, no .fvmrc, so fvm runs its default Flutter")" \
  "$(run plain-project "$TMP/ok:$TMP/sys" | grep '^fvm	')"

export EXTERNALLY=True
assert_eq "suggests Homebrew for an externally managed Python with brew" \
  "$(line pillow fix 'run `brew install pillow`')" \
  "$(run plain-project "$TMP/bad:$TMP/brew:$TMP/sys" | grep '^pillow	')"
assert_eq "suggests the system package manager for an externally managed Python" \
  "$(line pillow fix 'install Pillow with the system package manager, for example `sudo apt install python3-pil`')" \
  "$(run plain-project "$TMP/bad:$TMP/sys" | grep '^pillow	')"
unset EXTERNALLY

assert_eq "defaults to the current directory" \
  "$(run fvm-project "$TMP/ok:$TMP/sys")" \
  "$(cd "$TMP/fvm-project" && PATH="$TMP/ok:$TMP/sys" "$SCRIPT")"

assert_status "exits 2 when the project directory does not exist" 2 "$SCRIPT" "$TMP/missing"

finish
