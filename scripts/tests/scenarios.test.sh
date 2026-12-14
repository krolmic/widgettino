#!/usr/bin/env bash
# Checks that each case is complete for run.py and grade.py, and decodes the
# brief's reference images with Pillow. Run live scenarios manually as top-level
# `claude -p --plugin-dir` sessions.
. "$(dirname "$0")/lib.sh"

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# check_case <command dir> <case dir>: one "<path>: <finding>" line per gap.
check_case() {
  local command_dir="$1" dir="$2" root rel name command source dest
  root="$(dirname "$(dirname "$command_dir")")"
  rel="${dir#"$root"/}"
  name="$(basename "$dir")"
  command="$(basename "$command_dir")"

  if [ ! -f "$dir/case.yaml" ]; then
    echo "$rel: no case.yaml"
  else
    grep -qx "name: $name" "$dir/case.yaml" || echo "$rel/case.yaml: name is not $name"
    awk '/^expected_outcome:/ { f = 1; sub(/^expected_outcome:[ |>-]*/, ""); if ($0 != "") n++; next }
      f && /^[^ ]/ { f = 0 } f && /[^ ]/ { n++ } END { exit n ? 0 : 1 }' "$dir/case.yaml" \
      || echo "$rel/case.yaml: no expected_outcome"
  fi

  if [ ! -f "$dir/prompt.md" ]; then
    echo "$rel: no prompt.md"
  else
    awk 'NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit } f && /^allowed_tools:/ { ok = 1 } END { exit ok ? 0 : 1 }' "$dir/prompt.md" \
      || echo "$rel/prompt.md: no allowed_tools in the frontmatter"
    grep -q "^/widgettino:$command\( \|$\)" "$dir/prompt.md" || echo "$rel/prompt.md: no line that runs /widgettino:$command"
  fi

  if [ ! -f "$dir/persona.md" ]; then
    echo "$rel: no persona.md"
  else
    head -1 "$dir/persona.md" | grep -q '^# Persona: ' || echo "$rel/persona.md: does not start with '# Persona: '"
    grep -q '^- ' "$dir/persona.md" || echo "$rel/persona.md: has no reply"
  fi

  if [ ! -f "$dir/assertions.md" ]; then
    echo "$rel: no assertions.md"
  else
    grep -q '^- [^ ]' "$dir/assertions.md" || echo "$rel/assertions.md: has no assertion"
  fi

  if [ -f "$dir/setup.tsv" ]; then
    while IFS="$(printf '\t')" read -r source dest; do
      [ -f "$command_dir/fixtures/$source" ] || echo "$rel/setup.tsv: no fixtures/$source"
      case "$dest" in
        project/*|downloads/*) ;;
        *) echo "$rel/setup.tsv: $dest is not under project/ or downloads/" ;;
      esac
      case "$dest" in *..*) echo "$rel/setup.tsv: $dest leaves the run directory" ;; esac
    done < "$dir/setup.tsv"
  fi

  # Every file the persona points to is put there by setup.tsv. A dropped path
  # escapes its spaces with a backslash.
  [ -f "$dir/persona.md" ] && grep -oE '<RUN>/([^ "]|\\ )+' "$dir/persona.md" | sed 's/^<RUN>\///; s/\\ / /g; s/[].,;:)]*$//' | while IFS= read -r dest; do
    cut -f2 "$dir/setup.tsv" 2>/dev/null | grep -qxF "$dest" || echo "$rel/persona.md: setup.tsv does not put $dest in the run directory"
  done
}

# check_scenarios <root>: every case of every command in <root>/scenarios.
check_scenarios() {
  local command_dir dir
  for command_dir in "$1"/scenarios/*/; do
    command_dir="${command_dir%/}"
    [ -d "$command_dir/cases" ] || continue
    for dir in "$command_dir"/cases/*/; do
      [ -d "$dir" ] && check_case "$command_dir" "${dir%/}"
    done
  done | sort
}

# put <file> <line>...: writes the lines to <file>, creating its folder.
put() {
  local file="$1"
  shift
  mkdir -p "$(dirname "$file")"
  printf '%s\n' "$@" > "$file"
}

# A complete case of a demo command, which drops an image with a space in its name.
OK="$TMP/complete/scenarios/demo/cases/ok"
put "$OK/case.yaml" 'schema_version: "1.1"' 'name: ok' 'expected_outcome: |' '  The demo command saves the dropped image.'
put "$OK/prompt.md" '---' 'allowed_tools: [Read, Bash]' '---' '' '/widgettino:demo an example'
put "$OK/persona.md" '# Persona: drops one image' '' '- Question 1: "this one: <RUN>/downloads/my\ shot.png."' '- Anything else: "ok"'
put "$OK/assertions.md" '# Assertions' '' '- The image is saved'
put "$OK/setup.tsv" "$(printf 'images/shot.png\tdownloads/my shot.png')"
put "$TMP/complete/scenarios/demo/fixtures/images/shot.png" 'png'

# The same command with a persona that points at a file setup.tsv does not put there,
# a case that breaks every other rule, and an empty case.
cp -R "$TMP/complete" "$TMP/incomplete"
CASES="$TMP/incomplete/scenarios/demo/cases"
put "$CASES/ok/persona.md" '# Persona: points at a file nobody put there' '' '- Question 1: "<RUN>/downloads/other.png"'
put "$CASES/broken/case.yaml" 'schema_version: "1.1"' 'name: ok' 'expected_outcome: |'
put "$CASES/broken/prompt.md" '---' 'tags: [demo]' '---' '' '/widgettino:other an example'
put "$CASES/broken/persona.md" 'Replies:' '' 'none'
put "$CASES/broken/assertions.md" '# Assertions'
put "$CASES/broken/setup.tsv" "$(printf 'images/missing.png\tdownloads/missing.png')" "$(printf 'images/shot.png\t../outside.png')"
mkdir -p "$CASES/empty"

assert_eq "a complete case has no findings" "" "$(check_scenarios "$TMP/complete")"
assert_eq "an incomplete case has every finding" "$(sort <<'EOF'
scenarios/demo/cases/broken/assertions.md: has no assertion
scenarios/demo/cases/broken/case.yaml: name is not broken
scenarios/demo/cases/broken/case.yaml: no expected_outcome
scenarios/demo/cases/broken/persona.md: does not start with '# Persona: '
scenarios/demo/cases/broken/persona.md: has no reply
scenarios/demo/cases/broken/prompt.md: no allowed_tools in the frontmatter
scenarios/demo/cases/broken/prompt.md: no line that runs /widgettino:demo
scenarios/demo/cases/broken/setup.tsv: ../outside.png is not under project/ or downloads/
scenarios/demo/cases/broken/setup.tsv: ../outside.png leaves the run directory
scenarios/demo/cases/broken/setup.tsv: no fixtures/images/missing.png
scenarios/demo/cases/empty: no assertions.md
scenarios/demo/cases/empty: no case.yaml
scenarios/demo/cases/empty: no persona.md
scenarios/demo/cases/empty: no prompt.md
scenarios/demo/cases/ok/persona.md: setup.tsv does not put downloads/other.png in the run directory
EOF
)" "$(check_scenarios "$TMP/incomplete")"
assert_eq "every case in scenarios/ is complete" "" "$(check_scenarios "$ROOT")"

# A file can exist and still be the wrong format for the path the persona gives.
brief_images() {
  python3 -I - "$ROOT/scenarios/brief" "$1" <<'PY'
from pathlib import Path
import sys
from PIL import Image

root = Path(sys.argv[1])
setup = root / "cases" / sys.argv[2] / "setup.tsv"
for line in sorted(setup.read_text().splitlines()):
    source, dest = line.split("\t")
    dest = Path(dest)
    with Image.open(root / "fixtures" / source) as image:
        image.load()
        print(f"{source} -> {dest.parent}/*{dest.suffix} ({image.format})")
PY
}

check_brief_images() {
  local scenario="$1" folder="$2"
  assert_eq "$scenario maps both Spots exports to matching image formats" \
    "images/02-spots_list-empty.png -> $folder/*.png (PNG)
images/07-spot_create-default.webp -> $folder/*.webp (WEBP)" "$(brief_images "$scenario")"
}

check_brief_images dropped-paths-recipe-app downloads
check_brief_images references-in-project-root project

finish
