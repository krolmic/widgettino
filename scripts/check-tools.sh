#!/usr/bin/env bash
# Checks the command-line tools Widgettino uses, one tab-separated line per tool:
#
#   tool <TAB> ok|fix <TAB> what was found when ok, else the exact fix
#
# Usage: scripts/check-tools.sh [project-dir]   (default: the current directory)
#
# Tools, in this order:
#   fvm     needed when the project has .fvmrc; scripts/flutter.sh and dart.sh use it
#   gh      `gh auth status` succeeds; implement pushes and opens the pull request
#   pen     the pen CLI is on PATH and `pen status` succeeds; scripts/pen-save.sh
#   pillow  python3 imports PIL; verify-screen composes side-by-side images
#
# The pen.dev MCP server is not checked here, because only the agent can call it.
# Exits 0 after printing every line, or 2 when the project directory is missing.
set -u
export LC_ALL=C

if [ $# -gt 1 ] || [ ! -d "${1:-.}" ]; then
  printf 'Usage: %s [project-dir]\n' "$(basename "$0")" >&2
  exit 2
fi
cd "${1:-.}" || exit 2

line() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$3"
}

has() {
  command -v "$1" >/dev/null 2>&1
}

pinned=""
if [ -f .fvmrc ]; then
  pinned="$(grep -oE '"flutter"[[:space:]]*:[[:space:]]*"[^"]*"' .fvmrc | head -n 1 |
    sed -E 's/.*"([^"]*)"$/\1/')"
fi
if has fvm && [ -f .fvmrc ]; then
  line fvm ok "fvm $(fvm --version 2>/dev/null | head -n 1), .fvmrc pins Flutter ${pinned:-(no version)}"
elif [ -f .fvmrc ]; then
  line fvm fix ".fvmrc pins Flutter ${pinned:-(no version)}, but fvm is not installed. Install it: https://fvm.app/documentation/getting-started/installation"
elif has fvm; then
  line fvm ok "fvm $(fvm --version 2>/dev/null | head -n 1), no .fvmrc, so fvm runs its default Flutter"
else
  line fvm ok 'not used, scripts/flutter.sh runs flutter from PATH'
fi

if ! has gh; then
  line gh fix 'install the GitHub CLI (https://cli.github.com), then run `gh auth login`'
elif ! gh auth status >/dev/null 2>&1; then
  line gh fix 'run `gh auth login`'
else
  line gh ok 'logged in'
fi

if ! has pen; then
  line pen fix 'install the pen CLI with `npm install -g @pen.dev/cli`, then run `pen login`'
elif ! pen status >/dev/null 2>&1; then
  line pen fix 'run `pen login`'
else
  # The CLI prints an update notice before the version when a newer one exists.
  line pen ok "$(pen version 2>/dev/null | grep -E '^pen [0-9]' | head -n 1), logged in"
fi

if ! has python3; then
  line pillow fix 'install Python 3 (https://www.python.org/downloads/), then run `python3 -m pip install Pillow`'
elif version="$(python3 -c 'import PIL; print(PIL.__version__)' 2>/dev/null)"; then
  line pillow ok "Pillow $version"
elif [ "$(python3 -c 'import os, sysconfig; print(os.path.exists(os.path.join(sysconfig.get_path("stdlib"), "EXTERNALLY-MANAGED")))' 2>/dev/null)" = True ]; then
  if has brew; then
    line pillow fix 'run `brew install pillow`'
  else
    line pillow fix 'install Pillow with the system package manager, for example `sudo apt install python3-pil`'
  fi
else
  line pillow fix 'run `python3 -m pip install Pillow`'
fi
