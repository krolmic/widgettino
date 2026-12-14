#!/usr/bin/env bash
# Tests for scripts/font-faces.sh. The pages are fixtures read through file:// URLs, so
# curl needs no network.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/font-faces.sh"
FIXTURES="file://$ROOT/scripts/tests/fixtures/font-faces"

assert_eq "lists the families a page loads and uses, from its linked, imported and inline styles" \
  "$(printf '%s\tface\t%s\t%s\n' \
    "$FIXTURES/page.html" Karnak 1 \
    "$FIXTURES/page.html" nyt-cheltenham 1 \
    "$FIXTURES/page.html" nyt-franklin 1)
$(printf '%s\tused\t%s\t%s\n' \
    "$FIXTURES/page.html" nyt-franklin 2 \
    "$FIXTURES/page.html" "Inter Var" 1 \
    "$FIXTURES/page.html" Karnak 1 \
    "$FIXTURES/page.html" nyt-cheltenham 1 \
    "$FIXTURES/page.html" nyt-imperial 1)" \
  "$("$SCRIPT" "$FIXTURES/page.html")"
assert_status "exits 0 when it finds a family" 0 "$SCRIPT" "$FIXTURES/page.html"

assert_eq "leaves out generic and system families" "" "$("$SCRIPT" "$FIXTURES/plain.html")"
assert_status "exits 1 when it finds none" 1 "$SCRIPT" "$FIXTURES/plain.html"

assert_eq "reports a page it cannot fetch and goes on with the next" \
  "$(printf '%s\tunfetched\n%s\tface\tKarnak\t1' "$FIXTURES/missing.html" "$FIXTURES/page.html")" \
  "$("$SCRIPT" "$FIXTURES/missing.html" "$FIXTURES/page.html" | head -2)"
assert_status "exits 0 when one page cannot be fetched and another names a family" 0 "$SCRIPT" "$FIXTURES/missing.html" "$FIXTURES/page.html"
assert_status "exits 3 when no page can be fetched" 3 "$SCRIPT" "$FIXTURES/missing.html"
assert_status "exits 2 without a URL" 2 "$SCRIPT"

finish
