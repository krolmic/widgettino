#!/usr/bin/env python3
# Renders frames of a Lottie animation to PNG files with the project's Flutter and the
# lottie package, the renderer the app ships, so /widgettino:animate looks at what the app
# will draw and puts the same pixels into the design.
#
# Usage: scripts/render-animation.py --prepare
#        scripts/render-animation.py [--sheet <animation.json> <light|dark|#RRGGBB> <out.png> [<frames>]]...
#                                    [--still <animation.json> <out.png>]...
#        Options: --harness <dir> (default .dart_tool/widgettino/animation)
#                 --tokens <tokens.json> (default .widgettino/tokens.json)
#
# Run it from the project root. It renders in a harness, a small Flutter package of its
# own in the harness folder, which is outside the project's tracked files: the project's
# pubspec.yaml, lib/ and test/ stay as they are. The harness is written when missing or
# different, and every Flutter command runs in it through scripts/flutter.sh.
#
#   --prepare  writes the harness and fetches its packages with `flutter pub get`.
#              Prints `ready <TAB> harness <TAB> lottie <version>`.
#   --sheet    renders frames side by side at display size, 200x200 logical pixels each
#              at pixel ratio 2, on a background: the background token of the mode in
#              the tokens file, or a color. <frames> is comma-separated, such as
#              0,45,90; the default is frame 0, the midpoint and the last frame.
#              Prints `sheet <TAB> out.png <TAB> <width>x<height> <TAB> <frames>`.
#   --still    renders frame 0 at 800x800 pixels on a transparent background.
#              Prints `still <TAB> out.png <TAB> 800x800`.
#
# One call renders every --sheet and --still it names in one Flutter run, and prints
# `warning <TAB> animation.json <TAB> <text>` for each warning the lottie package gives
# while it reads a file, such as a feature it does not play.
#
# Exits 1 when an animation is not JSON, a frame is outside it or the render fails, with
# the end of Flutter's output; 2 for usage errors and a missing file; 3 when Flutter is
# missing or the packages cannot be fetched, with the fix.
import json
import os
import re
import subprocess
import sys

NAME = "render-animation.py"
HERE = os.path.dirname(os.path.abspath(__file__))
HARNESS = os.path.join(".dart_tool", "widgettino", "animation")
TOKENS = ".widgettino/tokens.json"
MODES = ("light", "dark")
HEX = re.compile(r"^#[0-9A-Fa-f]{6}$")
FRAMES = re.compile(r"^[0-9]+(,[0-9]+)*$")
DISPLAY_SIZE = 200
STILL_SIZE = 400
PIXEL_RATIO = 2
TAIL = 30

# Keeps the analyzer from reading the project's analysis options for the harness.
ANALYSIS_OPTIONS = "# The harness is not part of the app.\n"

PUBSPEC = """name: widgettino_animation_harness
description: Renders frames of Lottie animations for /widgettino:animate. Not part of the app.
publish_to: none

environment:
  sdk: ^3.0.0

dependencies:
  flutter:
    sdk: flutter
  lottie: ^3.0.0

dev_dependencies:
  flutter_test:
    sdk: flutter
"""

RENDER_TEST = r"""// Renders the frames that jobs.json lists to PNG files and writes results.json.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

const _gap = 8.0;

Color _color(String hex) =>
    Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

void main() {
  final jobs =
      (json.decode(File('jobs.json').readAsStringSync()) as List<dynamic>)
          .cast<Map<String, dynamic>>();
  final results = <Map<String, dynamic>>[];

  tearDownAll(() {
    File('results.json').writeAsStringSync(json.encode(results));
  });

  for (final job in jobs) {
    testWidgets('renders ${job['out']}', (tester) async {
      final bytes = File(job['file'] as String).readAsBytesSync();
      final composition = (await tester.runAsync(
        () => LottieComposition.fromBytes(bytes),
      ))!;
      final frames = (job['frames'] as List<dynamic>).cast<num>();
      final tile = (job['size'] as num).toDouble();
      final ratio = (job['pixelRatio'] as num).toDouble();
      final background = job['background'] as String?;
      final width = tile * frames.length + _gap * (frames.length - 1);
      final span = composition.endFrame - composition.startFrame;

      tester.view.devicePixelRatio = ratio;
      tester.view.physicalSize = Size(width, tile) * ratio;
      addTearDown(tester.view.reset);

      final row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, frame) in frames.indexed) ...[
            if (index > 0) const SizedBox(width: _gap),
            Lottie(
              composition: composition,
              controller: AlwaysStoppedAnimation(
                ((frame - composition.startFrame) / span).clamp(0.0, 1.0),
              ),
              width: tile,
              height: tile,
            ),
          ],
        ],
      );
      final boundary = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: boundary,
              child: background == null
                  ? row
                  : ColoredBox(color: _color(background), child: row),
            ),
          ),
        ),
      );

      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      late int imageWidth;
      late int imageHeight;
      final png = (await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: ratio);
        imageWidth = image.width;
        imageHeight = image.height;
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      }))!;
      File(job['out'] as String)
        ..createSync(recursive: true)
        ..writeAsBytesSync(png);
      results.add({
        'out': job['out'],
        'width': imageWidth,
        'height': imageHeight,
        'warnings': composition.warnings,
      });
    });
  }
}
"""


def usage():
    sys.stderr.write(
        "Usage: %s --prepare\n"
        "       %s [--sheet <animation.json> <light|dark|#RRGGBB> <out.png> [<frames>]]...\n"
        "       %s [--still <animation.json> <out.png>]...\n"
        "Options: --harness <dir>, --tokens <tokens.json>\n" % (NAME, " " * len(NAME), " " * len(NAME)))
    sys.exit(2)


def stop(code, message):
    sys.stdout.flush()
    sys.stderr.write("%s: %s\n" % (NAME, message))
    sys.exit(code)


def parse_args(argv):
    prepare = False
    harness = HARNESS
    tokens = TOKENS
    jobs = []
    args = list(argv)

    def take(count):
        if len(args) < count or any(a.startswith("--") for a in args[:count]):
            usage()
        values = args[:count]
        del args[:count]
        return values

    while args:
        arg = args.pop(0)
        if arg == "--prepare":
            prepare = True
        elif arg == "--harness":
            harness = take(1)[0]
        elif arg == "--tokens":
            tokens = take(1)[0]
        elif arg == "--sheet":
            path, background, out = take(3)
            frames = None
            if args and not args[0].startswith("--"):
                frames = args.pop(0)
                if not FRAMES.match(frames):
                    usage()
            jobs.append({"kind": "sheet", "file": path, "background": background, "out": out, "frames": frames})
        elif arg == "--still":
            path, out = take(2)
            jobs.append({"kind": "still", "file": path, "out": out})
        else:
            usage()
    if prepare == bool(jobs):
        usage()
    return prepare, harness, tokens, jobs


def background(value, tokens):
    """The color of a --sheet background: a #RRGGBB color, or a mode's background token."""
    if HEX.match(value):
        return value.upper()
    if value not in MODES:
        usage()
    if not os.path.isfile(tokens):
        stop(2, "no such file: %s" % tokens)
    try:
        with open(tokens, encoding="utf-8") as handle:
            color = json.load(handle)["colors"][value]["background"]
    except (ValueError, KeyError, TypeError):
        color = None
    if not isinstance(color, str) or not HEX.match(color[:7]):
        stop(1, "%s has no %s background color" % (tokens, value))
    return color[:7].upper()


def last_frame(path):
    """The number of frames of an animation file."""
    if not os.path.isfile(path):
        stop(2, "no such file: %s" % path)
    try:
        with open(path, encoding="utf-8") as handle:
            document = json.load(handle)
        frames = document["op"] - document.get("ip", 0)
    except (ValueError, KeyError, TypeError):
        stop(1, "%s is not a Lottie animation" % path)
    if not isinstance(frames, (int, float)) or frames < 1:
        stop(1, "%s has no frames" % path)
    return int(frames)


def write(path, text):
    """Writes the file when it is missing or holds something else."""
    try:
        with open(path, encoding="utf-8") as handle:
            if handle.read() == text:
                return
    except (IOError, OSError):
        pass
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text)


def flutter(harness, *arguments):
    """Runs Flutter in the harness through scripts/flutter.sh: (exit code, output)."""
    result = subprocess.run([os.path.join(HERE, "flutter.sh")] + list(arguments), cwd=harness,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
    return result.returncode, result.stdout


def tail(output):
    lines = [line for line in output.splitlines() if line.strip()]
    return "\n".join(lines[-TAIL:])


def lottie_version(harness):
    try:
        with open(os.path.join(harness, "pubspec.lock"), encoding="utf-8") as handle:
            match = re.search(r"^  lottie:\n(?:    .*\n)*?    version: \"?([^\"\n]+)\"?", handle.read(), re.M)
    except (IOError, OSError):
        match = None
    return match.group(1) if match else "unknown"


def write_harness(harness):
    """Writes the harness files that are missing or different. The project's .fvmrc
    goes with them, so scripts/flutter.sh picks the project's Flutter in the harness."""
    write(os.path.join(harness, "pubspec.yaml"), PUBSPEC)
    write(os.path.join(harness, "analysis_options.yaml"), ANALYSIS_OPTIONS)
    write(os.path.join(harness, "test", "render_test.dart"), RENDER_TEST)
    pin = os.path.join(harness, ".fvmrc")
    if os.path.isfile(".fvmrc"):
        with open(".fvmrc", encoding="utf-8") as handle:
            write(pin, handle.read())
    elif os.path.isfile(pin):
        os.remove(pin)


def prepare(harness):
    """Writes the harness and fetches its packages; exits 3 when that fails."""
    write_harness(harness)
    code, output = flutter(harness, "pub", "get")
    if code != 0:
        sys.stdout.write(tail(output) + "\n")
        if code == 127:
            stop(3, "Flutter is not available. Install it as the message above says, then run this again.")
        stop(3, "flutter pub get failed in %s, so the lottie package could not be fetched. "
                "Check the network connection and that `flutter pub get` works in this project, then run this again."
             % harness)


def prepared(harness):
    return (os.path.isfile(os.path.join(harness, "pubspec.lock"))
            and os.path.isfile(os.path.join(harness, ".dart_tool", "package_config.json")))


def main(argv):
    only_prepare, harness, tokens, jobs = parse_args(argv)
    if subprocess.call([os.path.join(HERE, "check-project.sh")]):
        return 1
    if only_prepare:
        prepare(harness)
        print("ready\t%s\tlottie %s" % (harness, lottie_version(harness)))
        return 0

    entries = []
    for job in jobs:
        count = last_frame(job["file"])
        if job["kind"] == "still":
            frames = [0]
        elif job["frames"] is None:
            frames = sorted(set([0, count // 2, count - 1]))
        else:
            frames = [int(f) for f in job["frames"].split(",")]
            outside = [f for f in frames if f >= count]
            if outside:
                stop(1, "%s has frames 0 to %d; frame %d is outside it" % (job["file"], count - 1, outside[0]))
        entries.append({
            "file": os.path.abspath(job["file"]),
            "out": os.path.abspath(job["out"]),
            "frames": frames,
            "size": STILL_SIZE if job["kind"] == "still" else DISPLAY_SIZE,
            "pixelRatio": PIXEL_RATIO,
            "background": None if job["kind"] == "still" else background(job["background"], tokens),
        })

    if prepared(harness):
        write_harness(harness)
    else:
        prepare(harness)
    results_path = os.path.join(harness, "results.json")
    if os.path.isfile(results_path):
        os.remove(results_path)
    with open(os.path.join(harness, "jobs.json"), "w", encoding="utf-8") as handle:
        json.dump(entries, handle, indent=2)
        handle.write("\n")

    code, output = flutter(harness, "test", "test/render_test.dart")
    if code == 127:
        sys.stdout.write(tail(output) + "\n")
        stop(3, "Flutter is not available. Install it as the message above says, then run this again.")
    try:
        with open(results_path, encoding="utf-8") as handle:
            results = dict((r["out"], r) for r in json.load(handle))
    except (IOError, OSError, ValueError, KeyError, TypeError):
        results = {}
    if code != 0 or any(entry["out"] not in results for entry in entries):
        sys.stdout.write(tail(output) + "\n")
        stop(1, "the render failed in %s; the end of Flutter's output is above" % harness)

    for job, entry in zip(jobs, entries):
        result = results[entry["out"]]
        size = "%dx%d" % (result["width"], result["height"])
        if job["kind"] == "still":
            print("still\t%s\t%s" % (job["out"], size))
        else:
            print("sheet\t%s\t%s\t%s" % (job["out"], size, ",".join(str(f) for f in entry["frames"])))
    warned = []
    for job, entry in zip(jobs, entries):
        for warning in results[entry["out"]].get("warnings") or []:
            line = "warning\t%s\t%s" % (job["file"], str(warning).replace("\t", " ").replace("\n", " "))
            if line not in warned:
                warned.append(line)
                print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
