#!/usr/bin/env bash
# Tests for scripts/pen-annotations.py.
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/scripts/tests/lib.sh"

SCRIPT="$ROOT/scripts/pen-annotations.py"
FIXTURES="$ROOT/scripts/tests/fixtures/pen-annotations"
VALID="$FIXTURES/valid.pen"
CHANNELS="$FIXTURES/channels.pen"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# variant <name> <python>: writes valid.pen to $TMP/<name>.pen after running the Python
# statements on it as `d`, with node(<id>) returning the node with that id.
variant() {
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
def node(i):
    stack = list(d["children"])
    while stack:
        n = stack.pop()
        if n.get("id") == i:
            return n
        stack.extend(n.get("children") or [])
    raise KeyError(i)
exec(sys.argv[3])
json.dump(d, open(sys.argv[2], "w"), indent=2)
' "$VALID" "$TMP/$1.pen" "$2"
}

# assert_finding <description> <design> <finding>: --validate exits 1 and prints the finding.
assert_finding() {
  local output status
  output="$("$SCRIPT" "$2" --validate 2>&1)"
  status=$?
  assert_eq "$1: exits 1" "exit 1" "exit $status"
  if printf '%s\n' "$output" | grep -qxF "$3"; then
    pass "$1: reports it"
  else
    fail "$1: reports it"
    printf '    expected the line: %s\n    got:\n%s\n' "$3" "$(printf '%s\n' "$output" | sed 's/^/      /')"
  fi
}

# assert_valid <description> <design>: --validate exits 0.
assert_valid() {
  local output status
  output="$("$SCRIPT" "$2" --validate 2>&1)"
  status=$?
  assert_eq "$1" "exit 0" "exit $status"
  [ "$status" -eq 0 ] || printf '%s\n' "$output" | sed 's/^/      /'
}

VALID_LIST="$(printf '%s\n' \
  'screen	habits_list	filled	/habits	scr10	Screen/habits_list/filled	metadata' \
  'screen	habits_list	empty	/habits	scr20	Screen/habits_list/empty	metadata' \
  'screen	habit_detail	default	/habits/:id	scr30	Screen/habit_detail/default	metadata' \
  'action	habits_list/filled	navigate	habit_detail	HabitTapped	scr13	Habit row	context' \
  'action	habits_list/filled	navigate	/habits/new	AddHabitTapped	scr14	Add button	context' \
  'action	habits_list/empty	navigate	habit_create	AddHabitTapped	scr23	Add button	context' \
  'action	habit_detail/default	back	-	BackTapped	scr32	Back button	metadata' \
  'component	button	AppButton	btn01	Button	metadata' \
  'component	list_tile	AppListTile	til01	List tile	metadata')"

assert_eq "--list prints screens, actions and components" "$VALID_LIST" "$("$SCRIPT" "$VALID" --list)"
assert_eq "lists without an option" "$VALID_LIST" "$("$SCRIPT" "$VALID")"
assert_eq "--validate passes a valid design" "valid: 3 screen frames, 4 actions, 2 components" "$("$SCRIPT" "$VALID" --validate)"
assert_status "--validate exits 0 for a valid design" 0 "$SCRIPT" "$VALID" --validate

python3 -I -c 'import json, sys; json.dump(json.load(open(sys.argv[1])), open(sys.argv[2], "w"), separators=(",", ":"))' \
  "$VALID" "$TMP/minified.pen"
assert_eq "reads a minified file" "$VALID_LIST" "$("$SCRIPT" "$TMP/minified.pen" --list)"

# Pen.app 2.0 saves the canvas in pages (version 2.26): the document's children are
# pages, and the frames and components are the children of a page.
variant paged 'd["version"] = "2.26"; d["children"] = [{"type": "page", "id": "page", "name": "Page 1", "children": d["children"]}]'
assert_eq "--list reads the nodes on a page as it reads them under the document" "$VALID_LIST" "$("$SCRIPT" "$TMP/paged.pen" --list)"
assert_eq "--validate passes a valid design on a page" "valid: 3 screen frames, 4 actions, 2 components" \
  "$("$SCRIPT" "$TMP/paged.pen" --validate)"
variant two-pages 'd["children"] = [{"type": "page", "id": "page", "name": "Page 1", "children": d["children"][:1]}, {"type": "page", "id": "pag02", "name": "Page 2", "children": d["children"][1:]}]'
assert_eq "--list reads the nodes of every page, in page order" "$VALID_LIST" "$("$SCRIPT" "$TMP/two-pages.pen" --list)"

# A part of an instance replaced by a still, a frame with an image fill, as animate leaves it.
variant still 'node("scr13")["descendants"]["til05"] = {"type": "frame", "id": "stl01", "name": "Illustration", "width": 200, "height": 200, "fill": {"type": "image", "enabled": True, "url": "animations/habits_list_empty.png", "mode": "contain"}}'
assert_eq "--validate passes a design whose frames hold stills" "valid: 3 screen frames, 4 actions, 2 components" \
  "$("$SCRIPT" "$TMP/still.pen" --validate)"
assert_eq "--list reads a design with stills as the design without them" "$VALID_LIST" "$("$SCRIPT" "$TMP/still.pen" --list)"
assert_eq "--tree prints the still with its image fill" \
  '      frame Illustration | width=200 height=200 fill={"type":"image","enabled":true,"url":"animations/habits_list_empty.png","mode":"contain"}' \
  "$("$SCRIPT" "$TMP/still.pen" --tree scr10 | grep Illustration)"
assert_eq "--text leaves out the icon the still replaced" "" "$("$SCRIPT" "$TMP/still.pen" --text scr10 | grep 'Chevron icon')"

# The channels: context first, then metadata, then the frame name. A context that is not
# widgettino:<json>, such as the tag of a node pen.dev's browser imported, is not an
# annotation, and neither is the content of a node of type "context".
assert_eq "resolves context, then metadata, then the frame name" "$(printf '%s\n' \
  'screen	habits_list	filled	/habits	scr10	Screen/habits_list/filled	context' \
  'screen	habit_create	default	-	scr20	Screen/habit_create/default	name' \
  'action	habits_list/filled	navigate	habit_detail	HabitTapped	scr11	Habit row	context' \
  'action	habits_list/filled	custom	-	HabitChecked	scr11/til02	Text	context' \
  'action	habits_list/filled	navigate	/habits/new	AddHabitTapped	scr12	Hero	metadata' \
  'action	habits_list/filled	submit	-	CheckTapped	scr15/rep01	Check button	metadata' \
  'component	list_tile	AppListTile	til01	List tile	metadata')" \
  "$("$SCRIPT" "$CHANNELS" --list)"
assert_eq "--validate flags only a frame that resolves from its name, and no literal without variables" \
  "node scr20 (Screen/habit_create/default): no widgettino.screen annotation; it resolves from its name only" \
  "$("$SCRIPT" "$CHANNELS" --validate)"
assert_status "--validate exits 1 for a frame that resolves from its name" 1 "$SCRIPT" "$CHANNELS" --validate
python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); d["children"] = [{"type": "page", "id": "page", "name": "Page 1", "children": d["children"]}]; json.dump(d, open(sys.argv[2], "w"), indent=2)' \
  "$CHANNELS" "$TMP/paged-channels.pen"
assert_eq "a frame on a page resolves from its name, as a top-level frame" "$("$SCRIPT" "$CHANNELS" --list)" \
  "$("$SCRIPT" "$TMP/paged-channels.pen" --list)"

variant both-channels '
node("scr32")["context"] = "widgettino:" + json.dumps({"type": "widgettino.action", "action": "navigate", "target": "habits_list", "event": "BackTapped"})
'
assert_eq "context wins over metadata on the same node" \
  "action	habit_detail/default	navigate	habits_list	BackTapped	scr32	Back button	context" \
  "$("$SCRIPT" "$TMP/both-channels.pen" --list | grep -F scr32)"

variant override-name '
node("scr13")["descendants"]["til05"] = {"name": "Check button", "context": "widgettino:" + json.dumps({"type": "widgettino.action", "action": "custom", "event": "HabitChecked"})}
'
assert_eq "an override that renames the part lists its own name" \
  "action	habits_list/filled	custom	-	HabitChecked	scr13/til05	Check button	context" \
  "$("$SCRIPT" "$TMP/override-name.pen" --list | grep -F scr13/)"

variant tag-context 'node("scr32")["context"] = "button"'
assert_eq "a context that is not widgettino:<json> leaves the metadata" \
  "action	habit_detail/default	back	-	BackTapped	scr32	Back button	metadata" \
  "$("$SCRIPT" "$TMP/tag-context.pen" --list | grep -F scr32)"
assert_valid "a context that is not widgettino:<json> is no finding" "$TMP/tag-context.pen"

variant broken-context 'node("scr32")["context"] = "widgettino:{\"type\": \"widgettino.action\""'
assert_finding "a broken widgettino: context" "$TMP/broken-context.pen" \
  'node scr32 (Back button): context starts with widgettino: but holds no JSON object'

# Annotation fields.
variant unknown-type 'node("scr32")["metadata"]["type"] = "widgettino.widget"'
assert_finding "an unknown type" "$TMP/unknown-type.pen" \
  'node scr32 (Back button): unknown annotation type "widgettino.widget"; use widgettino.screen, widgettino.action or widgettino.component'
variant no-type 'node("scr13")["context"] = "widgettino:{\"action\": \"navigate\", \"target\": \"habit_detail\"}"'
assert_finding "a context annotation without a type" "$TMP/no-type.pen" \
  'node scr13 (Habit row): annotation has no type'
variant other-metadata 'node("scr32")["metadata"] = {"type": "other.note"}'
assert_valid "metadata of another tool is not an annotation" "$TMP/other-metadata.pen"

variant screen-id '
node("scr30")["metadata"]["id"] = "HabitDetail"
node("scr30")["name"] = "Screen/HabitDetail/default"
'
assert_finding "a screen id that is not snake_case" "$TMP/screen-id.pen" \
  'node scr30 (Screen/HabitDetail/default): screen id "HabitDetail" is not snake_case'
variant route 'node("scr30")["metadata"]["route"] = "habits/:id"'
assert_finding "a route without a leading slash" "$TMP/route.pen" \
  'node scr30 (Screen/habit_detail/default): route "habits/:id" does not start with /'
variant no-route 'del node("scr30")["metadata"]["route"]'
assert_finding "a screen without a route" "$TMP/no-route.pen" \
  'node scr30 (Screen/habit_detail/default): screen annotation has no route'
variant state '
node("scr20")["metadata"]["state"] = "No Habits"
node("scr20")["name"] = "Screen/habits_list/No Habits"
'
assert_finding "a state that is not snake_case" "$TMP/state.pen" \
  'node scr20 (Screen/habits_list/No Habits): state "No Habits" is not snake_case'
variant frame-name 'node("scr20")["name"] = "Habits empty"'
assert_finding "a frame not named Screen/<id>/<state>" "$TMP/frame-name.pen" \
  'node scr20 (Habits empty): the frame is named "Habits empty", not "Screen/habits_list/empty"'
variant no-default 'node("scr30")["metadata"]["state"] = "loading"; node("scr30")["name"] = "Screen/habit_detail/loading"'
assert_finding "a screen without a filled or default state" "$TMP/no-default.pen" \
  'screen habit_detail has no filled or default state'
variant duplicate-state 'node("scr20")["metadata"]["state"] = "filled"; node("scr20")["name"] = "Screen/habits_list/filled"'
assert_finding "two frames for one state" "$TMP/duplicate-state.pen" \
  'screen habits_list/filled has more than one frame: scr10, scr20'
variant two-routes 'node("scr20")["metadata"]["route"] = "/today"'
assert_finding "states of one screen with different routes" "$TMP/two-routes.pen" \
  'screen habits_list has more than one route: /habits, /today'

variant action 'node("scr32")["metadata"]["action"] = "close"'
assert_finding "an action outside the set" "$TMP/action.pen" \
  'node scr32 (Back button): action "close" is not one of navigate, back, open_sheet, submit, custom'
variant target 'node("scr32")["metadata"].update(action="navigate", target="Habit list")'
assert_finding "a target that is neither a route nor a screen id" "$TMP/target.pen" \
  'node scr32 (Back button): target "Habit list" is neither a route nor a snake_case screen id'
variant no-target 'node("scr32")["metadata"]["action"] = "open_sheet"'
assert_finding "an open_sheet action without a target" "$TMP/no-target.pen" \
  'node scr32 (Back button): open_sheet action has no target'

variant component-id 'node("til01")["metadata"]["id"] = "ListTile"'
assert_finding "a component id that is not snake_case" "$TMP/component-id.pen" \
  'node til01 (List tile): component id "ListTile" is not snake_case'
variant no-dart 'del node("btn01")["metadata"]["dart"]'
assert_finding "a component without a Dart class" "$TMP/no-dart.pen" \
  'node btn01 (Button): component annotation has no dart class'

# Screen frames.
variant frame-size 'node("scr10")["height"] = "fit_content(844)"'
assert_finding "a screen frame that is not 390x844" "$TMP/frame-size.pen" \
  'node scr10 (Screen/habits_list/filled): the screen frame is 390xfit_content(844), not 390x844'
variant no-clip 'del node("scr30")["clip"]'
assert_finding "a screen frame without clip" "$TMP/no-clip.pen" \
  'node scr30 (Screen/habit_detail/default): the screen frame does not set clip: true'
variant placeholder 'node("scr10")["placeholder"] = True'
assert_finding "a placeholder left" "$TMP/placeholder.pen" \
  'node scr10 (Screen/habits_list/filled): placeholder: true is left'

# Component copies instead of refs.
variant copy-annotated '
copy = json.loads(json.dumps(node("btn01")))
del copy["reusable"]
copy["id"] = "cpy01"
node("scr21")["children"].append(copy)
'
assert_finding "a frame with a component annotation that is not reusable" "$TMP/copy-annotated.pen" \
  'node cpy01 (Button): carries the annotation of component button but is not reusable: a copy of btn01 instead of a ref'
variant copy-structure '
copy = json.loads(json.dumps(node("til01")))
del copy["reusable"], copy["metadata"]
copy["id"] = "cpy01"
node("scr11")["children"].append(copy)
'
assert_finding "a frame that repeats a component node by node" "$TMP/copy-structure.pen" \
  'node cpy01 (List tile): repeats component List tile (til01) node by node: a copy instead of a ref'
variant copy-reusable '
copy = json.loads(json.dumps(node("btn01")))
copy["id"] = "cpy01"
d["children"].append(copy)
'
assert_finding "a component defined twice" "$TMP/copy-reusable.pen" \
  'component button is defined by more than one node: btn01, cpy01'
assert_valid "a ref to a component is no copy" "$VALID"

# Literal values where a variable exists.
variant literal-color 'node("scr12")["fill"] = "#3d6b35"'
assert_finding "a literal color that a variable holds" "$TMP/literal-color.pen" \
  'node scr12 (Title): literal color #3d6b35 in fill; use $--primary'
variant literal-color-shared 'node("scr10")["fill"] = "#FFF"'
assert_finding "a literal color that two variables hold" "$TMP/literal-color-shared.pen" \
  'node scr10 (Screen/habits_list/filled): literal color #FFF in fill; use $--card or $--primary-foreground'
variant literal-color-other 'node("scr31")["stroke"] = {"type": "color", "color": "#FF0000"}'
assert_finding "a literal color that no variable holds" "$TMP/literal-color-other.pen" \
  'node scr31 (Content): literal color #FF0000 in stroke; bind a color variable'
variant literal-color-override 'node("scr13")["descendants"]["til03"]["fill"] = "#1E241C"'
assert_finding "a literal color in an instance override" "$TMP/literal-color-override.pen" \
  'node scr13/til03 (Title): literal color #1E241C in fill; use $--foreground'
variant literal-font 'node("scr34")["fontFamily"] = "Inter"'
assert_finding "a literal font family" "$TMP/literal-font.pen" \
  'node scr34 (Title): literal font family "Inter"; use $--font-secondary'
variant literal-font-other 'node("scr34")["fontFamily"] = "Roboto"'
assert_finding "a literal font family that no variable holds" "$TMP/literal-font-other.pen" \
  'node scr34 (Title): literal font family "Roboto"; use $--font-primary or $--font-secondary'
variant literal-gap 'node("scr11")["gap"] = 12'
assert_finding "a literal gap" "$TMP/literal-gap.pen" \
  'node scr11 (Content): literal gap 12; use $--space-m'
variant literal-padding 'node("scr11")["padding"] = [0, 16]'
assert_finding "a literal padding" "$TMP/literal-padding.pen" \
  'node scr11 (Content): literal padding 16; use $--space-l'
variant literal-radius 'node("scr32")["cornerRadius"] = [16, 16, 0, 0]'
assert_finding "a literal corner radius" "$TMP/literal-radius.pen" \
  'node scr32 (Back button): literal cornerRadius 16; use $--radius-l'
variant literal-font-size 'node("scr22")["fontSize"] = 22.0'
assert_finding "a literal font size" "$TMP/literal-font-size.pen" \
  'node scr22 (Title): literal fontSize 22; use $--font-size-title'
variant literal-free 'node("scr11")["gap"] = 10; node("scr32")["width"] = 16; node("scr11")["padding"] = [0, "$--space-l", 24, "$--space-l"]'
assert_valid "sizes no variable holds, and widths, are no finding" "$TMP/literal-free.pen"

# --text prints the text of a frame in reading order, and the icons between them, with
# instance overrides applied, nested instances resolved and hidden nodes left out.
TEXT="$FIXTURES/text.pen"
assert_eq "--text prints the texts and icons of a frame in reading order" "$(printf '%s\n' \
  'text	App bar / Title	Today' \
  'icon	App bar / Add habit button / Trailing icon	plus' \
  'text	Content / Date	Monday, November 2' \
  'icon	Content / Habit list / Drink water row / Leading / Leading icon	droplet' \
  'text	Content / Habit list / Drink water row / Text / Title	Drink water' \
  'text	Content / Habit list / Drink water row / Text / Subtitle	12-day streak' \
  'icon	Content / Habit list / Drink water row / Check button / Check circle / Check icon	check' \
  'icon	Content / Error area / Illustration / Illustration icon	cloud-off' \
  "text	Content / Error area / Title	Couldn't load your habits" \
  'text	Content / Error area / Body	Try again in a moment.' \
  'icon	Content / Error area / Retry button / Icon	refresh-cw' \
  'text	Content / Error area / Retry button / Label	Try again')" \
  "$("$SCRIPT" "$TEXT" --text scr10)"
assert_eq "--text of a component prints its own texts, without its hidden icon" \
  "text	Label	Add habit" \
  "$("$SCRIPT" "$TEXT" --text btn01)"
assert_eq "--text of a text node prints that text" "text	Date	Monday, November 2" "$("$SCRIPT" "$TEXT" --text scr13)"
assert_eq "--text names a node that is not in the file" "pen-annotations.py: no node scr99 in $TEXT" "$("$SCRIPT" "$TEXT" --text scr99 2>&1)"
assert_status "--text exits 1 for a node that is not in the file" 1 "$SCRIPT" "$TEXT" --text scr99
assert_status "exits 2 for --text without a node" 2 "$SCRIPT" "$TEXT" --text
assert_status "exits 2 for --text with --list" 2 "$SCRIPT" "$TEXT" --text scr10 --list

# --tree prints the subtree one node per line, with the same resolution.
assert_eq "--tree prints every node of a frame with its properties and annotation" "$(cat <<'TREE'
frame Screen/habits_list/error | layout=vertical width=390 height=844 clip=true fill=$--background | @screen habits_list /habits error
  ref App bar → App bar (app_bar, AppTopBar) | width=fill_container ref=bar01
    frame Leading | width=48 height=48 justifyContent=center alignItems=center enabled=false
    text Title | width=fill_container fill=$--foreground content=Today textGrowth=fixed-width fontFamily=$--font-primary fontSize=$--font-size-title fontWeight=600
    frame Add habit button | width=48 height=48 justifyContent=center alignItems=center fill=$--card cornerRadius=$--radius-pill | @action navigate habit_create AddHabitPressed
      icon Trailing icon | width=24 height=24 fill=$--foreground icon=plus library=lucide
  frame Content | layout=vertical width=fill_container height=fill_container padding=[0,"$--space-l"] gap=$--space-l
    text Date | fill=$--muted-foreground content="Monday, November 2" fontFamily=$--font-secondary fontSize=$--font-size-body
    text Hidden note | fill=$--muted-foreground content="Not shown" fontFamily=$--font-secondary fontSize=$--font-size-caption enabled=false
    frame Habit list | layout=vertical width=fill_container gap=$--space-s
      ref Drink water row → List tile (list_tile, AppListTile) | width=fill_container ref=til01 | @action navigate habit_detail HabitTapped
        frame Leading | width=40 height=40 justifyContent=center alignItems=center fill=$--muted cornerRadius=$--radius-pill
          icon Leading icon | width=20 height=20 fill=$--primary icon=droplet library=lucide
        frame Text | layout=vertical width=fill_container gap=$--space-xs
          text Title | fill=$--foreground content="Drink water" fontFamily=$--font-secondary fontSize=$--font-size-body fontWeight=600
          text Subtitle | fill=$--muted-foreground content="12-day streak" fontFamily=$--font-secondary fontSize=$--font-size-caption
        frame Check button | width=48 height=48 justifyContent=center alignItems=center | @action custom - HabitCheckToggled
          frame Check circle | width=32 height=32 justifyContent=center alignItems=center fill=$--accent cornerRadius=$--radius-pill
            icon Check icon | width=18 height=18 fill=$--accent-foreground icon=check library=lucide
    ref Error area → Empty state (empty_state, AppEmptyState) | width=fill_container ref=emp01
      frame Illustration | width=72 height=72 justifyContent=center alignItems=center fill=$--muted cornerRadius=$--radius-pill
        icon Illustration icon | width=32 height=32 fill=$--destructive icon=cloud-off library=lucide
      text Title | width=fill_container fill=$--foreground content="Couldn't load your habits" textGrowth=fixed-width fontFamily=$--font-primary fontSize=$--font-size-title fontWeight=600 textAlign=center
      text Body | width=fill_container fill=$--muted-foreground content="Try again in a moment." textGrowth=fixed-width fontFamily=$--font-secondary fontSize=$--font-size-body textAlign=center
      ref Retry button → Button (button, AppButton) | ref=btn01 | @action custom - RetryPressed
        icon Icon | width=20 height=20 fill=$--primary-foreground icon=refresh-cw library=lucide enabled=true
        text Label | fill=$--primary-foreground content="Try again" fontFamily=$--font-primary fontSize=$--font-size-label fontWeight=600
TREE
)" "$("$SCRIPT" "$TEXT" --tree scr10)"
assert_eq "--tree of a component keeps its position out and its annotation in" "$(cat <<'TREE'
frame Button | height=48 padding=[0,"$--space-xl"] gap=$--space-s justifyContent=center alignItems=center fill=$--primary cornerRadius=$--radius-m | @component button AppButton
  icon Icon | width=20 height=20 fill=$--primary-foreground icon=plus library=lucide enabled=false
  text Label | fill=$--primary-foreground content="Add habit" fontFamily=$--font-primary fontSize=$--font-size-label fontWeight=600
TREE
)" "$("$SCRIPT" "$TEXT" --tree btn01)"
VALID="$TEXT" variant tree-nested 'node("scr13")["x"] = 10; node("scr13")["y"] = 20; node("scr13")["stroke"] = {"type": "color", "color": "$--border"}'
assert_eq "--tree keeps the position of a node inside the subtree and prints an object as JSON" \
  '  text Date | fill=$--muted-foreground stroke={"type":"color","color":"$--border"} content="Monday, November 2" fontFamily=$--font-secondary fontSize=$--font-size-body x=10 y=20' \
  "$("$SCRIPT" "$TMP/tree-nested.pen" --tree scr12 | sed -n 2p)"
assert_eq "--tree leaves the position of the given node out" \
  'text Date | fill=$--muted-foreground stroke={"type":"color","color":"$--border"} content="Monday, November 2" fontFamily=$--font-secondary fontSize=$--font-size-body' \
  "$("$SCRIPT" "$TMP/tree-nested.pen" --tree scr13)"
assert_status "--tree exits 1 for a node that is not in the file" 1 "$SCRIPT" "$TEXT" --tree scr99
assert_status "exits 2 for --tree without a node" 2 "$SCRIPT" "$TEXT" --tree

printf '{"version": "2.21", "children": [' > "$TMP/broken.pen"
assert_status "exits 1 for a file that is not JSON" 1 "$SCRIPT" "$TMP/broken.pen"
assert_status "exits 2 without a file" 2 "$SCRIPT"
assert_status "exits 2 for a missing file" 2 "$SCRIPT" "$TMP/missing.pen"
assert_status "exits 2 for an unknown option" 2 "$SCRIPT" "$VALID" --pretty
assert_status "exits 2 for two modes" 2 "$SCRIPT" "$VALID" --list --validate
assert_status "exits 2 for two files" 2 "$SCRIPT" "$VALID" "$VALID"

finish
