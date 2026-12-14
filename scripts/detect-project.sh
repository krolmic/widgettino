#!/usr/bin/env bash
# Detects what init records in .widgettino/config.yaml, from project files only:
#
#   key <TAB> value <TAB> source
#
# Usage: scripts/detect-project.sh [project-dir]   (default: the current directory)
#
# Prints these keys in this order; an empty value means nothing was detected:
#   app           `name` in pubspec.yaml
#   architecture  bloc (flutter_bloc) or mvvm_provider (provider) in `dependencies`,
#                 bloc first
#   router        go_router or auto_route in `dependencies`, else navigator when
#                 lib/ uses Navigator or page routes
#   min_sdk       lower bound of environment.flutter in pubspec.yaml, else the
#                 version pinned in .fvmrc
#   design_file   design/<app>.pen when it exists, else the only design/*.pen
#                 (libraries excluded), else design/<app>.pen as a new file
#   config        .widgettino/config.yaml when it exists, so init keeps it
#
# Exits 1 on a Flutteria project or without pubspec.yaml and 2 when the project directory is missing.
set -u
export LC_ALL=C

if [ $# -gt 1 ] || [ ! -d "${1:-.}" ]; then
  printf 'Usage: %s [project-dir]\n' "$(basename "$0")" >&2
  exit 2
fi
"$(dirname "$0")/check-project.sh" "${1:-.}" || exit 1
cd "${1:-.}" || exit 2
if [ ! -f pubspec.yaml ]; then
  printf '%s: no pubspec.yaml in %s. Run Widgettino from the Flutter project root.\n' \
    "$(basename "$0")" "$(pwd)" >&2
  exit 1
fi

# One `name`, `dep` or `flutter` line per finding, tab-separated.
facts="$(awk '
  { sub(/\r$/, "") }
  /^[^ \t#]/ {
    section = $0
    sub(/:.*/, "", section)
    dep_indent = ""
    if (section == "name") {
      value = $0
      sub(/^name:[ \t]*/, "", value)
      sub(/[ \t]+#.*$/, "", value)
      gsub(/^["'\'']|["'\'']$/, "", value)
      print "name\t" value
    }
    next
  }
  section == "dependencies" && /^[ \t]+[A-Za-z0-9_]+[ \t]*:/ {
    match($0, /^[ \t]+/)
    if (dep_indent == "") dep_indent = RLENGTH
    if (RLENGTH != dep_indent) next
    package = $0
    sub(/^[ \t]+/, "", package)
    sub(/[ \t]*:.*$/, "", package)
    print "dep\t" package
  }
  section == "environment" && /^[ \t]+flutter[ \t]*:/ {
    if (match($0, /[0-9]+\.[0-9]+(\.[0-9]+)?/)) print "flutter\t" substr($0, RSTART, RLENGTH)
  }
' pubspec.yaml)"

fact() {
  printf '%s\n' "$facts" | awk -F '\t' -v key="$1" '$1 == key { print $2; exit }'
}

has_dep() {
  printf '%s\n' "$facts" | grep -qx "dep	$1"
}

line() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$3"
}

app="$(fact name)"
line app "$app" 'pubspec.yaml name'

if has_dep flutter_bloc; then
  line architecture bloc 'flutter_bloc in pubspec.yaml dependencies'
elif has_dep provider; then
  line architecture mvvm_provider 'provider in pubspec.yaml dependencies'
else
  line architecture '' 'no flutter_bloc or provider in pubspec.yaml dependencies'
fi

if has_dep go_router; then
  line router go_router 'go_router in pubspec.yaml dependencies'
elif has_dep auto_route; then
  line router auto_route 'auto_route in pubspec.yaml dependencies'
elif [ -d lib ] && grep -rqE --include='*.dart' \
  'Navigator\.|MaterialPageRoute|CupertinoPageRoute|onGenerateRoute|initialRoute' lib; then
  line router navigator 'Navigator routes in lib/'
else
  line router '' 'no go_router or auto_route in pubspec.yaml dependencies, no Navigator routes in lib/'
fi

flutter_bound="$(fact flutter)"
fvm_version=""
if [ -f .fvmrc ]; then
  fvm_version="$(grep -oE '"flutter"[[:space:]]*:[[:space:]]*"[0-9]+\.[0-9]+(\.[0-9]+)?' .fvmrc |
    head -n 1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?$')"
fi
if [ -n "$flutter_bound" ]; then
  line min_sdk "$flutter_bound" 'environment.flutter in pubspec.yaml'
elif [ -n "$fvm_version" ]; then
  line min_sdk "$fvm_version" '.fvmrc'
else
  line min_sdk '' 'no environment.flutter in pubspec.yaml, no version in .fvmrc'
fi

default_design="design/${app:-app}.pen"
others=""
count=0
for pen in design/*.pen; do
  [ -f "$pen" ] || continue
  case "$pen" in *.lib.pen) continue ;; esac
  others="$pen"
  count=$((count + 1))
done
if [ -f "$default_design" ]; then
  line design_file "$default_design" 'exists'
elif [ "$count" -eq 1 ]; then
  line design_file "$others" 'the only .pen file in design/'
else
  line design_file "$default_design" 'new'
fi

if [ -f .widgettino/config.yaml ]; then
  line config .widgettino/config.yaml 'exists'
else
  line config '' 'no .widgettino/config.yaml'
fi
