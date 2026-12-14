#!/usr/bin/env bash
# Tests for scripts/check-google-fonts.sh. A curl stub stands in for the Google Fonts catalog.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/check-google-fonts.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/check-google-fonts"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename sed tr grep awk mktemp rm cut cat
# The stub logs each URL and serves the catalog's metadata for the families in the fixtures,
# trimmed copies of the real files, and 404 for any other family, as the catalog does for
# Proxima Nova, which only the CSS API serves.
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
fixture=\"$FIXTURES/\${url##*/}.json\"
case \"\$url\" in
  https://fonts.google.com/metadata/fonts/*) [ -f \"\$fixture\" ] && cat \"\$fixture\" > \"\$out\" && printf 200 && exit 0 ;;
esac
printf 404"
stub "$TMP/down" curl 'printf 000; exit 6'

# run <PATH> <arg>...: runs the script with only <PATH>.
run() {
  local path="$1"
  shift
  PATH="$path" "$SCRIPT" "$@"
}

UP="$TMP/up:$TMP/sys"

assert_eq "finds a family and asks for it with spaces as +" \
  "$(printf 'found\tPlus Jakarta Sans\tlatin,latin-ext,vietnamese')" \
  "$(run "$UP" "Plus Jakarta Sans")"
assert_eq "requests the family's metadata in the Google Fonts catalog" \
  "https://fonts.google.com/metadata/fonts/Plus+Jakarta+Sans" \
  "$(tail -n 1 "$TMP/requests")"
assert_eq "reports a family outside the catalog as missing, although the CSS API serves it" \
  "$(printf 'missing\tProxima Nova')" \
  "$(run "$UP" "Proxima Nova")"

assert_eq "lists every group whose languages a family supports" \
  "$(printf 'found\tInter\tlatin,latin-ext,vietnamese,cyrillic,greek')" \
  "$(run "$UP" Inter)"
assert_eq "leaves out a group when one of its languages is missing" \
  "$(printf 'found\tFredoka\tlatin')" \
  "$(run "$UP" Fredoka)"
assert_eq "counts only Cyrillic Serbian for cyrillic" \
  "latin,latin-ext,vietnamese" \
  "$(run "$UP" "Plus Jakarta Sans" | cut -f 3)"
assert_eq "prints none when a family covers no group" \
  "$(printf 'found\tNoto Sans JP\tnone')" \
  "$(run "$UP" "Noto Sans JP")"
assert_eq "prints unknown when the metadata lists no languages" \
  "$(printf 'found\tLegacy Sans\tunknown')" \
  "$(run "$UP" "Legacy Sans")"

assert_eq "adds the --language code when a family supports it, in any script" \
  "$(printf 'found\tNoto Sans JP\tja\nfound\tInter\tlatin,latin-ext,vietnamese,cyrillic,greek,sr')" \
  "$(run "$UP" --language ja "Noto Sans JP"; run "$UP" --language sr Inter)"
assert_eq "and leaves it out when the family does not" \
  "$(printf 'found\tFredoka\tlatin')" \
  "$(run "$UP" --language pl Fredoka)"

assert_eq "reports every family in the order given" \
  "$(printf 'missing\tSatoshi\nfound\tFredoka\tlatin')" \
  "$(run "$UP" Satoshi Fredoka)"
assert_status "exits 1 when a family is missing" 1 run "$UP" Satoshi Inter
assert_status "exits 0 when every family is found, whatever it covers" 0 run "$UP" Inter "Noto Sans JP"

rm -f "$TMP/requests"
assert_eq "reports a name with other characters as missing" \
  "$(printf 'missing\tInter&subset=x')" \
  "$(run "$UP" 'Inter&subset=x')"
assert_eq "without asking the catalog for it" "no requests" "$([ -f "$TMP/requests" ] && echo requests || echo no requests)"

assert_eq "prints nothing when Google Fonts cannot be reached" "" "$(run "$TMP/down:$TMP/sys" Inter)"
assert_status "and exits 3" 3 run "$TMP/down:$TMP/sys" Inter
assert_status "exits 3 without curl" 3 run "$TMP/sys" Inter
assert_status "exits 2 without a family" 2 run "$UP"
assert_status "exits 2 with --language and no family" 2 run "$UP" --language pl
assert_status "exits 2 with --language and no code" 2 run "$UP" --language
assert_status "exits 2 with a code that is not two or three letters" 2 run "$UP" --language pl_Latn Inter

finish
