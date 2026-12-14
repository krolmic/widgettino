#!/usr/bin/env bash
# Checks a Widgettino brief against templates/brief.md and prints its screens:
#
#   id <TAB> route <TAB> states <TAB> name
#
# or, with --fonts, the families its Font field names:
#
#   heading <TAB> family
#   body <TAB> family
#
# Usage: scripts/check-brief.sh [--fonts] <brief.md>
#
# One line per screen in inventory order, with the states comma-separated. One
# family in Font fills both the heading and the body line. Rules:
#   - a "# <app name>" heading comes before the first section
#   - the sections One-liner, Users, Platforms, Core flows, Screen inventory, Brand
#     inputs, Constraints and Out of scope appear once each, in this order, and none
#     is empty; other "##" sections are ignored
#   - no {{placeholder}} is left
#   - the Screen inventory holds one "### <id>" block per screen, with a unique
#     snake_case id and the fields Name, Purpose, Key content, Entry points, Route
#     and States, each once and not empty, as "- <Field>: <value>" lines
#   - a route starts with / and has no spaces, and no two screens share one
#   - states are comma-separated, unique and snake_case, and include default or
#     filled
#   - Brand inputs has the fields Colors, Font, Tone and References, each once and
#     not empty, Colors names at least one #RRGGBB color, and Font is either
#     "<family>" or "<family> (headings), <family> (body)", where a family is
#     letters, digits and spaces
#   - every design/references/ path in References, plain or in backticks, exists;
#     paths are relative to the current directory, the project root
#   - every such path is followed by the note "(lends <traits>; not <what it does
#     not lend>)", whose second part ends with "its arrangement": a reference lends
#     traits and never its arrangement. App names and links need no note
# HTML comments are ignored, and so are fields the template does not have.
#
# Exits 1 with one finding per line, and no screens or families, when a rule fails,
# and 2 when the file is missing.
set -u
export LC_ALL=C

fonts=0
if [ "${1:-}" = --fonts ]; then
  fonts=1
  shift
fi
if [ $# -ne 1 ] || [ ! -f "$1" ]; then
  printf 'Usage: %s [--fonts] <brief.md>\n' "$(basename "$0")" >&2
  exit 2
fi

awk -v fonts="$fonts" '
  BEGIN {
    sections = split("One-liner|Users|Platforms|Core flows|Screen inventory|Brand inputs|Constraints|Out of scope", section_name, "|")
    for (i = 1; i <= sections; i++) section_index[section_name[i]] = i
    INVENTORY = 5
    BRAND = 6
    screen_fields = split("Name|Purpose|Key content|Entry points|Route|States", screen_field, "|")
    brand_fields = split("Colors|Font|Tone|References", brand_field, "|")
    current = 0
  }

  function report(line, message) {
    if (line) print "line " line ": " message
    else print message
    failed = 1
  }

  function trim(s) {
    sub(/^[ \t]+/, "", s)
    sub(/[ \t]+$/, "", s)
    return s
  }

  # without_comments(s): s without HTML comments, which may span lines.
  function without_comments(s,    out, at) {
    out = ""
    while (s != "") {
      if (in_comment) {
        at = index(s, "-->")
        if (!at) return out
        s = substr(s, at + 3)
        in_comment = 0
      } else {
        at = index(s, "<!--")
        if (!at) return out s
        out = out substr(s, 1, at - 1)
        s = substr(s, at + 4)
        in_comment = 1
      }
    }
    return out
  }

  # check_field(label, owner, line, value): reports a field that is missing or empty.
  function check_field(label, owner, line, value) {
    if (!(label in field_line)) report(line, owner_has(owner) " no \"- " label ":\" field")
    else if (value == "") report(field_line[label], "field \"" label "\" of " owner " is empty")
  }

  function owner_has(owner) {
    return (owner ~ /^screen /) ? owner " has" : "section " owner " has"
  }

  function close_screen(    owner, i, route, list, count, state, states, seen, base) {
    if (!screen) return
    owner = "screen \"" screen "\""
    for (i = 1; i <= screen_fields; i++)
      check_field(screen_field[i], owner, screen_line, field_value[screen_field[i]])

    route = field_value["Route"]
    gsub(/`/, "", route)
    if ("Route" in field_line && route != "") {
      if (route !~ /^\/[^ \t]*$/)
        report(field_line["Route"], "route \"" route "\" of " owner " must start with / and have no spaces")
      else if (route in route_owner)
        report(field_line["Route"], "route \"" route "\" of " owner " is also the route of \"" route_owner[route] "\"")
      else
        route_owner[route] = screen
    }

    list = field_value["States"]
    gsub(/`/, "", list)
    count = split(list, state, ",")
    states = ""
    base = 0
    for (i = 1; i <= count; i++) {
      state[i] = trim(state[i])
      if (state[i] == "") continue
      if (state[i] !~ /^[a-z][a-z0-9_]*$/)
        report(field_line["States"], "state \"" state[i] "\" of " owner " is not snake_case")
      else if (state[i] in seen)
        report(field_line["States"], "state \"" state[i] "\" of " owner " appears twice")
      seen[state[i]] = 1
      if (state[i] == "default" || state[i] == "filled") base = 1
      states = states (states == "" ? "" : ",") state[i]
    }
    if (states != "" && !base)
      report(field_line["States"], owner " has neither a default nor a filled state")

    name = field_value["Name"]
    gsub(/\t/, " ", name)
    output = output screen "\t" route "\t" states "\t" name "\n"
    screen = ""
  }

  function close_section(    owner, i) {
    close_screen()
    if (current < 1) return
    owner = "\"## " section_name[current] "\""
    if (!has_content) {
      report(section_line, "section " owner " is empty")
    } else if (current == INVENTORY && !screen_count) {
      report(section_line, "section " owner " has no \"### <screen_id>\" block")
    } else if (current == BRAND) {
      for (i = 1; i <= brand_fields; i++)
        check_field(brand_field[i], owner, section_line, field_value[brand_field[i]])
      if (("Colors" in field_line) && field_value["Colors"] != "" &&
          field_value["Colors"] !~ /#[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]/)
        report(field_line["Colors"], "field \"Colors\" names no #RRGGBB color")
      if (("Font" in field_line) && field_value["Font"] != "" && !read_fonts(field_value["Font"]))
        report(field_line["Font"], "field \"Font\" is neither \"<family>\" nor \"<family> (headings), <family> (body)\"")
      if ("References" in field_line)
        check_references(field_value["References"], field_line["References"])
    }
    current = 0
  }

  # read_fonts(value): sets heading_family and body_family from a Font value, or
  # returns 0 when it is neither "<family>" nor "<family> (headings), <family> (body)".
  function read_fonts(value,    comma) {
    gsub(/`/, "", value)
    if (value ~ /^[A-Za-z0-9][A-Za-z0-9 ]*$/) {
      heading_family = body_family = value
      return 1
    }
    if (value !~ /^[A-Za-z0-9][A-Za-z0-9 ]*[(]headings[)][ \t]*,[ \t]*[A-Za-z0-9][A-Za-z0-9 ]*[(]body[)]$/)
      return 0
    comma = index(value, ",")
    heading_family = substr(value, 1, comma - 1)
    body_family = substr(value, comma + 1)
    sub(/[(]headings[)].*$/, "", heading_family)
    sub(/[(]body[)]$/, "", body_family)
    heading_family = trim(heading_family)
    body_family = trim(body_family)
    return 1
  }

  # check_references(value, line): reports every design/references/ path in value,
  # in backticks or plain, that does not exist or lacks its note.
  function check_references(value, line,    path, rest) {
    while (match(value, /`design\/references\/[^`]+`/)) {
      path = substr(value, RSTART + 1, RLENGTH - 2)
      rest = substr(value, RSTART + RLENGTH)
      check_path(path, line)
      check_note(path, rest, line)
      value = substr(value, 1, RSTART - 1) " " rest
    }
    while (match(value, /design\/references\/[^ \t;,()`]+/)) {
      path = substr(value, RSTART, RLENGTH)
      value = substr(value, RSTART + RLENGTH)
      sub(/\.+$/, "", path)
      check_path(path, line)
      check_note(path, value, line)
    }
  }

  # check_note(path, rest, line): reports the path unless the text after it, up to
  # the next reference path, starts with "(lends <traits>; not <...> its arrangement)".
  function check_note(path, rest, line,    next_at) {
    next_at = index(rest, "design/references/")
    if (next_at) rest = substr(rest, 1, next_at - 1)
    if (rest !~ /^[ \t]*[(]lends [^;]+; not ([^;]*[ ,])?its arrangement[)]/)
      report(line, "reference \"" path "\" needs a note of the form \"(lends <traits>; not <what else it does not lend,> its arrangement)\"")
  }

  function check_path(path, line,    probe) {
    if ((getline probe < path) < 0) report(line, "reference \"" path "\" does not exist")
    close(path)
  }

  function reset_fields() {
    split("", field_line)
    split("", field_value)
  }

  {
    sub(/\r$/, "")
    rest = $0
    while (match(rest, /[{][{][^}]*[}][}]/)) {
      report(NR, "placeholder " substr(rest, RSTART, RLENGTH) " is not filled")
      rest = substr(rest, RSTART + RLENGTH)
    }
    line = trim(without_comments($0))
    if (line == "") next
  }

  line == "#" || line ~ /^# / {
    if (!headings) titled = (trim(substr(line, 2)) != "")
    headings++
    next
  }

  line == "##" || line ~ /^## / {
    close_section()
    headings++
    heading = trim(substr(line, 3))
    if (!(heading in section_index)) { current = -1; next }
    i = section_index[heading]
    if (i in section_seen) {
      report(NR, "section \"## " heading "\" appears twice")
      current = -1
      next
    }
    if (last && i < last)
      report(NR, "section \"## " heading "\" comes after \"## " section_name[last] "\"")
    section_seen[i] = NR
    if (i > last) last = i
    current = i
    section_line = NR
    has_content = 0
    reset_fields()
    next
  }

  current < 1 { next }

  { has_content = 1 }

  current == INVENTORY && (line == "###" || line ~ /^### /) {
    close_screen()
    reset_fields()
    screen = trim(substr(line, 4))
    gsub(/`/, "", screen)
    screen_line = NR
    screen_count++
    if (screen !~ /^[a-z][a-z0-9_]*$/)
      report(NR, "screen id \"" screen "\" is not snake_case")
    else if (screen in screen_seen)
      report(NR, "screen id \"" screen "\" appears twice")
    screen_seen[screen] = 1
    next
  }

  (current == BRAND || (current == INVENTORY && screen != "")) && line ~ /^- [A-Za-z ]+:/ {
    label = substr(line, 3, index(line, ":") - 3)
    if (label in field_line) {
      if (current == BRAND) report(NR, "section \"## Brand inputs\" has \"- " label ":\" twice")
      else report(NR, "screen \"" screen "\" has \"- " label ":\" twice")
      next
    }
    field_line[label] = NR
    field_value[label] = trim(substr(line, index(line, ":") + 1))
  }

  END {
    close_section()
    if (!titled) report(0, "no \"# <app name>\" heading before the first section")
    for (i = 1; i <= sections; i++)
      if (!(i in section_seen)) report(0, "missing section \"## " section_name[i] "\"")
    if (failed) exit 1
    if (fonts) printf "heading\t%s\nbody\t%s\n", heading_family, body_family
    else printf "%s", output
  }
' "$1"
