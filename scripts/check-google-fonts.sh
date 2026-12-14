#!/usr/bin/env bash
# Checks that font families are on Google Fonts, whose families pen.dev renders and
# implement bundles into the app with fetch-fonts.sh, so the brief names only fonts
# design can draw, and which languages each one covers. Prints one tab-separated line per family, in the
# order given:
#
#   found   <TAB> family <TAB> coverage
#   missing <TAB> family
#
# Usage: scripts/check-google-fonts.sh [--language <code>] <family>...
#
# The coverage lists, comma-separated, each group of languages that the family
# supports every one of, by the language list in its Google Fonts metadata:
#
#   latin        Western European: en de es fr it pt nl sv da nb fi is
#   latin-ext    Central and Eastern European, Baltic and Turkish: et lv lt pl cs sk sl hr hu ro tr
#   vietnamese   vi
#   cyrillic     ru uk bg sr, in Cyrillic
#   greek        el
#
# then the --language code, such as pl or ja, when the family supports that language
# in any script. It prints "none" when the family covers no group and "unknown" when
# its metadata lists no languages. A family can have Google Fonts' latin-ext subset
# and still lack letters these languages need: Fredoka has Ł and Ž but not Ą or Ę.
#
# A family is spelled as Google Fonts spells it, such as "Plus Jakarta Sans". The
# script asks for each one's metadata in the Google Fonts catalog with curl: 200 means
# found, 404 missing. It does not ask the CSS API, which also serves families outside
# the catalog, such as Proxima Nova and Helvetica. A name with characters other than
# letters, digits and spaces is missing without a request. Exits 1 when a family is
# missing, 2 for usage errors and 3, printing nothing, when curl is not installed or
# Google Fonts cannot be reached.
set -u
export LC_ALL=C

CATALOG="https://fonts.google.com/metadata/fonts"

usage() {
  printf 'Usage: %s [--language <code>] <family>...\n' "$(basename "$0")" >&2
  exit 2
}

language=""
if [ "${1-}" = "--language" ]; then
  case "${2-}" in
    [a-z][a-z] | [a-z][a-z][a-z]) language="$2" ;;
    *) usage ;;
  esac
  shift 2
fi
[ $# -eq 0 ] && usage
command -v curl >/dev/null 2>&1 || exit 3

body="$(mktemp)"
trap 'rm -f "$body"' EXIT

# coverage: prints the groups the family in $body covers, as the header describes.
coverage() {
  if ! grep -q '"languages"' "$body"; then
    echo unknown
    return
  fi
  tr -d '\n ' < "$body" | grep -o '"languages":\[[^]]*\]' | grep -o '[a-z]*_[A-Z][a-z]*' |
    awk -v language="$language" '
      BEGIN {
        groups = "latin latin-ext vietnamese cyrillic greek"
        need["latin"] = "en_Latn de_Latn es_Latn fr_Latn it_Latn pt_Latn nl_Latn sv_Latn da_Latn nb_Latn fi_Latn is_Latn"
        need["latin-ext"] = "et_Latn lv_Latn lt_Latn pl_Latn cs_Latn sk_Latn sl_Latn hr_Latn hu_Latn ro_Latn tr_Latn"
        need["vietnamese"] = "vi_Latn"
        need["cyrillic"] = "ru_Cyrl uk_Cyrl bg_Cyrl sr_Cyrl"
        need["greek"] = "el_Grek"
      }
      { have[$0] = 1; sub(/_.*/, ""); spoken[$0] = 1 }
      END {
        out = ""
        n = split(groups, group, " ")
        for (i = 1; i <= n; i++) {
          m = split(need[group[i]], code, " ")
          all = 1
          for (j = 1; j <= m; j++) if (!(code[j] in have)) all = 0
          if (all) out = out (out == "" ? "" : ",") group[i]
        }
        if (language != "" && (language in spoken)) out = out (out == "" ? "" : ",") language
        print (out == "" ? "none" : out)
      }'
}

out=""
status=0
for family in "$@"; do
  case "$family" in
    '' | *[!A-Za-z0-9\ ]*) code=400 ;;
    *) code="$(curl -s -o "$body" -w '%{http_code}' --max-time 10 "$CATALOG/$(printf '%s' "$family" | sed 's/ /+/g')")" ;;
  esac
  case "$code" in
    200) out="$out$(printf 'found\t%s\t%s' "$family" "$(coverage)")"$'\n' ;;
    400 | 404)
      out="$out$(printf 'missing\t%s' "$family")"$'\n'
      status=1
      ;;
    *) exit 3 ;;
  esac
done

printf '%s' "$out"
exit "$status"
