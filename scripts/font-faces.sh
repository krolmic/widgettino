#!/usr/bin/env bash
# Lists the font families a web page loads and uses, read from its stylesheets, which
# a page reader that returns the page's text never shows. The brief's font research
# runs it on the web apps and websites the font scout names. Prints one tab-separated
# line per family and page, by kind, then by count:
#
#   url <TAB> face <TAB> family <TAB> count   declared in an @font-face rule: the page loads its files
#   url <TAB> used <TAB> family <TAB> count   first family of a font-family declaration, or of a
#                                             custom property such as --font-sans that holds a stack
#
# Usage: scripts/font-faces.sh <url>...
#
#   url <TAB> unfetched                        the page could not be fetched, such as when a site refuses scripts
#
# Reads the page's inline <style> blocks, up to ten linked stylesheets and up to five
# @import rules in each. Generic and system families, such as sans-serif and system-ui,
# are left out, and a stylesheet that cannot be fetched is skipped. Exits 1 when no page
# names a family, 2 for usage errors, and 3 when curl is not installed or no page can be
# fetched.
set -u
export LC_ALL=C

AGENT="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

if [ $# -eq 0 ]; then
  printf 'Usage: %s <url>...\n' "$(basename "$0")" >&2
  exit 2
fi
command -v curl >/dev/null 2>&1 || exit 3

fetch() {
  curl -sfL --compressed --max-time 15 -A "$AGENT" "$1"
}

# resolve <base url> <href>: the absolute URL of href on the page at base.
resolve() {
  local base="${1%%[?#]*}" href="$2"
  case "$href" in
    http://* | https://* | file://*) printf '%s' "$href" ;;
    //*) printf '%s:%s' "${base%%:*}" "$href" ;;
    /*) printf '%s%s' "$(printf '%s' "$base" | sed -E 's#^([a-z]+://[^/]*).*#\1#')" "$href" ;;
    *) printf '%s/%s' "${base%/*}" "$href" ;;
  esac
}

# stylesheets <html>: the href of every <link rel=stylesheet>, one per line.
stylesheets() {
  printf '%s' "$1" | tr '\n' ' ' | tr '<' '\n' | grep -i '^link[ 	]' | grep -i 'stylesheet' \
    | sed -nE "s/.*[hH][rR][eE][fF][ 	]*=[ 	]*[\"']?([^\"' >]+).*/\1/p"
}

# inline_styles <html>: the text of every <style> block.
inline_styles() {
  printf '%s' "$1" | tr '\n' ' ' | tr '<' '\n' | sed -nE 's/^[sS][tT][yY][lL][eE][^>]*>//p'
}

# imports <css>: the URL of every @import rule, one per line.
imports() {
  printf '%s' "$1" | tr ';' '\n' \
    | sed -nE "s/.*@import[ 	]+(url\()?[ 	]*[\"']?([^\"') ]+).*/\2/p"
}

# page_css <url>: the page's inline styles and stylesheets, or exit 3.
page_css() {
  local url="$1" html href css sheet imported
  html="$(fetch "$url")" || return 3
  inline_styles "$html"
  stylesheets "$html" | head -10 | while IFS= read -r href; do
    sheet="$(resolve "$url" "$href")"
    css="$(fetch "$sheet")" || continue
    printf '%s\n' "$css"
    imports "$css" | head -5 | while IFS= read -r imported; do
      fetch "$(resolve "$sheet" "$imported")" || true
    done
  done
}

# families: one family<TAB>kind<TAB>count line per family in the CSS on stdin.
families() {
  awk '
    BEGIN {
      RS = "}"
      split("serif sans-serif monospace cursive fantasy system-ui ui-sans-serif ui-serif ui-monospace ui-rounded -apple-system blinkmacsystemfont inherit initial unset revert emoji math fangsong", g, " ")
      for (i in g) generic[g[i]] = 1
    }
    {
      face = ($0 ~ /@font-face/)
      n = split($0, decls, /[;{]/)
      for (i = 1; i <= n; i++) {
        d = decls[i]
        sub(/^[ \t\r\n]+/, "", d)
        if (match(d, /^font-family[ \t]*:/)) {
          kind = face ? "face" : "used"
        } else if (!face && match(d, /^--[A-Za-z0-9_-]*font[A-Za-z0-9_-]*[ \t]*:/)) {
          kind = "used"
        } else {
          continue
        }
        v = substr(d, RLENGTH + 1)
        if (kind == "used" && substr(d, 1, 2) == "--" && v !~ /,/ && v !~ /^[ \t]*["\047]/) continue
        sub(/,.*/, "", v)
        sub(/[ \t]*!important.*/, "", v)
        gsub(/["\047]/, "", v)
        gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", v)
        if (v == "" || v ~ /^var\(/ || v ~ /^[0-9]/ || (tolower(v) in generic)) continue
        count[kind "\t" v]++
      }
    }
    END { for (k in count) print k "\t" count[k] }
  '
}

status=1
fetched=0
for url in "$@"; do
  if ! css="$(page_css "$url")"; then
    printf '%s\tunfetched\n' "$url"
    continue
  fi
  fetched=1
  found="$(printf '%s\n' "$css" | families | sort -t "$(printf '\t')" -k1,1 -k3,3nr -k2,2)"
  [ -n "$found" ] || continue
  printf '%s\n' "$found" | awk -v url="$url" '{ print url "\t" $0 }'
  status=0
done
[ "$fetched" -eq 1 ] || exit 3
exit "$status"
