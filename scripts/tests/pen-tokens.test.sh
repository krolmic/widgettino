#!/usr/bin/env bash
# Tests for scripts/pen-tokens.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/pen-tokens.py"
FIXTURES="$ROOT/scripts/tests/fixtures/pen-tokens"
DESIGN="$FIXTURES/design.pen"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# variant <name> <python>: writes design.pen to $TMP/<name>.pen after running the
# Python statements on it as `d`.
variant() {
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
exec(sys.argv[3])
json.dump(d, open(sys.argv[2], "w"), indent=2)
' "$DESIGN" "$TMP/$1.pen" "$2"
}

# fonts: reads tokens on stdin and prints `role <TAB> family <TAB> weights` per font.
fonts() {
  python3 -I -c '
import json, sys
fonts = json.load(sys.stdin)["fonts"]
for role in ("heading", "body"):
    print("%s\t%s\t%s" % (role, fonts[role]["family"], ",".join(str(w) for w in fonts[role]["weights"])))
'
}

# assert_finding <description> <design> <finding>: the script exits 1 and prints the finding.
assert_finding() {
  local output status
  output="$("$SCRIPT" "$2" 2>&1)"
  status=$?
  assert_eq "$1: exits 1" "exit 1" "exit $status"
  if printf '%s\n' "$output" | grep -qxF "$3"; then
    pass "$1: reports it"
  else
    fail "$1: reports it"
    printf '    expected the line: %s\n    got:\n%s\n' "$3" "$(printf '%s\n' "$output" | sed 's/^/      /')"
  fi
}

assert_eq "prints the tokens of a design" "$(cat "$FIXTURES/expected.json")" "$("$SCRIPT" "$DESIGN")"
assert_status "exits 0 for a design with tokens" 0 "$SCRIPT" "$DESIGN"
"$SCRIPT" "$DESIGN" > "$TMP/stdout.json"
assert_eq "ends the output with one newline" "$(cksum < "$FIXTURES/expected.json")" "$(cksum < "$TMP/stdout.json")"

variant reordered '
d["variables"] = dict(reversed(list(d["variables"].items())))
d["children"].reverse()
d["themes"]["mode"] = ["light", "dark"]
'
assert_eq "the order of variables and nodes in the file does not change the output" \
  "$(cat "$FIXTURES/expected.json")" "$("$SCRIPT" "$TMP/reordered.pen")"

python3 -I -c 'import json, sys; json.dump(json.load(open(sys.argv[1])), open(sys.argv[2], "w"), separators=(",", ":"))' \
  "$DESIGN" "$TMP/minified.pen"
assert_eq "reads a minified file" "$(cat "$FIXTURES/expected.json")" "$("$SCRIPT" "$TMP/minified.pen")"

variant one-family 'd["variables"]["--font-primary"]["value"] = "Inter"'
assert_eq "one family takes the weights of headings and body" \
  "$(printf 'heading\tInter\t400,500,600,700\nbody\tInter\t400,500,600,700')" \
  "$("$SCRIPT" "$TMP/one-family.pen" | fonts)"

variant replaced-subtree '
d["children"][2]["children"][0]["descendants"]["crd03"] = {"type": "text", "id": "new01", "name": "Body", "content": "x", "fontFamily": "$--font-secondary", "fontWeight": "300"}
'
assert_eq "reads the weight of a text that replaces a descendant" \
  "$(printf 'heading\tFraunces\t600,700\nbody\tInter\t300,400,700')" \
  "$("$SCRIPT" "$TMP/replaced-subtree.pen" | fonts)"

variant weight-variable '
d["variables"]["--weight-strong"] = {"type": "string", "value": "800"}
d["children"][1]["children"][0]["fontWeight"] = "$--weight-strong"
'
assert_eq "resolves a weight bound to a variable" \
  "$(printf 'heading\tFraunces\t600,800\nbody\tInter\t400,500,700')" \
  "$("$SCRIPT" "$TMP/weight-variable.pen" | fonts)"

# --write writes only when the tokens changed.
mkdir -p "$TMP/project/.widgettino"
assert_eq "--write writes a missing file" \
  "$(printf 'wrote\t%s' "$TMP/project/.widgettino/tokens.json")" \
  "$("$SCRIPT" "$DESIGN" --write "$TMP/project/.widgettino/tokens.json")"
assert_eq "--write writes what the script prints" \
  "$(cksum < "$FIXTURES/expected.json")" "$(cksum < "$TMP/project/.widgettino/tokens.json")"
touch -t 202601010000 "$TMP/project/.widgettino/tokens.json"
assert_eq "--write skips a file that already holds the tokens" \
  "$(printf 'skipped\t%s\tunchanged' "$TMP/project/.widgettino/tokens.json")" \
  "$("$SCRIPT" "$DESIGN" --write "$TMP/project/.widgettino/tokens.json")"
assert_eq "--write leaves an unchanged file untouched" "202601010000" \
  "$(date -r "$TMP/project/.widgettino/tokens.json" +%Y%m%d%H%M)"
printf '{}\n' > "$TMP/project/.widgettino/tokens.json"
assert_eq "--write replaces a file that holds other tokens" \
  "$(printf 'wrote\t%s' "$TMP/project/.widgettino/tokens.json")" \
  "$("$SCRIPT" "$DESIGN" --write "$TMP/project/.widgettino/tokens.json")"
assert_eq "--write replaces it with the tokens" \
  "$(cksum < "$FIXTURES/expected.json")" "$(cksum < "$TMP/project/.widgettino/tokens.json")"

# --hash and --hash-file print one hash for a design file and the tokens.json written from it.
HASH="$("$SCRIPT" "$DESIGN" --hash)"
assert_eq "--hash prints a SHA-256 hex digest" "1" "$(printf '%s\n' "$HASH" | grep -cE '^[0-9a-f]{64}$')"
assert_eq "--hash-file prints the same hash for the tokens.json of the design" \
  "$HASH" "$("$SCRIPT" --hash-file "$FIXTURES/expected.json")"
assert_eq "--hash does not depend on the order of variables and nodes" "$HASH" "$("$SCRIPT" "$TMP/reordered.pen" --hash)"
python3 -I -c 'import json, sys; json.dump(json.load(open(sys.argv[1])), open(sys.argv[2], "w"), separators=(",", ":"), sort_keys=True)' \
  "$FIXTURES/expected.json" "$TMP/minified.json"
assert_eq "--hash-file does not depend on the file's formatting" "$HASH" "$("$SCRIPT" --hash-file "$TMP/minified.json")"
variant float-number 'd["variables"]["--space-xs"]["value"] = float(d["variables"]["--space-xs"]["value"])'
assert_eq "a whole number hashes alike with and without a fraction" "$HASH" "$("$SCRIPT" "$TMP/float-number.pen" --hash)"
variant other-color 'd["variables"]["--card"]["value"][0]["value"] = "#FAFAF7"'
if [ "$HASH" = "$("$SCRIPT" "$TMP/other-color.pen" --hash)" ]; then
  fail "another color gives another hash"
else
  pass "another color gives another hash"
fi
printf '[1, 2]\n' > "$TMP/list.json"
assert_status "--hash-file exits 1 for a file that holds no JSON object" 1 "$SCRIPT" --hash-file "$TMP/list.json"
variant no-modes-for-hash 'd["themes"] = {}'
assert_status "--hash exits 1 for a design without tokens" 1 "$SCRIPT" "$TMP/no-modes-for-hash.pen" --hash
assert_status "exits 2 for --hash-file without a path" 2 "$SCRIPT" --hash-file
assert_status "exits 2 for --hash-file with a design file too" 2 "$SCRIPT" "$DESIGN" --hash-file "$FIXTURES/expected.json"
assert_status "exits 2 for --hash with --write" 2 "$SCRIPT" "$DESIGN" --hash --write "$TMP/out.json"
assert_status "exits 2 for --hash-file with a missing file" 2 "$SCRIPT" --hash-file "$TMP/missing.json"

variant no-body-font 'del d["variables"]["--font-secondary"]'
assert_finding "the body font variable is required" "$TMP/no-body-font.pen" \
  'pen-tokens.py: no string variable --font-secondary'
variant numeric-font 'd["variables"]["--font-primary"] = {"type": "number", "value": 4}'
assert_finding "the heading font variable is a string" "$TMP/numeric-font.pen" \
  'pen-tokens.py: no string variable --font-primary'
variant no-modes 'd["themes"] = {}'
assert_finding "colors need the mode axis" "$TMP/no-modes.pen" \
  'pen-tokens.py: no "mode" theme axis'
variant alias-loop 'd["variables"]["--primary"]["value"] = "$--accent"'
assert_finding "an alias loop fails" "$TMP/alias-loop.pen" \
  'pen-tokens.py: variable --accent refers to itself through --primary'
variant missing-alias 'd["variables"]["--accent"]["value"] = "$--brand"'
assert_finding "an alias to a missing variable fails" "$TMP/missing-alias.pen" \
  'pen-tokens.py: variable --accent refers to --brand, which does not exist'
variant bad-color 'd["variables"]["--card"]["value"][0]["value"] = "white"'
assert_finding "a color is hex" "$TMP/bad-color.pen" \
  'pen-tokens.py: variable --card has "white" in mode light, which is not a #RGB, #RRGGBB or #RRGGBBAA color'
variant bad-weight 'd["children"][0]["children"][0]["fontWeight"] = "heavy-ish"'
assert_finding "a weight is a number or a CSS weight name" "$TMP/bad-weight.pen" \
  'pen-tokens.py: node btn02 has the font weight "heavy-ish"'

printf '{"version": "2.21", "children": [' > "$TMP/broken.pen"
assert_status "exits 1 for a file that is not JSON" 1 "$SCRIPT" "$TMP/broken.pen"
assert_status "exits 2 without a file" 2 "$SCRIPT"
assert_status "exits 2 for a missing file" 2 "$SCRIPT" "$TMP/missing.pen"
assert_status "exits 2 for --write without a path" 2 "$SCRIPT" "$DESIGN" --write
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" "$DESIGN" --pretty
assert_status "exits 2 for two files" 2 "$SCRIPT" "$DESIGN" "$DESIGN"

finish
