#!/usr/bin/env bash
# Tests for scripts/render-animation.py: its arguments, the harness it writes and how it
# runs Flutter there. A stub stands in for fvm, so no test renders a frame; the Flutter
# run itself is covered by the command's runs on the demo app.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/render-animation.py"
FIXTURES="$ROOT/scripts/tests/fixtures/render-animation"
HARNESS=".dart_tool/widgettino/animation"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

link_tools "$TMP/sys" bash basename python3 env mkdir
# The stub logs each call as `<folder> <TAB> <arguments>`. `pub get` writes what the real
# one leaves behind, and `test` answers every job of jobs.json with an empty image of the
# size the harness would render, and a warning for a file named warn.
stub "$TMP/fvm" fvm 'printf "%s\t%s\n" "$PWD" "$*" >> "$RENDER_LOG"
case "$2" in
  pub)
    [ -z "${FAIL_PUB:-}" ] || { echo "Got socket error trying to find package lottie at https://pub.dev."; exit 69; }
    mkdir -p .dart_tool
    printf "{}\n" > .dart_tool/package_config.json
    printf "packages:\n  lottie:\n    dependency: \"direct main\"\n    description:\n      name: lottie\n    source: hosted\n    version: \"3.8.2\"\n" > pubspec.lock ;;
  test)
    [ -z "${FAIL_TEST:-}" ] || { echo "00:01 +0 -1: Some tests failed."; exit 1; }
    python3 -I -c "
import json, os
results = []
for job in json.load(open(\"jobs.json\")):
    count = len(job[\"frames\"])
    os.makedirs(os.path.dirname(job[\"out\"]), exist_ok=True)
    open(job[\"out\"], \"wb\").close()
    results.append({\"out\": job[\"out\"], \"width\": int((job[\"size\"] * count + 8 * (count - 1)) * job[\"pixelRatio\"]),
                    \"height\": int(job[\"size\"] * job[\"pixelRatio\"]),
                    \"warnings\": [\"Animation contains merge paths.\"] if \"warn\" in job[\"file\"] else []})
json.dump(results, open(\"results.json\", \"w\"))
" ;;
esac'
export RENDER_LOG="$TMP/log"

# project <name>: copies the fixture project to $TMP/<name> and prints its path.
project() {
  cp -R "$FIXTURES/project" "$TMP/$1"
  printf '%s\n' "$TMP/$1"
}

# run <dir> [args...]: runs the script in the project with the stubbed fvm only.
run() {
  local dir="$1"
  shift
  (cd "$dir" && PATH="$TMP/fvm:$TMP/sys" "$SCRIPT" "$@" 2>&1)
}

# calls: the Flutter calls logged since the last call of this function.
calls() {
  cat "$RENDER_LOG" 2>/dev/null
  : > "$RENDER_LOG"
}

# jobs <dir> <python expression over jobs>: a value from the harness's jobs.json.
jobs() {
  python3 -I -c 'import json, sys; jobs = json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$1/$HARNESS/jobs.json" "$2"
}

CUP="assets/animations/cup.json"

# --prepare
dir="$(project prepare)"
assert_eq "--prepare reports the harness and the lottie version" \
  "$(printf 'ready\t%s\tlottie 3.8.2' "$HARNESS")" "$(run "$dir" --prepare)"
assert_eq "--prepare fetches the packages in the harness, through fvm" \
  "$(printf '%s\tflutter pub get' "$dir/$HARNESS")" "$(calls)"
assert_eq "the harness is a package with the lottie package and a render test" \
  "$(printf '%s\n' .fvmrc analysis_options.yaml pubspec.lock pubspec.yaml test/render_test.dart)" \
  "$(cd "$dir/$HARNESS" && find . -type f -not -path './.dart_tool/*' | sed 's|^\./||' | sort)"
assert_eq "the harness depends on lottie" "  lottie: ^3.0.0" "$(grep 'lottie:' "$dir/$HARNESS/pubspec.yaml")"
assert_eq "the harness takes the project's Flutter pin" "$(cat "$FIXTURES/project/.fvmrc")" "$(cat "$dir/$HARNESS/.fvmrc")"
assert_eq "the render test reads the jobs and loads the animation with the lottie package" "2" \
  "$(grep -c -e "File('jobs.json')" -e 'LottieComposition.fromBytes(bytes)' "$dir/$HARNESS/test/render_test.dart")"
assert_eq "leaves the project's own files as they were" "" \
  "$(diff -r -x .dart_tool "$FIXTURES/project" "$dir")"

rm "$dir/.fvmrc"
run "$dir" --prepare >/dev/null
assert_eq "a project without a Flutter pin leaves none in the harness" "" "$(ls "$dir/$HARNESS/.fvmrc" 2>/dev/null)"

# Sheets and the still.
dir="$(project render)"
: > "$RENDER_LOG"
assert_eq "renders sheets and a still in one run and reports each" "$(printf '%s\n' \
  "$(printf 'sheet\tout/light.png\t1232x400\t0,90,179')" \
  "$(printf 'sheet\tout/dark.png\t816x400\t0,45')" \
  "$(printf 'still\tdesign/animations/cup.png\t800x800')")" \
  "$(run "$dir" --sheet "$CUP" light out/light.png --sheet assets/animations/cup_dark.json dark out/dark.png 0,45 --still "$CUP" design/animations/cup.png)"
assert_eq "an unprepared harness fetches its packages first, then one Flutter run renders everything" "$(printf '%s\n' \
  "$(printf '%s\tflutter pub get' "$dir/$HARNESS")" \
  "$(printf '%s\tflutter test test/render_test.dart' "$dir/$HARNESS")")" "$(calls)"
assert_eq "a sheet shows frame 0, the midpoint and the last frame at display size on the mode's background" \
  "$dir/$CUP|$dir/out/light.png|[0, 90, 179]|200|2|#F4ECE1" \
  "$(jobs "$dir" '"|".join(str(jobs[0][k]) for k in ("file", "out", "frames", "size", "pixelRatio", "background"))')"
assert_eq "a sheet takes the frames it is given and the dark background" "[0, 45]|#1A130E" \
  "$(jobs "$dir" '"|".join(str(jobs[1][k]) for k in ("frames", "background"))')"
assert_eq "the still is frame 0 at 400 logical pixels and pixel ratio 2, without a background" \
  "$dir/design/animations/cup.png|[0]|400|2|None" \
  "$(jobs "$dir" '"|".join(str(jobs[2][k]) for k in ("out", "frames", "size", "pixelRatio", "background"))')"

assert_eq "a color stands for the background" "#FFFFFF" \
  "$(run "$dir" --sheet "$CUP" '#ffffff' out/white.png >/dev/null; jobs "$dir" 'jobs[0]["background"]')"
assert_eq "a prepared harness renders without fetching again" \
  "$(printf '%s\tflutter test test/render_test.dart' "$dir/$HARNESS")" "$(calls)"

printf '%s\n' '{"ip":0,"op":2,"layers":[]}' > "$dir/assets/animations/two.json"
assert_eq "an animation of two frames shows both once" "$(printf 'sheet\tout/two.png\t816x400\t0,1')" \
  "$(run "$dir" --sheet assets/animations/two.json light out/two.png)"

cp "$dir/$CUP" "$dir/assets/animations/warn.json"
assert_eq "reports each warning of the lottie package once" "$(printf '%s\n' \
  "$(printf 'sheet\tout/a.png\t1232x400\t0,90,179')" \
  "$(printf 'still\tout/b.png\t800x800')" \
  "$(printf 'warning\tassets/animations/warn.json\tAnimation contains merge paths.')")" \
  "$(run "$dir" --sheet assets/animations/warn.json light out/a.png --still assets/animations/warn.json out/b.png)"

assert_eq "--harness names another folder" "$(printf 'still\tout/c.png\t800x800')" \
  "$(run "$dir" --harness "$TMP/elsewhere" --still "$CUP" out/c.png)"
assert_eq "the other folder holds the harness" "pubspec.yaml" "$(cd "$TMP/elsewhere" && ls pubspec.yaml)"
assert_eq "--tokens names another tokens file" "#1A130E" \
  "$(cp "$dir/.widgettino/tokens.json" "$TMP/tokens.json"; rm "$dir/.widgettino/tokens.json"
     run "$dir" --tokens "$TMP/tokens.json" --sheet "$CUP" dark out/d.png >/dev/null; jobs "$dir" 'jobs[0]["background"]')"
cp "$TMP/tokens.json" "$dir/.widgettino/tokens.json"

# Failures.
dir="$(project failures)"
assert_status "exits 3 when the packages cannot be fetched" 3 env FAIL_PUB=1 PATH="$TMP/fvm:$TMP/sys" "$SCRIPT" --harness "$dir/$HARNESS" --prepare
assert_eq "shows the end of Flutter's output and names the fix" "$(printf '%s\n' \
  'Got socket error trying to find package lottie at https://pub.dev.' \
  "render-animation.py: flutter pub get failed in $HARNESS, so the lottie package could not be fetched. Check the network connection and that \`flutter pub get\` works in this project, then run this again.")" \
  "$(FAIL_PUB=1 run "$dir" --prepare)"
assert_status "exits 3 when a render cannot fetch the packages either" 3 \
  env FAIL_PUB=1 PATH="$TMP/fvm:$TMP/sys" "$SCRIPT" --harness "$dir/$HARNESS" --still "$dir/$CUP" "$TMP/none.png"

assert_status "exits 3 when Flutter is missing" 3 env PATH="$TMP/sys" "$SCRIPT" --harness "$dir/$HARNESS" --prepare
assert_eq "names the fix when Flutter is missing" "$(printf '%s\n' \
  'flutter.sh: .fvmrc pins the Flutter version, but fvm is not installed. Install it: https://fvm.app/documentation/getting-started/installation' \
  'render-animation.py: Flutter is not available. Install it as the message above says, then run this again.')" \
  "$(cd "$dir" && PATH="$TMP/sys" "$SCRIPT" --prepare 2>&1)"

run "$dir" --prepare >/dev/null
assert_status "exits 1 when the render fails" 1 env FAIL_TEST=1 PATH="$TMP/fvm:$TMP/sys" "$SCRIPT" --harness "$dir/$HARNESS" --still "$dir/$CUP" "$TMP/none.png"
assert_eq "shows the end of Flutter's output when the render fails" "$(printf '%s\n' \
  '00:01 +0 -1: Some tests failed.' \
  "render-animation.py: the render failed in $HARNESS; the end of Flutter's output is above")" \
  "$(FAIL_TEST=1 run "$dir" --still "$CUP" out/none.png)"

assert_status "exits 1 for a frame outside the animation" 1 run "$dir" --sheet "$CUP" light out/x.png 0,180
assert_eq "names the frame outside the animation" \
  "render-animation.py: $CUP has frames 0 to 179; frame 180 is outside it" "$(run "$dir" --sheet "$CUP" light out/x.png 0,180)"
printf '{"v": ' > "$dir/assets/animations/broken.json"
assert_status "exits 1 for a file that is not JSON" 1 run "$dir" --still assets/animations/broken.json out/x.png
printf '{}\n' > "$dir/.widgettino/tokens.json"
assert_status "exits 1 when the tokens have no background for the mode" 1 run "$dir" --sheet "$CUP" dark out/x.png
: > "$RENDER_LOG"
assert_status "exits 2 for a missing animation" 2 run "$dir" --still assets/animations/none.json out/x.png
assert_status "exits 2 for a background that is neither a mode nor a color" 2 run "$dir" --sheet "$CUP" sepia out/x.png
assert_status "exits 2 for frames that are not numbers" 2 run "$dir" --sheet "$CUP" light out/x.png 0,mid
assert_status "exits 2 for a sheet without an output" 2 run "$dir" --sheet "$CUP" light
assert_status "exits 2 for --prepare with something to render" 2 run "$dir" --prepare --still "$CUP" out/x.png
assert_status "exits 2 without arguments" 2 run "$dir"
assert_status "exits 2 for an unknown option" 2 run "$dir" --gif "$CUP" out/x.gif
assert_eq "a refused call runs no Flutter" "" "$(calls)"

finish
