#!/usr/bin/env bash
# Copies reference screenshots into design/references/, where the brief names them
# and design looks at them. Prints one tab-separated line per image:
#
#   wrote   <TAB> design/references/<file> <TAB> source
#   skipped <TAB> design/references/<file> <TAB> source <TAB> exists | in design/references
#   skipped <TAB> -                        <TAB> source <TAB> reason
#
# Usage: scripts/save-references.sh [--dry-run] [--project <dir>] <file or folder>...
#        scripts/save-references.sh --remove-sources [--project <dir>] <file>...
#
# A folder stands for the images directly inside it, in name order. Images are PNG,
# JPEG, GIF and WebP files, by extension. A copy is named ref-<the first 12 hex
# digits of the image's SHA-256>.<ext>, so an image is saved once and a rerun writes
# nothing (`exists`). An image already in design/references/ stays as it is. A file
# that is not an image, a missing path and a folder without images are skipped with
# the reason. --dry-run prints the same lines and copies nothing.
#
# --remove-sources deletes each given original whose identical copy is in
# design/references/ and prints `removed <TAB> source`. Anything else it keeps and
# prints `kept <TAB> source <TAB> reason`: an original without a copy, a file in
# design/references/, a file that is not an image, and anything but a file.
#
# The project is the current directory unless --project names it. Paths are printed
# as given. Exits 1 when a copy or a removal fails and 2 for usage errors.
set -u
export LC_ALL=C

name="$(basename "$0")"
mode=save
project=.
sources=()
failed=0
NOT_IMAGE='not a PNG, JPEG, GIF or WebP image'

usage() {
  printf 'Usage: %s [--dry-run] [--project <dir>] <file or folder>...\n' "$name" >&2
  printf '       %s --remove-sources [--project <dir>] <file>...\n' "$name" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run | --remove-sources)
      [ "$mode" = save ] || usage
      if [ "$1" = --dry-run ]; then mode=dry-run; else mode=remove; fi
      shift
      ;;
    --project)
      [ $# -ge 2 ] || usage
      project="$2"
      shift 2
      ;;
    --)
      shift
      while [ $# -gt 0 ]; do
        sources+=("$1")
        shift
      done
      ;;
    -*) usage ;;
    *)
      sources+=("$1")
      shift
      ;;
  esac
done
[ ${#sources[@]} -gt 0 ] || usage
[ -d "$project" ] || usage
project="$(cd "$project" && pwd -P)"
"$(dirname "$0")/check-project.sh" "$project" || exit 1
references="$project/design/references"

line() {
  local IFS=$'\t'
  printf '%s\n' "$*"
}

# image_ext <file>: prints the extension a copy of <file> gets, or fails.
image_ext() {
  case "$(printf '%s' "${1##*.}" | tr '[:upper:]' '[:lower:]')" in
    png) echo png ;;
    jpg | jpeg) echo jpg ;;
    gif) echo gif ;;
    webp) echo webp ;;
    *) return 1 ;;
  esac
}

sha256() {
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1"; else sha256sum "$1"; fi
}

# copy_name <file> <ext>: prints the path of the copy, relative to the project.
copy_name() {
  printf 'design/references/ref-%s.%s\n' "$(sha256 "$1" | cut -c1-12)" "$2"
}

in_references() {
  [ "$(cd "$(dirname "$1")" && pwd -P)" = "$references" ]
}

saved=""

save() {
  local src="$1" ext copy
  if [ ! -f "$src" ]; then
    line skipped - "$src" 'not found'
    return
  fi
  if ! ext="$(image_ext "$src")"; then
    line skipped - "$src" "$NOT_IMAGE"
    return
  fi
  if in_references "$src"; then
    line skipped "design/references/$(basename "$src")" "$src" 'in design/references'
    return
  fi
  copy="$(copy_name "$src" "$ext")"
  if [ -f "$project/$copy" ] || printf '%s' "$saved" | grep -qxF "$copy"; then
    line skipped "$copy" "$src" exists
    return
  fi
  saved="$saved$copy
"
  if [ "$mode" = save ]; then
    if ! mkdir -p "$references" || ! cp "$src" "$project/$copy"; then
      failed=1
      return
    fi
  fi
  line wrote "$copy" "$src"
}

remove() {
  local src="$1" ext copy
  if [ ! -e "$src" ]; then
    line kept "$src" 'not found'
  elif [ ! -f "$src" ]; then
    line kept "$src" 'not a file'
  elif ! ext="$(image_ext "$src")"; then
    line kept "$src" "$NOT_IMAGE"
  elif in_references "$src"; then
    line kept "$src" 'in design/references'
  else
    copy="$(copy_name "$src" "$ext")"
    if ! cmp -s "$src" "$project/$copy"; then
      line kept "$src" 'no copy in design/references'
    elif rm -f "$src"; then
      line removed "$src"
    else
      failed=1
    fi
  fi
}

for src in "${sources[@]}"; do
  if [ "$mode" = remove ]; then
    remove "$src"
  elif [ -d "$src" ]; then
    found=""
    for file in "${src%/}"/*; do
      [ -f "$file" ] && image_ext "$file" >/dev/null || continue
      found=1
      save "$file"
    done
    [ -n "$found" ] || line skipped - "$src" 'no images'
  else
    save "$src"
  fi
done

exit "$failed"
