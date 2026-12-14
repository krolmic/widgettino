#!/usr/bin/env bash
# Fetches Google Fonts families into a Flutter app's assets, so the app and its golden
# tests draw the families the design uses without the google_fonts package. Each family
# goes into <dest>/<family_snake>/, such as assets/fonts/plus_jakarta_sans/:
#
#   variable family   its variable TTF, saved as <Family>-VariableFont.ttf, and with :italic
#                     its italic one, <Family>-Italic-VariableFont.ttf. Never the static/
#                     instances, which Google Fonts makes at its own axis defaults
#   static family     its TTF per weight and style, such as Lobster-Regular.ttf
#   every family      its license file, such as OFL.txt, with Unix line endings
#
# Usage: scripts/fetch-fonts.sh --dest <dir> <family>:<weights>[:italic] ...
#
# Weights are comma-separated hundreds from 100 to 900, such as Inter:400,600, and each
# family is given once. A family is spelled as Google Fonts spells it; one with characters
# other than letters, digits and spaces is missing without a request. Variable files need
# Flutter 3.41 or later, where FontWeight sets the wght axis.
#
# The script first checks every family and style in the Google Fonts catalog, then takes
# each family's files and license text from fonts.google.com/download/list. It stages
# every file and writes all or nothing, replaces a file only when its content changed,
# and prints one tab-separated line per file, family by family:
#
#   wrote   <TAB> path
#   skipped <TAB> path                   the file already has this content
#   opsz    <TAB> family <TAB> default   after the files of a family whose variable file
#                                        has an opsz axis: the file's own default, which
#                                        the theme pins because pen.dev draws at it
#   height  <TAB> family <TAB> ratio     after them, for a family whose first file states
#                                        its vertical metrics: ascender minus descender
#                                        plus line gap over the units per em, the line
#                                        height pen.dev draws as a multiple of the size,
#                                        which the theme sets on every text style
#   missing <TAB> family [<TAB> style]   a family, or a style such as 700 or 700i, that
#                                        the catalog lacks
#
# Exits 1 when a family or style is missing, writing nothing, 2 for usage errors and 3,
# printing and writing nothing, when curl or python3 is not installed or Google Fonts
# cannot be reached or does not serve the files.
set -u
"${0%/*}/check-project.sh" || exit 1
export LC_ALL=C

CATALOG="https://fonts.google.com/metadata/fonts"
LIST="https://fonts.google.com/download/list?family="

usage() {
  printf 'Usage: %s --dest <dir> <family>:<weights>[:italic] ...\n' "$(basename "$0")" >&2
  [ $# -eq 0 ] || printf '%s\n' "$1" >&2
  exit 2
}

[ "${1-}" = "--dest" ] && [ -n "${2-}" ] || usage
dest="${2%/}"
shift 2
[ $# -eq 0 ] && usage

weights_re='^[1-9]00(,[1-9]00)*$'
families=()
weights=()
italics=()
for spec in "$@"; do
  IFS=: read -r family list style extra <<EOF
$spec
EOF
  [ -n "$family" ] && [[ $list =~ $weights_re ]] && [ -z "$extra" ] || usage
  case "$style" in
    '') italic=0 ;;
    italic) italic=1 ;;
    *) usage ;;
  esac
  for known in ${families[@]+"${families[@]}"}; do
    [ "$known" = "$family" ] && usage "give $family once, with all its weights, such as $family:400,600"
  done
  families+=("$family")
  weights+=("$list")
  italics+=("$italic")
done

command -v curl >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1 || exit 3

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

# fetch <url> <file>: saves the response to <file> and prints the HTTP status, 000 offline.
fetch() {
  curl -s -o "$2" -w '%{http_code}' --max-time 60 "$1"
}

# plus <family>: the family with spaces as +, as Google Fonts takes it in a URL.
plus() {
  printf '%s' "$1" | sed 's/ /+/g'
}

# styles <weights> <italic>: the catalog's style keys for the weights, roman then italic.
styles() {
  local weight
  for weight in $(printf '%s' "$1" | tr ',' ' '); do
    printf '%s\n' "$weight"
    [ "$2" = 1 ] && printf '%si\n' "$weight"
  done
}

# py <command> <arg>...: the parts that read JSON and font files.
#   styles <catalog.json>                       the family's style keys, one per line
#   select <list.json> <dir> <weights> <italic> writes the license into <dir> and prints
#                                               font<TAB>url<TAB>name and license<TAB>name,
#                                               or missing<TAB>style and exits 1
#   opsz <font>                                 the default of its opsz axis, if any
#   height <font>                               its line height as a multiple of the font
#                                               size, from hhea and head, if it has them
# Exits 3 for anything it cannot read.
py() {
  python3 -I - "$@" <<'PYTHON'
import json, re, struct, sys

NAMES = {100: "Thin", 200: "ExtraLight", 300: "Light", 400: "Regular", 500: "Medium",
         600: "SemiBold", 700: "Bold", 800: "ExtraBold", 900: "Black"}
SAFE = re.compile(r"[A-Za-z0-9][A-Za-z0-9_,.-]*\.ttf")

def load(path):
    text = open(path, encoding="utf-8").read()
    if text.startswith(")]}'"):
        text = text.split("\n", 1)[1]
    return json.loads(text)

def styles(path):
    for key in load(path)["fonts"]:
        print(key)

def select(path, folder, weights, italic):
    manifest = load(path)["manifest"]
    refs = [r for r in manifest["fileRefs"] if SAFE.fullmatch(r["filename"]) and r["url"].startswith("https://")]
    variable = [r for r in refs if "VariableFont_" in r["filename"]]
    weights = [int(w) for w in weights.split(",")]
    kinds = [False, True] if italic == "1" else [False]
    fonts, missing = [], []
    if variable:
        for is_italic in kinds:
            found = [r for r in variable if ("Italic-VariableFont_" in r["filename"]) == is_italic]
            if found:
                fonts.append((found[0]["url"], re.sub(r"_[^_.]*\.ttf$", ".ttf", found[0]["filename"])))
            else:
                missing += [f"{w}{'i' if is_italic else ''}" for w in weights]
    else:
        for w in weights:
            for is_italic in kinds:
                style = ("Italic" if w == 400 else NAMES[w] + "Italic") if is_italic else NAMES[w]
                found = [r for r in refs if r["filename"].endswith(f"-{style}.ttf")]
                if found:
                    fonts.append((found[0]["url"], found[0]["filename"]))
                else:
                    missing.append(f"{w}{'i' if is_italic else ''}")
    if missing:
        print("\n".join(f"missing\t{m}" for m in missing))
        sys.exit(1)
    licenses = [f for f in manifest["files"] if re.fullmatch(r"(OFL|UFL|LICENSE)\.txt", f["filename"])]
    if not licenses:
        sys.exit(3)
    with open(f"{folder}/{licenses[0]['filename']}", "w", encoding="utf-8", newline="\n") as out:
        out.write(licenses[0]["contents"].replace("\r\n", "\n"))
    for url, name in fonts:
        print(f"font\t{url}\t{name}")
    print(f"license\t{licenses[0]['filename']}")

def tables(path):
    data = open(path, "rb").read()
    if data[:4] not in (b"\x00\x01\x00\x00", b"true"):
        sys.exit(3)
    found = {}
    for i in range(struct.unpack(">H", data[4:6])[0]):
        tag, _, offset, length = struct.unpack(">4sIII", data[12 + 16 * i:28 + 16 * i])
        found[tag] = data[offset:offset + length]
    return found

def opsz(path):
    table = tables(path).get(b"fvar")
    if table is None:
        return
    axes, _, count, size = struct.unpack(">HHHH", table[4:12])
    for j in range(count):
        start = axes + j * size
        axis, _, default, _ = struct.unpack(">4siii", table[start:start + 16])
        if axis == b"opsz":
            print(f"{round(default / 65536, 2):g}")

def height(path):
    found = tables(path)
    if b"head" in found and b"hhea" in found:
        units = struct.unpack(">H", found[b"head"][18:20])[0]
        ascender, descender, gap = struct.unpack(">hhh", found[b"hhea"][4:10])
        if units:
            print(f"{round((ascender - descender + gap) / units, 3):g}")

try:
    {"styles": styles, "select": select, "opsz": opsz, "height": height}[sys.argv[1]](*sys.argv[2:])
except SystemExit:
    raise
except Exception:
    sys.exit(3)
PYTHON
}

out=""
status=0

# Check every family and style in the catalog before fetching anything.
for i in "${!families[@]}"; do
  family="${families[$i]}"
  case "$family" in
    *[!A-Za-z0-9\ ]*) code=404 ;;
    *) code="$(fetch "$CATALOG/$(plus "$family")" "$stage/catalog.json")" ;;
  esac
  case "$code" in
    200)
      have="$(py styles "$stage/catalog.json")" || exit 3
      for style in $(styles "${weights[$i]}" "${italics[$i]}"); do
        printf '%s\n' "$have" | grep -qxF "$style" && continue
        out="$out$(printf 'missing\t%s\t%s' "$family" "$style")"$'\n'
        status=1
      done
      ;;
    400 | 404)
      out="$out$(printf 'missing\t%s' "$family")"$'\n'
      status=1
      ;;
    *) exit 3 ;;
  esac
done
if [ "$status" -ne 0 ]; then
  printf '%s' "$out"
  exit 1
fi

# Stage every family's files, and list them with the opsz and height lines in $stage/plan.
: > "$stage/plan"
for i in "${!families[@]}"; do
  family="${families[$i]}"
  folder="$(printf '%s' "$family" | tr 'A-Z ' 'a-z_')"
  mkdir -p "$stage/files/$folder"
  [ "$(fetch "$LIST$(plus "$family")" "$stage/list.json")" = 200 ] || exit 3
  selected="$(py select "$stage/list.json" "$stage/files/$folder" "${weights[$i]}" "${italics[$i]}")"
  case $? in
    0) ;;
    1)
      out="$out$(printf '%s\n' "$selected" | sed "s/^missing	/missing	$family	/")"$'\n'
      status=1
      continue
      ;;
    *) exit 3 ;;
  esac
  default=""
  ratio=""
  while IFS=$'\t' read -r kind url name; do
    if [ "$kind" = license ]; then
      printf 'file\t%s/%s\n' "$folder" "$url" >> "$stage/plan"
      continue
    fi
    [ "$(fetch "$url" "$stage/files/$folder/$name")" = 200 ] || exit 3
    axis="$(py opsz "$stage/files/$folder/$name")" || exit 3
    [ -n "$default" ] || default="$axis"
    metrics="$(py height "$stage/files/$folder/$name")" || exit 3
    [ -n "$ratio" ] || ratio="$metrics"
    printf 'file\t%s/%s\n' "$folder" "$name" >> "$stage/plan"
  done <<EOF
$selected
EOF
  [ -z "$default" ] || printf 'opsz\t%s\t%s\n' "$family" "$default" >> "$stage/plan"
  [ -z "$ratio" ] || printf 'height\t%s\t%s\n' "$family" "$ratio" >> "$stage/plan"
done
if [ "$status" -ne 0 ]; then
  printf '%s' "$out"
  exit 1
fi

# Write the staged files whose content changed.
while IFS=$'\t' read -r kind path default; do
  if [ "$kind" = opsz ] || [ "$kind" = height ]; then
    out="$out$(printf '%s\t%s\t%s' "$kind" "$path" "$default")"$'\n'
  elif cmp -s "$stage/files/$path" "$dest/$path"; then
    out="$out$(printf 'skipped\t%s/%s' "$dest" "$path")"$'\n'
  else
    mkdir -p "$dest/${path%/*}" && mv "$stage/files/$path" "$dest/$path" || exit 3
    out="$out$(printf 'wrote\t%s/%s' "$dest" "$path")"$'\n'
  fi
done < "$stage/plan"

printf '%s' "$out"
