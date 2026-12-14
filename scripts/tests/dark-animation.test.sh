#!/usr/bin/env bash
# Tests for scripts/dark-animation.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/dark-animation.py"
CHECK="$ROOT/scripts/check-animation.py"
FIXTURES="$ROOT/scripts/tests/fixtures/dark-animation"
LIGHT="$FIXTURES/light.json"
TOKENS="$FIXTURES/tokens.json"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# edit <fixture> <name> <python>: writes the fixture to $TMP/<name>.json after running the
# Python statements on it as `d`.
edit() {
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
exec(sys.argv[3])
json.dump(d, open(sys.argv[2], "w"))
' "$FIXTURES/$1.json" "$TMP/$2.json" "$3"
}

# assert_finding <description> <finding> <light> [arguments]: the script exits 1, prints the
# finding and writes no dark file.
assert_finding() {
  local description="$1" finding="$2" output status
  shift 2
  rm -f "$TMP/none.json"
  output="$("$SCRIPT" "$1" "$TMP/none.json" --tokens "$TOKENS" "${@:2}" 2>&1)"
  status=$?
  assert_eq "$description: exits 1" "exit 1" "exit $status"
  if printf '%s\n' "$output" | grep -qxF -- "$finding"; then
    pass "$description: reports it"
  else
    fail "$description: reports it"
    printf '    expected the line: %s\n    got:\n%s\n' "$finding" "$(printf '%s\n' "$output" | sed 's/^/      /')"
  fi
  assert_eq "$description: writes no dark file" "" "$(ls "$TMP/none.json" 2>/dev/null)"
}

DARK="$TMP/assets/animations/bean_dark.json"
cp "$LIGHT" "$TMP/bean.json"
assert_eq "writes the dark file, creating its folder" "$(printf 'wrote\t%s' "$DARK")" \
  "$("$SCRIPT" "$TMP/bean.json" "$DARK" --tokens "$TOKENS")"
assert_eq "every color is the dark value of its token, and the rest is the light file" \
  "$(cksum < "$FIXTURES/expected-dark.json")" "$(cksum < "$DARK")"
assert_eq "the dark file passes the check in dark mode" \
  'valid: 1 layers, 180 frames at 60 fps (3 s, loop), colors: accent, foreground, primary, secondary' \
  "$("$CHECK" "$DARK" --play loop --tokens "$TOKENS" --mode dark)"
assert_eq "leaves the light file as it was" "$(cksum < "$LIGHT")" "$(cksum < "$TMP/bean.json")"

touch -t 202601010000 "$DARK"
assert_eq "a second run changes nothing" "$(printf 'skipped\t%s\tunchanged' "$DARK")" \
  "$("$SCRIPT" "$LIGHT" "$DARK" --tokens "$TOKENS")"
assert_eq "a second run leaves the file untouched" "202601010000" "$(date -r "$DARK" +%Y%m%d%H%M)"

python3 -I -c 'import json, sys; json.dump(json.load(open(sys.argv[1])), open(sys.argv[2], "w"), separators=(",", ":"))' \
  "$LIGHT" "$TMP/minified.json"
"$SCRIPT" "$TMP/minified.json" "$TMP/minified-dark.json" --tokens "$TOKENS" >/dev/null
assert_eq "the light file's formatting does not change the dark file" \
  "$(cksum < "$FIXTURES/expected-dark.json")" "$(cksum < "$TMP/minified-dark.json")"

printf '{}\n' > "$TMP/stale.json"
assert_eq "replaces a dark file that holds something else" "$(printf 'wrote\t%s' "$TMP/stale.json")" \
  "$("$SCRIPT" "$LIGHT" "$TMP/stale.json" --tokens "$TOKENS")"
assert_eq "replaces it with the dark file" "$(cksum < "$FIXTURES/expected-dark.json")" "$(cksum < "$TMP/stale.json")"

mkdir -p "$TMP/project/.widgettino"
cp "$TOKENS" "$TMP/project/.widgettino/tokens.json"
assert_eq "reads .widgettino/tokens.json by default" "$(printf 'wrote\tdark.json')" \
  "$(cd "$TMP/project" && "$SCRIPT" "$LIGHT" dark.json)"

# Colors the tokens cannot place.
edit light unknown 'd["layers"][0]["shapes"][0]["it"][2]["c"]["k"] = [0.5, 0.5, 0.5, 1]'
assert_finding "an unknown color fails" \
  'layer "Bean" / group "Body" / fill "Fill": color #808080 is no light color token' "$TMP/unknown.json"
edit light unknown-keyframe 'd["layers"][0]["shapes"][1]["it"][1]["c"]["k"][1]["s"] = [1, 0, 0, 1]'
assert_finding "an unknown color in a keyframe fails" \
  'layer "Bean" / group "Glow" / fill "Fill": color #FF0000 is no light color token' "$TMP/unknown-keyframe.json"

edit tokens shared 'd["colors"]["light"]["card"] = d["colors"]["light"]["primary"]'
assert_finding "a color that two tokens share, which differ in dark mode, fails" \
  'layer "Bean" / group "Body" / fill "Fill": color #6B4226 is the light value of card and primary, which differ in dark mode; name it after its token ("nm": "card")' \
  "$LIGHT" --tokens "$TMP/shared.json"
edit light named 'd["layers"][0]["shapes"][0]["it"][2]["nm"] = "card"'
"$SCRIPT" "$TMP/named.json" "$TMP/named-dark.json" --tokens "$TMP/shared.json" >/dev/null
assert_eq "a fill named after its token takes that token's dark value" "[0.149, 0.1098, 0.0824, 1]" \
  "$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["layers"][0]["shapes"][0]["it"][2]["c"]["k"])' "$TMP/named-dark.json")"

edit tokens no-dark 'del d["colors"]["dark"]'
assert_finding "tokens without dark colors fail" "dark-animation.py: $TMP/no-dark.json has no dark colors" \
  "$LIGHT" --tokens "$TMP/no-dark.json"
edit tokens no-dark-token 'del d["colors"]["dark"]["primary"]'
assert_finding "a token without a dark value fails" \
  'layer "Bean" / group "Body" / fill "Fill": the token primary has no dark value' "$LIGHT" --tokens "$TMP/no-dark-token.json"

printf '{"v": "5.7.4", "layers": [' > "$TMP/broken.json"
assert_status "exits 1 for a light file that is not JSON" 1 "$SCRIPT" "$TMP/broken.json" "$TMP/none.json" --tokens "$TOKENS"
assert_status "exits 2 without a dark file" 2 "$SCRIPT" "$LIGHT" --tokens "$TOKENS"
assert_status "exits 2 for a missing light file" 2 "$SCRIPT" "$TMP/missing.json" "$TMP/none.json" --tokens "$TOKENS"
assert_status "exits 2 for missing tokens" 2 "$SCRIPT" "$LIGHT" "$TMP/none.json" --tokens "$TMP/missing.json"
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" "$LIGHT" "$TMP/none.json" --tokens "$TOKENS" --overrides x
assert_status "exits 2 for three files" 2 "$SCRIPT" "$LIGHT" "$TMP/none.json" "$TMP/other.json" --tokens "$TOKENS"

finish
