#!/usr/bin/env python3
"""Fasst mehrere Prüfbilder in einem beschrifteten Übersichtsbild zusammen (ein Blick statt vieler).
Aufruf: contact_sheet.py ziel.png bild1.png bild2.png … [--cols=3] [--cell=640]      (braucht Pillow)"""
import sys, os
from PIL import Image, ImageDraw


def main():
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    files = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(files) < 2:
        print(__doc__)
        sys.exit(2)
    out, files = files[0], files[1:]
    cols = int(opts.get("cols", min(3, len(files))))
    cell = int(opts.get("cell", 640))
    thumbs = []
    for f in files:
        im = Image.open(f).convert("RGB")
        im.thumbnail((cell, cell), Image.LANCZOS)
        thumbs.append((os.path.splitext(os.path.basename(f))[0], im))
    rows = (len(thumbs) + cols - 1) // cols
    label = 22
    sheet = Image.new("RGB", (cols * cell, rows * (cell + label)), (18, 18, 22))
    d = ImageDraw.Draw(sheet)
    for i, (name, im) in enumerate(thumbs):
        x, y = (i % cols) * cell, (i // cols) * (cell + label)
        sheet.paste(im, (x + (cell - im.width) // 2, y + label + (cell - im.height) // 2))
        d.text((x + 6, y + 4), name, fill=(235, 235, 240))
    sheet.save(out)
    print(f"{out}: {len(thumbs)} Bilder, {sheet.width}x{sheet.height}")


main()
