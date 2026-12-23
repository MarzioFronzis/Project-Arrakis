"""Provino a contatto: python tools/sheet.py uscita.jpg colonne lato file..."""
import os, sys
from PIL import Image, ImageDraw
out, cols, side, fs = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4:]
rows = -(-len(fs) // cols)
w0, h0 = Image.open(fs[0]).size
hh = min(side, side * h0 // w0)
im = Image.new("RGB", (cols * side, rows * (hh + 14)), (40, 40, 40))
d = ImageDraw.Draw(im)
for i, f in enumerate(fs):
    x, y = i % cols * side, i // cols * (hh + 14)
    try:
        t = Image.open(f).convert("RGBA"); t.thumbnail((side, side)); im.paste(t, (x, y), t)
    except Exception:
        pass
    d.text((x + 2, y + hh), os.path.splitext(os.path.basename(f))[0][:32], fill=(255, 255, 255))
im.save(out, quality=88)