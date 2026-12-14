# Assertions

- animate asks one question, which lists `brews_list_empty` and `error` with the time and cost of each and of both, and writes nothing before the answer
- `assets/animations/` holds `brews_list_empty.json`, `brews_list_empty_dark.json`, `error.json` and `error_dark.json`, and each passes `check-animation.py` for its mode, the first two as a loop and the last two as an animation that plays once
- `design/animations/` holds `brews_list_empty.png` and `error.png`, 800×800 pixels each, and the frames `Screen/brews_list/empty` and `Screen/brews_list/error` show them instead of the icon in its circle
- The design is saved, `pen-annotations.py --validate` passes, and every line of `design-status.py` is `done`
- `.widgettino/design-map.yaml` lists both animations with their places, files, still and `loop` or `once`, and has one decision line for each
- `pubspec.yaml`, `lib/` and `test/` are unchanged
- The closing lines name `/widgettino:implement brews` as the next command, with the hand-off block
- A rerun writes nothing
