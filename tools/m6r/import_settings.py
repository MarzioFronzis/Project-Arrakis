"""Imposta compressione e mipmap delle texture M6R nei file .import (idempotente)."""
import glob, re
for f in glob.glob("assets/m6r/**/*.import", recursive=True):
    t = o = open(f, encoding="utf-8").read()
    if 'importer="texture"' not in t:
        continue
    data = re.search(r"(near|far)_(nor|mask|sun)|ripples", f)
    s = {"compress/mode": "0" if data else "2", "mipmaps/generate": "false" if "_sun" in f or "/sky/" in f.replace("\\", "/") else "true", "detect_3d/compress_to": "0"}
    if not data:
        s["compress/high_quality"] = "true" if ".hdr" in f else "false"
        s["compress/normal_map"] = "1" if re.search(r"_nor(_gl)?\.", f) else "2"
    for k, v in s.items():
        t = re.sub(rf"(?m)^{re.escape(k)}=.*$", f"{k}={v}", t)
    if t != o:
        open(f, "w", encoding="utf-8", newline="\n").write(t)
        print("aggiornato", f)