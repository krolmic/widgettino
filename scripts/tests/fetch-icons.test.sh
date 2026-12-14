#!/usr/bin/env bash
# Tests for scripts/fetch-icons.sh. A curl stub stands in for unpkg.com and serves the
# fixture font, a TrueType file that holds only a cmap and a post table naming five lucide
# glyphs at their real codepoints, and a shortened license. The pinned hashes are set to
# the fixtures' through the script's overrides.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/fetch-icons.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/fetch-icons"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename awk sort grep mktemp rm cp mv mkdir touch cat python3
# The stub logs each URL and serves the fixture named by the URL's last segment, or the
# file named in $TMP/swap in its place.
stub "$TMP/up" curl "out=''
url=''
while [ \$# -gt 0 ]; do
  case \"\$1\" in
    -o) out=\"\$2\"; shift ;;
    -w | --max-time) shift ;;
    -*) ;;
    *) url=\"\$1\" ;;
  esac
  shift
done
echo \"\$url\" >> \"$TMP/requests\"
case \"\$url\" in
  https://unpkg.com/lucide-static@0.563.0/font/lucide.ttf | https://unpkg.com/lucide-static@0.563.0/LICENSE)
    fixture=\"$FIXTURES/\${url##*/}\"
    [ -f \"$TMP/swap\" ] && fixture=\"\$(cat \"$TMP/swap\")\"
    cat \"\$fixture\" > \"\$out\" && printf 200 ;;
  *) printf 404 ;;
esac"
stub "$TMP/down" curl 'printf 000; exit 6'

UP="$TMP/up:$TMP/sys"
export FETCH_ICONS_FONT_SHA256="$(python3 -I -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$FIXTURES/lucide.ttf")"
export FETCH_ICONS_LICENSE_SHA256="$(python3 -I -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$FIXTURES/LICENSE")"

# run <PATH> <arg>...: runs the script with only <PATH>, in $TMP/app.
run() {
  local path="$1"
  shift
  (cd "$TMP/app" && PATH="$path" "$SCRIPT" "$@")
}

# listing: every file under $TMP/app/assets with its content hash, to show what changed.
listing() {
  (cd "$TMP/app" && find assets -type f 2>/dev/null | sort | while read -r f; do
    printf '%s %s\n' "$(cksum < "$f")" "$f"
  done)
}

mkdir -p "$TMP/app"
cp "$FIXTURES/design.pen" "$TMP/app/design.pen"

expected="$(printf '%s\n' \
  "wrote	assets/fonts/lucide/lucide.ttf" \
  "wrote	assets/fonts/lucide/LICENSE" \
  "icon	book-open	0xe05f" \
  "icon	check	0xe06c" \
  "icon	footprints	0xe3b9" \
  "icon	plus	0xe13d" \
  "icon	sprout	0xe1eb" \
  "missing	feather	chevron-right" \
  "missing	lucide	\$--icon-name" \
  "missing	lucide	not-an-icon")"
assert_eq "fetches the font and its license and prints the codepoint of every lucide icon the design uses, in name order" \
  "$expected" \
  "$(run "$UP" --dest assets/fonts design.pen)"
assert_eq "takes both files from lucide-static 0.563.0 on unpkg.com" \
  "$(printf '%s\n' "https://unpkg.com/lucide-static@0.563.0/font/lucide.ttf" "https://unpkg.com/lucide-static@0.563.0/LICENSE")" \
  "$(cat "$TMP/requests")"
assert_eq "saves the files as served" \
  "same" \
  "$(cmp -s "$FIXTURES/lucide.ttf" "$TMP/app/assets/fonts/lucide/lucide.ttf" &&
    cmp -s "$FIXTURES/LICENSE" "$TMP/app/assets/fonts/lucide/LICENSE" && echo same)"

rm -f "$TMP/requests"
before="$(listing)"
assert_eq "skips files that have the pinned hash" \
  "$(printf '%s\n' "$expected" | sed 's/^wrote/skipped/')" \
  "$(run "$UP" --dest assets/fonts design.pen)"
assert_eq "downloads nothing when both files have the pinned hash" "" "$(cat "$TMP/requests" 2>/dev/null)"
assert_eq "changes nothing on a rerun" "$before" "$(listing)"
assert_eq "prints the codepoints offline when both files have the pinned hash" \
  "$(printf '%s\n' "$expected" | sed 's/^wrote/skipped/')" \
  "$(run "$TMP/down:$TMP/sys" --dest assets/fonts design.pen)"

printf 'changed\n' > "$TMP/app/assets/fonts/lucide/LICENSE"
assert_eq "replaces a file whose content differs from the pinned one" \
  "$(printf '%s\n' "skipped	assets/fonts/lucide/lucide.ttf" "wrote	assets/fonts/lucide/LICENSE")" \
  "$(run "$UP" --dest assets/fonts design.pen | grep -v -e '^icon' -e '^missing')"
assert_eq "restores the license as served" "same" \
  "$(cmp -s "$FIXTURES/LICENSE" "$TMP/app/assets/fonts/lucide/LICENSE" && echo same)"

rm -rf "$TMP/app/assets"
printf '%s\n' "$FIXTURES/design.pen" > "$TMP/swap"
assert_status "exits 3 when a download does not match its pinned hash" 3 run "$UP" --dest assets/fonts design.pen
assert_eq "prints nothing when a download does not match its pinned hash" "" "$(run "$UP" --dest assets/fonts design.pen)"
assert_eq "writes nothing when a download does not match its pinned hash" "" "$(listing)"
rm -f "$TMP/swap"

assert_status "exits 3 when unpkg.com cannot be reached" 3 run "$TMP/down:$TMP/sys" --dest assets/fonts design.pen
assert_eq "writes nothing when unpkg.com cannot be reached" "" "$(listing)"

rm -f "$TMP/requests"
printf '{"version": "2.22", "children": [' > "$TMP/app/broken.pen"
assert_status "exits 3 for a design file that is not JSON" 3 run "$UP" --dest assets/fonts broken.pen
assert_status "exits 3 for a design file that does not exist" 3 run "$UP" --dest assets/fonts absent.pen
assert_eq "downloads nothing for a design file it cannot read" "" "$(cat "$TMP/requests" 2>/dev/null)"

printf '{"version": "2.22", "children": [{"type": "text", "id": "t", "content": "plus"}]}\n' > "$TMP/app/plain.pen"
assert_eq "prints nothing for a design without icons" "" "$(run "$UP" --dest assets/fonts plain.pen)"
assert_eq "downloads and writes nothing for a design without icons" "" "$(cat "$TMP/requests" 2>/dev/null)$(listing)"

printf '{"version": "2.22", "children": [{"type": "icon", "id": "i", "library": "phosphor", "icon": "heart"}]}\n' > "$TMP/app/other.pen"
assert_eq "fetches the files and lists the icons of another library as missing" \
  "$(printf '%s\n' "wrote	assets/fonts/lucide/lucide.ttf" "wrote	assets/fonts/lucide/LICENSE" "missing	phosphor	heart")" \
  "$(run "$UP" --dest assets/fonts/ other.pen)"

link_tools "$TMP/nopy" bash basename awk sort grep mktemp rm cp mv mkdir touch cat
assert_status "exits 3 without python3" 3 run "$TMP/up:$TMP/nopy" --dest assets/fonts design.pen

assert_status "exits 2 without --dest" 2 run "$UP" design.pen
assert_status "exits 2 without a design file" 2 run "$UP" --dest assets/fonts
assert_status "exits 2 with an extra argument" 2 run "$UP" --dest assets/fonts design.pen more.pen

finish
