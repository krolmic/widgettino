#!/usr/bin/env bash
# Fetches the lucide icon font into a Flutter app's assets, so the app and its golden tests
# draw the design's icons with the glyphs pen.dev draws them with. Pen.app 1.2.22 draws a
# lucide icon as a glyph of the lucide-static 0.563.0 icon font, which it loads from
# unpkg.com, so the script saves that version's lucide.ttf and its license into
# <dest>/lucide/ and prints the codepoint of every lucide icon the design file uses.
#
# Usage: scripts/fetch-icons.sh --dest <dir> <design file>
#
# The icon names come from the design file's JSON, read-only: every icon node, including
# those in a subtree an instance puts in place of a part, and every instance override that
# sets an icon, with the library of the node it overrides. An icon without a library is a
# lucide icon. The codepoints come from the font's own glyph names. The files are checked
# against pinned SHA-256 hashes, downloaded only when <dest>/lucide/ lacks them or holds
# other content, and written all or nothing. A design without icons fetches nothing.
# Prints one tab-separated line per file, then per icon name, in name order:
#
#   wrote   <TAB> path
#   skipped <TAB> path                   the file already has this content
#   icon    <TAB> name <TAB> codepoint   the glyph of a lucide icon, such as 0xe1eb
#   missing <TAB> library <TAB> name     an icon of another library, a name bound to a
#                                        variable, or a lucide name the font lacks
#
# Exits 0, also with missing lines, 2 for usage errors and 3, printing and writing
# nothing, when curl or python3 is not installed, the design file cannot be read,
# unpkg.com cannot be reached, or a download does not match its pinned hash.
set -u
"${0%/*}/check-project.sh" || exit 1
export LC_ALL=C

VERSION="0.563.0"
BASE="https://unpkg.com/lucide-static@$VERSION"
# The pins, overridable so the tests can serve fixture files.
FONT_SHA256="${FETCH_ICONS_FONT_SHA256:-a535afb87296862f51cf6cfc1bd29e794e7da6353823c2180bbb95877ed663f8}"
LICENSE_SHA256="${FETCH_ICONS_LICENSE_SHA256:-668dcc52803480e0a026b31140a4cae668772663cd764e5991d252eef03f98db}"

usage() {
  printf 'Usage: %s --dest <dir> <design file>\n' "$(basename "$0")" >&2
  exit 2
}

[ $# -eq 3 ] && [ "$1" = "--dest" ] && [ -n "$2" ] && [ -n "$3" ] || usage
dest="${2%/}"
design="$3"

command -v curl >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1 || exit 3

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

# py <command> <arg>...: the parts that read JSON and font files.
#   names <design.pen>      library<TAB>name of every icon, sorted and unique
#   sha256 <file>           the file's SHA-256, or nothing when it does not exist
#   glyphs <font> <names>   icon<TAB>name<TAB>codepoint or missing<TAB>lucide<TAB>name
#                           for each name of <names>, a file with one name per line
# Exits 3 for anything it cannot read.
py() {
  python3 -I - "$@" <<'PYTHON'
import hashlib, json, os, struct, sys

def names(path):
    document = json.load(open(path, encoding="utf-8"))
    nodes, found = {}, set()

    def index(node):
        if isinstance(node, dict):
            if "id" in node:
                nodes[node["id"]] = node
            for value in node.values():
                index(value)
        elif isinstance(node, list):
            for value in node:
                index(value)

    def library(node, part=None):
        if isinstance(node.get("library"), str):
            return node["library"]
        if part is not None and isinstance(part.get("library"), str):
            return part["library"]
        return "lucide"

    def add(library, icon):
        if isinstance(icon, str) and icon:
            found.add((library, icon))

    def walk(node):
        if isinstance(node, list):
            for child in node:
                walk(child)
            return
        if not isinstance(node, dict):
            return
        if node.get("type") == "icon":
            add(library(node), node.get("icon"))
        if node.get("type") == "ref":
            target = nodes.get(node.get("ref"), {})
            if "icon" in node:
                add(library(node, target), node["icon"])
            for key, override in (node.get("descendants") or {}).items():
                if not isinstance(override, dict):
                    continue
                if "type" in override:
                    walk(override)
                elif "icon" in override:
                    add(library(override, nodes.get(key.split("/")[-1], {})), override["icon"])
        for child in node.get("children") or []:
            walk(child)

    index(document["children"])
    walk(document["children"])
    for library_name, icon in sorted(found):
        print(f"{library_name}\t{icon}")

def sha256(path):
    if os.path.isfile(path):
        print(hashlib.sha256(open(path, "rb").read()).hexdigest())

def tables(data):
    if data[:4] not in (b"\x00\x01\x00\x00", b"true"):
        sys.exit(3)
    found = {}
    for i in range(struct.unpack(">H", data[4:6])[0]):
        tag, _, offset, length = struct.unpack(">4sIII", data[12 + 16 * i:28 + 16 * i])
        found[tag] = data[offset:offset + length]
    return found

def glyph_names(post):
    if struct.unpack(">I", post[:4])[0] != 0x20000:
        sys.exit(3)
    count = struct.unpack(">H", post[32:34])[0]
    indexes = struct.unpack(f">{count}H", post[34:34 + 2 * count])
    strings, at = [], 34 + 2 * count
    while at < len(post):
        size = post[at]
        strings.append(post[at + 1:at + 1 + size].decode("latin-1"))
        at += 1 + size
    return {glyph: strings[index - 258] for glyph, index in enumerate(indexes) if 258 <= index < 258 + len(strings)}

def codepoints(cmap):
    subtables = {}
    for i in range(struct.unpack(">H", cmap[2:4])[0]):
        platform, encoding, offset = struct.unpack(">HHI", cmap[4 + 8 * i:12 + 8 * i])
        subtables[(platform, encoding)] = cmap[offset:]
    mapping = {}
    for key in ((3, 10), (0, 4), (3, 1), (0, 3)):
        table = subtables.get(key)
        if table is None:
            continue
        kind = struct.unpack(">H", table[:2])[0]
        if kind == 12:
            for g in range(struct.unpack(">I", table[12:16])[0]):
                start, end, glyph = struct.unpack(">III", table[16 + 12 * g:28 + 12 * g])
                for code in range(start, end + 1):
                    mapping.setdefault(glyph + code - start, code)
            return mapping
        if kind == 4:
            count = struct.unpack(">H", table[6:8])[0] // 2
            ends = struct.unpack(f">{count}H", table[14:14 + 2 * count])
            starts = struct.unpack(f">{count}H", table[16 + 2 * count:16 + 4 * count])
            deltas = struct.unpack(f">{count}h", table[16 + 4 * count:16 + 6 * count])
            ranges_at = 16 + 6 * count
            ranges = struct.unpack(f">{count}H", table[ranges_at:ranges_at + 2 * count])
            for s in range(count):
                for code in range(starts[s], ends[s] + 1):
                    if code == 0xFFFF:
                        continue
                    if ranges[s] == 0:
                        glyph = (code + deltas[s]) & 0xFFFF
                    else:
                        at = ranges_at + 2 * s + ranges[s] + 2 * (code - starts[s])
                        glyph = struct.unpack(">H", table[at:at + 2])[0]
                        glyph = (glyph + deltas[s]) & 0xFFFF if glyph else 0
                    if glyph:
                        mapping.setdefault(glyph, code)
            return mapping
    sys.exit(3)

def glyphs(font, wanted):
    found = tables(open(font, "rb").read())
    if b"post" not in found or b"cmap" not in found:
        sys.exit(3)
    by_glyph = codepoints(found[b"cmap"])
    by_name = {name: by_glyph[glyph] for glyph, name in glyph_names(found[b"post"]).items() if glyph in by_glyph}
    for name in open(wanted, encoding="utf-8").read().splitlines():
        if name in by_name:
            print(f"icon\t{name}\t0x{by_name[name]:04x}")
        else:
            print(f"missing\tlucide\t{name}")

try:
    {"names": names, "sha256": sha256, "glyphs": glyphs}[sys.argv[1]](*sys.argv[2:])
except SystemExit:
    raise
except Exception:
    sys.exit(3)
PYTHON
}

# Read the icons before fetching anything.
[ -f "$design" ] || exit 3
icons="$(py names "$design")" || exit 3
[ -n "$icons" ] || exit 0
printf '%s\n' "$icons" | awk -F '\t' '$1 == "lucide" && substr($2, 1, 1) != "$" { print $2 }' > "$stage/lucide"
others="$(printf '%s\n' "$icons" | awk -F '\t' '$1 != "lucide" || substr($2, 1, 1) == "$" { print "missing\t" $0 }')"

# Stage each file: the copy in <dest> when it has the pinned hash, else a download that must.
out=""
mkdir -p "$stage/files"
for file in lucide.ttf LICENSE; do
  case "$file" in
    lucide.ttf) pin="$FONT_SHA256"; url="$BASE/font/lucide.ttf" ;;
    LICENSE) pin="$LICENSE_SHA256"; url="$BASE/LICENSE" ;;
  esac
  have="$(py sha256 "$dest/lucide/$file")" || exit 3
  if [ "$have" = "$pin" ]; then
    out="$out$(printf 'skipped\t%s/lucide/%s' "$dest" "$file")"$'\n'
    cp "$dest/lucide/$file" "$stage/files/$file" || exit 3
    continue
  fi
  code="$(curl -s -o "$stage/files/$file" -w '%{http_code}' --max-time 60 "$url")"
  [ "$code" = 200 ] || exit 3
  [ "$(py sha256 "$stage/files/$file")" = "$pin" ] || exit 3
  touch "$stage/files/$file.new"
  out="$out$(printf 'wrote\t%s/lucide/%s' "$dest" "$file")"$'\n'
done

if [ -s "$stage/lucide" ]; then
  found="$(py glyphs "$stage/files/lucide.ttf" "$stage/lucide")" || exit 3
else
  found=""
fi

# Write the downloaded files, then print.
for file in lucide.ttf LICENSE; do
  [ -f "$stage/files/$file.new" ] || continue
  mkdir -p "$dest/lucide" && mv "$stage/files/$file" "$dest/lucide/$file" || exit 3
done
printf '%s' "$out"
printf '%s\n' "$found" | grep '^icon' || true
{ printf '%s\n' "$found" | grep '^missing'; [ -z "$others" ] || printf '%s\n' "$others"; } | sort -t "$(printf '\t')" -k2,2 -k3,3
