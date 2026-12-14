#!/usr/bin/env bash
# Tests for scripts/check-animation.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/check-animation.py"
FIXTURES="$ROOT/scripts/tests/fixtures/check-animation"
LOOP="$FIXTURES/loop.json"
TOKENS="$FIXTURES/tokens.json"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# variant <name> <python>: writes loop.json to $TMP/<name>.json after running the Python
# statements on it as `d`, with layer(<name>) returning the layer of that name and
# item(<layer>, <name>) the shape of that name in the layer's group.
variant() {
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
def layer(name):
    return [l for l in d["layers"] if l["nm"] == name][0]
def item(layer_name, name):
    return [i for i in layer(layer_name)["shapes"][0]["it"] if i.get("nm") == name][0]
exec(sys.argv[3])
json.dump(d, open(sys.argv[2], "w"))
' "$LOOP" "$TMP/$1.json" "$2"
}

# tokens <name> <python>: writes tokens.json to $TMP/<name>.json after running the Python
# statements on it as `t`.
tokens() {
  python3 -I -c '
import json, sys
t = json.load(open(sys.argv[1]))
exec(sys.argv[3])
json.dump(t, open(sys.argv[2], "w"))
' "$TOKENS" "$TMP/$1.json" "$2"
}

# assert_finding <description> <finding> <file> [arguments]: the script exits 1 and prints
# the finding. Without arguments it checks a loop against the fixture tokens in light mode.
assert_finding() {
  local description="$1" finding="$2" output status
  shift 2
  [ $# -gt 1 ] || set -- "$1" --play loop
  output="$("$SCRIPT" --tokens "$TOKENS" "$@" 2>&1)"
  status=$?
  assert_eq "$description: exits 1" "exit 1" "exit $status"
  if printf '%s\n' "$output" | grep -qxF -- "$finding"; then
    pass "$description: reports it"
  else
    fail "$description: reports it"
    printf '    expected the line: %s\n    got:\n%s\n' "$finding" "$(printf '%s\n' "$output" | sed 's/^/      /')"
  fi
}

LOOP_VALID='valid: 3 layers, 180 frames at 60 fps (3 s, loop), colors: accent, border, foreground, primary, secondary'

assert_eq "a loop that follows the rules is valid" "$LOOP_VALID" "$("$SCRIPT" "$LOOP" --play loop --tokens "$TOKENS")"
assert_status "exits 0 for a valid animation" 0 "$SCRIPT" "$LOOP" --play loop --tokens "$TOKENS"
assert_eq "the animation an agent drew in the spike is valid" \
  'valid: 11 layers, 240 frames at 60 fps (4 s, loop), colors: accent, border, card, foreground, primary, secondary' \
  "$("$SCRIPT" "$FIXTURES/kettle.json" --play loop --tokens "$TOKENS")"
mkdir -p "$TMP/project/.widgettino"
cp "$TOKENS" "$TMP/project/.widgettino/tokens.json"
assert_eq "reads .widgettino/tokens.json by default" "$LOOP_VALID" "$(cd "$TMP/project" && "$SCRIPT" "$LOOP" --play loop)"

# An animation that plays once: the loop at half its length.
variant once '
def halve(value):
    if isinstance(value, dict):
        if "t" in value:
            value["t"] //= 2
        for inner in value.values():
            halve(inner)
    elif isinstance(value, list):
        for inner in value:
            halve(inner)
halve(d["layers"])
d["op"] = 90
for l in d["layers"]:
    l["op"] = 90
'
assert_eq "an animation that plays once in 1.5 seconds is valid" \
  'valid: 3 layers, 90 frames at 60 fps (1.5 s, once), colors: accent, border, foreground, primary, secondary' \
  "$("$SCRIPT" "$TMP/once.json" --play once --tokens "$TOKENS")"
assert_finding "an animation that plays once lasts at most two seconds" \
  'an animation that plays once lasts at most 2 seconds; this one lasts 3 (180 frames)' "$LOOP" --play once
assert_finding "a loop lasts at least three seconds" \
  'a loop lasts 3 to 4 seconds; this one lasts 1.5 (90 frames)' "$TMP/once.json"

# The composition.
variant size 'd["w"] = 512'
assert_finding "a wrong size" 'the composition is 512x400, not 400x400' "$TMP/size.json"
variant rate 'd["fr"] = 30'
assert_finding "a wrong frame rate" 'the frame rate is 30, not 60' "$TMP/rate.json"
variant start 'd["ip"] = 10'
assert_finding "a composition that does not start at frame 0" 'the composition starts at frame 10, not 0' "$TMP/start.json"
variant three-d 'd["ddd"] = 1'
assert_finding "a 3D composition" 'the composition is 3D' "$TMP/three-d.json"
variant image '
d["assets"] = [{"id": "image_0", "w": 100, "h": 100, "p": "cup.png"}]
d["layers"].append({"ind": 4, "ty": 2, "nm": "Photo", "refId": "image_0", "ks": {}, "ip": 0, "op": 180})
'
assert_finding "an image asset" '1 assets; images and precompositions are not allowed' "$TMP/image.json"
assert_finding "an image layer" 'layer "Photo": an image; only shape layers are allowed' "$TMP/image.json"
variant text '
d["fonts"] = {"list": [{"fName": "Inter", "fFamily": "Inter"}]}
d["layers"].append({"ind": 4, "ty": 5, "nm": "Title", "ks": {}, "ip": 0, "op": 180})
'
assert_finding "a text layer" 'layer "Title": a text layer; only shape layers are allowed' "$TMP/text.json"
assert_finding "fonts" 'fonts are not allowed; the animation holds no text' "$TMP/text.json"
variant slots '
d["slots"] = {"accent": {"p": {"a": 0, "k": [1, 0, 0]}}}
item("Cup", "Fill")["c"]["sid"] = "accent"
'
assert_finding "slots" 'slots are not allowed; write literal values' "$TMP/slots.json"
assert_finding "a slot reference" \
  'layer "Cup" / group "Body" / fill "Fill": a slot reference (sid); write the literal value' "$TMP/slots.json"
variant expression 'layer("Steam")["ks"]["o"]["x"] = "var $bm_rt; $bm_rt = wiggle(2, 10);"'
assert_finding "an expression" 'layer "Steam" / transform / o: an expression; not allowed' "$TMP/expression.json"

# The layers.
variant effect 'layer("Cup")["ef"] = [{"ty": 29, "nm": "Gaussian Blur"}]'
assert_finding "an effect" 'layer "Cup": effects; not allowed' "$TMP/effect.json"
variant mask 'layer("Cup")["hasMask"] = True; layer("Cup")["masksProperties"] = [{"mode": "a"}]'
assert_finding "a mask" 'layer "Cup": masks; not allowed' "$TMP/mask.json"
variant matte 'layer("Cup")["tt"] = 1'
assert_finding "a track matte" 'layer "Cup": a track matte; not allowed' "$TMP/matte.json"
variant blend 'layer("Sun")["bm"] = 1'
assert_finding "a blend mode" 'layer "Sun": a blend mode; not allowed' "$TMP/blend.json"
variant null 'layer("Sun")["ty"] = 3'
assert_finding "a null layer" 'layer "Sun": a null layer; only shape layers are allowed' "$TMP/null.json"
variant entrance 'layer("Steam")["ip"] = 30'
assert_finding "a layer that enters after frame 0" \
  'layer "Steam": plays frames 30 to 180, not the whole composition (0 to 180); hide it with opacity instead' "$TMP/entrance.json"
variant parent 'layer("Steam")["parent"] = 9'
assert_finding "a parent that is no layer" 'layer "Steam": its parent 9 is no other layer of the file' "$TMP/parent.json"
variant unnamed '
fill = item("Sun", "Fill")
del fill["nm"]
fill["c"]["k"][1]["s"] = [0.5, 0.5, 0.5, 1]
cup = layer("Cup")
del cup["nm"]
cup["ef"] = [{"ty": 29}]
'
assert_finding "a layer without a name is known by its position" 'layer 2: effects; not allowed' "$TMP/unnamed.json"
assert_finding "a shape without a name is known by its position" \
  'layer "Sun" / group "Disc" / fill 2: color #808080 is no light color token' "$TMP/unnamed.json"

# The shapes.
variant gradient 'item("Cup", "Fill").update({"ty": "gf", "nm": "Gradient"})'
assert_finding "a gradient fill" \
  'layer "Cup" / group "Body" / shape "Gradient": a gradient fill; use paths, rectangles, ellipses, fills, strokes and trim paths' \
  "$TMP/gradient.json"
variant background 'item("Cup", "Rect")["s"]["k"] = [400, 400]'
assert_finding "a rectangle that fills the composition" \
  'layer "Cup" / group "Body" / rectangle "Rect": a rectangle as large as the composition; the background stays transparent' \
  "$TMP/background.json"

# The colors.
variant no-token 'item("Cup", "Fill")["c"]["k"] = [0.5, 0.5, 0.5, 1]'
assert_finding "a color that is no token" \
  'layer "Cup" / group "Body" / fill "Fill": color #808080 is no light color token' "$TMP/no-token.json"
variant bytes 'item("Cup", "Outline")["c"]["k"] = [43, 29, 20]'
assert_finding "a color written as bytes" \
  'layer "Cup" / group "Body" / stroke "Outline": color [43, 29, 20] is not written as floats from 0 to 1' "$TMP/bytes.json"
variant keyframe-color 'item("Sun", "Fill")["c"]["k"][1]["s"] = [0.1, 0.2, 0.3, 1]'
assert_finding "a keyframe of an animated color that is no token" \
  'layer "Sun" / group "Disc" / fill "Fill": color #1A334C is no light color token' "$TMP/keyframe-color.json"
assert_finding "the light file has no dark colors" \
  'layer "Cup" / group "Body" / fill "Fill": color #6B4226 is no dark color token' "$LOOP" --play loop --mode dark
variant opacity 'item("Cup", "Fill")["o"] = {"a": 0, "k": 40}; item("Cup", "Fill")["c"]["k"][3] = 0.5'
assert_eq "opacity may vary" "$LOOP_VALID" "$("$SCRIPT" "$TMP/opacity.json" --play loop --tokens "$TOKENS")"

# Two tokens with one light value and two dark values: the fill names its token.
tokens shared 't["colors"]["light"]["card"] = t["colors"]["light"]["primary"]'
assert_finding "a color that two tokens share, which differ in dark mode" \
  'layer "Cup" / group "Body" / fill "Fill": color #6B4226 is the light value of card and primary, which differ in dark mode; name it after its token ("nm": "card")' \
  "$LOOP" --play loop --tokens "$TMP/shared.json"
variant named 'item("Cup", "Fill")["nm"] = "card"'
assert_eq "a fill named after its token says which of the two it is" \
  'valid: 3 layers, 180 frames at 60 fps (3 s, loop), colors: accent, border, card, foreground, secondary' \
  "$("$SCRIPT" "$TMP/named.json" --play loop --tokens "$TMP/shared.json")"
tokens same 't["colors"]["light"]["card"] = t["colors"]["light"]["primary"]; t["colors"]["dark"]["card"] = t["colors"]["dark"]["primary"]'
assert_eq "two tokens with the same value in both modes need no name" \
  'valid: 3 layers, 180 frames at 60 fps (3 s, loop), colors: accent, border, card, foreground, secondary' \
  "$("$SCRIPT" "$LOOP" --play loop --tokens "$TMP/same.json")"

# Frame 0 is the still.
variant drift 'layer("Cup")["ks"]["p"]["k"][-1]["s"] = [200, 230, 0]'
assert_finding "a property that ends on another value than it starts with" \
  'layer "Cup" / transform / p: ends on [200, 230, 0] at frame 180 but starts with [200, 240, 0]; frame 0 is the still, so it ends where it starts' \
  "$TMP/drift.json"
variant half-turn 'layer("Sun")["ks"]["r"]["k"][-1]["s"] = [180]'
assert_finding "a rotation that ends half a turn away" \
  'layer "Sun" / transform / r: ends on [180] at frame 180 but starts with [0]; frame 0 is the still, so it ends where it starts' \
  "$TMP/half-turn.json"
variant trim 'item("Steam", "Trim")["e"]["k"][-1]["s"] = [50]'
assert_finding "a trim path that ends on another value" \
  'layer "Steam" / group "Wisp" / trim path "Trim" / e: ends on [50] at frame 180 but starts with [0]; frame 0 is the still, so it ends where it starts' \
  "$TMP/trim.json"
variant color-drift 'item("Sun", "Fill")["c"]["k"][-1]["s"] = item("Sun", "Fill")["c"]["k"][1]["s"]'
assert_finding "a color that ends on another value" \
  'layer "Sun" / group "Disc" / fill "Fill" / color: ends on [0.9373, 0.8627, 0.7686, 1] at frame 180 but starts with [0.8784, 0.6431, 0.3451, 1]; frame 0 is the still, so it ends where it starts' \
  "$TMP/color-drift.json"
variant legacy '
keys = layer("Cup")["ks"]["p"]["k"]
keys[0]["e"] = keys[1]["s"]
keys[1]["e"] = keys[2]["s"]
del keys[2]["s"]
'
assert_eq "a last keyframe that takes its value from the one before, as older exporters write it" "$LOOP_VALID" \
  "$("$SCRIPT" "$TMP/legacy.json" --play loop --tokens "$TOKENS")"
variant split '
p = layer("Cup")["ks"]["p"]
layer("Cup")["ks"]["p"] = {"s": True, "x": {"a": 0, "k": 200},
                           "y": {"a": 1, "k": [{"t": 0, "s": [240]}, {"t": 90, "s": [232]}, {"t": 180, "s": [236]}]}}
'
assert_finding "a split position" \
  'layer "Cup" / transform / p / y: ends on [236] at frame 180 but starts with [240]; frame 0 is the still, so it ends where it starts' \
  "$TMP/split.json"
variant late 'layer("Cup")["ks"]["p"]["k"][-1]["t"] = 200'
assert_finding "a keyframe after the last frame" \
  'layer "Cup" / transform / p: keyframes from frame 0 to 200, outside the composition (0 to 180)' "$TMP/late.json"
variant order 'layer("Cup")["ks"]["p"]["k"][1]["t"] = 180'
assert_finding "keyframes out of order" 'layer "Cup" / transform / p: keyframes are not in ascending order' "$TMP/order.json"

# The file and the arguments.
printf '{"v": "5.7.4", "layers": [' > "$TMP/broken.json"
assert_status "exits 1 for a file that is not JSON" 1 "$SCRIPT" "$TMP/broken.json" --play loop --tokens "$TOKENS"
assert_eq "says that the file is not JSON" "check-animation.py: $TMP/broken.json is not JSON" \
  "$("$SCRIPT" "$TMP/broken.json" --play loop --tokens "$TOKENS" | sed 's/ is not JSON: .*/ is not JSON/')"
printf '{"colors": []}\n' > "$TMP/empty.json"
assert_finding "a file without layers" 'the file is not a Lottie animation with layers' "$TMP/empty.json"
assert_finding "tokens without colors" "check-animation.py: $TMP/empty.json has no colors" "$LOOP" --play loop --tokens "$TMP/empty.json"
assert_finding "a mode the tokens lack" "check-animation.py: $TOKENS has no sepia colors" "$LOOP" --play loop --mode sepia
assert_status "exits 2 without a file" 2 "$SCRIPT" --play loop --tokens "$TOKENS"
assert_status "exits 2 without --play" 2 "$SCRIPT" "$LOOP" --tokens "$TOKENS"
assert_status "exits 2 for another way to play" 2 "$SCRIPT" "$LOOP" --play twice --tokens "$TOKENS"
assert_status "exits 2 for a missing file" 2 "$SCRIPT" "$TMP/missing.json" --play loop --tokens "$TOKENS"
assert_status "exits 2 for missing tokens" 2 "$SCRIPT" "$LOOP" --play loop --tokens "$TMP/missing.json"
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" "$LOOP" --play loop --tokens "$TOKENS" --fix
assert_status "exits 2 for two files" 2 "$SCRIPT" "$LOOP" "$LOOP" --play loop --tokens "$TOKENS"

finish
