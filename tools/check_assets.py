"""Verifica asset: registro fonti, voci, duplicati, dimensioni. Exit 1 se qualcosa non va."""
import hashlib
import json
import os
import struct
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
A = os.path.join(ROOT, "assets")
bad = []
files = []
for d, _, fs in os.walk(A):
    for f in fs:
        if not f.endswith((".import", ".uid", ".md")):
            files.append(os.path.relpath(os.path.join(d, f), ROOT).replace("\\", "/"))

with open(os.path.join(A, "ASSET_SOURCES.md"), encoding="utf-8") as fh:
    reg = [r.split("|")[1].strip().strip("`") for r in fh if r.startswith("| `")]
for f in files:
    if not any(f == r or (r.endswith("/*") and f.startswith(r[:-1])) for r in reg):
        bad.append("non registrato: " + f)

seen = {}
for f in files:
    with open(os.path.join(ROOT, f), "rb") as fh:
        b = fh.read()
    h = hashlib.sha256(b).hexdigest()
    if h in seen:
        bad.append(f"duplicato: {f} = {seen[h]}")
    seen[h] = f
    if f.endswith(".png"):
        w, hh = struct.unpack(">II", b[16:24])
        if max(w, hh) > (2048 if "/m6r/" in f else 1024):
            bad.append(f"texture grande: {f} {w}x{hh}")

with open(os.path.join(ROOT, "data", "dialogue.json"), encoding="utf-8") as fh:
    ids = set(json.load(fh)["lines"])
for lang in ("it", "en"):
    have = {f[:-4] for f in os.listdir(os.path.join(A, "audio", "voice", lang)) if f.endswith(".ogg")}
    bad += [f"voce mancante: {lang}/{i}" for i in sorted(ids - have)] + [f"voce orfana: {lang}/{i}" for i in sorted(have - ids)]


def peak(f):
    r = subprocess.run(["ffmpeg", "-v", "info", "-i", os.path.join(ROOT, f), "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True)
    v = [x for x in r.stderr.splitlines() if "max_volume" in x]
    return f, float(v[0].split("max_volume:")[1].split("dB")[0]) if v else None


with ThreadPoolExecutor(4) as ex:
    for f, p in ex.map(peak, [f for f in files if f.endswith(".ogg")]):
        if p is None or p > -0.1 or p < -40:
            bad.append(f"livello audio anomalo: {f} {p} dB")

size = sum(os.path.getsize(os.path.join(ROOT, f)) for f in files) / 1e6
print(f"{len(files)} asset, {size:.1f} MB, {len(ids)} battute per lingua")
print("\n".join(bad) if bad else "PASS asset")
sys.exit(1 if bad else 0)
