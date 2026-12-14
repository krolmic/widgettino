#!/usr/bin/env bash
# Writes what init creates, skipping everything that already exists:
#
#   design/ and the design file   the file from templates/empty.pen
#   .widgettino/config.yaml        from templates/config.yaml
#
# Usage: scripts/init-project.sh [--architecture <a> --router <r>
#          --design-file <path.pen> [--min-sdk <version>]] [project-dir]
#
# Prints `wrote <TAB> path` or `skipped <TAB> path <TAB> reason` per item, in the
# order above. An existing config is never rewritten: its design.file wins and the
# options are ignored, so they are required only when the config is missing. The
# config pins design.pen_schema_version to the version the design file reports.
# Exits 1 for a Flutteria project, when the design file reports no version or the config names no
# design.file, and 2 for usage errors. Both write nothing.
set -u
export LC_ALL=C

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
name="$(basename "$0")"
architecture=""
router=""
design_file=""
min_sdk=""
project="."

usage() {
  printf 'Usage: %s [--architecture <a> --router <r> --design-file <path.pen> [--min-sdk <version>]] [project-dir]\n' "$name" >&2
  exit 2
}

invalid() {
  printf '%s: %s\n' "$name" "$1" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --architecture | --router | --design-file | --min-sdk)
      [ $# -ge 2 ] || usage
      case "$1" in
        --architecture) architecture="$2" ;;
        --router) router="$2" ;;
        --design-file) design_file="$2" ;;
        --min-sdk) min_sdk="$2" ;;
      esac
      shift 2
      ;;
    -*) usage ;;
    *)
      [ "$project" = . ] || usage
      project="$1"
      shift
      ;;
  esac
done
[ -d "$project" ] || usage
cd "$project" || exit 2
"$ROOT/scripts/check-project.sh" || exit 1

config=.widgettino/config.yaml
if [ -f "$config" ]; then
  design_file="$(awk '
    { sub(/\r$/, "") }
    /^[^ \t#]/ { in_design = ($0 ~ /^design:[ \t]*$/); next }
    in_design && /^[ \t]+file:/ {
      sub(/^[ \t]+file:[ \t]*/, "")
      sub(/[ \t]+#.*$/, "")
      gsub(/^["'\'']|["'\'']$/, "")
      print
      exit
    }
  ' "$config")"
  if [ -z "$design_file" ]; then
    printf '%s: %s has no design.file. Add it, or delete the config and rerun init.\n' "$name" "$config" >&2
    exit 1
  fi
else
  [ -n "$architecture" ] && [ -n "$router" ] && [ -n "$design_file" ] || usage
  printf '%s\n' "$architecture" | grep -qE '^[a-z][a-z0-9_]*$' ||
    invalid "architecture must be snake_case, got '$architecture'."
  printf '%s\n' "$router" | grep -qE '^[a-z][a-z0-9_]*$' ||
    invalid "router must be snake_case, got '$router'."
  printf '%s\n' "$design_file" | grep -qE '^[A-Za-z0-9_][A-Za-z0-9_./-]*\.pen$' ||
    invalid "design file must be a relative path to a .pen file, got '$design_file'."
  case "/$design_file/" in */../*) invalid "design file must stay inside the project, got '$design_file'." ;; esac
  [ -z "$min_sdk" ] || printf '%s\n' "$min_sdk" | grep -qE '^[0-9]+\.[0-9]+(\.[0-9]+)?$' ||
    invalid "min SDK must be a version such as 3.35.0, got '$min_sdk'."
fi

# read_version <file>: prints the top-level "version" of a .pen document.
read_version() {
  grep -oE '"version"[[:space:]]*:[[:space:]]*"[^"]*"' "$1" | head -n 1 | sed -E 's/.*"([^"]*)"$/\1/'
}

version_source="$design_file"
[ -f "$design_file" ] || version_source="$ROOT/templates/empty.pen"
pen_schema_version="$(read_version "$version_source")"
if [ -z "$pen_schema_version" ]; then
  printf '%s: %s reports no version. Is it a pen.dev document?\n' "$name" "$version_source" >&2
  exit 1
fi

wrote() {
  printf 'wrote\t%s\n' "$1"
}

skipped() {
  printf 'skipped\t%s\texists\n' "$1"
}

design_dir="$(dirname "$design_file")"
if [ "$design_dir" != . ]; then
  if [ -d "$design_dir" ]; then skipped "$design_dir/"; else mkdir -p "$design_dir" && wrote "$design_dir/"; fi
fi

if [ -f "$design_file" ]; then
  skipped "$design_file"
else
  cp "$ROOT/templates/empty.pen" "$design_file" && wrote "$design_file"
fi

if [ -f "$config" ]; then
  skipped "$config"
else
  mkdir -p .widgettino
  sed -e "s|{{architecture}}|$architecture|" \
    -e "s|{{router}}|$router|" \
    -e "s|{{design_file}}|$design_file|" \
    -e "s|{{pen_schema_version}}|$pen_schema_version|" \
    -e "s|{{min_sdk}}|$min_sdk|" \
    "$ROOT/templates/config.yaml" > "$config.tmp" &&
    mv "$config.tmp" "$config" && wrote "$config"
fi
