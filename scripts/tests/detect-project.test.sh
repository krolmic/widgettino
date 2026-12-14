#!/usr/bin/env bash
# Tests for scripts/detect-project.sh.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/detect-project.sh"
FIXTURES="$ROOT/scripts/tests/fixtures/detect-project"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# line <key> <value> <source>: prints one line as detect-project.sh does.
line() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$3"
}

# project <fixture> <name>: copies a fixture project to $TMP/<name> and prints its path.
project() {
  cp -R "$FIXTURES/$1" "$TMP/$2"
  printf '%s\n' "$TMP/$2"
}

assert_eq "detects nothing in a greenfield project" \
  "$(line app habits 'pubspec.yaml name'
    line architecture '' 'no flutter_bloc or provider in pubspec.yaml dependencies'
    line router '' 'no go_router or auto_route in pubspec.yaml dependencies, no Navigator routes in lib/'
    line min_sdk 3.47.6 '.fvmrc'
    line design_file design/habits.pen 'new'
    line config '' 'no .widgettino/config.yaml')" \
  "$("$SCRIPT" "$FIXTURES/greenfield")"

assert_eq "detects flutter_bloc and go_router, preferring bloc over provider" \
  "$(line app bloc_app 'pubspec.yaml name'
    line architecture bloc 'flutter_bloc in pubspec.yaml dependencies'
    line router go_router 'go_router in pubspec.yaml dependencies'
    line min_sdk 3.35.0 'environment.flutter in pubspec.yaml'
    line design_file design/bloc_app.pen 'new'
    line config '' 'no .widgettino/config.yaml')" \
  "$("$SCRIPT" "$FIXTURES/bloc")"

assert_eq "detects provider and a git auto_route, ignoring a channel in .fvmrc" \
  "$(line app provider_app 'pubspec.yaml name'
    line architecture mvvm_provider 'provider in pubspec.yaml dependencies'
    line router auto_route 'auto_route in pubspec.yaml dependencies'
    line min_sdk 3.32.0 'environment.flutter in pubspec.yaml'
    line design_file design/provider_app.pen 'new'
    line config '' 'no .widgettino/config.yaml')" \
  "$("$SCRIPT" "$FIXTURES/provider")"

assert_eq "detects plain Navigator routes in lib/" \
  "$(line router navigator 'Navigator routes in lib/')" \
  "$("$SCRIPT" "$FIXTURES/navigator" | grep '^router	')"

assert_eq "reports no min_sdk without environment.flutter or .fvmrc" \
  "$(line min_sdk '' 'no environment.flutter in pubspec.yaml, no version in .fvmrc')" \
  "$("$SCRIPT" "$FIXTURES/navigator" | grep '^min_sdk	')"

dir="$(project greenfield only-other)"
mkdir "$dir/design"
printf '{"version":"2.21","children":[]}\n' > "$dir/design/mockups.pen"
printf '{"version":"2.21","children":[]}\n' > "$dir/design/shared.lib.pen"
assert_eq "uses the only .pen file in design/, ignoring libraries" \
  "$(line design_file design/mockups.pen 'the only .pen file in design/')" \
  "$("$SCRIPT" "$dir" | grep '^design_file	')"

cp "$dir/design/mockups.pen" "$dir/design/habits.pen"
assert_eq "prefers design/<app>.pen when it exists" \
  "$(line design_file design/habits.pen 'exists')" \
  "$("$SCRIPT" "$dir" | grep '^design_file	')"

rm "$dir/design/habits.pen"
cp "$dir/design/mockups.pen" "$dir/design/sketches.pen"
assert_eq "proposes design/<app>.pen when design/ has several other files" \
  "$(line design_file design/habits.pen 'new')" \
  "$("$SCRIPT" "$dir" | grep '^design_file	')"

mkdir -p "$dir/.widgettino"
printf 'version: 1\n' > "$dir/.widgettino/config.yaml"
assert_eq "reports an existing config" \
  "$(line config .widgettino/config.yaml 'exists')" \
  "$("$SCRIPT" "$dir" | grep '^config	')"

dir="$(project greenfield crlf)"
sed 's/$/'"$(printf '\r')"'/' "$FIXTURES/bloc/pubspec.yaml" > "$dir/pubspec.yaml"
assert_eq "reads pubspec.yaml with CRLF line endings" \
  "$(line architecture bloc 'flutter_bloc in pubspec.yaml dependencies')" \
  "$("$SCRIPT" "$dir" | grep '^architecture	')"

assert_eq "defaults to the current directory" \
  "$("$SCRIPT" "$FIXTURES/greenfield")" \
  "$(cd "$FIXTURES/greenfield" && "$SCRIPT")"

mkdir "$TMP/no-pubspec"
assert_status "exits 1 without pubspec.yaml" 1 "$SCRIPT" "$TMP/no-pubspec"
assert_eq "explains a missing pubspec.yaml" \
  "detect-project.sh: no pubspec.yaml in $TMP/no-pubspec. Run Widgettino from the Flutter project root." \
  "$("$SCRIPT" "$TMP/no-pubspec" 2>&1)"
assert_status "exits 2 when the project directory does not exist" 2 "$SCRIPT" "$TMP/missing"

finish
