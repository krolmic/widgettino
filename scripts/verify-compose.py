#!/usr/bin/env python3
# Composes the side-by-side image that verify-screen looks at: the design export on the
# left and the golden on the right, each under a label with its size in pixels, on a
# gray canvas. Images of different sizes are scaled to the taller one's height, keeping
# their proportions, so a golden written at 1x sits next to a 2x export at the same
# height; images of the same size are placed as they are.
#
# Usage: scripts/verify-compose.py <design.png> <impl.png> <out.png>
#
# Prints three tab-separated lines, the two placed images and the output:
#
#   design <TAB> <width>x<height> <TAB> <placed width>x<placed height> <TAB> <x>,<y>
#   impl <TAB> <width>x<height> <TAB> <placed width>x<placed height> <TAB> <x>,<y>
#   out <TAB> <out.png> <TAB> <width>x<height>
#
# where x,y is the top-left corner of the placed image in the output. The same inputs
# give the same output bytes, and the output's folder is created when missing. Exits 1
# when an input is not an image, 2 for usage errors and a missing input, and 3 when
# Pillow is not installed, with the install command.
import os
import subprocess
import sys

NAME = "verify-compose.py"
HERE = os.path.dirname(os.path.abspath(__file__))
MARGIN = 24
GAP = 24
LABEL_HEIGHT = 56
FONT_SIZE = 28
BACKGROUND = (221, 221, 221)
INK = (17, 17, 17)
LABELS = {"design": "Design", "impl": "Implementation"}


def usage():
    sys.stderr.write("Usage: %s <design.png> <impl.png> <out.png>\n" % NAME)
    sys.exit(2)


def main(argv):
    if len(argv) != 3 or any(a.startswith("-") for a in argv):
        usage()
    design_path, impl_path, out_path = argv
    if subprocess.call([os.path.join(HERE, "check-project.sh")]):
        return 1
    for path in (design_path, impl_path):
        if not os.path.isfile(path):
            sys.stderr.write("%s: no such file: %s\n" % (NAME, path))
            return 2
    try:
        from PIL import Image, ImageDraw, ImageFont, UnidentifiedImageError
    except ImportError:
        sys.stderr.write(
            "%s: Pillow is not installed. Install it with python3 -m pip install Pillow, "
            "or brew install pillow where pip refuses.\n" % NAME
        )
        return 3

    images = []
    for kind, path in (("design", design_path), ("impl", impl_path)):
        try:
            with Image.open(path) as image:
                images.append((kind, image.convert("RGBA")))
        except UnidentifiedImageError:
            sys.stderr.write("%s: %s is not an image\n" % (NAME, path))
            return 1

    height = max(image.height for _, image in images)
    resampling = getattr(Image, "Resampling", Image).LANCZOS
    try:
        font = ImageFont.load_default(size=FONT_SIZE)
    except TypeError:
        font = ImageFont.load_default()

    placed = []
    for kind, image in images:
        label = "%s %dx%d" % (LABELS[kind], image.width, image.height)
        original = (image.width, image.height)
        if image.height != height:
            width = max(1, round(image.width * height / image.height))
            image = image.resize((width, height), resampling)
        placed.append((kind, label, original, image))

    draw = ImageDraw.Draw(Image.new("RGB", (1, 1)))
    columns = []
    for kind, label, original, image in placed:
        left, top, right, bottom = draw.textbbox((0, 0), label, font=font)
        columns.append(max(image.width, right - left))
    width = MARGIN * 2 + GAP + sum(columns)
    total_height = MARGIN * 2 + LABEL_HEIGHT + height
    out = Image.new("RGB", (width, total_height), BACKGROUND)
    draw = ImageDraw.Draw(out)

    x = MARGIN
    y = MARGIN + LABEL_HEIGHT
    for (kind, label, original, image), column in zip(placed, columns):
        draw.text((x, MARGIN + (LABEL_HEIGHT - FONT_SIZE) // 2), label, fill=INK, font=font)
        out.paste(image, (x, y), image)
        print("%s\t%dx%d\t%dx%d\t%d,%d" % (kind, original[0], original[1], image.width, image.height, x, y))
        x += column + GAP

    out_dir = os.path.dirname(os.path.abspath(out_path))
    os.makedirs(out_dir, exist_ok=True)
    out.save(out_path, format="PNG")
    print("out\t%s\t%dx%d" % (out_path, width, total_height))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
