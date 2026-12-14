#!/usr/bin/env bash
# Tests for scripts/fetch-fonts.sh. A curl stub stands in for Google Fonts: the catalog's
# metadata and download/list answers are trimmed copies of the real ones, whose font URLs
# end in the name of a fixture font. README text is synthetic. The fixture fonts hold only a
# TrueType header, for a variable font its fvar table, and, except Lobster, head and hhea
# tables with the family's vertical metrics.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/fetch-fonts.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/fetch-fonts"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename dirname sed tr grep mktemp rm cat cmp mv mkdir python3
# The stub logs each URL. It answers 404 for a family outside the catalog, 400 from
# download/list, as Google Fonts does, 500 for a font named in $TMP/broken, and an HTML
# page for a font named in $TMP/html.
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
  https://fonts.google.com/metadata/fonts/*) fixture=\"$FIXTURES/catalog/\${url##*/}.json\"; missing=404 ;;
  'https://fonts.google.com/download/list?family='*) fixture=\"$FIXTURES/list/\${url##*=}.json\"; missing=400 ;;
  https://fonts.gstatic.com/*)
    grep -qxF \"\${url##*/}\" \"$TMP/broken\" 2>/dev/null && printf 500 && exit 0
    fixture=\"$FIXTURES/fonts/\${url##*/}\"; missing=404
    grep -qxF \"\${url##*/}\" \"$TMP/html\" 2>/dev/null && fixture=\"$FIXTURES/fonts/not-a-font.ttf\" ;;
  *) fixture=''; missing=404 ;;
esac
[ -f \"\$fixture\" ] && cat \"\$fixture\" > \"\$out\" && printf 200 && exit 0
printf \"\$missing\""
stub "$TMP/down" curl 'printf 000; exit 6'

UP="$TMP/up:$TMP/sys"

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

assert_eq "fetches each family's variable file and license, and prints its default opsz and its line height" \
  "$(printf '%s\n' \
    "wrote	assets/fonts/fraunces/Fraunces-VariableFont.ttf" \
    "wrote	assets/fonts/fraunces/OFL.txt" \
    "opsz	Fraunces	9" \
    "height	Fraunces	1.233" \
    "wrote	assets/fonts/inter/Inter-VariableFont.ttf" \
    "wrote	assets/fonts/inter/OFL.txt" \
    "opsz	Inter	14" \
    "height	Inter	1.21")" \
  "$(run "$UP" --dest assets/fonts Fraunces:600 Inter:400,600)"
assert_eq "saves the variable files as served" \
  "same" \
  "$(cmp -s "$FIXTURES/fonts/Fraunces-VariableFont.ttf" "$TMP/app/assets/fonts/fraunces/Fraunces-VariableFont.ttf" &&
    cmp -s "$FIXTURES/fonts/Inter-VariableFont.ttf" "$TMP/app/assets/fonts/inter/Inter-VariableFont.ttf" && echo same)"
assert_eq "saves the license text with Unix line endings" \
  "$(printf '%s\n' "Copyright 2018 The Fraunces Project Authors (https://github.com/undercasetype/Fraunces)" "" \
    "This Font Software is licensed under the SIL Open Font License, Version 1.1.")" \
  "$(cat "$TMP/app/assets/fonts/fraunces/OFL.txt")"
assert_eq "ignores the README files that accompany the licenses" \
  "" "$(find "$TMP/app/assets/fonts" -name README.txt)"
assert_eq "asks the catalog for every family, then download/list, and never for a static/ file" \
  "$(printf '%s\n' \
    "https://fonts.google.com/metadata/fonts/Fraunces" \
    "https://fonts.google.com/metadata/fonts/Inter" \
    "https://fonts.google.com/download/list?family=Fraunces" \
    "https://fonts.gstatic.com/s/fraunces/v1/Fraunces-VariableFont.ttf" \
    "https://fonts.google.com/download/list?family=Inter" \
    "https://fonts.gstatic.com/s/inter/v1/Inter-VariableFont.ttf")" \
  "$(cat "$TMP/requests")"

before="$(listing)"
touch "$TMP/marker"
sleep 1
assert_eq "a rerun skips every file" \
  "$(printf '%s\n' \
    "skipped	assets/fonts/fraunces/Fraunces-VariableFont.ttf" \
    "skipped	assets/fonts/fraunces/OFL.txt" \
    "opsz	Fraunces	9" \
    "height	Fraunces	1.233" \
    "skipped	assets/fonts/inter/Inter-VariableFont.ttf" \
    "skipped	assets/fonts/inter/OFL.txt" \
    "opsz	Inter	14" \
    "height	Inter	1.21")" \
  "$(run "$UP" --dest assets/fonts Fraunces:600 Inter:400,600)"
assert_eq "and writes nothing" \
  "$before|" \
  "$(listing)|$(cd "$TMP/app" && find assets -newer "$TMP/marker")"

printf 'edited\n' > "$TMP/app/assets/fonts/inter/OFL.txt"
assert_eq "replaces only a file whose content changed" \
  "$(printf '%s\n' "wrote	assets/fonts/inter/OFL.txt" "skipped	assets/fonts/inter/Inter-VariableFont.ttf")" \
  "$(run "$UP" --dest assets/fonts Inter:400 | grep -E '^(wrote|skipped)' | sort -r)"
assert_eq "and restores it" "$before" "$(listing)"

rm -rf "$TMP/app/assets" "$TMP/requests"
: > "$TMP/requests"
assert_status "exits 3 when Google Fonts cannot be reached" 3 run "$TMP/down:$TMP/sys" --dest assets/fonts Fraunces:600 Inter:400
assert_eq "and prints nothing and writes nothing" \
  "|" \
  "$(run "$TMP/down:$TMP/sys" --dest assets/fonts Fraunces:600 Inter:400 2>&1)|$(listing)"
assert_status "exits 3 when curl is not installed" 3 run "$TMP/sys" --dest assets/fonts Inter:400

assert_eq "fetches the italic variable file when asked" \
  "$(printf '%s\n' \
    "wrote	assets/fonts/fraunces/Fraunces-VariableFont.ttf" \
    "wrote	assets/fonts/fraunces/Fraunces-Italic-VariableFont.ttf" \
    "wrote	assets/fonts/fraunces/OFL.txt" \
    "opsz	Fraunces	9" \
    "height	Fraunces	1.233")" \
  "$(run "$UP" --dest assets/fonts Fraunces:400,600:italic)"
assert_eq "fetches a static family's file per weight, with no opsz line and no height line when its file states no metrics" \
  "$(printf '%s\n' "wrote	assets/fonts/lobster/Lobster-Regular.ttf" "wrote	assets/fonts/lobster/OFL.txt")" \
  "$(run "$UP" --dest assets/fonts Lobster:400)"
assert_eq "and its roman and italic file per weight when asked" \
  "$(printf '%s\n' \
    "wrote	assets/fonts/cousine/Cousine-Regular.ttf" \
    "wrote	assets/fonts/cousine/Cousine-Italic.ttf" \
    "wrote	assets/fonts/cousine/Cousine-Bold.ttf" \
    "wrote	assets/fonts/cousine/Cousine-BoldItalic.ttf" \
    "wrote	assets/fonts/cousine/OFL.txt" \
    "height	Cousine	1.133")" \
  "$(run "$UP" --dest assets/fonts Cousine:400,700:italic)"
assert_eq "saves a family with spaces in a snake_case folder, with no opsz line when its file has no opsz axis" \
  "$(printf '%s\n' \
    "wrote	assets/fonts/plus_jakarta_sans/PlusJakartaSans-VariableFont.ttf" \
    "wrote	assets/fonts/plus_jakarta_sans/OFL.txt" \
    "height	Plus Jakarta Sans	1.314")" \
  "$(: > "$TMP/requests"; run "$UP" --dest assets/fonts "Plus Jakarta Sans:400,700")"
assert_eq "and asks for it with spaces as +" \
  "$(printf '%s\n' \
    "https://fonts.google.com/metadata/fonts/Plus+Jakarta+Sans" \
    "https://fonts.google.com/download/list?family=Plus+Jakarta+Sans")" \
  "$(sed -n 1,2p "$TMP/requests")"
rm -rf "$TMP/app/assets"

assert_eq "reports a family outside the catalog and a missing weight, and fetches nothing" \
  "$(printf '%s\n' "missing	Satoshi" "missing	Lobster	400i" "missing	Lobster	700" "missing	Lobster	700i")" \
  "$(: > "$TMP/requests"; run "$UP" --dest assets/fonts Inter:400 Satoshi:400 Lobster:400,700:italic)"
assert_eq "asking only the catalog" \
  "0" \
  "$(grep -cv '/metadata/fonts/' "$TMP/requests")"
assert_status "exits 1 when a family or weight is missing" 1 run "$UP" --dest assets/fonts Inter:400 Lobster:700
assert_eq "reports a family spelled with other characters as missing, without a request" \
  "$(printf 'missing\tInter;rm')|0" \
  "$(: > "$TMP/requests"; run "$UP" --dest assets/fonts 'Inter;rm:400')|$(grep -c . "$TMP/requests")"
assert_eq "writes nothing when a family is missing" "" "$(listing)"

printf '%s\n' Inter-VariableFont.ttf > "$TMP/broken"
assert_status "exits 3 when a font download fails" 3 run "$UP" --dest assets/fonts Fraunces:600 Inter:400
assert_eq "and writes nothing, not even the families fetched before it" "" "$(listing)"
: > "$TMP/broken"
printf '%s\n' Fraunces-VariableFont.ttf > "$TMP/html"
assert_status "exits 3 when a download is not a TrueType font" 3 run "$UP" --dest assets/fonts Fraunces:600
assert_eq "and writes nothing" "" "$(listing)"
rm "$TMP/html"

usage() {
  assert_status "exits 2 for $1" 2 run "$UP" "${@:2}"
}
usage "no arguments"
usage "no --dest" Inter:400
usage "no family" --dest assets/fonts
usage "a family without weights" --dest assets/fonts Inter
usage "a weight that is not a hundred" --dest assets/fonts Inter:450
usage "a weight outside 100 to 900" --dest assets/fonts Inter:1000
usage "a third field other than italic" --dest assets/fonts Inter:400:bold
usage "a family given twice" --dest assets/fonts Inter:400 Inter:600
assert_eq "names the fix for a family given twice" \
  "give Inter once, with all its weights, such as Inter:400,600" \
  "$(run "$UP" --dest assets/fonts Inter:400 Inter:600 2>&1 >/dev/null | tail -n 1)"

finish
