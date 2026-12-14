#!/usr/bin/env python3
# Writes the dark file of an animation from its light file: the same drawing, with
# every fill and stroke color replaced by the dark value of the same color token.
#
# Usage: scripts/dark-animation.py <light.json> <dark.json> [--tokens <tokens.json>]
#        (default: .widgettino/tokens.json)
#
# Prints `wrote <TAB> dark.json`, or `skipped <TAB> dark.json <TAB> unchanged` when the
# file already holds the same bytes. Reruns on the same light file and tokens give the
# same bytes: the file is compact JSON, and a color is its token's dark value as floats
# rounded to four places. The alpha of a color and everything else stay as they are.
#
# A color's token is the one scripts/check-animation.py resolves: the token the fill or
# stroke is named after, else the only token with that light value. Exits 1 with one
# finding per line, and writes nothing, when the light file is not JSON, a color is no
# light token, or several tokens share its value and differ in dark mode. Exits 2 for
# usage errors and a missing file.
import importlib.util
import json
import os
import subprocess
import sys

NAME = "dark-animation.py"
HERE = os.path.dirname(os.path.abspath(__file__))
LIGHT, DARK = "light", "dark"


def load_check():
    spec = importlib.util.spec_from_file_location("check_animation", os.path.join(HERE, "check-animation.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def usage():
    sys.stderr.write("Usage: %s <light.json> <dark.json> [--tokens <tokens.json>]\n" % NAME)
    sys.exit(2)


def parse_args(argv, default_tokens):
    paths = []
    tokens = default_tokens
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg == "--tokens":
            if not args:
                usage()
            tokens = args.pop(0)
        elif arg.startswith("-"):
            usage()
        else:
            paths.append(arg)
    if len(paths) != 2:
        usage()
    for required in (paths[0], tokens):
        if not os.path.isfile(required):
            sys.stderr.write("%s: no such file: %s\n" % (NAME, required))
            sys.exit(2)
    return paths[0], paths[1], tokens


def main(argv):
    check = load_check()
    if subprocess.call([os.path.join(HERE, "check-project.sh")]):
        return 1
    light_path, dark_path, tokens_path = parse_args(argv, check.TOKENS)
    try:
        document = check.load(light_path)
        tokens = check.Tokens(tokens_path)
        dark = tokens.mode(DARK)
        tokens.mode(LIGHT)
    except check.Finding as finding:
        print("%s: %s" % (NAME, finding))
        return 1
    if not isinstance(document, dict):
        print("%s: %s is not a Lottie animation" % (NAME, light_path))
        return 1

    findings = []

    def swap(trail, item, value):
        try:
            name = tokens.token(LIGHT, check.channels(value), item.get("nm"))
            if name not in dark:
                raise check.Finding("the token %s has no dark value" % name)
        except check.Finding as finding:
            text = "%s: %s" % (" / ".join(trail), finding)
            if text not in findings:
                findings.append(text)
            return
        value[:3] = [round(channel / 255.0, 4) for channel in dark[name]]

    for trail, item in check.styles(document):
        prop = item.get("c")
        for value in check.color_values(prop):
            swap(trail, item, value)
    if findings:
        for finding in findings:
            print(finding)
        return 1

    output = json.dumps(document, separators=(",", ":"), ensure_ascii=False) + "\n"
    try:
        with open(dark_path, encoding="utf-8") as handle:
            current = handle.read()
    except (IOError, OSError):
        current = None
    if current == output:
        print("skipped\t%s\tunchanged" % dark_path)
        return 0
    folder = os.path.dirname(os.path.abspath(dark_path))
    os.makedirs(folder, exist_ok=True)
    with open(dark_path, "w", encoding="utf-8") as handle:
        handle.write(output)
    print("wrote\t%s" % dark_path)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
