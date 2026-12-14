#!/usr/bin/env bash
# Tests for scripts/save-references.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/save-references.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/save-references"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

CALM=design/references/ref-4b1df88a4559.png
BOLD=design/references/ref-b9fd4e40cb3f.png
PHOTO=design/references/ref-a1aa4365e98e.jpg
NOT_IMAGE='not a PNG, JPEG, GIF or WebP image'

# run <project> <args...>: runs the script from inside the project, as the skill does.
run() {
  local project="$1"
  shift
  (cd "$TMP/$project" && "$SCRIPT" "$@")
}

# snapshot <dir>: prints every file and directory under <dir> with a checksum.
snapshot() {
  (cd "$1" && find . -print | sort | while read -r path; do
    if [ -f "$path" ]; then printf '%s %s\n' "$path" "$(cksum < "$path")"; else printf '%s/\n' "$path"; fi
  done)
}

mkdir -p "$TMP/app/lib" "$TMP/app/empty" "$TMP/Desktop"
cp "$FIXTURES/calm.png" "$FIXTURES/bold.png" "$FIXTURES/notes.txt" "$TMP/app/"
cp "$FIXTURES/photo.jpg" "$TMP/app/lib/inner.png"
cp "$FIXTURES/photo.jpg" "$TMP/Desktop/Shot One.JPEG"

assert_eq "copies an image under a name made from its content" \
  "$(printf 'wrote\t%s\tcalm.png' "$CALM")" \
  "$(run app calm.png)"
assert_eq "copies the image as it is" "$(cksum < "$FIXTURES/calm.png")" "$(cksum < "$TMP/app/$CALM")"

before="$(snapshot "$TMP/app")"
assert_eq "a rerun writes nothing" \
  "$(printf 'skipped\t%s\tcalm.png\texists' "$CALM")" \
  "$(run app calm.png)"
assert_eq "a rerun leaves every file as it was" "$before" "$(snapshot "$TMP/app")"

assert_eq "a folder stands for the images directly inside it, in name order" \
  "$(printf 'wrote\t%s\t./bold.png\nskipped\t%s\t./calm.png\texists' "$BOLD" "$CALM")" \
  "$(run app .)"

assert_eq "takes a path outside the project with spaces and an upper-case extension" \
  "$(printf 'wrote\t%s\t%s' "$PHOTO" "$TMP/Desktop/Shot One.JPEG")" \
  "$(run app "$TMP/Desktop/Shot One.JPEG")"

cp "$FIXTURES/bold.png" "$TMP/app/design/references/My board.png"
assert_eq "keeps an image that is already in design/references" \
  "$(printf 'skipped\tdesign/references/My board.png\tdesign/references/My board.png\tin design/references')" \
  "$(run app "design/references/My board.png")"
assert_eq "keeps every image of design/references when given the folder" \
  "$(printf 'skipped\tdesign/references/My board.png\tdesign/references/My board.png\tin design/references
skipped\t%s\tdesign/references/ref-4b1df88a4559.png\tin design/references
skipped\t%s\tdesign/references/ref-a1aa4365e98e.jpg\tin design/references
skipped\t%s\tdesign/references/ref-b9fd4e40cb3f.png\tin design/references' "$CALM" "$PHOTO" "$BOLD")" \
  "$(run app design/references)"
ln -s "$TMP/app" "$TMP/link"
assert_eq "recognizes design/references through a symbolic link" \
  "$(printf 'skipped\t%s\t%s/link/%s\tin design/references' "$CALM" "$TMP" "$CALM")" \
  "$(run app "$TMP/link/$CALM")"

assert_eq "skips what it cannot save, with the reason" \
  "$(printf 'skipped\t-\tnotes.txt\t%s\nskipped\t-\tmissing.png\tnot found\nskipped\t-\tempty\tno images' "$NOT_IMAGE")" \
  "$(run app notes.txt missing.png empty)"

mkdir "$TMP/twice"
cp "$FIXTURES/calm.png" "$TMP/twice/a.png"
cp "$FIXTURES/calm.png" "$TMP/twice/b.png"
assert_eq "saves an image given twice in one run once" \
  "$(printf 'wrote\t%s\ta.png\nskipped\t%s\tb.png\texists' "$CALM" "$CALM")" \
  "$(run twice a.png b.png)"

mkdir "$TMP/dry"
cp "$FIXTURES/calm.png" "$FIXTURES/bold.png" "$TMP/dry/"
before="$(snapshot "$TMP/dry")"
assert_eq "--dry-run prints what it would copy" \
  "$(printf 'wrote\t%s\t./bold.png\nwrote\t%s\t./calm.png' "$BOLD" "$CALM")" \
  "$(run dry --dry-run .)"
assert_eq "--dry-run writes nothing" "$before" "$(snapshot "$TMP/dry")"

mkdir "$TMP/other"
assert_eq "--project names the project to save into" \
  "$(printf 'wrote\t%s\t%s' "$CALM" "$FIXTURES/calm.png")" \
  "$(cd "$TMP/Desktop" && "$SCRIPT" --project "$TMP/other" "$FIXTURES/calm.png")"
assert_eq "--project leaves the current directory alone" "Shot One.JPEG" "$(ls "$TMP/Desktop")"

assert_eq "--remove-sources deletes only originals whose copy is saved" \
  "$(printf 'removed\tcalm.png
kept\tlib/inner.png\tno copy in design/references
kept\t%s\tin design/references
kept\tnotes.txt\t%s
kept\tmissing.png\tnot found
kept\tlib\tnot a file' "$CALM" "$NOT_IMAGE")" \
  "$(run app --remove-sources calm.png lib/inner.png "$CALM" notes.txt missing.png lib)"
assert_eq "--remove-sources keeps the copy and every other file" \
  "$(printf './bold.png\n./design/references/My board.png\n./%s\n./%s\n./%s\n./lib/inner.png\n./notes.txt' "$CALM" "$PHOTO" "$BOLD")" \
  "$(cd "$TMP/app" && find . -type f | LC_ALL=C sort)"

assert_status "exits 2 without a path" 2 run app
assert_status "exits 2 for an unknown option" 2 run app --force calm.png
assert_status "exits 2 for --dry-run with --remove-sources" 2 run app --dry-run --remove-sources bold.png
assert_status "exits 2 for --project without a directory" 2 run app --project
assert_status "exits 2 when the project directory does not exist" 2 run app --project "$TMP/missing" bold.png

finish
