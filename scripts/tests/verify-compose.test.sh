#!/usr/bin/env bash
# Tests for scripts/verify-compose.py. They need Pillow, as the script does.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/verify-compose.py"
FIXTURES="$ROOT/scripts/tests/fixtures/verify-compose"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# size <png>: the image's WxH.
size() {
  python3 -I -c 'from PIL import Image; import sys; print("%dx%d" % Image.open(sys.argv[1]).size)' "$1"
}

# pixel <png> <x> <y>: the pixel's R,G,B.
pixel() {
  python3 -I -c 'from PIL import Image; import sys
print(",".join(str(c) for c in Image.open(sys.argv[1]).convert("RGB").getpixel((int(sys.argv[2]), int(sys.argv[3])))))' "$1" "$2" "$3"
}

OUTPUT="$("$SCRIPT" "$FIXTURES/design.png" "$FIXTURES/impl.png" "$TMP/out/side.png")"
assert_status "exits 0 for two images" 0 "$SCRIPT" "$FIXTURES/design.png" "$FIXTURES/impl.png" "$TMP/side.png"
assert_eq "prints the design, placed as it is after the margin and the label" \
  "$(printf 'design\t400x169\t400x169\t24,80')" "$(printf '%s\n' "$OUTPUT" | sed -n 1p)"
assert_eq "prints the impl, scaled to the design's height and placed to its right" \
  "$(printf 'impl\t200x84\t402x169\t448,80')" "$(printf '%s\n' "$OUTPUT" | sed -n 2p)"
assert_eq "prints the output, creating its folder" "$(printf 'out\t%s\t874x273' "$TMP/out/side.png")" \
  "$(printf '%s\n' "$OUTPUT" | sed -n 3p)"
assert_eq "the output has the printed size" "874x273" "$(size "$TMP/out/side.png")"
assert_eq "the canvas is gray" "221,221,221" "$(pixel "$TMP/out/side.png" 0 0)"
assert_eq "the design sits where the design line says" "61,107,53" "$(pixel "$TMP/out/side.png" 24 80)"
assert_eq "and ends at its width" "221,221,221 61,107,53" \
  "$(pixel "$TMP/out/side.png" 424 80) $(pixel "$TMP/out/side.png" 423 248)"
assert_eq "the impl sits where the impl line says, scaled" "69,176,54 69,176,54" \
  "$(pixel "$TMP/out/side.png" 448 80) $(pixel "$TMP/out/side.png" 849 248)"
assert_eq "the label band above the images holds ink" "yes" \
  "$(python3 -I -c 'from PIL import Image; import sys
im = Image.open(sys.argv[1]).convert("RGB")
print("yes" if any(im.getpixel((x, y)) == (17, 17, 17) for x in range(24, 424) for y in range(24, 80)) else "no")' "$TMP/out/side.png")"

"$SCRIPT" "$FIXTURES/design.png" "$FIXTURES/impl.png" "$TMP/again.png" >/dev/null
assert_eq "the same inputs give the same bytes" "same" "$(cmp -s "$TMP/out/side.png" "$TMP/again.png" && echo same)"

assert_eq "images of the same size are placed as they are" "$(printf 'impl\t400x169\t400x169\t448,80')" \
  "$("$SCRIPT" "$FIXTURES/design.png" "$FIXTURES/design.png" "$TMP/same.png" | sed -n 2p)"
assert_eq "a taller impl scales the design instead" "$(printf 'design\t200x84\t402x169\t24,80')" \
  "$("$SCRIPT" "$FIXTURES/impl.png" "$FIXTURES/design.png" "$TMP/taller.png" | sed -n 1p)"

assert_status "exits 1 for an input that is not an image" 1 "$SCRIPT" "$FIXTURES/not-an-image.png" "$FIXTURES/impl.png" "$TMP/bad.png"
assert_eq "and names it" "verify-compose.py: $FIXTURES/not-an-image.png is not an image" \
  "$("$SCRIPT" "$FIXTURES/not-an-image.png" "$FIXTURES/impl.png" "$TMP/bad.png" 2>&1 >/dev/null)"
assert_status "exits 2 for a missing input" 2 "$SCRIPT" "$FIXTURES/design.png" "$TMP/missing.png" "$TMP/out.png"
assert_status "exits 2 without the output path" 2 "$SCRIPT" "$FIXTURES/design.png" "$FIXTURES/impl.png"
assert_status "exits 2 for an option" 2 "$SCRIPT" --help "$FIXTURES/impl.png" "$TMP/out.png"
# -S leaves site-packages, where Pillow lives, off the path.
assert_status "exits 3 without Pillow" 3 python3 -I -S "$SCRIPT" "$FIXTURES/design.png" "$FIXTURES/impl.png" "$TMP/out.png"
assert_eq "and names the install command" "verify-compose.py: Pillow is not installed. Install it with python3 -m pip install Pillow, or brew install pillow where pip refuses." \
  "$(python3 -I -S "$SCRIPT" "$FIXTURES/design.png" "$FIXTURES/impl.png" "$TMP/out.png" 2>&1 >/dev/null)"

finish
