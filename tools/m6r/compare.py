"""Immagini di consegna: scatti 1080p in JPEG e confronto v0.6 / M6R-A per soggetto."""
import os
from PIL import Image, ImageDraw, ImageFont
R = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
N, V, O = (os.path.join(R, *p) for p in (("test-results", "m6r"), ("test-results", "shots"), ("docs", "m6r")))
names = ["1_panorama", "2_rifugio", "3_narem", "4_mezzo", "5_verme", "6_tempesta"]
for n in names:
    Image.open(os.path.join(N, f"f_{n}.png")).convert("RGB").save(os.path.join(O, n + ".jpg"), quality=92)
pairs = [("crest", names[0]), ("refuge", names[1]), ("narem", names[2]), ("drive", names[3]), ("worm", names[4]), ("storm", names[5])]
w, h = 800, 450
s = Image.new("RGB", (w * 2 + 10, (h + 10) * 6 + 40), (24, 22, 20))
d = ImageDraw.Draw(s)
f = ImageFont.load_default(24)
d.text((10, 6), "v0.6 (respinta)", (230, 220, 200), f)
d.text((w + 20, 6), "M6R-A", (230, 220, 200), f)
for i, (a, b) in enumerate(pairs):
    for x, p in ((0, os.path.join(V, a + ".png")), (w + 10, os.path.join(O, b + ".jpg"))):
        s.paste(Image.open(p).convert("RGB").resize((w, h), Image.LANCZOS), (x, 40 + i * (h + 10)))
s.save(os.path.join(O, "confronto_v06_m6r.jpg"), quality=88)